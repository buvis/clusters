---
design: skip
default_model: sonnet
model_tier_rationale: exact manifests and flags are given; config-only change with a live issuance check
eligibility: test -n "$(kubectl --kubeconfig cluster-home/infrastructure/.kube/kubeconfig -n flux-system get secret cluster-secret-vars -o jsonpath={.data.SECRET_CLOUDFLARE_DNS_TOKEN})"
---

# ACME DNS-01 through Cloudflare

## Problem

Every new Let's Encrypt order through the HTTP-01 solver fails since at least 2026-12-05. The primary check passes, but Let's Encrypt's secondary (multi-perspective) validation gets a Cloudflare `522` (origin timeout) from remote vantage points, for every `*.buvis.net` host (`bim-crt`, `windmill-crt`, the 25-host `proxy-outpost-tls`). All 25 other certificates last renewed on 2026-10-30/31 and renew again from 2026-12-29 (`proxy-outpost-tls` first, 2026-12-29T05:12Z). On the HTTP-01 path every renewal will fail, and the certificates expire from 2027-01-28.

## Solution

Switch both ClusterIssuers to a DNS-01 solver that writes `_acme-challenge` TXT records through the Cloudflare API. Let's Encrypt then never connects to the origin. cert-manager's own propagation check must use public resolvers, because cluster DNS sends `buvis.net` to the gateway's unbound, which answers from local data. The maintainer adds the API token (Zone DNS Edit on `buvis.net`) as SECRET_CLOUDFLARE_DNS_TOKEN in `cluster-home/operations/flux-system/extras/cluster-secrets.yaml` before this PRD runs; the eligibility check holds the PRD until that key is live, which also avoids the Flux substitution stall a new key causes.

## Requirements

### Must have
- `letsencrypt-production` and `letsencrypt-staging` solve with DNS-01 through Cloudflare, with no HTTP-01 solver left.
- The token reaches cert-manager only through a Secret in namespace `kube-tools`.
- cert-manager checks DNS-01 propagation only against `1.1.1.1:53` and `9.9.9.9:53`.
- `bim-crt`, `windmill-crt` and `proxy-outpost-tls` become Ready.
- A test pins the solver type and the token reference.

### Nice to have
- None.

## Implementation

### Module: issuers
- **Location**: `cluster-home/operations/kube-tools/cert-manager/operators/letsencrypt-production.yaml`, `cluster-home/operations/kube-tools/cert-manager/operators/letsencrypt-staging.yaml`, `cluster-home/operations/kube-tools/cert-manager/operators/cloudflare-api-token.yaml`
- **Responsibility**: Replace each issuer's `solvers` list with one entry dns01.cloudflare.apiTokenSecretRef (`name: cloudflare-api-token`, `key: api-token`). Add the Secret `kube-tools/cloudflare-api-token` (`type: Opaque`, `stringData.api-token: "${SECRET_CLOUDFLARE_DNS_TOKEN}"`) with the same header comment as `cluster-home/operations/vpn/vpn-gateway/secret.yaml`.
- **Exports**: none

### Module: cert-manager flags
- **Location**: `cluster-home/operations/kube-tools/cert-manager/helmrelease.yaml`
- **Responsibility**: Under `values.extraArgs`, keep the existing `--acme-http01-solver-nameservers` line and add `--dns01-recursive-nameservers-only` and `--dns01-recursive-nameservers=1.1.1.1:53,9.9.9.9:53`.
- **Exports**: none

### Module: policy test and record
- **Location**: `cluster-home/tests/acme-dns01.sh`, `CHANGELOG.md`, `docs/dev/project-management/notes/follow-ups-2026-11-29.md`
- **Responsibility**: The test runs `yq --exit-status` on both issuer files (`.spec.acme.solvers | length == 1`, `.spec.acme.solvers[0].dns01.cloudflare.apiTokenSecretRef.name == "cloudflare-api-token"`, no `http01` key) and on the HelmRelease (`.spec.values.extraArgs` contains both new flags). CHANGELOG under `### Fixed`: `- **cert-manager**: issue certificates with DNS-01 so Cloudflare origin timeouts no longer block renewals`.
- **Exports**: none

### Dependencies
- issuers: No dependencies (foundation)
- cert-manager flags: No dependencies (foundation)
- policy test and record: Depends on [issuers, cert-manager flags]

## Tasks

### Phase 0: Foundation
- [ ] Write `cluster-home/tests/acme-dns01.sh` first - Acceptance: `bash cluster-home/tests/acme-dns01.sh` exits non-zero against the current manifests.
- [ ] Change both issuers, add the token Secret, add the two cert-manager flags, add the CHANGELOG line - Acceptance: `bash cluster-home/tests/acme-dns01.sh` exits 0; `pre-commit run --files` on the changed files passes.

### Phase 1: Core
- [ ] Commit, push, `flux reconcile kustomization flux-system --with-source`, then `flux reconcile kustomization cert-manager` and `cert-manager-operators` (depends on: Phase 0) - Acceptance: `kubectl get clusterissuer letsencrypt-production -o jsonpath='{.status.conditions[0].status}'` prints `True`; `kubectl -n kube-tools get secret cloudflare-api-token -o go-template='{{len .data}}'` prints `1`.
- [ ] Re-issue the failing certificates: delete the failed CertificateRequests for `gtd/bim-crt`, `windmill/windmill-crt`, `security/proxy-outpost-tls`, and delete any Challenge whose spec.dnsName is windmill.bobiste.cz. Premise: each request's Ready condition is `False`; skip and report any that is not (depends on: previous task) - Acceptance: `kubectl wait certificate --for=condition=Ready --timeout=15m` succeeds for all three; `kubectl get challenge -A` lists no windmill.bobiste.cz entry.
- [ ] Record the result in follow-up item 14 and the new item for the 522 failures in `docs/dev/project-management/notes/follow-ups-2026-11-29.md` (depends on: previous task) - Acceptance: `rg -n "DNS-01" docs/dev/project-management/notes/follow-ups-2026-11-29.md` matches.

## Success Criteria

- `bash cluster-home/tests/acme-dns01.sh` passes.
- `kubectl get certificate -A` shows every Certificate Ready.
- No Challenge remains in state pending or `invalid` after the re-issue task.
