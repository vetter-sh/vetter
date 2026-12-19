# pfSense

pfSense loads the list as a URL Table alias and refreshes it on a schedule.

```text
Firewall › Aliases › URLs › Add
  Name:   Vetter
  Type:   URL Table (IPs)
  URL:    https://vetter.sh/lists/vetter-all-7d.txt
  Update: 1 day

Then add a Block rule on WAN with source = Vetter.
```

A floating rule on all WAN interfaces covers multi-WAN setups. pfBlockerNG can also take the URL as a feed if you want hourly refresh.

## Choosing a list

The example uses the list most people want here. Any list URL from the [README](../../README.md#the-lists) works the same way: swap `all` for a category such as `ssh`, or `7d` for `30d` or `90d`.

Please refresh no more than once an hour.
