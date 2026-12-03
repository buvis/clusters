# PRD 00001 review dispositions

The fresh review used Alice for consensus, Blake for the blind PRD review,
and Bob's Claude fallback for doubt and de-slop. The Codex wrapper refused
nested dispatch. The doubt reviewer returned all five rubric verdicts.

| Cycle 1 finding | Disposition |
|---|---|
| F1 | Fixed in `92a1bdf6`. The qBittorrent startup port override took precedence over the port saved by the ProtonVPN hook. The LAN Service stays in place under task 8's original scope. Follow-up item 12 tracks its removal. |
| F2 | Fixed in `92a1bdf6`. The app-template 3.7.3 renders for Prowlarr, Sabnzbd and qBittorrent were byte-identical with and without the null annotation. Removed that annotation key and the explicit default for `preserveValues`. |
| F3, F10 | Documented the image entrypoint and the literal Gluetun port placeholder in the HelmRelease. |
| F4 | The Byparr limit change was a separate fix in `9d92983a`. Phase 0 evidence records its independent reconcile. |
| F5 | Recovered the Phase 0 comparison and canary deletion transcript. Recorded the exact-name deviation, the DNS loss during the canary outage and the Phase 2 live checks in the PRD. |
| F6 | Updated the VPN section and live state in the project capsule. The capsule stays unstaged with its prior local edits. |
| F7 | Added changelog entries for the gateway and the Radarr CZ route. The separate Byparr change remains identifiable in Git. |
| F8 | The maintainer closed the rotation follow-up on 2026-12-03 after confirming the credentials stayed private. Item 11 tracks the move to Secret references. |
| F9 | The current live qBittorrent API returned the forwarded port and the `wg0` binding using localhost. The `lo` target on tunnel teardown is the reset used for the earlier successful Gluetun restart test. |
| F11 | Keep the cert-manager dependency. The gateway webhook needs cert-manager to issue its certificate. |

The pinned qBittorrent version maps `QBT_TORRENTING_PORT` to its startup
option. The live configuration also held the correct port on disk before
the fix. The regression test failed against the pre-fix manifest and
passed against the fix. [qBittorrent 5.3.1 startup options](https://raw.githubusercontent.com/qbittorrent/qBittorrent/release-5.3.1/src/app/cmdoptions.cpp)

Flux applied `92a1bdf6`. A live app-only restart increased the app
container's restart count by one. The pod UID and Gluetun restart count
stayed the same. The API still reported the same ProtonVPN port on `wg0`.

## Cycle 2

| Finding | Disposition |
|---|---|
| F1 | Documented the legacy LAN Service port in the manifest and kept follow-up 12. |
| F2, F3 | Documented the manual test in the PRD. The test now rejects a missing app environment as well as a forced startup port. Both negative cases failed and the fixed manifest passed. |
| F4 | Added the Byparr changelog entry. |
| F5 | Recorded the app-only restart and the Flux revision in the completed PRD. |
| F6, F7, F8 | Kept the existing port setup, forwarding-hook options and startup health wait. The live restart and previous tunnel reconnect verified this combination. |
| F9 | The maintainer closed item 2. Item 11 tracks Secret references. |
| F10 | Accepted the recorded Phase 0 deviation. The sole app replacement followed a separate Byparr reconcile. The one-time canary test has already run. |
