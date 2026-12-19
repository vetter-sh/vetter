#!/bin/sh
# Vetter for GL.iNet routers (firmware 4.x, OpenWrt 21.02, banIP 0.7)
#
#   Install:    wget -qO- https://vetter.sh/install/glinet.sh | sh
#   Uninstall:  wget -qO- https://vetter.sh/install/glinet.sh | sh -s uninstall
#
# Adds the Vetter 7-day list (https://vetter.sh) to banIP as an incoming-only
# blocklist on every WAN connection in the firewall's wan zone, refreshes it
# hourly, and keeps the setup through firmware upgrades. GL.iNet's own banIP
# files are not changed; Vetter uses a copy of banIP's source list.
# Running it again is safe. Uninstall restores banIP's previous settings.
#
# Source and changes: https://github.com/vetter-sh/vetter
# Lists are free for use on your own systems: https://vetter.sh/terms.html

set -u
ORIG=/etc/banip/banip.sources.gz
ARC=/etc/banip/vetter.sources.gz
PREV=/etc/banip/vetter.previous
CRON='15 * * * * /etc/init.d/banip reload'

say()  { printf '%s\n' "$*"; }
fail() { printf 'Vetter: %s\n' "$*" >&2; exit 1; }

check() {
	[ "$(id -u)" = 0 ] || fail "run this as root."
	[ -f /etc/openwrt_release ] || fail "this script is for GL.iNet / OpenWrt routers."
	command -v uci >/dev/null 2>&1 || fail "uci not found; this script is for GL.iNet / OpenWrt routers."
	if [ -f /etc/banip/banip.feeds ]; then
		fail "this router has banIP 1.x (OpenWrt 23.05 or later). This script is for banIP 0.7 on GL.iNet firmware 4.x."
	fi
	[ -x /etc/init.d/banip ] && [ -f "$ORIG" ] || \
		fail "banIP is not installed. In the GL.iNet admin panel open Applications > Plug-ins, install 'banip', then run this again."
}

# Networks in the firewall's wan zone that exist in the network config.
wan_ifaces() {
	i=0
	while z=$(uci -q get "firewall.@zone[$i].name"); do
		if [ "$z" = wan ]; then
			for n in $(uci -q get "firewall.@zone[$i].network"); do
				[ -n "$(uci -q get "network.$n")" ] && printf '%s ' "$n"
			done
		fi
		i=$((i + 1))
	done
}

install() {
	check
	ifaces=$(wan_ifaces)
	[ -n "$ifaces" ] || fail "could not find any WAN connection in the firewall's wan zone."

	# Remember banIP's settings once, so uninstall can put them back.
	if [ ! -f "$PREV" ]; then
		for o in ban_enabled ban_autodetect ban_trigger ban_ifaces ban_srcarc; do
			printf '%s=%s\n' "$o" "$(uci -q get "banip.global.$o")"
		done > "$PREV"
	fi

	# banIP's source list with a Vetter entry added at the top.
	{
		cat <<'EOF'
{
	"vetter": {
		"url_4": "https://vetter.sh/lists/vetter-all-7d.v4.txt",
		"url_6": "https://vetter.sh/lists/vetter-all-7d.v6.txt",
		"rule_4": "/^(([0-9]{1,3}\\.){3}(1?[0-9][0-9]?|2[0-4][0-9]|25[0-5])(\\/(1?[0-9]|2?[0-9]|3?[0-2]))?)([[:space:]]|$)/{print \"add vetter_4 \"$1}",
		"rule_6": "/^(([0-9A-f]{0,4}:){1,7}[0-9A-f]{0,4}:?(\\/(1?[0-2][0-8]|[0-9][0-9]))?)([[:space:]]|$)/{print \"add vetter_6 \"$1}",
		"focus": "Vetter attacker IPs",
		"descurl": "https://vetter.sh"
	},
EOF
		zcat "$ORIG" | sed 1d
	} | gzip > "$ARC.new" || fail "could not write $ARC."
	zcat "$ARC.new" | jsonfilter -e '@.vetter.url_4' >/dev/null 2>&1 || { rm -f "$ARC.new"; fail "the source list did not validate; nothing was changed."; }
	mv "$ARC.new" "$ARC"
	rm -f /tmp/ban_sources.json

	uci set banip.global.ban_srcarc="$ARC"
	uci -q del_list banip.global.ban_sources='vetter'
	uci add_list banip.global.ban_sources='vetter'
	uci -q del_list banip.global.ban_settype_src='vetter'
	uci add_list banip.global.ban_settype_src='vetter'
	uci set banip.global.ban_autodetect='0'
	uci -q delete banip.global.ban_ifaces
	for n in $ifaces; do uci add_list banip.global.ban_ifaces="$n"; done
	set -- $ifaces
	uci set banip.global.ban_trigger="$1"
	uci set banip.global.ban_enabled='1'
	uci commit banip

	grep -qF "$CRON" /etc/crontabs/root 2>/dev/null || echo "$CRON" >> /etc/crontabs/root
	/etc/init.d/cron restart >/dev/null 2>&1
	for f in "$ARC" "$PREV" /etc/crontabs/root; do
		grep -qx "$f" /etc/sysupgrade.conf 2>/dev/null || echo "$f" >> /etc/sysupgrade.conf
	done

	say "Vetter: loading the list (this takes a few seconds)..."
	/etc/init.d/banip enable
	/etc/init.d/banip restart
	n=0
	while [ $n -lt 30 ]; do
		sleep 2; n=$((n + 1))
		cnt=$(ipset list vetter_4 -t 2>/dev/null | sed -n 's/^Number of entries: //p')
		[ -n "$cnt" ] && [ "$cnt" -gt 0 ] && break
	done
	if [ -n "${cnt:-}" ] && [ "$cnt" -gt 0 ]; then
		say "Vetter is protecting: $ifaces"
		say "Addresses loaded: $cnt (IPv4). Refreshes hourly. Check any time with: /etc/init.d/banip status"
		say "To remove: wget -qO- https://vetter.sh/install/glinet.sh | sh -s uninstall"
	else
		fail "banIP did not load the list. Check the router can reach https://vetter.sh, then see: /etc/init.d/banip status"
	fi
}

uninstall() {
	[ "$(id -u)" = 0 ] || fail "run this as root."
	[ -x /etc/init.d/banip ] || fail "banIP is not installed; nothing to remove."
	uci -q del_list banip.global.ban_sources='vetter'
	uci -q del_list banip.global.ban_settype_src='vetter'
	if [ -f "$PREV" ]; then
		while IFS='=' read -r o v; do
			uci -q delete "banip.global.$o"
			[ -z "$v" ] && continue
			if [ "$o" = ban_ifaces ]; then
				for x in $v; do uci add_list "banip.global.$o=$x"; done
			else
				uci set "banip.global.$o=$v"
			fi
		done < "$PREV"
	else
		uci -q delete banip.global.ban_srcarc
	fi
	[ -n "$(uci -q get banip.global.ban_sources)" ] || uci set banip.global.ban_enabled='0'
	uci commit banip

	if [ -f /etc/crontabs/root ]; then
		grep -vxF "$CRON" /etc/crontabs/root > /tmp/vetter.cron; cat /tmp/vetter.cron > /etc/crontabs/root; rm -f /tmp/vetter.cron
	fi
	/etc/init.d/cron restart >/dev/null 2>&1
	sed -i -e "\#^$ARC\$#d" -e "\#^$PREV\$#d" /etc/sysupgrade.conf 2>/dev/null
	rm -f "$ARC" "$PREV" /tmp/ban_sources.json

	if [ "$(uci -q get banip.global.ban_enabled)" = 1 ]; then
		/etc/init.d/banip restart
	else
		/etc/init.d/banip stop >/dev/null 2>&1
	fi
	ipset -q destroy vetter_4; ipset -q destroy vetter_6
	say "Vetter has been removed. banIP's previous settings are restored."
}

case "${1:-install}" in
	install) install ;;
	uninstall|remove) uninstall ;;
	*) fail "usage: sh glinet.sh [install|uninstall]" ;;
esac
