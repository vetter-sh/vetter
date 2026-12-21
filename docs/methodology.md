# Methodology

How an address gets on a Vetter list, and how it comes off.

## Where the data comes from

Vetter is built from attacks on infrastructure operated by [StackLinux](https://stacklinux.com): our own servers and websites, decoy servers and network sensors. Three kinds of evidence are collected every hour:

- **Websites**: requests blocked by web application firewall attack signatures, requests for exploit and probe paths, and rate-limit hits.
- **Server firewalls and login-failure detection**: SSH, mail, FTP and control-panel brute force, port scans and web server security-module blocks.
- **Decoys and sensors**: decoy servers and network sensors that offer nothing real, so only attackers and scanners have a reason to contact them.

No third-party lists or user reports are imported. Every listed address was seen attacking directly.

Independent public lists are used only as a second opinion. An address our own servers caught, on a hosting or unknown network, that falls just short of the listing bar can be listed when IPsum (3+ sources) or CINS Army also reports it. That applies to port scans seen on two or more of our servers and to SSH, FTP and login blocks. Their addresses are never added on their own, and home networks are never listed this way.

## What counts as evidence

Only attacks:

- requests to platform login, admin and known-vulnerable paths (WordPress, Magento, Joomla, Drupal)
- probes for files that should never be public (`.env`, `.git`, backups, web shells)
- requests matching attack signatures: SQL injection, cross-site scripting, path traversal, remote code execution and similar
- repeated login failures on SSH, mail, FTP and control panels
- port scans

What does **not** count: our own policy blocks. Blocking a country, a network or a user agent never lists an address on its own.

## Bad bots

Bots join the attack lists only on behaviour: following hidden trap links, ignoring blocks, repeatedly failing visitor checks, declared low-quality crawlers, and AI bots that keep coming back after being blocked. Search engines and mainstream AI crawlers are never listed, and addresses on home and mobile networks are never listed for bot behaviour alone.

## AI Shield

AI Shield is separate from the attack lists and is about traffic volume and policy, not intent: it cuts AI traffic whether it is well-behaved or not. It blocks the addresses seen from a reviewed set of hosting networks whose traffic on our sites is almost entirely automated (bots and proxies), and includes our bot addresses so one list covers it. The "Block all AI activity" files also add the published ranges of mainstream AI crawlers, for sites and networks that don't allow AI traffic at all.

## Never listed

Search engines, mainstream AI crawlers, CDN edge servers (Cloudflare, Bunny, Fastly, CloudFront, Sucuri), monitoring and webhook services, large shared networks and private addresses. The published ranges of these services are refreshed nightly.

## Scoring

Each event type carries points according to how strong the evidence is. A request for a web shell or a SQL injection attempt is strong; a single `GET` of a login page is weak. Repeats add to the score with diminishing returns, and an address seen attacking several of our systems is weighted up. An address is listed when its score in the window passes a fixed threshold, and each list is ordered by score. The exact points and threshold aren't published, so attackers can't learn how to stay just below them.

Some signals are deliberately weak or ignored on their own:

- generic anomaly scores, which ordinary visitors with unusual URLs can trip
- failed mail and control-panel logins from a home connection on a single target, which usually means someone's phone has an old password
- a single login-failure block (SSH, mail, FTP, control panel) or web server security-module block: it counts only when it repeats, or when a second server sees the same address. Home and mobile addresses with only this kind of evidence need two servers.

## What is never listed

- private, reserved and other non-public addresses
- CDN and proxy networks, including Cloudflare's published ranges
- search engine crawlers and major platforms (for example Google, Apple, Meta)
- internet research scanners (for example Shodan, Censys, Shadowserver), identified by network and reverse DNS
- large shared egress networks where one address stands for thousands of users (enterprise security proxies, satellite internet)
- our own infrastructure

## Home and mobile connections

Home and mobile addresses change hands often. They appear only on the 7-day lists, never on the 30-day or 90-day lists.

## How addresses come off

Nothing is permanent. Each list covers a rolling window; once an address has not attacked for 7, 30 or 90 days, it falls off that list at the next hourly build. To have an address removed sooner, see [delisting.md](delisting.md).

## Reports to AbuseIPDB

Some listed addresses are also reported to [AbuseIPDB](https://www.abuseipdb.com/), so the networks they come from hear about them. A report names the attack type only, never which of our systems was attacked. Home and mobile addresses, and addresses seen only port scanning, are not reported.

## Limits

- Vetter sees attacks on our own infrastructure, not the whole internet. Use it alongside broader lists.
- Attackers rent and abandon addresses. An address that attacked last week may belong to someone else today. Start with the 7-day list and watch what it blocks.
- The exact weights and thresholds are tuned over time and not published, so they can't be used to stay just under the line.
