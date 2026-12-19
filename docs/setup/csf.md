# CSF

ConfigServer Security & Firewall downloads block lists itself via `csf.blocklists`.

```sh
# /etc/csf/csf.blocklists
VETTER|3600|0|https://vetter.sh/lists/vetter-all-7d.txt

# then reload:
csf -r
```

Set LF_IPSET = "1" in csf.conf so CSF uses ipset rather than one rule per address. Set IPV6 = "1" to block the IPv6 entries too.

## Choosing a list

The example uses the list most people want here. Any list URL from the [README](../../README.md#the-lists) works the same way: swap `all` for a category such as `ssh`, or `7d` for `30d` or `90d`.

Please refresh no more than once an hour.
