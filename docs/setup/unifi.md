# UniFi

UniFi gateways load the list as two Network Lists, one per address family, and refresh them daily.

```text
UniFi Network 11 or later, on a gateway with the zone-based firewall

Network Lists › Create New
  Name:     Vetter IPv4
  Type:     IP (IPv4)
  Source:   Dynamic
  URL:      https://vetter.sh/lists/vetter-all-7d.v4.txt
  Refresh:  24 hours
Repeat with Name Vetter IPv6, Type IP (IPv6) and
  https://vetter.sh/lists/vetter-all-7d.v6.txt

Settings › Policy Table › Create New Policy
  Action:            Block
  Source zone:       External    Source: both Vetter lists
  Destination zone:  Internal    Destination: Any
Add the same policy with Destination zone Gateway, and place
both above any policy that allows the same traffic.
```

UniFi takes one address family per list and no comment lines, so the `.v4.txt` and `.v6.txt` files hold the same addresses as the main list, split in two. UniFi refreshes a list once a day at most. Menu names can differ slightly between UniFi Network versions.

Ubiquiti has not published a file format for Network Lists, so this guide follows what current UniFi versions are reported to accept. If a step doesn't match your controller, please [open an issue](https://github.com/vetter-sh/vetter/issues/new?template=docs-problem.yml).

## Choosing a list

The plain `.v4.txt` and `.v6.txt` files exist for the `all` lists only: swap `7d` for `30d` or `90d`.
