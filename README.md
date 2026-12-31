# Vetter

**IP blocklists built from live attacks & AI traffic. Updated every hour. Free up to 10,000 attackers plus 5,000 AI Shield IPs.**

Vetter lists addresses caught probing websites for exploits, brute-forcing logins and scanning ports on servers, websites and decoys we operate, plus **AI Shield**, a separate list for restricting AI traffic whatever its intent. Point your firewall, web server or WAF at a list URL and it keeps itself current.

[![The vetter.sh homepage](docs/images/vetter-homepage.png)](https://vetter.sh)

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

Current list sizes: [stats.json](https://vetter.sh/lists/stats.json). Pick, combine and copy lists on the website: https://vetter.sh/#lists

## Setup guides

Step-by-step guides live on the website: **https://vetter.sh/setup/**

- **Firewalls and routers:** [Palo Alto](https://vetter.sh/setup/palo-alto/) · [FortiGate](https://vetter.sh/setup/fortigate/) · [Cisco](https://vetter.sh/setup/cisco/) · [Check Point](https://vetter.sh/setup/check-point/) · [Juniper](https://vetter.sh/setup/juniper/) · [Meraki MX](https://vetter.sh/setup/meraki-mx/) (alpha) · [Sophos](https://vetter.sh/setup/sophos/) · [WatchGuard](https://vetter.sh/setup/watchguard/) · [pfSense](https://vetter.sh/setup/pfsense/) · [OPNsense](https://vetter.sh/setup/opnsense/) · [UniFi](https://vetter.sh/setup/unifi/) · [SonicWall](https://vetter.sh/setup/sonicwall/) · [GL.iNet](https://vetter.sh/setup/glinet/) · [OpenWrt](https://vetter.sh/setup/openwrt/) · [MikroTik](https://vetter.sh/setup/mikrotik/)
- **Edge and CDN:** [Cloudflare](https://vetter.sh/setup/cloudflare/) · [AWS WAF](https://vetter.sh/setup/aws-waf/)
- **Linux servers:** [UFW](https://vetter.sh/setup/ufw/) · [iptables](https://vetter.sh/setup/iptables/) · [nftables](https://vetter.sh/setup/nftables/) · [firewalld](https://vetter.sh/setup/firewalld/) · [ipset](https://vetter.sh/setup/ipset/) · [CSF](https://vetter.sh/setup/csf/) · [fail2ban](https://vetter.sh/setup/fail2ban/) · [Docker](https://vetter.sh/setup/docker/) · [Proxmox](https://vetter.sh/setup/proxmox/)
- **Web servers and proxies:** [nginx](https://vetter.sh/setup/nginx/) · [Apache](https://vetter.sh/setup/apache/) · [HAProxy](https://vetter.sh/setup/haproxy/) · [Caddy](https://vetter.sh/setup/caddy/) · [BunkerWeb](https://vetter.sh/setup/bunkerweb/) · [Traefik](https://vetter.sh/setup/traefik/) · [F5 BIG-IP](https://vetter.sh/setup/f5-big-ip/)
- **Windows:** [Windows Firewall](https://vetter.sh/setup/windows-firewall/)
- **Applications:** [WordPress](https://vetter.sh/setup/wordpress/) · [Magento 2](https://vetter.sh/setup/magento-2/) · [OpenMage](https://vetter.sh/setup/openmage/) · [Joomla](https://vetter.sh/setup/joomla/) · [Drupal](https://vetter.sh/setup/drupal/) · [Discourse](https://vetter.sh/setup/discourse/)
- **Hosting control panels:** [Plesk](https://vetter.sh/setup/plesk/)
- **Mail servers:** [Postfix](https://vetter.sh/setup/postfix/) · [Exim](https://vetter.sh/setup/exim/) · [Dovecot](https://vetter.sh/setup/dovecot/)
- **Security monitoring:** [Wazuh](https://vetter.sh/setup/wazuh/) · [Suricata](https://vetter.sh/setup/suricata/) · [Graylog](https://vetter.sh/setup/graylog/) · [Splunk](https://vetter.sh/setup/splunk/)

## The lists

Every list comes in three windows. An address stays on a list while it has attacked within that window, then drops off by itself.

| Window | Use it for |
|---|---|
| `7d` | The default. Recent, active attackers. Includes home and mobile connections. |
| `30d` | Web server deny lists and anywhere a bit more history helps. Hosting networks only. |
| `90d` | Persistent attackers who come back over time. Hosting networks only. |

### Attack lists

| List | Addresses seen |
|---|---|
| `vetter-all-*` | **All attacks**: everything below in one list. Formats: `.txt` `.json` `.csv` `.rsc` `.edl.txt` `.f5.txt` `.wazuh.txt` `.v4.txt` `.v6.txt` |
| `vetter-web-*` | Web attacks: exploit attempts, probes and abuse aimed at web apps |
| `vetter-bruteforce-*` | Brute force: repeated login guessing against SSH, mail and admin pages |
| `vetter-portscan-*` | Port scans: repeated scanning of ports on our servers and decoys |
| `vetter-bot-*` | Bad bots: caught following hidden trap links, or failing human checks again and again. Search engines and major AI crawlers are never listed |

### AI Shield (separate list)

For AI traffic volume and policy, not attacks: it cuts AI traffic volume, bandwidth and server load, whatever its intent. Not part of All attacks (bad bots, for security, are in `vetter-bot-*`).

- **Order:** AI and bot networks first (ranked by requests detected in the last 7 days, busiest first), then bad bots.
- **Free:** the first 5,000 of that order, re-ranked once a day. Try it first: the busiest AI traffic sources we see. "Block all AI activity" adds the published AI crawler ranges after these, so it only makes a difference with Vetter Pro.
- **Vetter Pro:** the complete list, updated every hour. AI traffic changes fast and the busiest addresses shift, so 5,000 may stop being enough; with the full list you are covered whatever the order.

| List | Contents |
|---|---|
| `vetter-aishield-*` | AI traffic from bot and proxy networks. Mainstream AI crawlers stay allowed |
| `vetter-aishield-ai-*` | Block all AI activity: the above plus the published ranges of mainstream AI crawlers (including Anthropic and OpenAI) |

### Combined files

| List | Contents |
|---|---|
| `vetter-complete-*` / `vetter-complete-ai-*` | All attacks + AI Shield in one file, duplicates removed |
| `vetter-mix-<types>[-aishield\|-aishield-ai]-*` | Any combination from the list builder, e.g. `vetter-mix-web-bruteforce-aishield-7d.txt`. Chosen attack types fill first, then AI Shield |

### By attack type (`.txt` only, kept for existing setups)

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

The `all` lists are the union of every attack type, including web application firewall detections that don't fit one category. Full details: [docs/formats.md](docs/formats.md).

## Free limit and Vetter Pro

Free lists hold up to **10,000 attackers** and up to **5,000 AI Shield IPs**. All free attack files draw from the same strongest 10,000 attackers, so combining them never adds up to more; AI Shield has its own 5,000. When there are more, you get the strongest; the weakest are left out. Vetter Pro lists are complete.

**Vetter Lite** raises the limits to 15,000 attackers and 10,000 AI Shield IPs, through a private link for 1 network, with the same hourly updates.

[Vetter Pro](https://vetter.sh/#pricing) gives the full lists with no limit, through private download links (Pro: up to 5 networks; MSP & hosting: up to 100), with faster updates (attack lists every 15 minutes, AI Shield every hour) and a license for systems you manage for clients (MSP & hosting plan).

## Formats

| Extension | For |
|---|---|
| `.txt` | Almost everything: CSF, pfSense, OPNsense, FortiGate, ipset, nftables, nginx, Apache, Cloudflare |
| `.json` | Scripts and dashboards. Adds score, categories, hit count, first/last seen, ASN, network name, country |
| `.csv` | Tools that read a table from a URL (Graylog). Columns `ip,categories` |
| `.f5.txt` | F5 BIG-IP AFM IP Intelligence feed lists (`address,mask,bl,`) |
| `.wazuh.txt` | Wazuh CDB lists (`key:value`, value = attack types) |
| `.rsc` | MikroTik RouterOS `/import` script, kept for existing setups. New setups: see the [MikroTik guide](https://vetter.sh/setup/mikrotik/) |
| `.edl.txt` | Palo Alto Networks external dynamic lists (no comment lines) |
| `.v4.txt` / `.v6.txt` | UniFi Network Lists, SonicWall dynamic groups and other devices that take one address family per list, bare addresses only |

`https://vetter.sh/lists/stats.json` has list sizes and category counts.

## How addresses get listed

Only attacks count: exploit and file probes, login brute force on SSH, mail and admin panels, port scans, requests matching web application firewall attack signatures, and bots caught misbehaving. An address is only listed for attacks it made itself, never because of its country or network. Search engines, mainstream AI crawlers, CDN edge servers (Cloudflare, Bunny, Fastly, CloudFront, Sucuri), monitoring services and large shared networks are never listed.

Details: [docs/methodology.md](docs/methodology.md).

## Listed by mistake?

Email **delist@vetter.sh** with the address and what you were doing at the time. See [docs/delisting.md](docs/delisting.md). You can also [open an issue](../../issues/new/choose), but issues are public.

## Update schedule and fair use

- Attack lists are rebuilt every hour, a few minutes past the hour (UTC). Free AI Shield files refresh once a day.
- Download each list **no more than once an hour** per system. Clients that download much more often may be rate limited.
- Use HTTPS. Plain HTTP works for `/lists/` only, for old devices that can't do TLS, and gives no protection against the list being altered in transit.

## Listed in

- [FilterLists](https://filterlists.com/)
- [free-for-dev](https://github.com/ripienaar/free-for-dev)
- [stack-on-a-budget](https://github.com/255kb/stack-on-a-budget)
- [Open-Source-Threat-Intel-Feeds](https://github.com/Bert-JanP/Open-Source-Threat-Intel-Feeds)
- [awesome-suricata](https://github.com/satta/awesome-suricata)

## Add Vetter to your project

Open-source projects may include the free list URLs as an option or a default, without asking us.

| List | URL |
|---|---|
| All attacks, IPv4 and IPv6 | `https://vetter.sh/lists/vetter-all-7d.txt` |
| All attacks, IPv4 only | `https://vetter.sh/lists/vetter-all-7d.v4.txt` |
| All attacks, IPv6 only | `https://vetter.sh/lists/vetter-all-7d.v6.txt` |

- Have each installation download the list from vetter.sh itself, at most once an hour.
- Don't publish copies or include the lists in another blocklist without written permission. Copies go stale, and IPs we removed would stay blocked.
- Keep the header line that names Vetter as the source. Your tool may strip comments when it loads the list.
- Commercial products need written permission to ship the URLs as a default: licensing@vetter.sh
- The free lists are for your users' own systems. Protecting systems they manage for clients needs the [MSP & hosting plan](https://vetter.sh/msp/).

Added Vetter to your project, or need another format? Email contact@vetter.sh.

## Terms

The free lists can be used on systems you or your own organization own or operate, including business use. Deploying them on systems you manage for clients (MSPs, agencies, consultants, hosting providers) needs a license: the [MSP & hosting plan](https://vetter.sh/#pricing). Selling the lists, including them in a paid product, or publishing copies or mirrors needs written permission. Keep the header line that names Vetter as the source. No warranty.

Full terms: https://vetter.sh/terms.html · Commercial licensing: licensing@vetter.sh

The docs and code examples in this repository are free to copy and adapt.

## Use it alongside

Vetter covers what we see. For wider coverage, add these well-known lists too:

- [Spamhaus DROP](https://www.spamhaus.org/blocklists/do-not-route-or-peer/): hijacked and criminal network ranges
- [CINS Army](https://cinsscore.com/#list): poor-reputation addresses across many sensors

## About

Vetter is maintained by [Hayden James](https://haydenjames.io), a Linux systems administrator, and supported by [StackLinux](https://stacklinux.com), which provides the servers it runs on.
