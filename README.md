# Vetter

**Free IP blocklists built from live attacks, updated every hour.**

Vetter lists addresses caught probing websites built on WordPress, Magento, Joomla, Drupal and more, as well as brute-forcing SSH and mail services on the servers behind them. Point your firewall, web server or WAF at a list URL and it keeps itself current.

Website: **https://vetter.sh** · Check an IP address: https://vetter.sh/#check

This repository holds the documentation, setup guides and policies. The lists themselves are served only from `https://vetter.sh/lists/`; there are no copies here. The code that collects and scores attacks stays private, so attackers can't learn how to avoid being listed.

## Quick start

```
https://vetter.sh/lists/vetter-all-7d.txt
```

Plain text, one IPv4 or IPv6 address per line, lines starting with `#` are comments. Most firewalls can take this URL as-is. Have a look:

```sh
curl -s https://vetter.sh/lists/vetter-all-7d.txt | head -n 8
```

Current list sizes: [stats.json](https://vetter.sh/lists/stats.json)

## Setup guides

Step-by-step guides live on the website: **https://vetter.sh/setup/**

- **Firewalls and routers:** [Palo Alto](https://vetter.sh/setup/palo-alto/) · [FortiGate](https://vetter.sh/setup/fortigate/) · [Sophos](https://vetter.sh/setup/sophos/) · [pfSense](https://vetter.sh/setup/pfsense/) · [OPNsense](https://vetter.sh/setup/opnsense/) · [UniFi](https://vetter.sh/setup/unifi/) · [SonicWall](https://vetter.sh/setup/sonicwall/) · [GL.iNet](https://vetter.sh/setup/glinet/) · [OpenWrt](https://vetter.sh/setup/openwrt/) · [MikroTik](https://vetter.sh/setup/mikrotik/)
- **Edge and CDN:** [Cloudflare](https://vetter.sh/setup/cloudflare/) · [AWS WAF](https://vetter.sh/setup/aws-waf/)
- **Linux servers:** [UFW](https://vetter.sh/setup/ufw/) · [nftables](https://vetter.sh/setup/nftables/) · [firewalld](https://vetter.sh/setup/firewalld/) · [ipset](https://vetter.sh/setup/ipset/) · [CSF](https://vetter.sh/setup/csf/) · [fail2ban](https://vetter.sh/setup/fail2ban/)
- **Web servers and proxies:** [nginx](https://vetter.sh/setup/nginx/) · [Apache](https://vetter.sh/setup/apache/) · [HAProxy](https://vetter.sh/setup/haproxy/) · [Caddy](https://vetter.sh/setup/caddy/)
- **Applications:** [Discourse](https://vetter.sh/setup/discourse/)
- **Mail servers:** [Postfix](https://vetter.sh/setup/postfix/)
- **Security monitoring:** [Wazuh](https://vetter.sh/setup/wazuh/) · [Suricata](https://vetter.sh/setup/suricata/) · [Graylog](https://vetter.sh/setup/graylog/)

## The lists

Every list comes in three windows. An address stays on a list while it has attacked within that window, then drops off by itself.

| Window | Use it for |
|---|---|
| `7d` | The default. Recent, active attackers. Includes home and mobile connections. |
| `30d` | Web server deny lists and anywhere a bit more history helps. Hosting networks only. |
| `90d` | Persistent attackers. Hosting networks only. Largest list. |

**All attacks**

| List | Formats |
|---|---|
| `vetter-all-{7d,30d,90d}` | `.txt` `.json` `.rsc` `.edl.txt` |

**By attack type** (`.txt` only)

| List | Addresses seen |
|---|---|
| `vetter-wordpress-*` | probing WordPress logins, XML-RPC and plugin paths |
| `vetter-magento-*` | probing Magento admin and API paths |
| `vetter-joomla-*` | probing Joomla admin and component paths |
| `vetter-drupal-*` | probing Drupal paths |
| `vetter-ssh-*` | brute-forcing SSH |
| `vetter-mail-*` | brute-forcing SMTP, POP3 and IMAP logins |
| `vetter-portscan-*` | scanning ports |

Example: `https://vetter.sh/lists/vetter-ssh-30d.txt`

The `all` lists are the union of everything, including web application firewall detections that don't fit one category. Full details: [docs/formats.md](docs/formats.md).

## Formats

| Extension | For |
|---|---|
| `.txt` | Almost everything: CSF, pfSense, OPNsense, FortiGate, ipset, nftables, nginx, Apache, Cloudflare |
| `.json` | Scripts and dashboards. Adds score, categories, hit count, first/last seen, ASN, network name, country |
| `.rsc` | MikroTik RouterOS `/import` script |
| `.edl.txt` | Palo Alto Networks external dynamic lists (no comment lines) |
| `.v4.txt` / `.v6.txt` | UniFi Network Lists, SonicWall dynamic groups and other devices that take one address family per list, bare addresses only |

`https://vetter.sh/lists/stats.json` has list sizes and category counts.

## How addresses get listed

Only attacks count: exploit and file probes, login brute force on SSH, mail and admin panels, port scans, and requests matching web application firewall attack signatures. Blocking a country or network never lists an address on its own. Search engines, CDNs, large shared networks and private addresses are never listed.

Details: [docs/methodology.md](docs/methodology.md).

## Listed by mistake?

Email **delist@vetter.sh** with the address and what you were doing at the time. See [docs/delisting.md](docs/delisting.md). You can also [open an issue](../../issues/new/choose), but issues are public.

## Update schedule and fair use

- Lists are rebuilt every hour, a few minutes past the hour (UTC).
- Download each list **no more than once an hour** per system. Clients that download much more often may be rate limited.
- Use HTTPS. Plain HTTP works for `/lists/` only, for old devices that can't do TLS, and gives no protection against the list being altered in transit.

## Terms

The lists are free to use on systems you own or operate, including business use and servers you manage for customers. Selling them, including them in a paid product, or publishing copies or mirrors needs written permission. Keep the header line that names Vetter as the source. No warranty.

Full terms: https://vetter.sh/terms.html · Commercial licensing: licensing@vetter.sh

The docs and code examples in this repository are free to copy and adapt.

## Use it alongside

Vetter covers what we see. For wider coverage, add these well-known lists too:

- [Spamhaus DROP](https://www.spamhaus.org/blocklists/do-not-route-or-peer/): hijacked and criminal network ranges
- [CINS Army](https://cinsscore.com/#list): poor-reputation addresses across many sensors

## About

Vetter is maintained by [Hayden James](https://haydenjames.io), a Linux systems administrator, and supported by [StackLinux](https://stacklinux.com), which provides the servers it runs on.
