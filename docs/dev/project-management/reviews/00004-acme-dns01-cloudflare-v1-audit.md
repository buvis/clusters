# Decision Audit Log: 00004-acme-dns01-cloudflare-v1

PRD: `00004-acme-dns01-cloudflare-v1.md`
Started: 2026-12-28T12:13:44Z
Completed: 2026-12-28T12:13:44Z
Autonomous: 3  |  Deferred: 0  |  Doubts: 0

### [autonomous] 2026-12-28T12:13:44Z

**Decision**: The test pins the token reference on the issuer side only. It stays green if `cloudflare-api-token.yaml` is removed or its name, namespace or key `api-token` changes. The PRD test contract does not ask for this check, and the live Secret is correct (key `api-token`, base64 length 72)

**Choice**: auto-fixed

**Rationale**: fixed by review-close

### [autonomous] 2026-12-28T12:13:44Z

**Decision**: R1: the DNS-01 policy test does not check the Secret manifest

**Choice**: Tail sweep: extend cluster-home/tests/acme-dns01.sh

**Rationale**: Two of three reviewers raised it. A deleted or renamed Secret stops every certificate renewal and the test would stay green.

### [autonomous] 2026-12-28T12:13:44Z

**Decision**: R2, R3, R4: Secret header comment wording, certificate served for bim.buvis.net, capsule sentence on prior DNS-01 work

**Choice**: Discarded, recorded in the ledger

**Rationale**: Single-voice low findings. R3 was also measured: the ingress serves a verified Let's Encrypt certificate for the host.
