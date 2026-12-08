# Inherit selected Helm chart defaults in cluster-home

Status: closed without a PRD on 2026-12-06. The measured yield is too low. See the Decision in `discovery.md`. Recorded 2026-12-05.

Received: 2026-12-05

> I have an idea for my cluster-home: could we remove teh helmrelease values from our yaml files if they are the same as chart's defaults? Don't do anything yet, but think of risks

## Decision for discovery

Which explicit HelmRelease values add noise, and which record choices that cluster-home must keep across chart upgrades? A value is a candidate for removal when omitting it has no effect with the pinned chart **and** the operator wants to inherit future chart defaults for that setting.

## Questions to resolve

- **Cluster policy.** Which storage, access, and network settings should stay explicit even when they match upstream? For example, ingress-nginx sets `controller.hostNetwork: false`. Would a future chart change to host networking be acceptable? [Ingress controller release](../../../../../../cluster-home/operations/kube-tools/ingress-nginx/helmrelease.yaml)
- **Effective values.** Can the release be rendered before and after each proposed removal using the exact chart version, dependencies, and Flux inputs? Helm merges maps, replaces lists as a whole, and can use an explicit `null` to remove a default. Sonarr's ingress paths are a useful list case. [Sonarr release](../../../../../../cluster-home/operations/media/sonarr/helmrelease.yaml) · [Helm values guide](https://helm.sh/docs/chart_template_guide/values_files/)
- **Upgrade effects.** Which releases have upgrade hooks that could run when Flux observes changed values, even if the rendered workloads match? [Flux HelmRelease documentation](https://fluxcd.io/flux/components/helm/helmreleases/)

## Expected discovery result

Recommend whether the cleanup is worthwhile. For each value proposed for removal, record the release, chart version, value path, before-and-after render evidence, and why future default changes are acceptable. Record the reason for keeping policy-sensitive or uncertain values. Assess removals separately from chart upgrades so each diff has one cause.
