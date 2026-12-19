# Discourse

The [discourse-vetter](https://github.com/haydenjames/discourse-vetter) plugin checks new sign-ups against IP lists.

```text
Admin › Plugins › Vetter › IP lists
  vetter review blocklist urls:  add https://vetter.sh/lists/vetter-all-7d.txt
  Save
```

The discourse-vetter plugin checks new sign-ups against the list and holds matches for review.

## Choosing a list

The example uses the list most people want here. Any list URL from the [README](../../README.md#the-lists) works the same way: swap `all` for a category such as `ssh`, or `7d` for `30d` or `90d`.

Please refresh no more than once an hour.
