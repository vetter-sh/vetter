# ipset

For plain iptables hosts: load the list into ipset sets and drop matches.

```sh
curl -fsS https://vetter.sh/lists/vetter-all-7d.txt -o /tmp/vetter.txt
ipset create vetter4 hash:net family inet -exist
ipset create vetter6 hash:net family inet6 -exist
ipset create vetter4n hash:net family inet -exist
ipset create vetter6n hash:net family inet6 -exist
{ grep -v '^#' /tmp/vetter.txt | grep -v : | sed 's/^/add vetter4n /'
  grep -v '^#' /tmp/vetter.txt | grep : | sed 's/^/add vetter6n /'
} | ipset restore -exist
ipset swap vetter4n vetter4 && ipset destroy vetter4n
ipset swap vetter6n vetter6 && ipset destroy vetter6n

# once:
iptables  -I INPUT -m set --match-set vetter4 src -j DROP
ip6tables -I INPUT -m set --match-set vetter6 src -j DROP
```

Run the refresh part from cron every hour. The swap replaces the whole list at once, so there is never a gap. On an EdgeRouter, create firewall groups named `vetter4` (network-group) and `vetter6` (ipv6-network-group), use them in your WAN drop rules instead of the iptables lines, and run the refresh part from the task scheduler. EdgeOS keeps these groups as ipsets of the same name.

## Choosing a list

The example uses the list most people want here. Any list URL from the [README](../../README.md#the-lists) works the same way: swap `all` for a category such as `ssh`, or `7d` for `30d` or `90d`.

Please refresh no more than once an hour.
