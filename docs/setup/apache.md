# Apache

Blocks listed addresses at the web server with `Require not ip`. Uses the 30-day list, which has no home or mobile connections.

```sh
curl -fsS https://vetter.sh/lists/vetter-all-30d.txt -o /tmp/vetter.txt && {
  echo '<RequireAll>'
  echo '  Require all granted'
  grep -v '^#' /tmp/vetter.txt | sed 's/^/  Require not ip /'
  echo '</RequireAll>'
} > /etc/apache2/vetter-deny.conf
apachectl configtest && apachectl graceful

# once, inside your <Directory> block, in place of "Require all granted":
Include /etc/apache2/vetter-deny.conf
```

Replace the existing "Require all granted" line rather than adding next to it: two separate Require lines mean either one allows the visitor. Behind Cloudflare, enable mod_remoteip with RemoteIPHeader CF-Connecting-IP. The same block also works in .htaccess.

## Choosing a list

The example uses the list most people want here. Any list URL from the [README](../../README.md#the-lists) works the same way: swap `all` for a category such as `ssh`, or `7d` for `30d` or `90d`.

Please refresh no more than once an hour.
