# iptables

Drops listed addresses with one iptables and one ip6tables rule that match ipset sets, saved so they load again at boot.

The full guide, with the steps, how to check it works and common problems, is on the website:

**https://vetter.sh/setup/iptables/**

It includes a log-only mode, so you can see what the list would catch before you block anything: set `VETTER_MODE=log` when you run the script, or use the manual steps in the guide.

If a step doesn't match your version, please [open an issue](https://github.com/vetter-sh/vetter/issues/new?template=docs-problem.yml).

The install script is served from https://vetter.sh/install/iptables.sh; the same file is in [scripts/iptables.sh](../../scripts/iptables.sh) so you can review it here.
