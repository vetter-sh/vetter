# Setup guides

Full guides for every platform are on the website: **https://vetter.sh/setup/**

## Firewalls and routers

- [Arista NG Firewall](https://vetter.sh/setup/arista-ng-firewall/): Adds Vetter as a source in the Dynamic Blocklist app of Arista Edge Threat Management NG Firewall (formerly Untangle).
- [BSD pf](https://vetter.sh/setup/bsd-pf/): Drops listed addresses on FreeBSD and OpenBSD with a persistent pf table, loaded from a file and replaced every hour.
- [Check Point](https://vetter.sh/setup/check-point/): Uses a Network Feed object, which the gateway downloads itself, as the source of a Drop rule.
- [Cisco](https://vetter.sh/setup/cisco/): Adds the list as a custom Security Intelligence feed that the management center refreshes and pushes to your firewalls.
- [FortiGate](https://vetter.sh/setup/fortigate/): Reads the list as an external threat feed (IP address connector).
- [GL.iNet](https://vetter.sh/setup/glinet/): One command adds Vetter through the banIP plug-in on firmware 4.x, refreshed hourly.
- [IPFire](https://vetter.sh/setup/ipfire/): Drops listed addresses on IPFire 2.x with an ipset set and two rules in firewall.local, IPFire's documented place for custom firewall rules.
- [Juniper](https://vetter.sh/setup/juniper/): Loads the IPv4 and IPv6 lists as dynamic addresses that the SRX refreshes itself, then denies them in a security policy.
- [MikroTik](https://vetter.sh/setup/mikrotik/): Downloads the plain text list, checks every line, and loads it into an address list every hour.
- [OpenWrt](https://vetter.sh/setup/openwrt/): Adds Vetter to banIP as a custom feed and refreshes it hourly.
- [OPNsense](https://vetter.sh/setup/opnsense/): Loads the list as a URL Table alias and refreshes it hourly.
- [Palo Alto](https://vetter.sh/setup/palo-alto/): Reads the list as an external dynamic list and refreshes it on its own.
- [pfSense](https://vetter.sh/setup/pfsense/): Loads the list hourly with pfBlockerNG, or daily as a URL Table alias without any package.
- [SonicWall](https://vetter.sh/setup/sonicwall/): Loads the plain .v4.txt list as a Dynamic External Address Group on SonicOS 7.
- [Sophos](https://vetter.sh/setup/sophos/): Adds the list as a third-party threat feed that Sophos Firewall polls and blocks itself.
- [Ubiquiti EdgeRouter](https://vetter.sh/setup/ubiquiti-edgerouter/): Drops listed addresses on an EdgeRouter (EdgeOS) with two firewall network groups, filled hourly by a script that swaps in a new ipset without touching the saved config.
- [UniFi](https://vetter.sh/setup/unifi/): Loads the plain .v4.txt and .v6.txt lists as Network Lists on UniFi gateways, refreshed daily.
- [VyOS](https://vetter.sh/setup/vyos/): Two remote groups download the list over HTTPS and two drop rules use them, refreshed hourly by VyOS itself.
- [WatchGuard](https://vetter.sh/setup/watchguard/): Blocks listed addresses on a Firebox with a custom dynamic alias that pulls the list from a URL and sits in Blocked Sites.
- [Zyxel](https://vetter.sh/setup/zyxel/): Loads the list into IP Reputation's External Block List on Zyxel USG FLEX, ATP and USG FLEX H firewalls.

## Edge and CDN

- [Akamai](https://vetter.sh/setup/akamai/): Keeps an Akamai network list updated with Vetter and activates it every hour, so a security policy's IP/Geo Firewall denies listed addresses.
- [AWS WAF](https://vetter.sh/setup/aws-waf/): Keeps two AWS WAF IP sets filled with the list, so a web ACL rule blocks listed addresses in front of CloudFront, load balancers and API Gateway.
- [Bunny.net](https://vetter.sh/setup/bunnynet/): Keeps a Bunny Shield custom access list updated with Vetter, so listed addresses are blocked at bunny.net's edge before they reach your origin.
- [Cloudflare](https://vetter.sh/setup/cloudflare/): Blocks listed addresses at the edge, before they reach your server, using an account IP list and a WAF custom rule.
- [Fastly](https://vetter.sh/setup/fastly/): Keeps a Fastly Next-Gen WAF IP list or a Delivery service's IP block list updated with Vetter, so listed addresses are blocked at Fastly's edge.
- [Imperva](https://vetter.sh/setup/imperva/): Keeps the IP list inside an Imperva Cloud WAF ACL policy updated with Vetter, so every site using that policy blocks listed addresses.
- [Sucuri](https://vetter.sh/setup/sucuri/): Adds the strongest listed addresses to the Sucuri Firewall's IP blocklist through its API, and removes them again when they drop off the list.

## Linux servers

- [CSF](https://vetter.sh/setup/csf/): Downloads the list itself through csf.blocklists (ConfigServer Security & Firewall).
- [Docker](https://vetter.sh/setup/docker/): Drops listed addresses before they reach published container ports, with ipset rules in the DOCKER-USER chain (or an nftables table on Docker 29's nftables backend).
- [fail2ban](https://vetter.sh/setup/fail2ban/): Keep it and add Vetter alongside through nftables or ipset. Known attackers are dropped, and new ones still get banned.
- [firewalld](https://vetter.sh/setup/firewalld/): Two ipsets bound to the drop zone on Red Hat, Rocky, Alma and Fedora servers, refreshed hourly without a reload.
- [ipset](https://vetter.sh/setup/ipset/): Loads the list into ipset sets and drops matches on plain iptables hosts and EdgeRouters.
- [iptables](https://vetter.sh/setup/iptables/): Drops listed addresses with one iptables and one ip6tables rule that match ipset sets, saved so they load again at boot.
- [Kubernetes](https://vetter.sh/setup/kubernetes/): Denies listed addresses at every node of a Calico cluster with a GlobalNetworkSet and a pre-DNAT GlobalNetworkPolicy, refreshed hourly by a small script.
- [nftables](https://vetter.sh/setup/nftables/): Two interval sets on hosts or routers, refreshed hourly in one transaction.
- [Proxmox](https://vetter.sh/setup/proxmox/): Fills the datacenter blacklist IPSet from the list every hour, so every node, and guests with the firewall on, drop listed addresses.
- [Shorewall](https://vetter.sh/setup/shorewall/): Two ipsets refreshed hourly and swapped in one step (no gap in protection), dropped by Shorewall's blrules for IPv4 and IPv6.
- [UFW](https://vetter.sh/setup/ufw/): Drops listed addresses on Ubuntu and Debian servers that use UFW, through two ipset sets and one rule in UFW's own rules files.

## Web servers and proxies

- [Apache](https://vetter.sh/setup/apache/): Blocks listed addresses at the web server with Require not ip.
- [Caddy](https://vetter.sh/setup/caddy/): Blocks listed addresses with a named matcher that the hourly refresh writes and each site block imports.
- [Envoy](https://vetter.sh/setup/envoy/): Blocks listed addresses using Envoy's RBAC filter, with an hourly script updating a listener file that Envoy reloads automatically.
- [F5 BIG-IP](https://vetter.sh/setup/f5-big-ip/): Adds the list as an IP Intelligence feed list on BIG-IP AFM and drops listed addresses with an IP Intelligence policy.
- [HAProxy](https://vetter.sh/setup/haproxy/): Loads the list as an ACL file, so listed addresses get a 403 or are refused before they reach your backends.
- [LiteSpeed](https://vetter.sh/setup/litespeed/): Blocks listed addresses in OpenLiteSpeed with a rewrite map refreshed hourly. LiteSpeed Enterprise servers block them at the firewall.
- [nginx](https://vetter.sh/setup/nginx/): Blocks listed addresses at the web server with deny rules.
- [Traefik](https://vetter.sh/setup/traefik/): Returns 403 to listed addresses through the DenyIP plugin, fed by a generated dynamic config file.
- [Varnish](https://vetter.sh/setup/varnish/): Blocks listed addresses with a VCL ACL that the hourly refresh writes, checks and loads with a graceful VCL reload.

## Windows

- [Windows Firewall](https://vetter.sh/setup/windows-firewall/): Blocks inbound traffic from listed addresses with Windows Firewall rules that a scheduled task refreshes every hour.

## Applications

- [Discourse](https://vetter.sh/setup/discourse/): The discourse-vetter plugin checks new sign-ups against the list.
- [Drupal](https://vetter.sh/setup/drupal/): The Vetter module for Drupal blocks listed IPs on the login, registration and password pages and every form post or API write, or on the whole site.
- [FreePBX and Asterisk](https://vetter.sh/setup/freepbx-and-asterisk/): Drops listed addresses on a FreePBX or Asterisk server using two ipsets (IPv4 and IPv6) refreshed hourly, with the drop rules kept in place across FreePBX Firewall restarts via FreePBX's custom rules files.
- [Gitea and Forgejo](https://vetter.sh/setup/gitea-and-forgejo/): Gitea and Forgejo can't block client IPs themselves, so this blocks the list at the firewall (covering both the web UI and Git over SSH) or at nginx (web only).
- [Joomla](https://vetter.sh/setup/joomla/): The Vetter package for Joomla blocks listed IPs on login pages and every form post or API write, or on the whole site.
- [Magento 2](https://vetter.sh/setup/magento-2/): The Vetter module for Magento 2 and Adobe Commerce blocks listed IPs on login pages and every form post or API write, card testing included, or on the whole store.
- [Mastodon](https://vetter.sh/setup/mastodon/): Adds listed IPs as Mastodon IP rules using Mastodon's tootctl command, renewed hourly, so they get an HTTP 403 on every page and API call.
- [MediaWiki](https://vetter.sh/setup/mediawiki/): Loads the list from a local file through $wgProxyList, so listed IPs can read the wiki but can't edit it. The file is refreshed hourly.
- [OpenMage](https://vetter.sh/setup/openmage/): The Vetter module for OpenMage (Magento 1) blocks listed IPs on login pages and every form post, checkout included, or on the whole store.
- [phpBB](https://vetter.sh/setup/phpbb/): phpBB can't load an IP list, so this blocks the list at the firewall or at nginx in front of the board, refreshed hourly.
- [WordPress](https://vetter.sh/setup/wordpress/): The Vetter plugin blocks listed IPs on the login page, XML-RPC and every form post, or on the whole site.
- [XenForo](https://vetter.sh/setup/xenforo/): XenForo has no documented way to load an IP list, so this blocks the list at the firewall or at nginx in front of the forum, refreshed hourly.

## Hosting control panels

- [aaPanel](https://vetter.sh/setup/aapanel/): Drops listed addresses on an aaPanel server using its own nftables table, alongside the ufw or firewalld rules aaPanel manages.
- [CloudPanel](https://vetter.sh/setup/cloudpanel/): Drops listed addresses on a CloudPanel server with an nftables table of its own, next to CloudPanel's UFW-based firewall.
- [cPanel](https://vetter.sh/setup/cpanel/): Drops listed addresses on cPanel & WHM servers without CSF, with an nftables table of its own next to cPanel's firewall rules, or through Imunify360's external blacklist.
- [CyberPanel](https://vetter.sh/setup/cyberpanel/): Drops listed addresses on a CyberPanel server with two firewalld ipsets bound to the drop zone, next to CyberPanel's own firewall rules.
- [DirectAdmin](https://vetter.sh/setup/directadmin/): Loads the list into CSF, the firewall DirectAdmin installs and works with, through one line in csf.blocklists.
- [HestiaCP](https://vetter.sh/setup/hestiacp/): Loads the list into HestiaCP's own IPset IP lists and drops it with two firewall rules, refreshed hourly by Hestia's own command.
- [Plesk](https://vetter.sh/setup/plesk/): Drops listed addresses on a Plesk for Linux server with an nftables table of its own, next to the Plesk Firewall.
- [Webmin and Virtualmin](https://vetter.sh/setup/webmin-and-virtualmin/): Drops listed addresses on Webmin and Virtualmin servers using its own nftables table, alongside the firewall rules Webmin manages.

## Mail servers

- [Dovecot](https://vetter.sh/setup/dovecot/): Fails IMAP and POP3 logins from listed IPv4 addresses with a deny passdb keyed on the client address.
- [Exim](https://vetter.sh/setup/exim/): Drops SMTP connections from listed addresses with a host list file in the connect ACL.
- [Postfix](https://vetter.sh/setup/postfix/): Rejects mail connections from listed addresses with a cidr table in smtpd_client_restrictions.
- [Rspamd](https://vetter.sh/setup/rspamd/): Rejects mail from listed addresses with one Rspamd multimap rule that downloads the list from its URL and keeps it up to date by itself.

## Security monitoring

- [Elastic](https://vetter.sh/setup/elastic/): Raises Elastic Security alerts for events from listed addresses, using a value list refreshed hourly through the Kibana API and an indicator match rule.
- [Graylog](https://vetter.sh/setup/graylog/): Loads the list as a lookup table that Graylog refreshes itself, so a pipeline rule marks messages from listed addresses.
- [IBM QRadar](https://vetter.sh/setup/ibm-qradar/): Loads the list into a QRadar reference set through the REST API every hour, so a rule raises offenses (alerts) for events from listed addresses (QRadar detects and alerts; it does not block traffic).
- [Microsoft Sentinel](https://vetter.sh/setup/microsoft-sentinel/): Keeps the list as a Sentinel watchlist, replaced daily through the Azure API, so an analytics rule raises alerts for events from listed addresses (Sentinel detects and alerts; it does not block traffic).
- [MISP](https://vetter.sh/setup/misp/): Adds the list as a MISP feed that MISP downloads itself, stored in one fixed event so addresses that leave the list are removed automatically (MISP stores and shares indicators; it does not block traffic).
- [OpenCTI](https://vetter.sh/setup/opencti/): Imports the list as IPv4 and IPv6 address observables using two built-in CSV feeds that OpenCTI downloads every hour (OpenCTI stores and correlates indicators; it does not block traffic).
- [Security Onion](https://vetter.sh/setup/security-onion/): Adds the list to Security Onion's Zeek intel file on the manager, so matching connections are logged in Zeek's intel.log on every sensor (Security Onion monitors and alerts; it does not block traffic).
- [Snort](https://vetter.sh/setup/snort/): Loads the list into Snort 3's reputation inspector as a blocklist, so listed addresses are dropped in inline (IPS) mode or raise alerts in passive (IDS) mode.
- [Splunk](https://vetter.sh/setup/splunk/): Keeps a CSV lookup up to date on the search head, so searches and automatic lookups mark events from listed addresses.
- [Suricata](https://vetter.sh/setup/suricata/): Loads the list as an IP reputation file, so a rule flags or drops traffic from listed addresses.
- [Wazuh](https://vetter.sh/setup/wazuh/): Loads the list as a CDB list on the Wazuh manager, so a rule flags known attackers and active response can block them.
- [Zeek](https://vetter.sh/setup/zeek/): Loads the list into Zeek's Intelligence Framework as an intel file, so matching connections are logged in intel.log (Zeek only logs and does not block traffic).

## Limited support

- [Firewalla](https://vetter.sh/setup/firewalla/): Add the strongest 200 or 2,000 attackers as a target list and block it with one rule; Firewalla can't subscribe to a list URL yet.

## Not a fit

- [Pi-hole, AdGuard Home and NextDNS](https://vetter.sh/setup/dns-filters/): Why DNS filters can't use an IP blocklist, and what to use alongside them.

Using something that isn't listed? Email contact@vetter.sh with what you run, and we'll look at adding it.

If a guide doesn't work on your version, please [open an issue](https://github.com/vetter-sh/vetter/issues/new?template=docs-problem.yml).

## Cloud firewalls

- [Akamai Cloud](https://vetter.sh/setup/akamai-cloud/): Puts the strongest 1,000 entries at the top of a Linode Cloud Firewall as drop rules, refreshed hourly through the API, without touching your own rules.
- [AWS Network Firewall](https://vetter.sh/setup/aws-network-firewall/): Keeps a stateful rule group filled with drop rules for the list, so AWS Network Firewall drops listed addresses on all traffic routed through it, not only web requests.
- [Azure](https://vetter.sh/setup/azure/): Keeps two deny rules in an Azure network security group filled with the list, so listed addresses can't open new connections to your VMs. Azure Firewall users can load an IP Group too.
- [Google Cloud](https://vetter.sh/setup/google-cloud/): Keeps two VPC firewall deny rules filled with the list, so listed addresses can't reach your Compute Engine VMs. Cloud Armor Enterprise users can load address groups for load balancers.
