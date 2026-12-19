# FortiGate

FortiOS reads the list as an external threat feed (IP address connector).

```text
Security Fabric › External Connectors › Create New
  Threat Feeds › IP Address
  Name:          Vetter
  URI:           https://vetter.sh/lists/vetter-all-7d.txt
  Refresh rate:  60 minutes

Then use Vetter as the source address in a firewall policy with
action Deny, placed above your allow policies. A local-in policy
protects the FortiGate's own management interfaces.
```

FortiOS downloads the list itself and keeps the last copy if a download fails.

## Choosing a list

The example uses the list most people want here. Any list URL from the [README](../../README.md#the-lists) works the same way: swap `all` for a category such as `ssh`, or `7d` for `30d` or `90d`.

Please refresh no more than once an hour.
