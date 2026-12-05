# Spike: replace qbrr with qui

## Idea (verbatim, follow-up item 7)

Request: `qbrr-to-qui`

> Replace qbrr (unmaintained, author points to `qui`), or rename `qbrr.yaml` so Renovate sees it.

## Facts

- `cluster-home/operations/media/qbittorrent/qbrr.yaml` runs `ghcr.io/buroa/qbrr:0.1.6` against `http://qbittorrent.media:8080` with `SECRET_QB_USERNAME`/`SECRET_QB_PASSWORD`.
- Renovate's `helm-values` manager only scans files matching `helmrelease.yaml`, so this image never updates.
- tqm (same directory) already tags and cleans torrents.

## Smallest end-to-end outcome

1. State in one paragraph what qbrr does for this cluster today, from its logs and upstream README.
2. Run qui in a scratch namespace `spike-qui`, pointed at qBittorrent, with the same credentials Secret pattern as `tqm-secret.yaml`, and show it performs that same job (or show the job is already covered by tqm, so qbrr can go with no replacement).

qBittorrent itself is not changed. Nothing in `media` changes.

## Guessed contract

- Use a disposable local Kubernetes cluster for `spike-qui`, synthetic credentials, and a private test torrent (guess).
- Feed the same tracker failure to each daemon in turn. Observe a retry for the failed torrent and use a healthy torrent as a control (guess).
- qbrr's job is re-announcing stalled torrents to trackers (guess).
- qui (`autobrr/qui`) offers the same function as a built-in automation (guess).
- qui needs a persistent volume for its own state (guess).

## Graduates to

A PRD that either moves qui into `cluster-home/operations/media/qui/helmrelease.yaml` and deletes qbrr, or deletes qbrr outright when tqm covers it.

## Reproduce the comparison

From the spike worktree, run `bash docs/dev/project-management/spikes/qbrr-to-qui/run.sh`. This requires local Docker with privileged containers, Bash and Mike Farah's yq v4. The runner starts its own k3s node, runs both trials in `spike-qui`, and removes the node and its volumes on exit.

Each daemon gets its own qBittorrent 5.3.1, the image pinned in `media`. The pods use synthetic Kubernetes Secret credentials, ephemeral storage and loopback networking. Each qBittorrent gets two private one-byte test torrents with no peers. The tracker accepts one immediately. It returns an unregistered error for the other until the recorder sees the daemon request reannouncement for its hash. This distinguishes daemon action from qBittorrent's own retries.

## What the configuration tells us

On 2026-12-05, both trials passed. qbrr 0.1.6 and qui 1.37.0 each sent one force-reannounce request for the rejected hash and zero for the healthy hash. The tracker then accepted the rejected torrent. qbrr logged `Reannounced successfully` and qui recorded a `succeeded` activity for that hash. These are scratch daemon logs. The trial did not sample production logs or measure how often this happens in `media`.

The cluster starts qbrr 0.1.6 without arguments. Its daemon scans stalled torrents every seven seconds, skips healthy trackers and considers up to 300 seconds of active time. It allows three attempts per cycle and leaves the torrent in place if recovery fails. The configured tqm jobs run `retag`, `clean` and `orphan`. The tracker-error tag records a condition and does not request another announce. [qbrr usage](https://github.com/buroa/qbrr/blob/0.1.6/README.md) · [Daemon settings](https://github.com/buroa/qbrr/blob/0.1.6/internal/config/config.go) · [Loop and age limit](https://github.com/buroa/qbrr/blob/0.1.6/cmd/qbrr/main.go)

qui's per-instance Reannounce switch defaults to off. This trial enables it for all stalled torrents, with a 15-second initial wait, a seven-second interval, three retries per cycle and a 300-second age limit. qui measures time since addition. An old torrent resumed today can still qualify under qbrr's active-time limit and fall outside qui's limit. qui also has a cooldown between cycles. [Reannounce settings](https://github.com/autobrr/qui/blob/v1.37.0/documentation/docs/features/reannounce.md) · [Age and state checks](https://github.com/autobrr/qui/blob/v1.37.0/internal/services/reannounce/service.go)

For a lasting deployment with the default SQLite backend, preserve `/config`, including the database and the secret used to decrypt the stored qBittorrent login. The fixture posts the mounted login to the instance API once. A Kubernetes Secret change alone would not update the stored login. [Storage](https://github.com/autobrr/qui/blob/v1.37.0/documentation/docs/getting-started/docker.md) · [Session secret](https://github.com/autobrr/qui/blob/v1.37.0/documentation/docs/configuration/reference.md)

The original note calls qbrr unmaintained. As checked on 2026-12-05, the repository was unarchived, and 0.1.6 was its latest published release. The qui feature request explicitly names qbrr. Neither source confirms a maintenance handoff. Renaming the qbrr manifest to match the repo's Renovate pattern remains an option if image discovery is the only goal. [qbrr release](https://github.com/buroa/qbrr/releases/tag/0.1.6) · [qui feature request](https://github.com/autobrr/qui/issues/604)

## Open question

Does recovery need to cover older torrents that were paused soon after addition? If the requirement is recovery for new additions, graduate the tested settings. If active-time parity is required, retain qbrr and bring its manifest into Renovate's scan.
