# Cloudflare

Blocks listed addresses at Cloudflare's edge, before they reach your server, using an account IP list and a WAF custom rule.

```sh
# once, in the Cloudflare dashboard:
#   Manage account › Configurations › Lists › Create IP list
#     Name: vetter
#   Your domain › Security › Security rules › Create rule › Custom rules
#     Name: Vetter list: block
#     Expression: (ip.src in $vetter)   Action: Block

# hourly from cron, with an API token that can edit account filter lists:
curl -fsS https://vetter.sh/lists/vetter-all-7d.txt | grep -v '^#' \
  | jq -R '{ip: .}' | jq -s . \
  | curl -fsS -X PUT \
      "https://api.cloudflare.com/client/v4/accounts/$ACCOUNT_ID/rules/lists/$LIST_ID/items" \
      -H "Authorization: Bearer $CF_API_TOKEN" \
      -H "Content-Type: application/json" --data @-
```

Attackers are stopped at Cloudflare's edge and never reach your server. The PUT replaces the whole list in one step. All IP lists in an account share 10,000 entries on non-Enterprise plans, so the 7-day list fits. Place the rule first, or after rules that only allow verified bots and your own integrations.

## Choosing a list

The example uses the list most people want here. Any list URL from the [README](../../README.md#the-lists) works the same way: swap `all` for a category such as `ssh`, or `7d` for `30d` or `90d`.

Please refresh no more than once an hour.
