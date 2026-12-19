# OPNsense

OPNsense loads the list as a URL Table alias and refreshes it on a schedule.

```text
Firewall › Aliases › Add
  Name:    Vetter
  Type:    URL Table (IPs)
  Refresh: 1 day
  Content: https://vetter.sh/lists/vetter-all-7d.txt

Then block the alias as source on WAN.
```

## Choosing a list

The example uses the list most people want here. Any list URL from the [README](../../README.md#the-lists) works the same way: swap `all` for a category such as `ssh`, or `7d` for `30d` or `90d`.

Please refresh no more than once an hour.
