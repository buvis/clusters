# PRD 00004 assumptions

## 1: Write the ACME DNS-01 policy test

- No CI or pre-commit step calls the scripts in `cluster-home/tests`, so the test has no wiring. It runs by hand, like the other scripts there.

## 2: Switch both issuers to DNS-01 through Cloudflare

- "Same header comment" means the `# Referenced by secretKeyRef ...` line of the vpn-gateway Secret, copied verbatim.
- The Secret names its namespace (`kube-tools`) in the manifest, from the contract `kube-tools/cloudflare-api-token`.
- The corrected solver comment reads "Add a single challenge solver, DNS01 through Cloudflare".
- The CHANGELOG line goes at the end of the `### Fixed` list.

## 3: Deploy the DNS-01 issuers to the home cluster

- The worker went silent after the deploy and was stopped, so its assumptions footer is missing. The orchestrator checked every expected result itself.

## 4: Re-issue the failing certificates

- cert-manager retried both certificates by itself on 2026-12-28 before the manual trigger worked, so the trigger was dropped. The API server had refused the one status patch that was sent.
- The new requests reuse the names `bim-crt-1` and `proxy-outpost-tls-7`. They belong to the certificates in use and stay.
- The orphaned `invalid` Challenge for longhorn.buvis.net was deleted too, because the PRD allows no invalid Challenge at the end. The PRD does not name it.
- The 23 `valid` Challenges of the same old order stay. The success criteria do not cover them.

## 5: Record the DNS-01 result in the follow-ups note

- The deploy date (2026-12-27) and the deleted longhorn.buvis.net Challenge are not in the note, to keep the two additions short.
