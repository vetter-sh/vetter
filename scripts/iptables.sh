#!/bin/sh
# Vetter for iptables (Debian, Ubuntu, Rocky, Alma, RHEL)
#
#   Install:    curl -fsSL https://vetter.sh/install/iptables.sh | sudo sh
#   Status:     sudo vetter-iptables status
#   Uninstall:  curl -fsSL https://vetter.sh/install/iptables.sh | sudo sh -s uninstall
#
# Loads the Vetter 7-day list (https://vetter.sh) into two ipset sets, vetter4
# and vetter6, and drops their traffic with one iptables and one ip6tables rule
# at the top of INPUT. Uses iptables-nft or iptables-legacy, whichever already
# holds your rules. Every hour /usr/local/sbin/vetter-iptables fills spare sets
# and swaps them in, so the old list keeps blocking until the new one is
# complete; a failed or invalid download changes nothing. At boot a small
# service loads the last good list and the two rules after netfilter-persistent
# or iptables-services, without saving your whole ruleset, so fail2ban and
# Docker rules are never stored twice. Your other rules are not touched.
# Running it again is safe. Uninstall removes everything it added.
#
# Router or VM host: also drop forwarded traffic from listed addresses with
#   curl -fsSL https://vetter.sh/install/iptables.sh | sudo VETTER_FORWARD=1 sh
#
# Log only, block nothing (to see what the list would catch):
#   curl -fsSL https://vetter.sh/install/iptables.sh | sudo VETTER_MODE=log sh
#   sudo vetter-iptables seen      the addresses that matched, busiest first
# Start blocking when you're ready:
#   curl -fsSL https://vetter.sh/install/iptables.sh | sudo VETTER_MODE=block sh
#
# Never block an address: put it on its own line in /etc/vetter/allow, or pass
# it when installing (space-separated IPs or CIDRs):
#   curl -fsSL https://vetter.sh/install/iptables.sh | sudo VETTER_ALLOW="203.0.113.10" sh
# The installer also stops, changing nothing, if your SSH address is on the list.
#
# Source and changes: https://github.com/vetter-sh/vetter
# Lists are free for use on your own systems: https://vetter.sh/terms.html
set -u
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin; export PATH
NAME=iptables
HELPER=/usr/local/sbin/vetter-iptables
CONF=/etc/vetter/vetter.conf
ALLOW=/etc/vetter/allow
STATE=/var/lib/vetter
SD=/etc/systemd/system
CRON=/etc/cron.d/vetter
URL=https://vetter.sh/install/$NAME.sh

say()  { printf '%s\n' "$*"; }
fail() { printf 'Vetter: %s\n' "$*" >&2; exit 1; }
has()  { command -v "$1" >/dev/null 2>&1; }

# The refresh helper, written to $1.
write_helper() {
	cat > "$1" <<'HELPER_EOF'
#!/bin/sh
# Vetter blocklist refresh (https://vetter.sh)
# Installed by https://vetter.sh/install/iptables.sh. Remove it with that script:
#   curl -fsSL https://vetter.sh/install/iptables.sh | sudo sh -s uninstall
#
#   vetter-iptables          download the latest list and swap it in (hourly)
#   vetter-iptables boot     load the last good list (at boot)
#   vetter-iptables status   show what is loaded
#   vetter-iptables seen     addresses that matched in log-only mode, last 7 days
#
# Addresses in /etc/vetter/allow (one IP or CIDR per line) are never blocked.
# A failed or invalid download changes nothing: the current list stays loaded.
set -u
PATH=/usr/sbin:/usr/bin:/sbin:/bin
CONF=/etc/vetter/vetter.conf
ALLOW=/etc/vetter/allow
STATE=/var/lib/vetter
BASE=${VETTER_BASE:-https://vetter.sh/lists/}
LIST=vetter-all-7d
MIN=500
MAXELEM=200000
METHOD=iptables IPT=iptables IP6T=ip6tables FORWARD=no MODE=block
[ -r "$CONF" ] && . "$CONF"
[ "$MODE" = log ] || MODE=block

O='(25[0-5]|2[0-4][0-9]|1[0-9][0-9]|[1-9]?[0-9])'
RE4="^$O\.$O\.$O\.$O(/(3[0-2]|[12][0-9]|[89]))?\$"
H='[0-9a-fA-F]{1,4}'
RE6="^(($H:){7}$H|($H:){1,7}:|($H:){1,6}:$H|($H:){1,5}(:$H){1,2}|($H:){1,4}(:$H){1,3}|($H:){1,3}(:$H){1,4}|($H:){1,2}(:$H){1,5}|$H:(:$H){1,6}|:((:$H){1,7}|:))(/(12[0-8]|1[01][0-9]|[2-9][0-9]|1[6-9]))?\$"

log() {
	printf 'Vetter: %s\n' "$*" >&2
	command -v logger >/dev/null 2>&1 && logger -t vetter -- "$*" 2>/dev/null
	return 0
}

lock() {
	command -v flock >/dev/null 2>&1 || return 0
	exec 9>/run/vetter.lock && flock -w 120 9 || { log "another Vetter refresh is still running."; exit 1; }
}

# No EXIT trap: dash runs it in every $(...) subshell.
tmpdir() {
	# /run, not /tmp: at boot systemd-tmpfiles may be emptying /tmp while this runs.
	T=$(mktemp -d /run/vetter.XXXXXX 2>/dev/null || mktemp -d) || { log "could not create a temporary directory."; exit 1; }
	trap 'rm -rf "$T"; exit 1' HUP INT TERM
}
finish() { rm -rf "$T"; exit "$1"; }

# Comment-free copy of $1 in $2. Fails if any line is not an address of the family in $3.
clean() {
	sed -e 's/\r$//' -e 's/#.*//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^$/d' "$1" > "$2" || return 1
	bad=$(grep -Evc "$3" "$2")
	[ "$bad" = 0 ] && return 0
	log "$bad line(s) in the download are not valid addresses, e.g. '$(grep -Ev "$3" "$2" | head -n 1 | cut -c1-60 | tr -cd '[:print:]')'."
	return 1
}

fetch() {
	case $1 in https://*) ;; *) log "refusing a non-https URL: $1"; return 1 ;; esac
	if command -v curl >/dev/null 2>&1; then
		curl -A vetter-setup/iptables -fsS --proto '=https' --max-time 60 --retry 2 -o "$2" "$1"
	elif command -v wget >/dev/null 2>&1; then
		wget -U vetter-setup/iptables -q --https-only -T 60 -t 3 -O "$2" "$1"
	else
		log "neither curl nor wget is installed."; return 1
	fi
}

count() { c=$(ipset list "$1" -t 2>/dev/null | sed -n "s/^Number of entries: //p"); echo "${c:-0}"; }

# Fill a spare set from file $3, then swap it in: the old set works until the new one is complete.
load() {
	ipset create "$1" hash:net family "$2" maxelem $MAXELEM -exist || return 1
	ipset create "${1}n" hash:net family "$2" maxelem $MAXELEM -exist || return 1
	ipset flush "${1}n"
	if sed "s/^/add ${1}n /" "$3" | ipset restore -exist; then
		ipset swap "${1}n" "$1"; r=$?
	else
		r=1
	fi
	ipset destroy "${1}n" 2>/dev/null
	return $r
}

# Allow list split by family. Loopback is always allowed.
allow() {
	printf '127.0.0.0/8\n' > "$T/a4"
	printf '::1\n' > "$T/a6"
	if [ -r "$ALLOW" ]; then
		sed -e 's/\r$//' -e 's/#.*//' -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//' -e '/^$/d' "$ALLOW" > "$T/al"
		grep -E "$RE4" "$T/al" >> "$T/a4"
		grep -E "$RE6" "$T/al" >> "$T/a6"
		grep -Ev "$RE4" "$T/al" | grep -Ev "$RE6" | while read -r x; do
			log "ignoring '$x' in $ALLOW: not an IP address or CIDR."
		done
	fi
	load vetter4-allow inet "$T/a4" && load vetter6-allow inet6 "$T/a6"
}

# rule <iptables command> <-C|-I|-D> <4|6> <chain> <block|log>
rule() {
	if [ "$5" = log ]; then
		"$1" -w "$2" "$4" -m set --match-set "vetter$3" src -m set ! --match-set "vetter$3-allow" src \
			-m conntrack --ctstate NEW -j LOG --log-prefix "vetter: "
	else
		"$1" -w "$2" "$4" -m set --match-set "vetter$3" src -m set ! --match-set "vetter$3-allow" src -j DROP
	fi
}
# Remove every copy of a rule: unrule <iptables command> <4|6> <chain> <block|log>
unrule() { while rule "$1" -C "$2" "$3" "$4" 2>/dev/null; do rule "$1" -D "$2" "$3" "$4" || break; done; }

v6ok() { $IP6T -w -S INPUT >/dev/null 2>&1; }

# One rule per family at the top of INPUT (and FORWARD if chosen): DROP, or LOG in log-only mode.
# The other mode's rule is removed only once the wanted one is in place. UFW's rules live in its own files.
rules() {
	[ "$METHOD" = ufw ] || [ "${VETTER_NORULES:-}" = 1 ] && return 0
	r=0; chains=INPUT; [ "$FORWARD" = yes ] && chains="INPUT FORWARD"
	other=log; [ "$MODE" = log ] && other=block
	for c in $chains; do
		if rule $IPT -C 4 $c $MODE 2>/dev/null || rule $IPT -I 4 $c $MODE; then unrule $IPT 4 $c $other
		else log "could not add the IPv4 rule to $c."; r=1; fi
		if v6ok; then
			if rule $IP6T -C 6 $c $MODE 2>/dev/null || rule $IP6T -I 6 $c $MODE; then unrule $IP6T 6 $c $other
			else log "could not add the IPv6 rule to $c."; r=1; fi
		fi
	done
	return $r
}

refresh() {
	lock; tmpdir
	ok=1
	if fetch "$BASE$LIST.v4.txt" "$T/r4" && fetch "$BASE$LIST.v6.txt" "$T/r6"; then
		clean "$T/r4" "$T/v4" "$RE4" && clean "$T/r6" "$T/v6" "$RE6" || ok=0
	else
		ok=0
	fi
	if [ $ok = 1 ]; then
		n4=$(wc -l < "$T/v4"); n6=$(wc -l < "$T/v6"); n4=$((n4 + 0)); n6=$((n6 + 0))
		[ $((n4 + n6)) -ge $MIN ] || { log "the download has only $((n4 + n6)) addresses (expected at least $MIN)."; ok=0; }
	fi
	if [ $ok = 0 ]; then
		log "list not updated; keeping the current one ($(count vetter4) IPv4, $(count vetter6) IPv6 addresses)."
		ipset list -n vetter4 >/dev/null 2>&1 && rules
		finish 1
	fi
	allow && load vetter4 inet "$T/v4" && load vetter6 inet6 "$T/v6" || { log "could not load the list into ipset."; finish 1; }
	mkdir -p "$STATE" && cp "$T/v4" "$STATE/v4.txt.new" && cp "$T/v6" "$STATE/v6.txt.new" \
		&& mv "$STATE/v4.txt.new" "$STATE/v4.txt" && mv "$STATE/v6.txt.new" "$STATE/v6.txt" \
		&& printf '%s %s IPv4, %s IPv6\n' "$(date -u '+%Y-%m-%d %H:%M UTC')" "$n4" "$n6" > "$STATE/last-refresh"
	rules || finish 1
	log "loaded $n4 IPv4 and $n6 IPv6 addresses."
	finish 0
}

# At boot: sets from the last good copy, so blocking starts before the network is up.
boot() {
	lock; tmpdir
	allow || { log "could not create the ipset sets."; finish 1; }
	for f in 4 6; do
		if [ $f = 4 ]; then fam=inet; re=$RE4; else fam=inet6; re=$RE6; fi
		if [ -s "$STATE/v$f.txt" ] && clean "$STATE/v$f.txt" "$T/v$f" "$re"; then
			load vetter$f $fam "$T/v$f" || log "could not load the saved IPv$f list."
		else
			ipset create vetter$f hash:net family $fam maxelem $MAXELEM -exist
		fi
	done
	rules
	log "loaded the saved list ($(count vetter4) IPv4, $(count vetter6) IPv6 addresses)."
	finish 0
}

# Remove the rules and sets (used by uninstall).
stop() {
	r=0
	if [ "$METHOD" != ufw ]; then
		for c in INPUT FORWARD; do
			for m in block log; do unrule $IPT 4 $c $m; unrule $IP6T 6 $c $m; done
		done
	fi
	for s in vetter4 vetter6 vetter4-allow vetter6-allow vetter4n vetter6n vetter4-allown vetter6-allown; do
		ipset list -n "$s" >/dev/null 2>&1 || continue
		ipset destroy "$s" 2>/dev/null || { log "ipset $s is still used by a rule Vetter did not add; it was left in place."; r=1; }
	done
	return $r
}

status() {
	printf 'Method:   %s' "$METHOD"; [ "$METHOD" = ufw ] && echo || echo " ($IPT, $IP6T)"
	[ "$MODE" = log ] && echo 'Mode:     log only (nothing is blocked)' || echo 'Mode:     blocking'
	printf 'Loaded:   %s IPv4, %s IPv6 addresses\n' "$(count vetter4)" "$(count vetter6)"
	a4=$(count vetter4-allow); a6=$(count vetter6-allow)
	printf 'Allowed:  %s IPv4, %s IPv6 entries in %s (loopback is always allowed)\n' "$((${a4:-1} - 1))" "$((${a6:-1} - 1))" "$ALLOW"
	printf 'Updated:  %s\n' "$(cat "$STATE/last-refresh" 2>/dev/null || echo never)"
	echo 'Rules (packets, bytes):'
	if [ "$METHOD" = ufw ]; then
		iptables -w -L ufw-before-input -v -n 2>/dev/null | grep vetter
		ip6tables -w -L ufw6-before-input -v -n 2>/dev/null | grep vetter
	else
		$IPT -w -L INPUT -v -n 2>/dev/null | grep vetter
		$IP6T -w -L INPUT -v -n 2>/dev/null | grep vetter
		[ "$FORWARD" = yes ] && { $IPT -w -L FORWARD -v -n | grep vetter; $IP6T -w -L FORWARD -v -n | grep vetter; }
	fi
	if [ -d /run/systemd/system ] && [ -f /etc/systemd/system/vetter-refresh.timer ]; then
		systemctl list-timers vetter-refresh.timer --no-pager 2>/dev/null | sed -n 2p | awk '{print "Next:     " $1 " " $2 " " $3 " " $4}'
	fi
	return 0
}

# Addresses that matched in log-only mode, busiest first.
seen() {
	T=$(mktemp) || exit 1
	if command -v journalctl >/dev/null 2>&1; then journalctl -k -q --no-pager --since "-7 days" 2>/dev/null
	else cat /var/log/kern.log /var/log/messages 2>/dev/null; fi |
		sed -n 's/.*vetter: .*SRC=\([^ ]*\) .*/\1/p' | sort | uniq -c | sort -rn > "$T"
	printf 'Connections  Address   (%s different addresses, last 7 days)\n' "$(($(wc -l < "$T")))"
	head -n 20 "$T"; rm -f "$T"
}

case "${1:-refresh}" in
	refresh) refresh ;;
	boot) boot ;;
	status) status ;;
	seen) seen ;;
	stop) stop ;;
	*) echo "usage: vetter-iptables [refresh|boot|status|seen]" >&2; exit 2 ;;
esac
HELPER_EOF
	chmod 755 "$1"
}

family() {
	( . /etc/os-release 2>/dev/null
	  case " ${ID:-} ${ID_LIKE:-} " in
		*" debian "*|*" ubuntu "*) echo debian ;;
		*" rhel "*|*" fedora "*|*" centos "*) echo rhel ;;
		*) echo other ;;
	  esac )
}

check() {
	[ "$(id -u)" = 0 ] || fail "run this as root, e.g. with sudo."
	[ "$(uname -s)" = Linux ] || fail "this script is for Linux."
	FAM=$(family)
	miss=""; pk=""
	has ipset || { miss="$miss ipset"; pk="$pk ipset"; }
	if ! has iptables || ! has ip6tables; then
		miss="$miss iptables"
		[ "$FAM" = rhel ] && pk="$pk iptables-nft" || pk="$pk iptables"
	fi
	has curl || has wget || { miss="$miss curl"; pk="$pk curl"; }
	if [ ! -d /run/systemd/system ] && ! has cron && ! has crond; then
		miss="$miss cron"; [ "$FAM" = rhel ] && pk="$pk cronie" || pk="$pk cron"
	fi
	if [ -n "$miss" ]; then
		case $FAM in
			debian) how="apt install$pk" ;;
			rhel) how="dnf install$pk"
				;;
			*) how="your package manager:$pk" ;;
		esac
		fail "missing:$miss. Install with: $how, then run this again. Nothing was changed."
	fi
	ipset create vetter-probe hash:net -exist 2>/dev/null && ipset destroy vetter-probe 2>/dev/null || \
		fail "the kernel has no ipset support (module ip_set). Nothing was changed."

	# Only one Vetter script at a time, and not on top of a manual setup from the guides.
	if [ -f "$CONF" ]; then
		m=$(sed -n 's/^METHOD=//p' "$CONF")
		[ "$m" = "$NAME" ] || fail "Vetter is already set up with the $m script. Remove that first: curl -fsSL https://vetter.sh/install/$m.sh | sudo sh -s uninstall"
	else
		found=""
		ipset list -n vetter4 >/dev/null 2>&1 && found="$found ipset-vetter4"
		for f in /usr/local/sbin/vetter-refresh /usr/local/sbin/vetter-iptables /etc/cron.d/vetter-iptables $SD/vetter-ipset.service; do
			[ -e "$f" ] && found="$found $f"
		done
		crontab -l 2>/dev/null | grep -q vetter && found="$found root-crontab"
		grep -qs 'match-set vetter' /etc/ufw/before.rules /etc/ufw/before6.rules && found="$found /etc/ufw/before*.rules"
		[ -z "$found" ] || fail "found parts of an earlier manual Vetter setup:$found. Remove them first, then run this again. Nothing was changed."
	fi
}

# iptables-nft or iptables-legacy: use the one that already holds rules.
backend() {
	IPT=iptables; IP6T=ip6tables
	if has iptables-legacy && has iptables-nft; then
		l=0; [ -r /proc/net/ip_tables_names ] && l=$(iptables-legacy-save 2>/dev/null | grep -c '^-A'); n=$(iptables-nft-save 2>/dev/null | grep -c '^-A')
		case $(iptables -V 2>/dev/null) in *legacy*) d=legacy ;; *) d=nft ;; esac
		if [ $d = nft ] && [ "$l" -gt 0 ] && [ "$n" -eq 0 ]; then IPT=iptables-legacy; IP6T=ip6tables-legacy
		elif [ $d = legacy ] && [ "$n" -gt 0 ] && [ "$l" -eq 0 ]; then IPT=iptables-nft; IP6T=ip6tables-nft
		fi
	fi
	$IPT -w -N vetter-probe 2>/dev/null; $IPT -w -F vetter-probe 2>/dev/null
	if ! $IPT -w -A vetter-probe -m set --match-set vetter-probe src -j DROP 2>/dev/null; then
		ipset create vetter-probe hash:net -exist 2>/dev/null
		$IPT -w -A vetter-probe -m set --match-set vetter-probe src -j DROP 2>/dev/null; p=$?
		$IPT -w -F vetter-probe; $IPT -w -X vetter-probe; ipset destroy vetter-probe 2>/dev/null
		[ $p = 0 ] || fail "iptables can't match ipset sets (kernel module xt_set). Nothing was changed."
	else
		$IPT -w -F vetter-probe; $IPT -w -X vetter-probe
	fi
}

# Addresses from VETTER_ALLOW are added to /etc/vetter/allow.
setup_allow() {
	mkdir -p /etc/vetter
	[ -f "$ALLOW" ] || cat > "$ALLOW" <<'EOF'
# Addresses Vetter never blocks: one IP or CIDR per line, IPv4 or IPv6.
# Changes apply at the next hourly refresh, or now with: vetter-iptables
EOF
	for a in ${VETTER_ALLOW:-}; do
		grep -qx "$a" "$ALLOW" || printf '%s\n' "$a" >> "$ALLOW"
	done
}

# Peers of SSH sessions to this host that the list would block.
ssh_blocked() {
	has ss || return 0
	ports=$(sshd -T 2>/dev/null | awk '$1 == "port" {print $2}'); ports=" ${ports:-22} "
	ss -Htn state established 2>/dev/null | awk -v P="$(echo $ports)" '
		BEGIN { n = split(P, a, " "); for (i = 1; i <= n; i++) ok[a[i]] = 1 }
		{ l = $3; sub(/.*:/, "", l); if (!(l in ok)) next
		  p = $4; sub(/:[0-9]+$/, "", p); gsub(/[][]/, "", p); sub(/^::ffff:/, "", p); print p }' | sort -u |
	while read -r ip; do
		f=4; case $ip in *:*) f=6 ;; esac
		ipset -q test vetter$f "$ip" && ! ipset -q test vetter$f-allow "$ip" && printf '%s ' "$ip"
	done
}

schedule() {
	if [ -d /run/systemd/system ]; then
		cat > $SD/vetter-boot.service <<EOF
[Unit]
Description=Vetter blocklist: load the saved list at boot (https://vetter.sh)
DefaultDependencies=no
After=local-fs.target netfilter-persistent.service iptables.service ip6tables.service firewalld.service
Before=network-pre.target shutdown.target
Wants=network-pre.target
Conflicts=shutdown.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=$HELPER boot

[Install]
WantedBy=multi-user.target
EOF
		cat > $SD/vetter-refresh.service <<EOF
[Unit]
Description=Vetter blocklist: download the latest list (https://vetter.sh)
Wants=network-online.target
After=network-online.target vetter-boot.service

[Service]
Type=oneshot
ExecStart=$HELPER
EOF
		cat > $SD/vetter-refresh.timer <<EOF
[Unit]
Description=Vetter blocklist: hourly refresh (https://vetter.sh)

[Timer]
OnStartupSec=2min
OnCalendar=hourly
RandomizedDelaySec=55min
FixedRandomDelay=true

[Install]
WantedBy=timers.target
EOF
		systemctl daemon-reload
		systemctl enable -q vetter-boot.service
		systemctl start vetter-boot.service
		systemctl enable -q --now vetter-refresh.timer
	else
		m=$(awk '/vetter-iptables$/ && $1 ~ /^[0-9]+$/ {print $1; exit}' "$CRON" 2>/dev/null)
		[ -n "$m" ] || m=$(awk 'BEGIN { srand(); print int(rand() * 60) }')
		cat > "$CRON" <<EOF
# Vetter blocklist (https://vetter.sh), from $URL
$m * * * * root $HELPER
@reboot root $HELPER boot; sleep 60; $HELPER
EOF
		chmod 644 "$CRON"
	fi
}

unschedule() {
	if has systemctl; then
		for u in vetter-refresh.timer vetter-refresh.service vetter-boot.service; do
			[ -f $SD/$u ] || continue
			systemctl disable -q --now $u 2>/dev/null
			rm -f $SD/$u
		done
		[ -d /run/systemd/system ] && systemctl daemon-reload
	fi
	rm -f "$CRON"
}


install() {
	check
	first=1; [ -f "$CONF" ] && first=0
	backend
	fwd=no
	case ${VETTER_FORWARD:-} in 1|yes) fwd=yes ;; "") [ -f "$CONF" ] && fwd=$(sed -n 's/^FORWARD=//p' "$CONF") ;; esac
	was=block; [ -f "$CONF" ] && grep -qx 'MODE=log' "$CONF" && was=log
	mode=$was
	case ${VETTER_MODE:-} in log|block) mode=$VETTER_MODE ;; "") ;; *) fail "VETTER_MODE is log or block, not '$VETTER_MODE'. Nothing was changed." ;; esac
	setup_allow
	mkdir -p "$STATE"
	{
		echo "# Written by $URL; run it again to change these."
		echo "METHOD=$NAME"
		echo "IPT=$IPT"
		echo "IP6T=$IP6T"
		echo "FORWARD=$fwd"
		echo "MODE=$mode"
	} > "$CONF"
	write_helper "$HELPER"

	say "Vetter: downloading the list..."
	if ! VETTER_NORULES=1 "$HELPER"; then
		[ $first = 1 ] && { cleanup >/dev/null 2>&1; fail "the first download failed, so nothing was installed. Check this server can reach https://vetter.sh"; }
		say "Vetter: the download failed; the list loaded before stays in use."
	fi
	b=$(ssh_blocked); b=${b% }
	if [ -n "$b" ] && [ $mode = log ]; then
		say "Note: your SSH session comes from $b, which is on the list. Add it to $ALLOW before you start blocking."
	elif [ -n "$b" ]; then
		if [ $first = 1 ]; then cleanup >/dev/null 2>&1
		else sed -i "s/^MODE=.*/MODE=$was/" "$CONF"; fi     # stay in the mode it was in
		fail "your SSH session comes from $b, which is on the list. To keep access, add it to the allow list: curl -fsSL $URL | sudo VETTER_ALLOW=\"$b\" sh"
	fi
	"$HELPER" boot >/dev/null 2>&1
	target=DROP; [ $mode = log ] && target=LOG
	if ! $IPT -w -S INPUT 2>/dev/null | grep -q "match-set vetter4 src.*-j $target"; then
		[ $first = 1 ] && cleanup >/dev/null 2>&1
		fail "could not add the iptables rule."
	fi
	schedule

	doing="blocking"; [ $mode = log ] && doing="logging, not blocking,"
	say "Vetter is $doing $(ipset list vetter4 -t | sed -n 's/^Number of entries: //p') IPv4 and $(ipset list vetter6 -t | sed -n 's/^Number of entries: //p') IPv6 addresses. Refreshes hourly."
	[ "$IPT" = iptables ] || say "Rules are in the $IPT ruleset, where your other rules are."
	has firewall-cmd && systemctl is-active -q firewalld 2>/dev/null && say "Note: firewalld is running. The firewalld guide (https://vetter.sh/setup/firewalld/) fits this server better."
	say "Never block an address: add it to $ALLOW"
	say "Check any time with: $HELPER status"
	if [ $mode = log ]; then
		say "See what matched: $HELPER seen"
		say "Start blocking: curl -fsSL $URL | sudo VETTER_MODE=block sh"
	fi
	say "To remove: curl -fsSL $URL | sudo sh -s uninstall"
}

# Everything install creates, and nothing else.
cleanup() {
	unschedule
	h=$(mktemp) && write_helper "$h" && "$h" stop; rc=$?
	rm -f "$h" "$HELPER" "$CONF" "$ALLOW"
	rmdir /etc/vetter 2>/dev/null
	rm -rf "$STATE"
	rm -f /run/vetter.lock
	return $rc
}

uninstall() {
	[ "$(id -u)" = 0 ] || fail "run this as root, e.g. with sudo."
	if [ -f "$CONF" ]; then
		m=$(sed -n 's/^METHOD=//p' "$CONF")
		[ "$m" = "$NAME" ] || fail "Vetter was set up with the $m script. Remove it with: curl -fsSL https://vetter.sh/install/$m.sh | sudo sh -s uninstall"
	elif [ ! -e "$HELPER" ] && [ ! -d "$STATE" ]; then
		say "Vetter is not installed; nothing to remove."; exit 0
	fi
	[ -f "$ALLOW" ] && grep -qv '^#' "$ALLOW" && say "Removed allow list entries: $(grep -v '^#' "$ALLOW" | tr '\n' ' ')"
	cleanup || say "Some ipset sets were left because other rules still use them (see above)."
	# If the rules were saved with netfilter-persistent or iptables-services, take Vetter's
	# rule and set lines out of the saved files too, so they don't come back at boot.
	for f in /etc/iptables/rules.v4 /etc/iptables/rules.v6 /etc/sysconfig/iptables /etc/sysconfig/ip6tables \
		/etc/iptables/ipsets /etc/sysconfig/ipset; do
		grep -Eqs 'match-set vetter[46] src|^(create|add) vetter[46](-allow)?n? ' "$f" || continue
		cp -p "$f" "$f.vetter-tmp" && sed -E '/match-set vetter[46] src|^(create|add) vetter[46](-allow)?n? /d' "$f" > "$f.vetter-tmp" \
			&& mv "$f.vetter-tmp" "$f" && say "Removed Vetter's lines from the saved file $f"
	done
	say "Vetter has been removed."
}

case "${1:-install}" in
	install) install ;;
	uninstall|remove) uninstall ;;
	status)
		[ -x "$HELPER" ] || { say "Vetter ($NAME) is not installed."; exit 1; }
		"$HELPER" status ;;
	*) fail "usage: sh $NAME.sh [install|status|uninstall]" ;;
esac
