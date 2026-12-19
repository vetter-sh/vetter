# Palo Alto

PAN-OS reads the `.edl.txt` form of the list as an external dynamic list.

```text
Objects › External Dynamic Lists › Add
  Name:    Vetter
  Type:    IP List
  Source:  https://vetter.sh/lists/vetter-all-7d.edl.txt
  Repeat:  Hourly

Then add a Security policy rule above your allow rules:
  Source Address:  Vetter
  Action:          Drop
```

The .edl.txt file is the same list in the format PAN-OS documents for external dynamic lists: one address per line, with the notice as a comment on the first entry. PAN-OS refreshes it on its own; commit once after adding the list and the rule.

## Choosing a list

The `.edl.txt` form exists for the `all` lists only: `vetter-all-7d.edl.txt`, `vetter-all-30d.edl.txt` or `vetter-all-90d.edl.txt`.

Please refresh no more than once an hour.
