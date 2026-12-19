# Cloudflare

Blocks listed addresses at Cloudflare's edge, before they reach your server, using an account IP list and a WAF custom rule.

```sh
# once, in the Cloudflare dashboard:
#   Manage Account › Configurations › Lists › Create list
#     Name: vetter   Type: IP
#   Security › WAF › Custom rules › Create rule
#     (ip.src in $vetter)  →  Block

# hourly from cron, with an API token that can edit account filter lists:
curl -fsS https://vetter.sh/lists/vetter-all-7d.txt | grep -v '^#' \
  | jq -R '{ip: .}' | jq -s . \
  | curl -fsS -X PUT \
      "https://api.cloudflare.com/client/v4/accounts/$ACCOUNT_ID/rules/lists/$LIST_ID/items" \
      -H "Authorization: Bearer $CF_API_TOKEN" \
      -H "Content-Type: application/json" --data @-
```

Attackers are stopped at Cloudflare's edge and never reach your server. The PUT replaces the whole list in one step. The free plan's single list holds 10,000 entries, enough for the 7-day list.

## Choosing a list

The example uses the list most people want here. Any list URL from the [README](../../README.md#the-lists) works the same way: swap `all` for a category such as `ssh`, or `7d` for `30d` or `90d`.

Please refresh no more than once an hour.
