---
prd: 00001-vpn-pod-gateway-v1.md
cycle: 1
date: 2026-12-02
head_sha: 7a82e38dd554aef7570acf9c416e2a41a636a29f
reviewers: alice,blake,bob
---

# Review 1: PRD 00001 One VPN gateway for the media apps

Diff range: 791e6b2963faadd855ff7b3f8e37b847492d24b5..HEAD (state `work_start_sha`, full range).
codex_rung_guard: not fired

## Run notes (read first)

- Mode: standalone staging (no `--state`), so `state.json`, dispatch rows and telemetry stayed untouched. Task rows came from a scratch copy.
- State discrepancy: `state.json` lists tasks 4-8 as `pending`. The PRD ticks them `[x]` and Git carries the work (a3836f5a, 7d96912a revert, ba3f6d59 retry, 6d976e9f/aaa162d1/501fdce6 Sabnzbd fixes, 1b279eb5/3c0f5050/bde637a8 Prowlarr, 66f5e056/dbe802af/247db469 qBittorrent, c5d34279 retirement, 57a8b283). Recorded here, not corrected. `state.cycle` is null.
- Reviewer routing:
  - Alice: Claude subagent `autopilot:alice` (legacy engine; `consensus_engine: legacy`).
  - Blake: Claude subagent `autopilot:blake`, blind (PRD and rubric only; no diff, no history).
  - Bob: Claude fallback (`autopilot:worker-opus`, model `opus`) running Bob's exact assembled doubt prompt. `codex-run.sh` exited 3 ("refusing nested dispatch (already inside a CLI agent)") in this session. The guard was not bypassed. No independent OpenAI voice this cycle.
  - Carl: not run. `gemini-run.sh` exited 3 with the same refusal (a dispatch guard refusal, not a latched unavailability). Eve: not active (`doubt_reviewer: codex`, no codex-implemented task).
- Secrets: the `cluster-secrets.yaml` hunk and the two `dispatch-metrics.jsonl` hunks were replaced by a one-line placeholder in the reviewer diff. Reviewers were told to avoid secret files, kubeconfig contents and credential logs, and made no cluster or network calls.
- Pack: ok. Errors from `review-stage`: none.
- Consolidation was model-side after `consolidate_findings.py`. The script ran, but its suffix-stripped merge folded Alice's `preserveValues`/`annotations: null` finding into a qBittorrent port row and left near-duplicates in separate rows (R1/R9, R7/R8/R11). The table below is merged by hand from the three raw outputs. The script's 20-row table and the three raw outputs stay in `docs/dev/tmp/*-output-r1.txt`.
- Repo gate (`.github/workflows/pr-check.yml`: yamllint, `ruff check buvisctl/`): the staged gate run was skipped ("working tree dirty outside the store: docs/dev/.gitkeep"; the dirty tree is kept on purpose). The two commands were run by hand at HEAD instead: yamllint exit 0 with two `document-start` warnings in `cluster-home/test-area/koolna.yaml` and scratch `docs/dev/tmp/vpn-gateway-values.yaml` (neither in the diff), and `ruff check buvisctl/` passed. The parent session ran the five targeted pre-commit hooks against the changed manifests at the reviewed HEAD. All five passed with zero skips.
- Mechanical test checks: no `[MECH]` findings (the diff adds no tests; the block only holds its instructions).
- Cluster-side acceptance (gluetun logs, egress IPs, `FORWARD` policy, `listen_port`, Success Metrics, `flux get`) was not checked. This worker session may not touch the cluster.
- Spot checks by the consolidator against the repo: `qbittorrent/helmrelease.yaml` lines 24, 41, 56-65, 68, 150-154 match the findings; the Prowlarr `1Gi` to `2Gi` change comes from 9d92983a (the byparr container sits in the Prowlarr pod).

## Consolidated findings

| Ref | Consensus | Severity | Issue | File | Task | Found By |
|-----|-----------|----------|-------|------|------|----------|
| F1 | [3/3] | 🟡 | qBittorrent still sets `QBT_TORRENTING_PORT: ${SECRET_VPN_BT_FORWARD_PORT}` (the old NordVPN port) and the Service keeps a LoadBalancer `bittorrent` port on the same secret. gluetun only allows inbound 8080, so the Service port reaches nothing. If only the app container restarts, qBittorrent starts on the stale port and keeps it until gluetun next runs the up command. That works against the PRD metric "qBittorrent listens on the port that ProtonVPN forwards". Drop the env var and the Service port, or document why they stay. | cluster-home/operations/media/qbittorrent/helmrelease.yaml:68 (Service port 150-154) | 8 | ALICE, BLAKE, BOB |
| F2 | [3/3] | 🟡 | Leftovers from the forced-replacement recovery: `defaultPodOptions.annotations: null` (line 41) in sabnzbd, prowlarr, qbittorrent, and `upgrade.preserveValues: false` (line 24, the Flux default, so a no-op) in the same three. The other six routed apps have neither, and the PRD says "nothing else changes". `annotations: null` may be a no-op, so confirm with a render diff before removing it. | cluster-home/operations/media/sabnzbd/helmrelease.yaml:41 | 4, 5, 8 | ALICE, BLAKE, BOB |
| F3 | [2/3] | 🟡 | The qBittorrent app container overrides `command` and hard-codes `exec /usr/bin/catatonit -- /entrypoint.sh`. A Renovate bump that moves the entrypoint leaves the pod down (it fails closed). A comment at line 56 already names the dependency in part. Bob lists this as KNOWN (the startup gate is the PRD's chosen design). | cluster-home/operations/media/qbittorrent/helmrelease.yaml:65 | 8 | ALICE, BOB |
| F4 | [1/3] | 🟡 | Prowlarr's memory limit rises from 1Gi to 2Gi in the reviewed range (commit 9d92983a, a separate byparr fix). It is outside every PRD task and outside "nothing else changes". | cluster-home/operations/media/prowlarr/helmrelease.yaml:77 | 5 | ALICE |
| F5 | [3/3] | 🟡 | Verification gaps. The Phase 2 exit criteria (three Success Metrics, `flux get kustomizations`, `flux get helmreleases -n media`) have no recorded final output in the PRD. The gateway-pod-loss recovery test (about 80 s) was "not repeated"; its stated reason (NordVPN login throttle) no longer applies with WireGuard. The Phase 0 pod-name comparison was not recovered. Cluster-side checks could not be redone statically. Record the evidence or an explicit deviation in the PRD. | docs/dev/project-management/prds/wip/00001-vpn-pod-gateway-v1.md:138 | general | ALICE, BLAKE, BOB |
| F6 | [2/3] | ⚪ | The project capsule is half-updated: it still names `add-vpn-sidecar`, the deleted spike SPEC.md, suspended HelmReleases and tasks 3-8 pending. Follow-up item 10 in `follow-ups-2026-11-29.md` already tracks it. | docs/dev/project-management/meta/project-capsule.md:16 | 7 | ALICE, BOB |
| F7 | [2/3] | ⚪ | CHANGELOG lacks entries for the `vpn-gateway` release (a42c7c28), the radarr-cz canary route (df731887) and the byparr 2Gi fix (9d92983a). | CHANGELOG.md:5 | 2 | ALICE, BOB |
| F8 | [1/3] | ⚪ | WireGuard private keys (`SECRET_VPN_GATEWAY_KEY`, `SECRET_QB_VPN_KEY`) are Flux-substituted into plain `env` values on the pod spec. The old sidecar did the same, so this is no regression. A `secretKeyRef` is optional hardening. | cluster-home/operations/vpn/vpn-gateway/helmrelease.yaml:629 | 2 | ALICE |
| F9 | [1/3] | ⚪ | The up command trusts `WebUI\LocalHostAuth=false` (an accepted PRD premise, unverifiable from the repo). If it is off, the `until wget` loop retries forever with no log of the 401/403. The down command's `lo` interface value is an unstated assumption. | cluster-home/operations/media/qbittorrent/helmrelease.yaml:97 | 8 | BLAKE |
| F10 | [1/3] | ⚪ | The `{{ "{{PORTS}}" }}` double-template escape has no comment. A later "simplification" would break the up command. | cluster-home/operations/media/qbittorrent/helmrelease.yaml:99 | 8 | BOB |
| F11 | [1/3] | ⚪ | The vpn-gateway HelmRelease adds `dependsOn: cert-manager` (kube-tools), which the PRD does not state. Alice confirmed the target exists and the webhook needs it. | cluster-home/operations/vpn/vpn-gateway/helmrelease.yaml:8 | 2 | BLAKE |

## Alice

Consensus lens (Claude, `autopilot:alice`). Findings F1, F2, F3, F4, F5, F6, F7, F8. Checks: no workload carries `vpn/gluetun-inject`; nothing references the deleted policy, CronJob or spike outside notes and the PRD; the `cert-manager` target exists; no TODO or debug markers in the changed manifests. Verdicts: R1 fail, R9 fail; R2-R4, R6-R8, R10-R13 pass (no R5 line emitted).

## Blake

Blind lens (Claude, `autopilot:blake`). Findings F1, F2, F5, F9, F11. Confirmed against the PRD: gateway values, self-heal probe and CPU limit, `vpn` namespace and `angelnu` source, eight `setGateway: "true"` files with no `vpn/gluetun-inject` under `media`, qBittorrent tunnel, sidecar retirement. Verdicts: B7 fail; B1-B6 and B8-B19 pass.

## Bob

Doubt and de-slop lens (Claude fallback, `autopilot:worker-opus`; codex refused nested dispatch). Findings F1, F2, F3, F5, F6, F7, F10. Bob's VERIFY items (run `helm template` with and without `annotations: null`; delete the gateway pod once and time recovery; run the PRD's Success Metric commands) are not runnable here and were not queued (no cycle state).

D1: pass
D2: pass
D3: pass
D4: pass
D5: pass

## Auto-dismissed (ledger)

None (cycle 1, no ledger).

Verdict: 11 findings
Tests: 5 passed, 0 skipped (targeted manifest pre-commit hooks)
