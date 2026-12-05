# Spike: split the Flux root Kustomization from the apps

## Idea (verbatim, maintainer, 2026-12-05)

> This what you said: "The bootstrap deadlock comes from flux-system substituting from a Secret that only flux-system-extras writes, which itself waits on flux-system. I'll add a temporary empty default to break the cycle, then restore strict mode once the secret exists." bothers me for years. Isn't there a better way of doing this?

## Facts

- `cluster-home/operations/flux-system/gotk-sync.yaml`: Kustomization `flux-system` has `path: ./cluster-home/operations`, so it applies every manifest in the tree, including each app's HelmRelease.
- `cluster-home/operations/flux-system/flux-system-kustomization.patch.yaml` makes it substitute from Secret `cluster-secret-vars`, which `flux-system-extras` (`extras.yaml`, `dependsOn: flux-system`) writes. A new `SECRET_*` key therefore stalls `flux-system` and every Kustomization that depends on it (seen 2026-12-05 with `SECRET_BIM_REPO_CREDENTIALS`).
- 13 child Kustomizations (`cert-manager.yaml`, `linkace.yaml`, `mkdocs-zettelkasten.yaml` and others) point inside the same tree, so their manifests are applied twice, by the root and by the child.
- `cluster-office/` has the same layout.

## Smallest end-to-end outcome

On a throwaway kind cluster with Flux 2.10 and a copy of this layout (three dummy apps, one `${SECRET_X}` consumer):

1. Reproduce the stall: add a new key and its consumer in one commit.
2. Move to: `flux-system` applies only the bootstrap folder with no substitution; a new `apps` Kustomization (`dependsOn: flux-system-extras`) applies the rest with substitution.
3. Show the handover keeps every object (no delete or recreate: same `metadata.uid` before and after), then show that a new key and its consumer in one commit reconcile with no stall.

## Guessed contract

- Moving the bootstrap folder out of `operations/` (for example to `cluster-home/flux/`) is simpler than per-folder `kustomization.yaml` lists (guess).
- Setting `prune: false` on `flux-system` for the handover, then back to `true`, prevents deletes (guess).
- The new owner adopts existing objects through server-side apply without a recreate (guess).
- Child Kustomizations can stay as they are once the root no longer covers their folders (guess).

## Graduates to

A PRD that moves `cluster-home` first, then `cluster-office`, with a uid-preservation check per step.
