# Changelog

Changes to list URLs, formats and fields. Anything that could break a working setup is announced here before it happens.

## 2026-12-31

- IPFire guide: new, simpler setup in one paste, tested on IPFire 2.29 Core Update 207. It keeps the current list when a download fails or comes back too short, and skips private network ranges. **If you use the older setup, please take out its rules in `firewall.local` and its hourly job before you paste the new one.**

## 2026-12-30

- MikroTik guide: new, safer setup. The router now checks the certificate, downloads the plain text list and accepts only valid IPs, instead of importing a downloaded script. **If you use the older setup, please paste the new block:** it replaces the old script, schedule and rules. The old one also did not reload the list right after a reboot; the new one does.
- The `.rsc` files stay available, so existing setups keep working.

## 2026-12-27

- iptables guide: new log-only steps, with a command that counts the addresses that matched.
- `scripts/iptables.sh`: new log-only mode (`VETTER_MODE=log`), `vetter-iptables seen` to list the addresses that matched, and `VETTER_MODE=block` to start blocking. The default is unchanged: it blocks.

## 2026-12-26

- New guide, in alpha: Cisco Meraki MX, with a sync script (`scripts/meraki.py`) that writes the strongest entries to the MX firewall through the Dashboard API. Two methods: Layer 7 rules for port forwarding and 1:1 NAT, or the inbound firewall for networks that already use NAT Exceptions. Tested against a simulated API so far; feedback from live networks is welcome.
- New guide: BunkerWeb (built-in blacklist, `BLACKLIST_IP_URLS`).

## 2026-12-20

- Free lists hold up to 10,000 entries each, strongest first, and every free file (the `.json` included) comes from the same strongest 10,000. The 7-day and 30-day All attacks lists currently fit within the limit. Full lists: Vetter Pro (https://vetter.sh/#pricing). This replaces the earlier note below about lists being uncapped.
- New attack-type lists: `vetter-web-*`, `vetter-bruteforce-*`, `vetter-bot-*` (AI scrapers & bad bots), alongside `vetter-portscan-*`. The per-platform files remain.
- New separate list, AI Shield: `vetter-aishield-*` and `vetter-aishield-ai-*` (block all AI activity), refreshed daily on the free plan.
- New combined files: `vetter-complete[-ai]-*` and `vetter-mix-<types>[-aishield|-aishield-ai]-*` from the list builder on the website.
- CDN edge servers (Bunny, Fastly, CloudFront) are now never listed, like Cloudflare and Sucuri.
- Client use (MSPs, agencies, hosting providers) now needs a licence.
- New guide: OpenWrt 23.05, 24.10 and 25.12 (banIP).
- New guides: UFW, Postfix and Suricata.
- New guides: HAProxy, Caddy and Sophos Firewall. New page: Firewalla (target lists). New strongest-entry size: `top200`.
- New format: CSV with a header row, `vetter-all-{7d,30d,90d}.csv`. New guides: AWS WAF and Graylog.
- New format: Wazuh CDB list, `vetter-all-{7d,30d,90d}.wazuh.txt`. New guide: Wazuh (4.x).
- Lists are no longer capped at 10,000 entries. New strongest-entry files for devices with a size limit: `vetter-all-{7d,30d}.top{1000,2000,5000,10000}.txt`. The Cloudflare guide now uses `vetter-all-7d.top10000.txt`, and the nginx and Apache guides `vetter-all-30d.top10000.txt`.

## 2026-12-19

- New guide: GL.iNet routers (firmware 4.x, banIP plug-in), with a one-line install script (`scripts/glinet.sh`).
- New guide: firewalld (Red Hat, Rocky, Alma, Fedora). New page: why DNS filters (Pi-hole, AdGuard Home, NextDNS) and Vetter do different jobs.
- vetter.sh launched (open to search engines). New guide: using Vetter alongside fail2ban.
- Setup guides moved to the website, with steps, checks and common problems: https://vetter.sh/setup/. The files in `docs/setup/` now point there.
- Setup guide for SonicWall (SonicOS 7 dynamic address groups).
- Plain one-family files for UniFi and similar devices: `vetter-all-{7d,30d,90d}.v4.txt` and `.v6.txt`.
- Palo Alto Networks external dynamic list format: `vetter-all-{7d,30d,90d}.edl.txt`.

## 2026-12-18

- Lists served from `https://vetter.sh/lists/`, rebuilt hourly.
- Formats: `.txt` for every list; `.json` and MikroTik `.rsc` for the `all` lists.
- Category lists: `wordpress`, `magento`, `joomla`, `drupal`, `ssh`, `mail`, `portscan`.
- Windows: `7d`, `30d`, `90d`.
