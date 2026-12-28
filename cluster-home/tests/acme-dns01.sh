#!/usr/bin/env bash
set -euo pipefail

ops="$(dirname "$0")/../operations"
cm="$ops/kube-tools/cert-manager"

# Certificates must use DNS-01: HTTP-01 validation fails behind the Cloudflare proxy.
for env in production staging; do
  issuer="$cm/operators/letsencrypt-$env.yaml"

  yq --exit-status '.spec.acme.solvers | length == 1' "$issuer" >/dev/null
  yq --exit-status '.spec.acme.solvers[0].dns01.cloudflare.apiTokenSecretRef.name == "cloudflare-api-token"' "$issuer" >/dev/null
  yq --exit-status '.spec.acme.solvers[0].dns01.cloudflare.apiTokenSecretRef.key == "api-token"' "$issuer" >/dev/null
  yq --exit-status '.spec.acme.solvers[0] | has("http01") | not' "$issuer" >/dev/null
done

yq --exit-status '.spec.values.extraArgs | any_c(. == "--dns01-recursive-nameservers-only")' "$cm/helmrelease.yaml" >/dev/null
yq --exit-status '.spec.values.extraArgs | any_c(. == "--dns01-recursive-nameservers=1.1.1.1:53,9.9.9.9:53")' "$cm/helmrelease.yaml" >/dev/null

# Both issuers read the token from this Secret, and the repo is public: placeholder only.
secret="$cm/operators/cloudflare-api-token.yaml"

yq --exit-status '.kind == "Secret" and .metadata.name == "cloudflare-api-token" and .metadata.namespace == "kube-tools"' "$secret" >/dev/null
yq --exit-status '.stringData["api-token"] == "${SECRET_CLOUDFLARE_DNS_TOKEN}"' "$secret" >/dev/null
