# Removal requests

If your address is on a Vetter list and shouldn't be, we'll look at it.

## Before you ask

1. Check the address at https://vetter.sh/#check. It shows which lists it's on, why, and when it was last seen.
2. If `last_seen` is old, it may drop off by itself: the 7-day list forgets an address 7 days after its last attack.
3. If the address belongs to a server you run, check it for compromise first. Most listings of "innocent" servers turn out to be a hacked site or a leaked SSH key.

## How to ask

Email **delist@vetter.sh** with:

- the address
- who you are (the network or service it belongs to)
- what you think caused the listing, and what you've fixed, if anything

Email is private. You can also open a [false positive issue](https://github.com/vetter-sh/vetter/issues/new?template=false-positive.yml), but issues are public, so don't include anything you wouldn't want published.

## What happens next

We check the events behind the listing. If it was a mistake, the address is removed at the next hourly build and excluded from then on, and we ask AbuseIPDB to remove the reports we sent about it. If the attacks were real and have stopped, we remove it and it stays off unless it attacks again.

We don't charge for removal and never will.
