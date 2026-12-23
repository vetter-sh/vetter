#!/bin/sh
# Vetter for UFW (Ubuntu, Debian)
#
#   Install:    curl -fsSL https://vetter.sh/install/ufw.sh | sudo sh
#   Status:     sudo vetter-refresh status
#   Uninstall:  curl -fsSL https://vetter.sh/install/ufw.sh | sudo sh -s uninstall
#
# Loads the Vetter 7-day list (https://vetter.sh) into two ipset sets, vetter4
# and vetter6, and drops their traffic with one line in each of UFW's own rules
# files, /etc/ufw/before.rules and before6.rules, below "# End required lines".
# UFW's before.init hook creates the sets each time UFW starts, so ufw reload,
# ufw disable / enable and reboots keep working. Every hour
# /usr/local/sbin/vetter-refresh fills spare sets and swaps them in, so the old
# list keeps blocking until the new one is complete; a failed or invalid
# download changes nothing. Your ufw allow and deny rules are not touched.
# Running it again is safe. Uninstall removes everything it added.
#
# Never block an address: put it on its own line in /etc/vetter/allow, or pass
# it when installing (space-separated IPs or CIDRs):
#   curl -fsSL https://vetter.sh/install/ufw.sh | sudo VETTER_ALLOW="203.0.113.10" sh
# The installer also stops, changing nothing, if your SSH address is on the list.
#
# Source and changes: https://github.com/vetter-sh/vetter
# Lists are free for use on your own systems: https://vetter.sh/terms.html
set -u
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin; export PATH
NAME=ufw
HELPER=/usr/local/sbin/vetter-refresh
CONF=/etc/vetter/vetter.conf
ALLOW=/etc/vetter/allow
STATE=/var/lib/vetter
SD=/etc/systemd/system
CRON=/etc/cron.d/vetter
URL=https://vetter.sh/install/$NAME.sh
BI=/etc/ufw/before.init
BEGIN='# BEGIN Vetter blocklist (https://vetter.sh)'
END='# END Vetter blocklist'

say()  { printf '%s\n' "$*"; }
fail() { printf 'Vetter: %s\n' "$*" >&2; exit 1; }
has()  { command -v "$1" >/dev/null 2>&1; }

# The refresh helper, written to $1.
write_helper() {
	cat > "$1" <<'HELPER_EOF'
#!/bin/sh
# Vetter blocklist refresh (https://vetter.sh)
# Installed by https://vetter.sh/install/ufw.sh. Remove it with that script:
#   curl -fsSL https://vetter.sh/install/ufw.sh | sudo sh -s uninstall
#
#   vetter-refresh          download the latest list and swap it in (hourly)
#   vetter-refresh boot     load the last good list (at boot)
#   vetter-refresh status   show what is loaded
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
METHOD=ufw IPT=iptables IP6T=ip6tables FORWARD=no
[ -r "$CONF" ] && . "$CONF"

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
		curl -A vetter-setup/ufw -fsS --proto '=https' --max-time 60 --retry 2 -o "$2" "$1"
	elif command -v wget >/dev/null 2>&1; then
		wget -U vetter-setup/ufw -q --https-only -T 60 -t 3 -O "$2" "$1"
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

rule() { printf '%s -m set --match-set vetter%s src -m set ! --match-set vetter%s-allow src -j DROP' "$2" "$1" "$1"; }

v6ok() { $IP6T -w -S INPUT >/dev/null 2>&1; }

# One DROP rule per family at the top of INPUT (and FORWARD if chosen). UFW's rules live in its own files.
rules() {
	[ "$METHOD" = ufw ] || [ "${VETTER_NORULES:-}" = 1 ] && return 0
	r=0; chains=INPUT; [ "$FORWARD" = yes ] && chains="INPUT FORWARD"
	for c in $chains; do
		$IPT -w -C $(rule 4 $c) 2>/dev/null || $IPT -w -I $(rule 4 $c) || { log "could not add the IPv4 rule to $c."; r=1; }
		if v6ok; then
			$IP6T -w -C $(rule 6 $c) 2>/dev/null || $IP6T -w -I $(rule 6 $c) || { log "could not add the IPv6 rule to $c."; r=1; }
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
			while $IPT -w -C $(rule 4 $c) 2>/dev/null; do $IPT -w -D $(rule 4 $c) || break; done
			while $IP6T -w -C $(rule 6 $c) 2>/dev/null; do $IP6T -w -D $(rule 6 $c) || break; done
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

case "${1:-refresh}" in
	refresh) refresh ;;
	boot) boot ;;
	status) status ;;
	stop) stop ;;
	*) echo "usage: vetter-refresh [refresh|boot|status]" >&2; exit 2 ;;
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
	has ufw || { miss="$miss ufw"; pk="$pk ufw"; }
	if [ -n "$miss" ]; then
		case $FAM in
			debian) how="apt install$pk" ;;
			rhel) how="dnf install$pk"
				case $pk in *ufw*) how="dnf install epel-release && $how" ;; esac
				;;
			*) how="your package manager:$pk" ;;
		esac
		fail "missing:$miss. Install with: $how, then run this again. Nothing was changed."
	fi
	ipset create vetter-probe hash:net -exist 2>/dev/null && ipset destroy vetter-probe 2>/dev/null || \
		fail "the kernel has no ipset support (module ip_set). Nothing was changed."
	for f in /etc/ufw/before.rules /etc/ufw/before6.rules; do
		[ -f "$f" ] || continue
		grep -q '^# End required lines' "$f" || fail "$f has no '# End required lines' marker, so the rule can't be placed safely. Nothing was changed."
	done
	[ -f /etc/ufw/before.rules ] || fail "/etc/ufw/before.rules not found. Nothing was changed."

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


# Addresses from VETTER_ALLOW are added to /etc/vetter/allow.
setup_allow() {
	mkdir -p /etc/vetter
	[ -f "$ALLOW" ] || cat > "$ALLOW" <<'EOF'
# Addresses Vetter never blocks: one IP or CIDR per line, IPv4 or IPv6.
# Changes apply at the next hourly refresh, or now with: vetter-refresh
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
		cat > $SD/vetter-refresh.service <<EOF
[Unit]
Description=Vetter blocklist: download the latest list (https://vetter.sh)
Wants=network-online.target
After=network-online.target ufw.service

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
		systemctl enable -q --now vetter-refresh.timer
	else
		m=$(awk '/vetter-refresh$/ && $1 ~ /^[0-9]+$/ {print $1; exit}' "$CRON" 2>/dev/null)
		[ -n "$m" ] || m=$(awk 'BEGIN { srand(); print int(rand() * 60) }')
		cat > "$CRON" <<EOF
# Vetter blocklist (https://vetter.sh), from $URL
$m * * * * root $HELPER
@reboot root sleep 60; $HELPER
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

# Delete our block from a file in place, keeping its owner and mode.
strip_block() {
	[ -f "$1" ] && grep -qF "$BEGIN" "$1" || return 0
	cp -p "$1" "$1.vetter-tmp" && awk -v b="$BEGIN" -v e="$END" '
		$0 == b { skip = 1; next } skip && $0 == e { skip = 0; next } !skip' "$1" > "$1.vetter-tmp" && mv "$1.vetter-tmp" "$1"
}

# Our block right below "# End required lines" in before.rules / before6.rules.
add_block() {
	[ -f "$1" ] || return 0
	strip_block "$1"
	cp -p "$1" "$1.vetter-tmp" && awk -v b="$BEGIN" -v e="$END" -v r="$2" '
		{ print } !done && /^# End required lines/ { print b; print r; print e; done = 1 }' "$1" > "$1.vetter-tmp" && mv "$1.vetter-tmp" "$1"
}

# before.init runs each time UFW starts: it creates the sets before UFW loads its rules.
hook() {
	mkdir -p "$STATE"
	if [ ! -e "$BI" ]; then
		printf '#!/bin/sh\n' > "$BI"; echo created > "$STATE/before.init.orig"
	elif [ ! -f "$STATE/before.init.orig" ]; then
		stat -c %a "$BI" > "$STATE/before.init.orig"
	fi
	strip_block "$BI"
	ln=$(grep -n '^set -e' "$BI" | head -n 1 | cut -d: -f1); [ -n "$ln" ] || ln=1
	cp -p "$BI" "$BI.vetter-tmp" && awk -v n="$ln" -v b="$BEGIN" -v e="$END" -v h="$HELPER" '
		{ print } NR == n { print b; print "if [ \"$1\" = start ]; then " h " boot >/dev/null 2>&1 || true; fi"; print e }' "$BI" > "$BI.vetter-tmp" && mv "$BI.vetter-tmp" "$BI"
	chmod u+x "$BI"
}

unhook() {
	[ -f "$BI" ] || return 0
	strip_block "$BI"
	o=$(cat "$STATE/before.init.orig" 2>/dev/null)
	case $o in
		created) rm -f "$BI" ;;
		[0-7]*) chmod "$o" "$BI" ;;
	esac
}

ufw_on() { ufw status 2>/dev/null | grep -q '^Status: active'; }

ufw_apply() {
	# The same rule in a scratch chain first, so a reload can't fail on it.
	iptables -w -N vetter-probe 2>/dev/null; iptables -w -F vetter-probe
	iptables -w -A vetter-probe -m set --match-set vetter4 src -m set ! --match-set vetter4-allow src -j DROP 2>/dev/null; p=$?
	iptables -w -F vetter-probe; iptables -w -X vetter-probe
	[ $p = 0 ] || return 1
	hook
	add_block /etc/ufw/before.rules '-A ufw-before-input -m set --match-set vetter4 src -m set ! --match-set vetter4-allow src -j DROP'
	add_block /etc/ufw/before6.rules '-A ufw6-before-input -m set --match-set vetter6 src -m set ! --match-set vetter6-allow src -j DROP'
	if ufw_on; then
		ufw reload >/dev/null || return 1
	fi
	return 0
}

ufw_unapply() {
	strip_block /etc/ufw/before.rules
	strip_block /etc/ufw/before6.rules
	unhook
	ufw_on && ufw reload >/dev/null
	return 0
}

install() {
	check
	first=1; [ -f "$CONF" ] && first=0
	setup_allow
	mkdir -p "$STATE"
	{
		echo "# Written by $URL; run it again to change these."
		echo "METHOD=$NAME"
	} > "$CONF"
	write_helper "$HELPER"

	say "Vetter: downloading the list..."
	if ! VETTER_NORULES=1 "$HELPER"; then
		[ $first = 1 ] && { cleanup >/dev/null 2>&1; fail "the first download failed, so nothing was installed. Check this server can reach https://vetter.sh"; }
		say "Vetter: the download failed; the list loaded before stays in use."
	fi
	b=$(ssh_blocked); b=${b% }
	if [ -n "$b" ]; then
		[ $first = 1 ] && cleanup >/dev/null 2>&1
		fail "your SSH session comes from $b, which is on the list. To keep access, add it to the allow list: curl -fsSL $URL | sudo VETTER_ALLOW=\"$b\" sh"
	fi
	if ! ufw_apply; then
		ufw_unapply
		[ $first = 1 ] && cleanup >/dev/null 2>&1
		fail "UFW could not load the Vetter rule (iptables set match, module xt_set), so it was taken out again."
	fi
	schedule

	say "Vetter is blocking $(ipset list vetter4 -t | sed -n 's/^Number of entries: //p') IPv4 and $(ipset list vetter6 -t | sed -n 's/^Number of entries: //p') IPv6 addresses. Refreshes hourly."
	ufw_on || say "UFW is not enabled yet. Vetter starts blocking when you run: ufw enable"
	[ -d /run/systemd/system ] && ! systemctl is-enabled -q ufw.service 2>/dev/null && \
		say "Note: ufw.service is not enabled, so UFW (and Vetter) won't start at boot. Fix with: systemctl enable ufw"
	say "Never block an address: add it to $ALLOW"
	say "Check any time with: $HELPER status"
	say "To remove: curl -fsSL $URL | sudo sh -s uninstall"
}

# Everything install creates, and nothing else.
cleanup() {
	unschedule
	ufw_unapply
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
