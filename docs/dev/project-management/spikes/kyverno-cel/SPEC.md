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

## Graduates to

A PRD that migrates all six objects one at a time, deletes legacy objects only after their replacement is proven on a real workload, then lifts the chart pin (`cluster-home/operations/kube-tools/kyverno/helmrelease.yaml`) and the Renovate hold (`.github/renovate/allowedVersions.json`).
