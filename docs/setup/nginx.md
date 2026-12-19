# nginx

Blocks listed addresses at the web server with `deny` rules. Uses the 30-day list, which has no home or mobile connections.

```sh
curl -fsS https://vetter.sh/lists/vetter-all-30d.txt \
  | grep -v '^#' \
  | sed 's/.*/deny &;/' \
  > /etc/nginx/vetter-deny.conf
nginx -t && systemctl reload nginx

# once, inside your server block:
include /etc/nginx/vetter-deny.conf;
```

Behind Cloudflare or another proxy, set up real_ip (set_real_ip_from and real_ip_header CF-Connecting-IP), otherwise nginx sees the proxy's address and the rules never match.

## Choosing a list

The example uses the list most people want here. Any list URL from the [README](../../README.md#the-lists) works the same way: swap `all` for a category such as `ssh`, or `7d` for `30d` or `90d`.

Please refresh no more than once an hour.
