# Setup guides

Full guides for every platform are on the website: **https://vetter.sh/setup/**

## Firewalls and routers

- [Palo Alto](https://vetter.sh/setup/palo-alto/): PAN-OS reads the list as an external dynamic list and refreshes it itself.
- [FortiGate](https://vetter.sh/setup/fortigate/): FortiOS reads the list as an external threat feed (IP address connector).
- [pfSense](https://vetter.sh/setup/pfsense/): pfSense loads the list as a URL Table alias and refreshes it on a schedule.
- [OPNsense](https://vetter.sh/setup/opnsense/): OPNsense loads the list as a URL Table alias and refreshes it on a schedule.
- [UniFi](https://vetter.sh/setup/unifi/): UniFi gateways load the plain .v4.txt and .v6.txt lists as Network Lists, refreshed daily.
- [SonicWall](https://vetter.sh/setup/sonicwall/): SonicOS 7 loads the plain .v4.txt list as a Dynamic External Address Group.
- [MikroTik](https://vetter.sh/setup/mikrotik/): RouterOS fetches the .rsc script form of the list and imports it hourly.

## Edge and CDN

- [Cloudflare](https://vetter.sh/setup/cloudflare/): Blocks listed addresses at Cloudflare's edge, before they reach your server, using an account IP list and a WAF custom rule.

## Linux servers

- [nftables](https://vetter.sh/setup/nftables/): For hosts or routers using nftables: two interval sets, refreshed hourly in one transaction.
- [ipset](https://vetter.sh/setup/ipset/): For plain iptables hosts (and EdgeRouters): load the list into ipset sets and drop matches.
- [CSF](https://vetter.sh/setup/csf/): ConfigServer Security & Firewall downloads the list itself via csf.blocklists.
- [fail2ban](https://vetter.sh/setup/fail2ban/): Keep fail2ban and add Vetter next to it with nftables or ipset: known attackers are dropped, new ones still get banned.

## Web servers

- [nginx](https://vetter.sh/setup/nginx/): Blocks listed addresses at the web server with deny rules.
- [Apache](https://vetter.sh/setup/apache/): Blocks listed addresses at the web server with Require not ip.

## Applications

- [Discourse](https://vetter.sh/setup/discourse/): The discourse-vetter plugin checks new sign-ups against the list.

If a guide doesn't work on your version, please [open an issue](https://github.com/vetter-sh/vetter/issues/new?template=docs-problem.yml).
