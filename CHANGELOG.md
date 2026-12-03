# Changelog

## [Unreleased]

### Added

- **vpn**: add a shared NordVPN gateway for media workloads
- **media**: route the Radarr CZ canary through the shared VPN gateway
- **media**: route six media apps through the shared VPN gateway
- **media**: route Prowlarr through the shared VPN gateway
- **media**: use ProtonVPN port forwarding for qBittorrent

### Fixed

- **flux**: keep Git sync working when SSH port 22 is blocked
- **media**: give Byparr 2 GiB to handle Cloudflare challenges
- **media**: prevent Sabnzbd's legacy VPN sidecar from conflicting with the gateway
- **media**: remove Prowlarr's stale VPN sidecar after gateway routing
- **media**: restore qBittorrent's VPN tunnel after a sidecar restart
- **media**: keep qBittorrent's ProtonVPN port when only qBittorrent restarts
- **vpn**: keep WireGuard private keys out of pod specs by reading them from Secrets

### Removed

- **vpn**: retire legacy Gluetun sidecar injection and its watchdog
