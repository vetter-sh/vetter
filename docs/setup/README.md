# Setup guides

Point your firewall at a list URL. It refreshes itself; nothing to install.

## Firewalls and routers

- [Palo Alto](palo-alto.md): PAN-OS reads the `.edl.txt` form of the list as an external dynamic list.
- [FortiGate](fortigate.md): FortiOS reads the list as an external threat feed (IP address connector).
- [pfSense](pfsense.md): pfSense loads the list as a URL Table alias and refreshes it on a schedule.
- [OPNsense](opnsense.md): OPNsense loads the list as a URL Table alias and refreshes it on a schedule.
- [UniFi](unifi.md): UniFi gateways load the plain `.v4.txt` and `.v6.txt` lists as Network Lists, refreshed daily.
- [SonicWall](sonicwall.md): SonicOS 7 loads the plain `.v4.txt` list as a Dynamic External Address Group.
- [MikroTik](mikrotik.md): RouterOS fetches the `.rsc` script form of the list and imports it hourly.

## Edge / CDN

- [Cloudflare](cloudflare.md): Blocks listed addresses at Cloudflare's edge, before they reach your server, using an account IP list and a WAF custom rule.

## Linux servers

- [nftables](nftables.md): For hosts or routers using nftables: two interval sets, refreshed hourly in one transaction.
- [ipset](ipset.md): For plain iptables hosts (and EdgeRouters): load the list into ipset sets and drop matches.
- [CSF](csf.md): ConfigServer Security & Firewall downloads the list itself via `csf.blocklists`.

## Web servers

- [nginx](nginx.md): Blocks listed addresses at the web server with `deny` rules.
- [Apache](apache.md): Blocks listed addresses at the web server with `Require not ip`.

## Applications

- [Discourse](discourse.md): The [discourse-vetter](https://github.com/haydenjames/discourse-vetter) plugin checks new sign-ups against the list.

Every guide has been tried on the platform it describes or checked against the vendor's documented list format. If something doesn't work on your version, please [open an issue](https://github.com/vetter-sh/vetter/issues/new?template=docs-problem.yml).
