# SonicWall

SonicOS 7 loads the list as a Dynamic External Address Group and downloads it on a schedule.

```text
Object › Match Objects › Dynamic Group › Add
  Type:              Address Group
  Name:              Vetter
  Zone Assignment:   WAN
  Periodic download: on, every 1 hour
  Protocol:          HTTPS
  URL Name:          https://vetter.sh/lists/vetter-all-7d.v4.txt

Then add an access rule from WAN to LAN with source
DEAG_Vetter and action Deny, above your allow rules.
```

SonicOS 7 reads one address per line and names the group `DEAG_Vetter` (older 7.0 menus call it Dynamic External Objects). It takes IPv4 here, so this uses the plain `.v4.txt` list. Smaller models cap a dynamic group at a quarter of their address-object limit, which can be below the list size; a red status dot means the download failed.

## Choosing a list

The plain `.v4.txt` file exists for the `all` lists only: swap `7d` for `30d` or `90d`.
