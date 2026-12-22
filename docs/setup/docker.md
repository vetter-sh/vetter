# Docker

Drops listed addresses before they reach published container ports, with ipset rules in the DOCKER-USER chain (or an nftables table on Docker 29's nftables backend).

The full guide, with the steps, how to check it works and common problems, is on the website:

**https://vetter.sh/setup/docker/**

If a step doesn't match your version, please [open an issue](https://github.com/vetter-sh/vetter/issues/new?template=docs-problem.yml).

The install script is served from https://vetter.sh/install/docker.sh; the same file is in [scripts/docker.sh](../../scripts/docker.sh) so you can review it here.
