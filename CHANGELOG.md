# Changelog

## [Unreleased]

### Added

- **vpn**: add a shared VPN-A gateway for media workloads
- **media**: route the Radarr CZ canary through the shared VPN gateway
- **media**: route six media apps through the shared VPN gateway
- **media**: route Prowlarr through the shared VPN gateway
- **media**: use VPN-B port forwarding for qBittorrent

### Changed

- **media**: run Beets 2.15 from the LinuxServer image (was the unmaintained beets-custom 2.5.1 build); sidecar files such as `.lrc` are deleted with the emptied import folder instead of moved by extrafiles, while sidecars already in the library are kept
- **gtd**: serve the knowledge base as BUVIS InfoMesh from the `bim` repo at bim.buvis.net (was zkn.buvis.net)

### Fixed

- **talos**: Keep worker rollback available when Talos omits empty machine settings.
- **talos**: Save worker recovery data before patching and check client versions and canary placement.
- **radio**: allow Mopidy up to two minutes to recover after watchdog restarts, retain a failure message in pod status if recovery misses the deadline, and start recovery probes only when their full five-second request budget fits before the deadline
- **windmill**: request the TLS certificate for windmill.buvis.net instead of an old host
- **flux**: keep Git sync working when SSH port 22 is blocked
- **flux**: use GitHub SSH on port 443 when bootstrapping or updating the home cluster
- **media**: give Byparr 2 GiB to handle Cloudflare challenges
- **media**: prevent Sabnzbd's legacy VPN sidecar from conflicting with the gateway
- **media**: remove Prowlarr's stale VPN sidecar after gateway routing
- **media**: restore qBittorrent's VPN tunnel after a sidecar restart
- **media**: keep qBittorrent's VPN-B port when only qBittorrent restarts
- **vpn**: keep WireGuard private keys out of pod specs by reading them from Secrets
- **cert-manager**: issue certificates with DNS-01 so Cloudflare origin timeouts no longer block renewals
- **talos**: Reclaim worker image cache earlier and check disk headroom before updates.

### Removed

- **vpn**: retire legacy Gluetun sidecar injection and its watchdog
- **media**: drop qBittorrent's unused LAN peer port
- **storage**: remove MinIO, which stored no data and no longer gets public images
