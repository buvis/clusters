# B0 dry-run pilot: yield of the Helm defaults cleanup

Measured 2026-12-06 15:20 +0100 on `master` 845583d7 plus the local autopilot commits. Nothing in the repo was changed.

## Method

For each pilot release, the script `pilot_dry_run.py` (beside this file) pulls the chart at the pinned version and renders it with the values of the release (`helm template`). It then removes each leaf value in turn and renders again. A value is removable when the render is identical. All removable values are then removed together and the render is compared once more.

Limits: a list counts as one leaf, because Helm replaces lists whole, so values inside list items are not tested one by one. Values that are removable only as a group are missed. The render uses Helm defaults for the Kubernetes version, the same on both sides.

## Result

| Release | Chart | Leaf values | Removable | Values lines before | after |
|---|---|---|---|---|---|
| ingress-nginx | ingress-nginx 4.15.1 | 15 | 2 | 34 | 32 |
| descheduler | descheduler 0.37.0 | 27 | 0 | 53 | 53 |
| beets | app-template 3.7.3 | 48 | 5 | 110 | 105 |
| sabnzbd | app-template 3.7.3 | 47 | 4 | 91 | 86 |
| **Total** | | **137** | **11 (8%)** | **288** | **276 (-4%)** |

Removable values:

- ingress-nginx: `controller.hostNetwork: false`, `controller.service.type: LoadBalancer`. Both equal the chart default in `values.yaml`.
- beets: `enabled: true` on `persistence.config`, `persistence.config-file`, `persistence.data`, `persistence.media`, and `configMaps.config`.
- sabnzbd: `enabled: true` on `persistence.config`, `persistence.downloads`, `persistence.incomplete`; `controllers.sabnzbd.containers.app.probes.startup.enabled: false`.
- The app-template values are not in the chart `values.yaml`. The default lives in the templates, so only a render shows it.

## Reading

- The yield is low: 12 lines out of 288 in the pilot.
- 9 of the 11 removable values are one pattern, `enabled: true` in app-template releases.
- No stale value (a key the chart does not read) appeared in the pilot.
- The two upstream charts gave 2 lines together. The two ingress-nginx values are network settings (host networking, Service type), the kind the intake brief wanted to keep explicit.
- Projection, not measured: 20 app-template releases at 4 to 5 lines each is about 90 lines for the whole cluster.
