---
prd: docs/dev/project-management/prds/wip/00004-acme-dns01-cloudflare-v1.md
review: 1
date: 2026-12-28
head_sha: 6a89eb2b9779c46dc14d309c3540dc52774b80d4
codex_thread_id: 01a2bbf2-e2e2-7c01-bdf5-df937f1206e2
reviewers: alice,blake,bob
agents:
  alice: available
  blake: available
  bob: available
  carl: unavailable
dispatch_rows:
  bob: 3acf3c40
  carl: 6cbc94ff
---

# Review: 00004-acme-dns01-cloudflare-v1

Diff range: `9bde412d535699603ca14e5944418244c579c16d..6a89eb2b9779c46dc14d309c3540dc52774b80d4`

codex_rung_guard: not fired

Reviewed: 5 completed tasks, full review, cycle 1. The range also holds two Renovate commits (`13d520168`, `93b77d911`) that are not part of this PRD.

Carl (UI lens) is unavailable for this cycle. Both runs, the first and its one retry, exited 1 with `Model "gemini-3.8-flash" is not available`. The diff has no UI files.

## Consolidated Findings

| Ref | Consensus | Severity | Issue | File | Task | Found By |
|-----|-----------|----------|-------|------|------|----------|
| R1 | [2/3] | 🟡 | The test pins the token reference on the issuer side only. It stays green if `cloudflare-api-token.yaml` is removed or its name, namespace or key `api-token` changes. The PRD test contract does not ask for this check, and the live Secret is correct (key `api-token`, base64 length 72) | cluster-home/tests/acme-dns01.sh:12 | 1 | ALICE, BOB |
| R2 | [1/3] | ⚪ | The header comment says the Secret is "Referenced by secretKeyRef so the key stays out of pod and ReplicaSet specs", but both ClusterIssuers read it through `apiTokenSecretRef` and no pod spec is involved. The text is copied from the vpn-gateway Secret because the PRD asks for that header, so the implementation matches the contract. A truthful line would name `apiTokenSecretRef` in the two letsencrypt issuers | cluster-home/operations/kube-tools/cert-manager/operators/cloudflare-api-token.yaml:2 | 2 | ALICE |
| R3 | [1/3] | ⚪ | F2 The supplied Certificate status confirms issuance but does not establish which certificate bim.buvis.net serves. | N/A | 4 | BOB |
| R4 | [1/3] | ⚪ | F3 The capsule claims no prior DNS-01 work exists despite recording incomplete search coverage. | docs/dev/project-management/meta/project-capsule.md:43 | general | BOB |

## Alice

Two low findings: R2, and the finding she shares with Bob in R1. All twelve consensus rules pass (R1 to R4, R6 to R13).

## Blake

No issues found. All nineteen blind rules pass (B1 to B19).

## Bob

Three findings: R1 (medium), R3 and R4 (low). Consensus rule R1 fails, because of the missing Secret check. Rules R2 to R4 and R6 to R13 pass.

R3 is in his VERIFY bucket. Not queued: command shape (it names no exact project verification command). It was measured by hand on 2026-12-28 instead: the cluster ingress serves a verified Let's Encrypt certificate for `bim.buvis.net` with start date 2026-12-28, which is the shared `proxy-outpost-tls` certificate.

D1: pass
D2: pass
D3: pass
D4: pass
D5: pass

## Live checks

All read-only, 2026-12-28.

- 29 of 29 certificates are Ready. `bim-crt` and `proxy-outpost-tls` were issued on 2026-12-28.
- Both ClusterIssuers are Ready with one DNS-01 Cloudflare solver and no HTTP-01 solver.
- No ACME challenge is pending or invalid.
- `bim.buvis.net` returns HTTP 503. This is the known `bim` item (follow-ups item 20), not a certificate fault.

Verdict: 4 findings
Tests: 6 passed, 0 failed, 0 skipped (reused from last-verification.json at 5203f7b)
