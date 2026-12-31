# List formats

All lists live under `https://vetter.sh/lists/` and are rebuilt every hour. File names follow:

```
vetter-<scope>-<window>.<ext>
```

- **scope**: `all`; attack types `web`, `bruteforce`, `portscan`, `bot`; AI Shield `aishield`, `aishield-ai`; combined `complete`, `complete-ai` and `mix-<types>[-aishield|-aishield-ai]`; and the older per-platform files `wordpress`, `magento`, `joomla`, `drupal`, `ssh`, `mail`
- **window**: `7d`, `30d`, `90d`
- **ext**: `txt` for every scope; `json`, `csv`, `rsc`, `edl.txt`, `f5.txt`, `wazuh.txt`, `v4.txt` and `v6.txt` for `all` only

Attack lists hold single addresses; AI Shield's "all AI" files also contain published crawler ranges in CIDR form (a range counts as one entry). IPv4 and IPv6 are mixed in the same file, except in `.v4.txt` and `.v6.txt`. Within a list, entries are ordered by score, highest first.

Free files hold up to 10,000 entries, strongest first, and all free files come from the same strongest 10,000 (the `.json` included). When a list is larger, its header says so: `(free list: strongest 10,000; full list with Vetter Pro)`. Vetter Pro serves the full lists from private links: https://vetter.sh/#pricing

## Strongest-entry files (`.topN.txt`)

For devices and services with an item limit, the 7-day and 30-day `all` lists are also published as their strongest 200, 1,000, 2,000, 5,000 and 10,000 entries:

```
vetter-all-<7d|30d>.top<200|1000|2000|5000|10000>.txt
```

Each file is exactly the first N lines of the full `.txt` list from the same build, so it holds the highest-scored addresses, not a sample. Same `.txt` format, header included. Examples: `vetter-all-7d.top10000.txt` for Cloudflare accounts on non-Enterprise plans (10,000 list items per account), `vetter-all-7d.top2000.txt` for devices limited to about 2,000 entries, `vetter-all-7d.top200.txt` for Firewalla's free plan.

## `.txt`

```
# Vetter IP blocklist - vetter-all-7d
# Generated 2026-12-19T14:06:24Z UTC - 2057 entries, strongest first
# Addresses caught attacking: web attacks, brute force, port scans and bad bots. How they are listed: https://vetter.sh/#method
# Also as IPv4 only (vetter-all-7d.v4.txt) and IPv6 only (vetter-all-7d.v6.txt).
# Free for use on your own systems. No resale or republishing. No warranty. Terms: https://vetter.sh/terms.html
192.0.2.10
198.51.100.7
2001:db8::25
```

- UTF-8, LF line endings, one address per line.
- Line 2 gives the entry count and the order: attack lists are strongest first; AI Shield is most active first, then bad bots (both versions share this order; "Block all AI activity" adds the published AI crawler ranges after them); combined files put attacks first, then AI Shield. Line 3 says what kind of list it is.
- Lines starting with `#` are comments. The header lines are always present (All attacks lists add one pointing to the IPv4 and IPv6 files); keep them if you store the file.
- To get bare addresses: `grep -v '^#' vetter-all-7d.txt`
- IPv4 only or IPv6 only: All attacks lists also come as `.v4.txt` and `.v6.txt`, with no comment lines. For other lists: `grep -v -e '^#' -e ':'` (IPv4) or `grep -v '^#' | grep ':'` (IPv6).

## `.json`

```json
{
  "generated": "2026-12-19T14:06:24Z",
  "window": "7d",
  "count": 2057,
  "source": "https://vetter.sh",
  "terms": "Free for use on your own systems. No resale or republishing. No warranty. https://vetter.sh/terms.html",
  "entries": [
    {
      "ip": "192.0.2.10",
      "score": 3771.6,
      "categories": ["generic", "waf", "wordpress"],
      "hits": 430,
      "first_seen": "2026-12-17T21:00:00Z",
      "last_seen": "2026-12-19T13:00:00Z",
      "asn": "64500",
      "as_name": "EXAMPLE HOSTING LTD",
      "country": "NL",
      "network": "hosting"
    }
  ]
}
```

| Field | Meaning |
|---|---|
| `ip` | IPv4 or IPv6 address |
| `score` | Strength of the evidence in this window. Higher is worse. Not comparable across windows. |
| `categories` | What it was seen doing (see below) |
| `hits` | Events recorded in this window |
| `first_seen`, `last_seen` | UTC, to the hour |
| `asn`, `as_name` | Origin network, as a string; may be `null` |
| `country` | ISO 3166-1 alpha-2 code of the network; may be `null` |
| `network` | `hosting`, `residential` or `unknown`, inferred from the network name |

Categories:

| Value | Meaning |
|---|---|
| `wordpress`, `magento`, `joomla`, `drupal` | Requests to that platform's login, admin or known-vulnerable paths |
| `generic` | Probes for files that are never public: `.env`, `.git`, backups, shells, config files |
| `waf` | Requests matching web application firewall attack signatures (SQL injection, XSS, path traversal, remote code execution and similar) |
| `ratelimit` | Hit rate limits on login or sensitive endpoints |
| `ssh` | SSH login brute force |
| `mail` | SMTP, POP3 or IMAP login brute force |
| `login` | Brute force on FTP, telnet, control panels or password-protected areas |
| `portscan` | Port scanning |
| `repeat` | Blocked repeatedly over time by server firewalls |

New categories may be added. Treat unknown values as plain attack evidence.

## `.rsc` (MikroTik RouterOS)

Kept for existing setups. New setups should follow [the MikroTik guide](https://vetter.sh/setup/mikrotik/), which loads the plain `.v4.txt` and `.v6.txt` lists and never runs a downloaded script. If you still import this file, always fetch it with `check-certificate=yes`, because RouterOS does not check certificates by default.

A RouterOS script for `/import`. It loads all entries into the address list `vetter-new` with `timeout=3d` (kept in memory, so hourly updates don't write to flash), then removes the old `vetter` list and renames `vetter-new` to `vetter`. IPv4 and IPv6 are handled in the same file. See [vetter.sh/setup/mikrotik](https://vetter.sh/setup/mikrotik/).

## `.edl.txt` (Palo Alto Networks)

The same addresses in the external dynamic list format PAN-OS documents: one entry per line, no whole-line comments. The notice is an inline comment on the first entry:

```
192.0.2.10 # Vetter (vetter.sh) 7d list, 2026-12-19T14:06:24Z UTC. Free for use on your own systems, no resale. Terms: https://vetter.sh/terms.html
198.51.100.7
```

## `.f5.txt` (F5 BIG-IP IP Intelligence feed)

The same addresses in the CSV layout F5 documents for AFM IP Intelligence feed lists: `address,mask,list type,category` on each line, with no header or comments. Single addresses carry mask 32 (IPv4) or 128 (IPv6), list type is `bl` (blacklist), and the category is left empty so each entry takes the feed list's default category. See [vetter.sh/setup/f5-big-ip](https://vetter.sh/setup/f5-big-ip/).

## `.wazuh.txt` (Wazuh CDB list)

The same addresses as a Wazuh 4.x CDB list: one `key:value` line per entry, no comments. The value is the entry's categories, so rules can match any listing (`address_match_key`) or one kind of attack (`address_match_key_value`). IPv6 keys are quoted, as Wazuh requires. See [vetter.sh/setup/wazuh](https://vetter.sh/setup/wazuh/).

```
192.0.2.10:ssh,portscan
"2001:db8::1":wordpress
```

## `.csv` (table with a header row)

The same addresses as a two-column CSV for tools that load a table from a URL, such as Graylog's DSV adapter. The first line names the columns; the categories are separated by spaces, so the only comma on a line is the separator. See [vetter.sh/setup/graylog](https://vetter.sh/setup/graylog/).

```
ip,categories
192.0.2.10,ssh portscan
2001:db8::1,wordpress
```

## `.v4.txt` and `.v6.txt` (plain, one family)

The same addresses as the `.txt`, split by address family, with no comment lines: bare addresses, one per line. Made for devices that take one family per list and don't skip comments, such as UniFi Network Lists and SonicWall dynamic groups. See [vetter.sh/setup/unifi](https://vetter.sh/setup/unifi/) and [vetter.sh/setup/sonicwall](https://vetter.sh/setup/sonicwall/).

```
192.0.2.10
198.51.100.7
```

## `stats.json`

List sizes and category counts for every window, plus `data_days` (how many days of history the lists are built from). Useful for monitoring.

## Stability

File names, URL paths and the fields above are stable. Changes are announced in [CHANGELOG.md](../CHANGELOG.md) before anything is removed or renamed.

Addresses in the examples on this page are from the documentation ranges (RFC 5737, RFC 3849, RFC 5398), not real entries.
