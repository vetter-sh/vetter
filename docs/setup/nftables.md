# nftables

For hosts or routers using nftables: two interval sets, refreshed hourly in one transaction.

```sh
# once: save as /etc/nftables.d/vetter.nft and include it from /etc/nftables.conf
table inet vetter {
  set v4 { type ipv4_addr; flags interval; auto-merge; }
  set v6 { type ipv6_addr; flags interval; auto-merge; }
  chain input {
    type filter hook input priority -10; policy accept;
    ip saddr @v4 drop
    ip6 saddr @v6 drop
  }
}

# hourly from cron (replaces both sets in one transaction):
curl -fsS https://vetter.sh/lists/vetter-all-7d.txt -o /tmp/vetter.txt && {
  echo 'flush set inet vetter v4'; echo 'flush set inet vetter v6'
  grep -v '^#' /tmp/vetter.txt | grep -v : | sed 's/.*/add element inet vetter v4 { & }/'
  grep -v '^#' /tmp/vetter.txt | grep :    | sed 's/.*/add element inet vetter v6 { & }/'
} | nft -f -
```

nft applies the file as one transaction, so the sets are never empty. On a router, add the same two rules to a forward chain to protect the hosts behind it.

## Choosing a list

The example uses the list most people want here. Any list URL from the [README](../../README.md#the-lists) works the same way: swap `all` for a category such as `ssh`, or `7d` for `30d` or `90d`.

Please refresh no more than once an hour.
