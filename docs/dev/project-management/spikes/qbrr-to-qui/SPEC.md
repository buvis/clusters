# Spike: replace qbrr with qui

## Idea (verbatim, follow-up item 7)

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

- qbrr's job is re-announcing stalled torrents to trackers (guess).
- qui (`autobrr/qui`) offers the same function as a built-in automation (guess).
- qui needs a persistent volume for its own state (guess).

## Graduates to

A PRD that either moves qui into `cluster-home/operations/media/qui/helmrelease.yaml` and deletes qbrr, or deletes qbrr outright when tqm covers it.
