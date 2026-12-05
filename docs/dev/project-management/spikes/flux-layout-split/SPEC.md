# Spike: split the Flux root Kustomization from the apps

## Idea (verbatim, maintainer, 2026-12-05)

> This what you said: "The bootstrap deadlock comes from flux-system substituting from a Secret that only flux-system-extras writes, which itself waits on flux-system. I'll add a temporary empty default to break the cycle, then restore strict mode once the secret exists." bothers me for years. Isn't there a better way of doing this?

## Facts

- In `cluster-home/operations/flux-system/gotk-sync.yaml`, the root path is `./cluster-home/operations`. The root includes app payloads. Nested Kustomize resource lists limit what it includes.
- `cluster-home/operations/flux-system/flux-system-kustomization.patch.yaml` makes it substitute from Secret `cluster-secret-vars`, which `flux-system-extras` (`extras.yaml`, `dependsOn: flux-system`) writes. A new `SECRET_*` key therefore stalls `flux-system` and every Kustomization that depends on it (seen 2026-12-05 with `SECRET_BIM_REPO_CREDENTIALS`).
- Local renders show two cases. The mkdocs-zettelkasten directory includes its own Flux Kustomization and the `bim` HelmRelease. The cert-manager directory includes its HelmRelease and two Flux Kustomizations. The LinkAce list includes only its Flux Kustomization, which points at a separate manifests directory. A path prefix alone cannot establish duplicate ownership.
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

## Replay

Run `bash run.sh` from this directory. It needs local Docker at `/var/run/docker.sock`, Flux CLI 2.10.x, kubectl, jq, Git, and kind or Go. The script creates a kind cluster with its own kubeconfig and serves a disposable Git repository on the kind network. It removes both on exit.

The fixture starts with an existing substitution Secret. Three ConfigMaps stand in for apps so their values and UIDs are directly observable. One child initially applies both its ConfigMap and its own Flux Kustomization, as in the mkdocs-zettelkasten layout. The controller installation sits outside the fixture inventory.

## Observed on 2026-12-06

Flux 2.10.1 ran on kind 0.31.0 with Kubernetes 1.35.0. All four final Kustomizations reported Ready at the same Git revision. The initial eight objects kept their UIDs at every migration checkpoint.

| Fixture commit | Change | Observation |
| --- | --- | --- |
| `6dc4d8e` | Establish the old layout | Root and child inventories both contained the third app and the child definition. |
| `27d360e` | Add `SECRET_X` and its consumer together | Root failed substitution. Extras reported `DependencyNotReady`. The Secret lacked the new key and the consumer retained `baseline`. |
| `3b6a0c3` | Withdraw that pair and set `prune: false` on root and child | Both losing owners applied the revision with pruning disabled. |
| `3065442` | Move definitions to `flux/` and let the old root path include `../flux` for one commit | The root applied its own new path. Extras wrote the Secret. Apps and child took their separate payloads. |
| `2567dca` | Remove the temporary include and restore pruning | Root and child applied the revision with pruning enabled. All eight UIDs still matched. |
| `c7c93ee` | Replay the key and its consumer together | The consumer read `paired`. Flux reconciled unaided. The four inventories had zero shared IDs. |

Final ownership was five control objects under root, one Secret under extras, two app ConfigMaps under apps, and one app ConfigMap under child. Only the apps owner used substitution. Its dependency on extras let it wait for the Secret. The run did not establish whether disabling pruning on the root alone would protect a child that drops its own definition.

## Rollout questions

- Which objects will each owner reconcile in each cluster? Compare the rendered object IDs and current inventories before migration. Keep child payloads out of the parent list and move child definitions that currently apply themselves.
- Where must SOPS decryption run after the move? The fixture uses plain dummy data. The home tree contains encrypted app manifests for Radicale and Windmill as well as the extras Secret. Verify decryption under the owner of each encrypted manifest.
- Which paths must a fresh bootstrap or scheduled Flux update write? Check the home `buvisctl` repository config, the home update workflow, and the office Makefile against the chosen bootstrap directory. Exercise a fresh install separately before rollout.

The upstream example uses distinct infrastructure and application entry points. Flux documents dependency readiness, substitution, inventory and pruning in the Kustomization reference. [Flux example](https://github.com/fluxcd/flux2-kustomize-helm-example) · [Kustomization reference](https://fluxcd.io/flux/components/kustomize/kustomizations/)
