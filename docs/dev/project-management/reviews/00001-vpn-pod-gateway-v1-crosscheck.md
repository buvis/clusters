---
prd: 00001-vpn-pod-gateway-v1
kind: crosscheck
date: 2026-12-03
head_sha: 7a82e38d
reviewers: alice,blake,bob,carl
codex_thread_id_file: docs/dev/tmp/bob-thread-20261202r1.txt
---

# PRD 00001 cross-check review

A second `/autopilot:review-work-completion` run that started from the same
handoff, in a separate Claude Code session. It ran standalone against
`791e6b29..7a82e38d`, at the same time as the session that ran review cycles 1
and 2 and closed the PRD (`92a1bdf6`, `ea49c938`, `52c7e048`). It is not a third
review cycle. Its findings are mapped below to the dispositions already recorded
in `00001-vpn-pod-gateway-v1-resolution.md`.

Diff range: `791e6b29..7a82e38d`
codex_rung_guard: not fired

Run notes:

- `state.json` listed tasks 4-8 as `pending`, but Git carries them. The run used a
  corrected task list and did not change the state.
- Test gate: `review-stage` skipped it (dirty tree). `pre-commit run yamllint
  --all-files` was run manually and passed. The repo has no unit test suite.
- Bob ran on codex (exit 0). Carl ran on copilot with `gemini-3.8-flash`. Carl
  read Bob's output file before it wrote its own, so his agreement with Bob is
  not independent.
- Alice's and Blake's outputs were saved in lightly condensed form.
- `consolidate_findings.py` wrongly merged Bob's firewall-flush finding (`:82`)
  into the port row. The table below fixes that, and merges paraphrased
  duplicates by hand.

## Consolidated findings and dispositions

| Ref | Consensus | Sev | Finding | Found by | Disposition |
|---|---|---|---|---|---|
| X1 | [4/4] | 🟠 | qBittorrent kept the static NordVPN port in `QBT_TORRENTING_PORT` and the LoadBalancer `bittorrent` port | ALICE, BLAKE, CARL, BOB | Fixed in `92a1bdf6` (env). Service port documented, follow-up 12. |
| X2 | [3/4] | 🟠 | WireGuard private keys are substituted into pod env, so pod inspection shows them | BOB, CARL, ALICE | Deferred: follow-up 11. The PRD prescribed substitution. |
| X3 | [3/4] | 🟡 | Prowlarr Byparr memory limit 1Gi -> 2Gi is outside the scope | ALICE, BOB, CARL | Rejected: separate fix `9d92983a`, now in CHANGELOG. |
| X4 | [3/4] | 🟡 | Gateway-delete recovery and Phase 0 pod-name evidence were missing | ALICE, BLAKE, BOB | Resolved: evidence recovered, deviation accepted (resolution F5, cycle 2 F10). Do not repeat the one-time test. |
| X5 | [2/4] | 🟡 | `annotations: null` and `preserveValues: false` leftovers | ALICE, BLAKE | Fixed in `92a1bdf6`. |
| X6 | [2/4] | 🟡 | Exposed gateway key rotation still open | BOB, CARL | Closed by the maintainer on 2026-12-03 (follow-up 2). |
| X7 | [2/4] | 🟡 | `SECRET_VPN_GATEWAY_USER` and `SECRET_VPN_GATEWAY_PASSWORD` stay in `cluster-secrets.yaml`, but no manifest reads them | ALICE, BLAKE | Resolved 2026-12-03: the maintainer removed both keys with `sops unset`; `SECRET_VPN_GATEWAY_KEY` stays. No manifest references remain. The maintainer confirmed the credentials stayed private, so no rotation was needed. |
| X8 | [2/4] | 🟡 | `iptables -F; ip6tables -F; exec` continues after a failed flush | BOB, CARL | Rejected: PRD 00001 line 60 prescribes this exact command, copied from the retired sidecar. Gluetun installs its own rules. |
| X9 | [1/4] | 🟠 | Reverting an app route after task 6 cannot restore the retired injector | BOB | Resolved: PRD line 173 states it. |
| X10 | [1/4] | 🟡 | Non-media HelmReleases not Ready (zettelkasten, mopidy, snapserver, windmill) | BLAKE | Out of scope: follow-up 3 (`charts.buvis.net` certificate). |
| X11 | [1/4] | ⚪ | Flux SSH-over-443 change is unrelated to the PRD | ALICE | Accepted: own commit `f518c12b`, CHANGELOG, follow-up 9. |
| X12 | [1/4] | ⚪ | Project capsule is stale | ALICE | Tracked: follow-up 10. |
| X13 | [1/4] | ⚪ | Up command adds `random_port:false`, `upnp:false` | BLAKE | Accepted (resolution cycle 2 F6-F8). |

## Alice

See X1-X5, X7, X11, X12. R1: fail, R2: pass, R3: pass, R4: fail, R6: pass,
R7: pass, R8: pass, R9: fail, R10: pass, R11: pass, R12: pass, R13: pass.

## Blake

See X1, X4, X5, X7, X10, X13. B7: fail. All other B1-B19: pass.

## Bob

See X1-X4, X6, X8, X9. R1: fail, R4: fail, R9: fail, R10: fail, others pass.
D1: pass, D2: pass, D3: pass, D4: pass, D5: pass.

## Carl

See X1-X3, X6, X8. R1: fail, R10: fail, others pass.

Verdict: 0 open findings (X7 resolved 2026-12-03)
Tests: pre-commit yamllint passed at 7a82e38d (manual; review-stage gate skipped, dirty tree)
