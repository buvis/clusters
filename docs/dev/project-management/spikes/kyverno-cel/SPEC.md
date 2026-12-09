# Spike: Kyverno legacy policies to CEL

## Idea (verbatim, follow-up item 4)

> Migrate Kyverno policies to CEL, then remove the 3.9.2 pin and the Renovate hold. Spike first. See `kyverno-cel-migration.md`.

Background and guard rails: `docs/dev/project-management/notes/kyverno-cel-migration.md`. PRD 00001 removed `add-vpn-sidecar`, so six objects remain: `inject-timezone`, `remove-cpu-limits`, `add-authentik-ingress-annotations`, `snapshot-cronjob-controller`, `validate-one-ingress-host`, `authentik-outpost-multi-host`.

## Smallest end-to-end outcome

In a scratch namespace `spike-kyverno` on the live Kyverno 1.19.2:

1. A `MutatingPolicy` equivalent of `remove-cpu-limits` (including the `gluetun` exception) strips `limits.cpu` from a test Deployment's containers except one named `gluetun`, while the legacy policy is scoped away from that namespace.
2. A `GeneratingPolicy` equivalent of `snapshot-cronjob-controller` creates one CronJob for a test PVC, with the same name pattern (`<ns>-<pvc>-snapshot`), owner reference and node affinity as the legacy output, and keeps it in sync when the PVC label changes.

Nothing outside `spike-kyverno` changes. Legacy policies stay untouched.

## Guessed contract

- CEL `MutatingPolicy` can express "every container except name `gluetun`" with a `ApplyConfiguration` or JSON patch loop (guess).
- `GeneratingPolicy` supports a synchronize-equivalent that updates the CronJob on PVC change (guess).
- The JMESPath-built affinity maps to a CEL expression; the `ignoreAffinity` defect gets fixed in the CEL form (guess).
- A namespace selector on both legacy and new policies lets them run side by side without double-mutation (guess).

## Observed (run 1, 2026-12-06, live Kyverno 1.19.2)

Built with `NamespacedMutatingPolicy` and `NamespacedGeneratingPolicy` in `spike-kyverno`. The namespaced kinds confine the test without any edit to legacy policies. Files: `policies.yaml`, `workloads.yaml`, `adopt.yaml`. The namespace was deleted after the run.

Mutate (`remove-cpu-limits`):

- JSONPatch `filter` + `map` with `indexOf` works. `app` and `init` lost `limits.cpu`. `gluetun` kept it. A container with no limits was skipped.
- It ran next to the legacy policy with no patch conflict. The `has` filter makes the order irrelevant.
- `#` comments inside a CEL expression fail to compile.

Generate (`snapshot-cronjob-controller`):

- `template` + `interpolate: cel` + `(( ))` gives the same name, labels, ownerReference and affinity as the legacy output. Kyverno adds `generate.kyverno.io/*` trigger labels itself.
- A literal `$((` in the shell script must be written `$\((`.
- A whole-value placeholder (`affinity: (( variables.affinity ))`) splices a map. `ignoreAffinity=true` now drops the affinity. This fixes the legacy defect, and the legacy policy ignored the label in the same test.
- A label change on the PVC updates the CronJob in place (same UID). The docs say "modify trigger: downstream deleted". That did not happen.
- A manual edit of the CronJob is reverted (synchronize works).
- A CronJob that existed before, with the same name, is NOT adopted. This is true with `useServerSideApply: true` too. No error or event shows.
- When that CronJob is deleted, nothing recreates it until the policy is re-created. Then `generateExisting` builds it.
- When the policy is deleted, its CronJobs stay. The docs say that the default deletes them.
- When the PVC loses `snapshot.home.arpa/enabled`, the legacy policy deletes its CronJob, but the CEL CronJob stays (an orphan).

## Run 2 plan

The user chose "Refine and re-spike" and gave no answers to the open questions. Run 2 tests them in `spike-kyverno`:

1. Cut-over rehearsal. A legacy `kyverno.io/v1 Policy` (namespaced, `synchronize: true`) generates `<ns>-<pvc>-snapshot`. Delete it and record what happens to its CronJob. Then create the CEL policy with the same name pattern (no `-cel` suffix) and measure the gap until the CronJob exists again.
2. Opt-out fix. Remove `objectSelector` and match every PVC. Make the generation conditional on the labels: `variables.enabled ? generator.Apply(...) : true`. Record whether synchronize deletes the CronJob when a PVC opts out.

## Observed (run 2, 2026-12-07, live Kyverno 1.19.2)

Files: `run2-legacy.yaml`, `run2-cel.yaml`. The namespace was deleted after the run.

Cut-over:

- When the legacy `kyverno.io/v1 Policy` (`synchronize: true`) is deleted, its CronJobs are deleted too. This happens within seconds.
- The CEL policy with the same name pattern, created next, rebuilt both CronJobs about 1 s after creation (`generateExisting`).
- Order: delete legacy, then create CEL. The gap is the time between the two applies (seconds). Run it well away from 03:00.
- In Flux, one commit that removes the legacy policy and adds the CEL policy gives no fixed order. Two commits (remove, then add) or a manual apply is safer. The adoption test in run 1 shows why: when the CEL policy comes first, it skips the CronJobs that still exist.
- A namespaced legacy `Policy` rejects a templated `generate.namespace`. This affects only the test, not the ClusterPolicy.

Opt-out:

- Matching every PVC and generating an empty list when `enabled` is absent does NOT delete the CronJob.
- After opt-out, Kyverno still owns that CronJob and reverts edits to it. So an opted-out PVC keeps its backup job. The legacy policy deletes it.
- No pure generate-side fix was found. Options: a `DeletingPolicy` on a schedule, manual deletion, or accept it (opt-out is rare).

API facts:

- In a namespaced generating policy, `generator.Apply` takes only the list: `generator.Apply([objs])`. In the cluster-wide kind it is `generator.Apply(ns, [objs])`. The docs show only the cluster-wide form. Source: `kyverno/sdk` `extensions/cel/libs/generator/lib.go`.
- `kubectl wait --for=create` fails at once when the object does not exist yet. Use `get --watch`.
- The Kyverno policy controller logged `failed to list matched resource ... found '<'` once. The source was not traced. It may come from an existing cluster policy.

## Graduates to

A PRD that migrates all six objects one at a time, deletes legacy objects only after their replacement is proven on a real workload, then lifts the chart pin (`cluster-home/operations/kube-tools/kyverno/helmrelease.yaml`) and the Renovate hold (`.github/renovate/allowedVersions.json`).
