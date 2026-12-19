# Security policy

## Reporting a vulnerability

If you find a security problem with vetter.sh, the list files or anything in this repository (for example a setup snippet that could be abused if the list were tampered with), please email **security@vetter.sh**. Don't open a public issue.

We'll acknowledge within 3 working days and keep you updated until it's fixed.

## Trusting the lists

The lists are served only from `https://vetter.sh/lists/` over HTTPS. Don't load them from copies elsewhere.

Every setup guide treats the downloaded file as data: entries are added to address sets or deny rules, never executed. The one exception is the MikroTik `.rsc` file, which RouterOS imports as a script. If you'd rather not import a script, use the `.txt` list with your own parser instead.

A blocklist can block legitimate traffic. Keep your own management addresses on an allow rule placed above the block rule, so a bad list can never lock you out.
