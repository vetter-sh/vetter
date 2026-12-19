# MikroTik

RouterOS fetches the `.rsc` script form of the list and imports it hourly.

```routeros
/system script add name=vetter-update source="/tool fetch url=https://vetter.sh/lists/vetter-all-7d.rsc dst-path=vetter.rsc; :delay 5s; /import file-name=vetter.rsc"
/system scheduler add name=vetter-update interval=1h start-time=startup on-event=vetter-update
/system script run vetter-update

# once: drop listed addresses before connection tracking
/ip firewall raw add chain=prerouting src-address-list=vetter action=drop comment=Vetter
/ipv6 firewall raw add chain=prerouting src-address-list=vetter action=drop comment=Vetter
```

The .rsc file is the same list in RouterOS script form. Importing it swaps in the new vetter address lists for IPv4 and IPv6. Entries are kept in memory with a 3-day expiry, so hourly updates never wear the router's flash, and the scheduler reloads them at boot.

## Choosing a list

The `.rsc` form exists for the `all` lists only: `vetter-all-7d.rsc`, `vetter-all-30d.rsc` or `vetter-all-90d.rsc`.

Please refresh no more than once an hour.
