# Methodology

How an address gets on a Vetter list, and how it comes off.

## Where the data comes from

Vetter is built from attackers observed in traffic monitored by [StackLinux](https://stacklinux.com). Two kinds of evidence are collected every hour:

- **Web traffic** at the edge: requests blocked by web application firewall attack signatures, requests for exploit and probe paths, and rate-limit hits.
- **Server firewalls and login-failure detection**: SSH, mail, FTP and control-panel brute force, port scans and web server security-module blocks.

No third-party lists or user reports are imported. Every listed address was seen attacking directly.

## What counts as evidence

Only attacks:

- requests to platform login, admin and known-vulnerable paths (WordPress, Magento, Joomla, Drupal)
- probes for files that should never be public (`.env`, `.git`, backups, web shells)
- requests matching attack signatures: SQL injection, cross-site scripting, path traversal, remote code execution and similar
- repeated login failures on SSH, mail, FTP and control panels
- port scans

What does **not** count: our own policy blocks. Blocking a country, a network or a user agent on a monitored site never lists an address on its own.

## Scoring

Each event type carries points according to how strong the evidence is. A request for a web shell or a SQL injection attempt is strong; a single `GET` of a login page is weak. Repeats add to the score with diminishing returns, and an address seen attacking several monitored targets is weighted up. An address is listed when its score in the window passes a fixed threshold, and each list is ordered by score. The exact points and threshold aren't published, so attackers can't learn how to stay just below them.

Some signals are deliberately weak or ignored on their own:

- generic anomaly scores, which ordinary visitors with unusual URLs can trip
- failed mail and control-panel logins from a home connection on a single target, which usually means someone's phone has an old password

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

## Limits

- Vetter sees attacks on the infrastructure it monitors, not the whole internet. Use it alongside broader lists.
- Attackers rent and abandon addresses. An address that attacked last week may belong to someone else today. Start with the 7-day list and watch what it blocks.
- The exact weights and thresholds are tuned over time and not published, so they can't be used to stay just under the line.
