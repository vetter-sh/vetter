#!/bin/sh
# Vetter for Proxmox VE (8.x and 9.x)
#
#   Install:    curl -fsSL https://vetter.sh/install/proxmox.sh | sudo sh
#   Status:     curl -fsSL https://vetter.sh/install/proxmox.sh | sudo sh -s status
#   Uninstall:  curl -fsSL https://vetter.sh/install/proxmox.sh | sudo sh -s uninstall
#
# With the datacenter firewall on, fills Proxmox's own "blacklist" IPSet in
# /etc/pve/firewall/cluster.fw with the Vetter 7-day list (https://vetter.sh),
# IPv4 and IPv6. Every node, and every guest network device with the firewall
# ticked, then drops listed addresses. Run it on ONE node; the file is shared.
# The set is replaced every hour under the same cluster lock the GUI uses; if
# a download fails, the set in use stays. Entries you had in the blacklist
# set are kept, and put back on uninstall. Nodes on the nftables firewall
# (proxmox-firewall) get a datacenter rule that drops the set.
# With the datacenter firewall off, protects this node only, with a separate
# nftables table (inet vetter), and changes nothing in the Proxmox firewall.
# Addresses in /etc/vetter/allow are never blocked.
# Running it again is safe. Uninstall removes everything it added.
#
# Another list:  curl -fsSL https://vetter.sh/install/proxmox.sh | sudo VETTER_LIST=https://vetter.sh/lists/vetter-all-30d.txt sh
#
# Source and changes: https://github.com/vetter-sh/vetter
# Lists are free for use on your own systems: https://vetter.sh/terms.html

set -u
NAME=vetter-pve
SCRIPT=proxmox
BIN=/usr/local/sbin/$NAME
UNITS=/etc/systemd/system
DROPIN=$UNITS/nftables.service.d/vetter.conf
CONF=/etc/vetter/vetter.conf
ALLOW=/etc/vetter/allow
BEFORE=/etc/vetter/blacklist.before
STATE=/var/lib/vetter
FW=/etc/pve/firewall/cluster.fw
URL=https://vetter.sh/install/$SCRIPT.sh
NODE=$(uname -n); NODE=${NODE%%.*}

say()  { printf '%s\n' "$*"; }
fail() { printf 'Vetter: %s\n' "$*" >&2; exit 1; }

check() {
	[ "$(id -u)" = 0 ] || fail "run this as root (with sudo)."
	[ -d /run/systemd/system ] || fail "this script needs a system running systemd."
	command -v pveversion >/dev/null 2>&1 && [ -d /etc/pve/nodes ] ||
		fail "Proxmox VE was not found (no pveversion, or /etc/pve is not mounted). For other Linux servers, see https://vetter.sh/setup/nftables/"
}

# datacenter: the datacenter firewall is on. node: it is off.
pick_mode() {
	if [ -f "$FW" ] && awk '/^\[/ { o = (tolower($0) ~ /^\[options\]/) } o && /^enable:[ \t]*1[ \t]*$/ { f = 1 } END { exit !f }' "$FW"; then
		echo datacenter
	else
		echo node
	fi
}

conf_get() { [ -r "$CONF" ] && sed -n "s/^$1=//p" "$CONF" | tail -n 1; }

# Node named in the blacklist header, if Vetter wrote it.
owner() {
	sed -n 's/^\[[Ii][Pp][Ss][Ee][Tt][[:space:]][[:space:]]*blacklist\].*refreshed hourly by node \([^ ]*\).*/\1/p' "$FW" 2>/dev/null | head -n 1
}

# The address of the SSH session that started this script, if any.
ssh_client() {
	pid=$$
	while [ -n "$pid" ] && [ "$pid" -gt 1 ]; do
		v=$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | sed -n 's/^SSH_CLIENT=\([^ ]*\) .*/\1/p')
		[ -n "$v" ] && { printf '%s\n' "${v#::ffff:}"; return; }
		pid=$(sed -n 's/^PPid:[[:space:]]*//p' "/proc/$pid/status" 2>/dev/null)
	done
}

fetch() {
	if command -v curl >/dev/null 2>&1; then
		curl -A vetter-setup/proxmox -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 20 --max-time 120 --retry 2 -o "$2" "$1"
	elif command -v wget >/dev/null 2>&1; then
		wget -U vetter-setup/proxmox -q --https-only -T 60 -t 2 -O "$2" "$1"
	else
		fail "curl or wget is needed."
	fi
}

need_nft() {
	command -v nft >/dev/null 2>&1 && return 0
	say "Vetter: installing the nft command (package nftables)..."
	was=$(systemctl is-enabled nftables.service 2>/dev/null)
	export DEBIAN_FRONTEND=noninteractive
	apt-get install -y -q --no-install-recommends nftables >/dev/null 2>&1 < /dev/null ||
		{ apt-get update -q >/dev/null 2>&1 < /dev/null && apt-get install -y -q --no-install-recommends nftables >/dev/null < /dev/null; }
	command -v nft >/dev/null 2>&1 || fail "could not install nftables. Install it, then run this again."
	if [ "$was" != enabled ] && [ "$(systemctl is-enabled nftables.service 2>/dev/null)" = enabled ]; then
		systemctl disable nftables.service >/dev/null 2>&1
	fi
}

# The blacklist set as it is now, if Vetter did not write it.
save_before() {
	[ -f "$BEFORE" ] && return 0
	[ -f "$FW" ] || return 0
	awk '/^\[/ { s = (tolower($0) ~ /^\[ipset[ \t]+blacklist\]/) } s' "$FW" > "$BEFORE.new"
	if [ -s "$BEFORE.new" ] && ! head -n 1 "$BEFORE.new" | grep -q 'Vetter'; then
		mv -f "$BEFORE.new" "$BEFORE"
		say "Vetter: your $(sed '1d' "$BEFORE" | grep -cv '^[[:space:]]*\(#\|$\)') entries in the blacklist set are kept, and put back on uninstall."
	else
		rm -f /etc/vetter/blacklist.before.new
	fi
}

node_units() {
	cat > "$UNITS/$NAME.service" <<-X
	[Unit]
	Description=Vetter blocklist: load the last good list at boot
	Documentation=https://vetter.sh
	DefaultDependencies=no
	After=local-fs.target nftables.service
	Before=network-pre.target shutdown.target
	Wants=network-pre.target
	Conflicts=shutdown.target

	[Service]
	Type=oneshot
	RemainAfterExit=yes
	ExecStart=$BIN restore

	[Install]
	WantedBy=multi-user.target
	X
	mkdir -p "${DROPIN%/*}"
	cat > "$DROPIN" <<-X
	# Added by $URL
	[Service]
	ExecStartPost=-$BIN restore
	ExecReload=-$BIN restore
	X
}

remove_node_units() {
	systemctl disable "$NAME.service" >/dev/null 2>&1
	systemctl stop "$NAME.service" >/dev/null 2>&1
	rm -f /etc/systemd/system/vetter-pve.service /etc/systemd/system/nftables.service.d/vetter.conf
	rmdir /etc/systemd/system/nftables.service.d 2>/dev/null
	command -v nft >/dev/null 2>&1 && nft delete table inet vetter 2>/dev/null
	return 0
}

write_files() {
	mkdir -p /etc/vetter "$STATE" || fail "could not create /etc/vetter."
	list=${VETTER_LIST:-$(conf_get LIST)}
	[ -n "$list" ] || list=https://vetter.sh/lists/vetter-all-7d.txt
	case "$list" in https://*) ;; *) fail "the list URL must start with https:// ($list)" ;; esac
	cat > "$CONF" <<-X
	# Vetter settings. After a change, run: $NAME refresh
	# The list to load (https only). All lists: https://vetter.sh/lists/
	LIST=$list
	# datacenter: the blacklist IPSet in cluster.fw. node: an nftables table on
	# this node only. Set by the install script; run it again to change.
	MODE=$mode
	X
	if [ ! -f "$ALLOW" ]; then
		cat > "$ALLOW" <<-X
		# Addresses and networks Vetter never blocks, one per line: IPv4 or IPv6,
		# a single address or CIDR. Comments start with #.
		# After a change, run: $NAME refresh
		X
	fi
	write_helper > "$BIN.new" && chmod 755 "$BIN.new" && mv -f "$BIN.new" "$BIN" || fail "could not write $BIN."
	cat > "$UNITS/$NAME-refresh.service" <<-X
	[Unit]
	Description=Vetter blocklist: download and swap in the current list
	Documentation=https://vetter.sh
	After=network-online.target pve-cluster.service
	Wants=network-online.target

	[Service]
	Type=oneshot
	ExecStart=$BIN refresh
	X
	# Hourly, at a fixed minute per server between :20 and :50.
	cat > "$UNITS/$NAME-refresh.timer" <<-X
	[Unit]
	Description=Vetter blocklist: hourly refresh

	[Timer]
	OnCalendar=*-*-* *:20:00
	RandomizedDelaySec=30min
	FixedRandomDelay=true
	Persistent=true

	[Install]
	WantedBy=timers.target
	X
	if [ "$mode" = node ]; then node_units; else remove_node_units; fi
	systemctl daemon-reload
}

install() {
	check
	mode=${VETTER_MODE:-$(pick_mode)}
	case "$mode" in datacenter|node) ;; *) fail "VETTER_MODE must be datacenter or node." ;; esac
	old=$(conf_get MODE)
	o=$(owner)
	if [ "$mode" = datacenter ] && [ -n "$o" ] && [ "$o" != "$NODE" ] && [ -d "/etc/pve/nodes/$o" ]; then
		fail "node $o already refreshes the list for the whole cluster. Run this on $o, or run the uninstall there first."
	fi
	[ "$mode" = node ] && need_nft
	if [ -f /etc/cron.d/vetter-pve ]; then
		rm -f /etc/cron.d/vetter-pve
		say "Vetter: the cron job from the manual guide (/etc/cron.d/vetter-pve) is replaced by a systemd timer."
	fi
	if [ "$old" = datacenter ] && [ "$mode" = node ] && [ -x "$BIN" ]; then
		"$BIN" remove-datacenter && rm -f /etc/vetter/blacklist.before
	fi
	mkdir -p /etc/vetter
	[ "$mode" = datacenter ] && save_before
	write_files
	T=$(mktemp -d) || fail "mktemp failed."
	trap 'rm -rf "${T:?}"' EXIT
	say "Vetter: downloading the list..."
	fetch "$(conf_get LIST)" "$T/list" || fail "could not download the list. Check that this node can reach https://vetter.sh, then run this again."
	ip=$(ssh_client)
	if [ -n "$ip" ] && grep -qxF "$ip" "$T/list" && ! grep -qxF "$ip" "$ALLOW"; then
		printf '%s    # your SSH address, on the list at install time\n' "$ip" >> "$ALLOW"
		say "Vetter: your SSH address $ip is on the list. It was added to $ALLOW so you are not locked out."
	fi
	"$BIN" refresh "$T/list" || fail "the list did not load; see the message above."
	if [ "$mode" = node ]; then
		systemctl enable "$NAME.service" >/dev/null 2>&1
		systemctl start "$NAME.service" >/dev/null 2>&1
	fi
	systemctl enable --now "$NAME-refresh.timer" >/dev/null 2>&1 || fail "could not start $NAME-refresh.timer."
	if [ "$mode" = datacenter ]; then
		say "Vetter is filling the datacenter blacklist IPSet. Every node drops listed addresses, and so does each guest network device with Firewall ticked."
		say "This node ($NODE) refreshes it hourly. Don't run this on the other nodes."
		if grep -qs '^nftables:[[:space:]]*1' /etc/pve/nodes/*/host.fw; then
			say "Nodes on the nftables firewall: a datacenter rule now drops the set for the nodes. For their guests, add the same rule in each guest's firewall or in a security group:"
			say "  IN DROP -source +dc/blacklist"
		fi
	else
		say "Vetter is protecting this node only (nftables table inet vetter), because the datacenter firewall is off."
		say "To cover every node and the guests, turn the datacenter firewall on (read https://vetter.sh/setup/proxmox/ first), then run this again."
	fi
	say "Never blocked: $ALLOW. Check any time with: $NAME status"
	say "To remove: curl -fsSL $URL | sudo sh -s uninstall"
}

uninstall() {
	[ "$(id -u)" = 0 ] || fail "run this as root (with sudo)."
	systemctl disable --now "$NAME-refresh.timer" >/dev/null 2>&1
	o=$(owner)
	if [ -n "$o" ] && [ "$o" != "$NODE" ] && [ -d "/etc/pve/nodes/$o" ]; then
		say "Vetter: node $o manages the blacklist set, so cluster.fw was not changed. Run the uninstall on $o to remove it there."
	elif [ -n "$o" ] || grep -qs '# Vetter: blacklist drop' "$FW"; then
		if [ -x "$BIN" ]; then
			"$BIN" remove-datacenter || fail "could not restore cluster.fw; nothing else was removed."
			[ -s "$BEFORE" ] && say "Vetter: the blacklist set is back to your own entries."
		else
			say "Vetter: $BIN is missing, so cluster.fw was not changed. Remove the blacklist IPSet in Datacenter > Firewall > IPSet."
		fi
	fi
	remove_node_units
	rm -f /etc/systemd/system/vetter-pve-refresh.service /etc/systemd/system/vetter-pve-refresh.timer /usr/local/sbin/vetter-pve /run/vetter-pve.lock
	systemctl daemon-reload 2>/dev/null
	rm -rf /var/lib/vetter
	rm -f /etc/vetter/vetter.conf /etc/vetter/blacklist.before /etc/vetter/blacklist.before.new
	if [ -f "$ALLOW" ] && grep -qv '^[[:space:]]*\(#\|$\)' "$ALLOW"; then
		kept=" Your allow list was kept: $ALLOW"
	else
		rm -f /etc/vetter/allow; kept=""
	fi
	rmdir /etc/vetter 2>/dev/null
	say "Vetter has been removed.$kept"
}

status() {
	[ -x "$BIN" ] || fail "Vetter is not installed."
	"$BIN" status
}

write_helper() {
cat <<'VETTER_HELPER'
#!/bin/sh
# Vetter blocklist for Proxmox VE: keeps the datacenter blacklist IPSet (or,
# with the datacenter firewall off, the nftables table "inet vetter") filled
# with the Vetter list. Installed by https://vetter.sh/install/proxmox.sh;
# remove with that script's "uninstall".
#
#   vetter-pve refresh   download the list and swap it in (hourly, vetter-pve-refresh.timer)
#   vetter-pve restore   load the last good list (at boot, after nftables.service reloads)
#   vetter-pve status    show what is loaded
#
# Settings: /etc/vetter/vetter.conf. Never blocked: /etc/vetter/allow.

set -u
umask 022
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
LIST=https://vetter.sh/lists/vetter-all-7d.txt
MIN=100
MODE=datacenter
CHAINS="input"
ALLOW=/etc/vetter/allow
STATE=/var/lib/vetter
[ -r /etc/vetter/vetter.conf ] && . /etc/vetter/vetter.conf

say()  { printf 'Vetter: %s\n' "$*"; }
fail() { printf 'Vetter: %s\n' "$*" >&2; exit 1; }

lock() {
	command -v flock >/dev/null 2>&1 || return 0
	exec 9>/run/vetter-pve.lock
	flock -w 300 9 || fail "another run is still busy."
}

fetch() {
	case "$1" in https://*) ;; *) fail "LIST in /etc/vetter/vetter.conf must start with https://" ;; esac
	if command -v curl >/dev/null 2>&1; then
		curl -A vetter-setup/proxmox -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 20 --max-time 120 --retry 2 -o "$2" "$1"
	elif command -v wget >/dev/null 2>&1; then
		wget -U vetter-setup/proxmox -q --https-only -T 60 -t 2 -O "$2" "$1"
	else
		fail "curl or wget is needed."
	fi
}

# Strict check of every line: IPv4/IPv6 address or CIDR only. Private,
# loopback, link-local and multicast ranges and very wide networks (shorter
# than /16 or /32) are never blocked. Entries inside /etc/vetter/allow are
# dropped. Output: "A4 x", "A6 x" (allow) and "L4 x", "L6 x" (block).
filter() {
	awk -v ALLOW="$ALLOW" -v MIN="$MIN" '
# Reads the allow file (ALLOW) and a list on stdin. Prints "A4 x", "A6 x"
# (allow entries) and "L4 x", "L6 x" (list entries to block), normalised and
# without duplicates. Exit 3 if the list looks wrong.
function hexbits(g,   b, i) { while (length(g) < 4) g = "0" g; b = ""; for (i = 1; i <= 4; i++) b = b H2B[substr(g, i, 1)]; return b }
function bin8(n,   b, j) { b = ""; for (j = 0; j < 8; j++) { b = (n % 2) b; n = int(n / 2) } return b }
function dec(b,   n, i) { n = 0; for (i = 1; i <= length(b); i++) n = n * 2 + substr(b, i, 1); return n }
function parse(s,   a, n, p, o, i, x, k, l, r, nl, nr, gl, gr, bits, c, g, bs, bl, rs0) {
	n = split(s, a, "/"); if (n > 2) return 0
	if (index(a[1], ":") == 0) {
		if (split(a[1], o, ".") != 4) return 0
		bits = ""
		for (i = 1; i <= 4; i++) { if (o[i] !~ /^[0-9][0-9]?[0-9]?$/ || o[i] + 0 > 255) return 0; bits = bits bin8(o[i] + 0) }
		FAM = 4; LEN = 32
	} else {
		x = tolower(a[1]); if (x !~ /^[0-9a-f:]+$/ || x ~ /:::/) return 0
		k = gsub(/::/, "::", x); if (k > 1) return 0
		if (k == 1) { i = index(x, "::"); l = substr(x, 1, i - 1); r = substr(x, i + 2) } else { l = x; r = "" }
		nl = (l == "") ? 0 : split(l, gl, ":"); nr = (r == "") ? 0 : split(r, gr, ":")
		if ((k == 1 && nl + nr > 7) || (k == 0 && nl != 8)) return 0
		bits = ""
		for (i = 1; i <= nl; i++) { if (gl[i] !~ /^[0-9a-f][0-9a-f]?[0-9a-f]?[0-9a-f]?$/) return 0; bits = bits hexbits(gl[i]) }
		for (i = nl + nr; i < 8; i++) bits = bits "0000000000000000"
		for (i = 1; i <= nr; i++) { if (gr[i] !~ /^[0-9a-f][0-9a-f]?[0-9a-f]?[0-9a-f]?$/) return 0; bits = bits hexbits(gr[i]) }
		FAM = 6; LEN = 128
	}
	if (n == 2) { if (a[2] !~ /^[0-9][0-9]?[0-9]?$/ || a[2] + 0 > LEN) return 0; p = a[2] + 0 } else p = LEN
	BITS = substr(bits, 1, p) substr(ZEROS, 1, LEN - p); PFX = p
	c = ""
	if (FAM == 4) {
		for (i = 0; i < 4; i++) c = c (i ? "." : "") dec(substr(BITS, i * 8 + 1, 8))
	} else {
		bs = -1; bl = 0; rs0 = -1
		for (i = 0; i < 8; i++) {
			g = ""; for (k = 0; k < 4; k++) g = g B2H[substr(BITS, i * 16 + k * 4 + 1, 4)]
			sub(/^0+/, "", g); if (g == "") g = "0"
			G[i] = g
			if (g == "0") { if (rs0 < 0) rs0 = i; if (i - rs0 + 1 > bl) { bl = i - rs0 + 1; bs = rs0 } } else rs0 = -1
		}
		if (bl < 2) bs = -1
		for (i = 0; i < 8; i++) {
			if (i == bs) { c = c "::"; i += bl - 1; continue }
			c = c ((i && i != bs + bl) || (i && bs < 0) ? ":" : "") G[i]
		}
	}
	CANON = (p < LEN) ? c "/" p : c
	return 1
}
function overlaps(f, b, p, i) { return f == RF[i] && substr(b, 1, (p < RP[i] ? p : RP[i])) == substr(RB[i], 1, (p < RP[i] ? p : RP[i])) }
function clean(s) { sub(/#.*/, "", s); gsub(/[ \t\r]+/, " ", s); sub(/^ /, "", s); sub(/ .*/, "", s); return s }
BEGIN {
	ZEROS = "0000000000000000000000000000000000000000000000000000000000000000"; ZEROS = ZEROS ZEROS
	for (i = 0; i < 16; i++) { h = substr("0123456789abcdef", i + 1, 1); b = ""; v = i; for (j = 0; j < 4; j++) { b = (v % 2) b; v = int(v / 2) } H2B[h] = b; B2H[b] = h }
	# never blocked, whatever the list says: private, loopback, link-local, multicast
	nr = split("0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12 192.168.0.0/16 224.0.0.0/3 ::/8 fc00::/7 fe80::/10 ff00::/8", rs, " ")
	for (i = 1; i <= nr; i++) { parse(rs[i]); RF[i] = FAM; RB[i] = BITS; RP[i] = PFX }
	na = 0
	if (ALLOW != "") while ((getline line < ALLOW) > 0) {
		line = clean(line); if (line == "") continue
		if (!parse(line)) { printf "Vetter: ignoring bad line in %s: %s\n", ALLOW, line > "/dev/stderr"; continue }
		if (("A" CANON) in seen) continue
		seen["A" CANON] = 1; na++; AF[na] = FAM; AB[na] = BITS; AP[na] = PFX
		print "A" FAM " " CANON
	}
}
{
	line = clean($0); if (line == "") next
	total++
	if (!parse(line)) { bad++; next }
	if ((FAM == 4 && PFX < 16) || (FAM == 6 && PFX < 32)) { skipped++; next }
	for (i = 1; i <= nr; i++) if (overlaps(FAM, BITS, PFX, i)) { skipped++; next }
	for (i = 1; i <= na; i++) if (FAM == AF[i] && PFX >= AP[i] && substr(BITS, 1, AP[i]) == substr(AB[i], 1, AP[i])) { allowed++; next }
	if (("L" CANON) in seen) next
	seen["L" CANON] = 1; good++
	print "L" FAM " " CANON
}
END {
	printf "entries=%d bad=%d skipped=%d allowed=%d\n", good, bad, skipped, allowed > "/dev/stderr"
	if (good + allowed < MIN || bad * 20 > total) exit 3
}
'
}

elements() {
	awk -v p="$1" '$1 == p { printf "%s%s", (n++ ? ",\n\t\t\t" : "\t\telements = { "), $2 } END { if (n) print " }" }' "$2"
}

# One nft transaction: the old table is replaced by the new one atomically,
# so blocking never stops during a refresh.
build() {
	echo 'table inet vetter'
	echo 'delete table inet vetter'
	echo 'table inet vetter {'
	for s in allow4:A4:ipv4_addr allow6:A6:ipv6_addr v4:L4:ipv4_addr v6:L6:ipv6_addr; do
		n=${s%%:*}; r=${s#*:}; p=${r%%:*}; t=${r#*:}
		printf '\tset %s {\n\t\ttype %s; flags interval; auto-merge;\n' "$n" "$t"
		elements "$p" "$1"
		printf '\t}\n'
	done
	for c in $CHAINS; do
		printf '\tchain %s {\n\t\ttype filter hook %s priority -10; policy accept;\n' "$c" "$c"
		printf '\t\tip saddr @allow4 accept\n\t\tip6 saddr @allow6 accept\n'
		printf '\t\tip saddr @v4 counter drop\n\t\tip6 saddr @v6 counter drop\n\t}\n'
	done
	echo '}'
}

loaded() { nft list table inet vetter >/dev/null 2>&1; }

restore() {
	if [ -s "$STATE/vetter.nft" ]; then
		nft -f "$STATE/vetter.nft" || fail "could not load $STATE/vetter.nft."
		say "loaded the last good list ($(grep -c '^L' "$STATE/list") entries)."
	else
		say "no saved list yet; the next refresh loads one."
	fi
}

keep() {
	[ "${MODE:-nft}" = nft ] && { loaded || restore; }
	fail "$1; the list in use was kept."
}

# Download (or take the given file), check, and leave the result in $T/ok.
get_list() {
	lock
	T=$(mktemp -d) || fail "mktemp failed."
	trap 'rm -rf "${T:?}"' EXIT
	trap 'exit 1' INT TERM
	if [ -n "${1:-}" ]; then cp "$1" "$T/raw"; else fetch "$LIST" "$T/raw" || keep "download of $LIST failed"; fi
	filter < "$T/raw" > "$T/ok" 2> "$T/log"
	rc=$?
	sed '$d' "$T/log" >&2
	st=$(tail -n 1 "$T/log")
	[ "$rc" = 0 ] || keep "the downloaded list does not look right ($st)"
	counts="$(grep -c '^L4' "$T/ok") IPv4 and $(grep -c '^L6' "$T/ok") IPv6 entries, $(grep -c '^A' "$T/ok") allowed"
}

save_list() {
	mkdir -p "$STATE"
	cp "$T/ok" "$STATE/list.new" && mv -f "$STATE/list.new" "$STATE/list"
}

nft_refresh() {
	get_list "${1:-}"
	build "$T/ok" > "$T/vetter.nft"
	nft -f "$T/vetter.nft" 2> "$T/err" || { cat "$T/err" >&2; keep "nft refused the new list"; }
	mkdir -p "$STATE"
	cp "$T/vetter.nft" "$STATE/vetter.nft.new"
	mv -f "$STATE/vetter.nft.new" "$STATE/vetter.nft"
	save_list
	say "list loaded: $counts ($st)."
}

nft_status() {
	if loaded; then
		n=$(nft list table inet vetter | awk '/counter packets/ { for (i = 1; i < NF; i++) if ($i == "packets") s += $(i + 1) } END { print s + 0 }')
		say "active: $(grep -c '^L4' "$STATE/list") IPv4 and $(grep -c '^L6' "$STATE/list") IPv6 entries, $(grep -c '^A' "$STATE/list") allowed."
		say "list: $LIST, last loaded $(date -r "$STATE/list" '+%Y-%m-%d %H:%M %Z')."
		say "packets dropped since then: $n"
	else
		say "the inet vetter table is not loaded. Run: vetter-pve refresh"
	fi
	systemctl list-timers --all --no-pager vetter-pve-refresh.timer 2>/dev/null | sed -n '1,2p'
	loaded
}

# ---- Proxmox VE datacenter firewall (MODE=datacenter) ----
FW=/etc/pve/firewall/cluster.fw
LOCKD=/etc/pve/priv/lock/firewall-cluster
BEFORE=/etc/vetter/blacklist.before
RULE='IN DROP -source +dc/blacklist -log nolog # Vetter: blacklist drop for nodes on the nftables firewall'
NODE=$(uname -n); NODE=${NODE%%.*}

# The same cluster-wide lock the GUI and API take for cluster.fw, so a GUI
# change and a refresh never overwrite each other.
pve_lock() {
	mkdir "${LOCKD%/*}" 2>/dev/null
	[ -d "${LOCKD%/*}" ] || fail "the Proxmox cluster file system is not online; nothing was changed."
	i=0
	until mkdir "$LOCKD" 2>/dev/null; do
		i=$((i + 1))
		[ "$i" -lt 30 ] || fail "cluster.fw stays locked by another change; nothing was changed."
		touch -m -d @0 "$LOCKD" 2>/dev/null
		sleep 1
	done
	trap 'rmdir "$LOCKD" 2>/dev/null; rm -rf "${T:?}"' EXIT
}

# Node named in the blacklist header, if Vetter wrote it.
pve_owner() {
	[ -f "$FW" ] && sed -n 's/^\[[Ii][Pp][Ss][Ee][Tt][[:space:]][[:space:]]*blacklist\].*refreshed hourly by node \([^ ]*\).*/\1/p' "$FW" | head -n 1
}

pve_check_owner() {
	o=$(pve_owner)
	if [ -n "$o" ] && [ "$o" != "$NODE" ] && [ -d "/etc/pve/nodes/$o" ]; then
		fail "node $o already refreshes the list. Keep it on one node: run the uninstall there first."
	fi
}

nft_nodes() { grep -qs '^nftables:[[:space:]]*1' /etc/pve/nodes/*/host.fw; }

# cluster.fw with the blacklist set replaced by file $1, in its old place or
# else before [RULES] and groups. Sets must come before the rules that use
# them: Proxmox checks a rule's +set when it reads the rule.
# With $2 = 1, the drop rule for nftables nodes goes first in [RULES].
pve_rewrite() {
	awk -v sec="$1" -v want="$2" -v rule="$RULE" '
	function put() { if (!done) { while ((getline l < sec) > 0) print l; close(sec); done = 1 } }
	/^\[/ {
		h = tolower($0); inbl = (h ~ /^\[ipset[ \t]+blacklist\]/)
		if (inbl) { put(); next }
		if (skip) print ""
		skip = 0
		if (h ~ /^\[rules\]/ || h ~ /^\[group[ \t]/) put()
		print; blank = 0
		if (h ~ /^\[rules\]/) { rules = 1; if (want) { print ""; print rule; skip = 1 } }
		next
	}
	inbl { next }
	$0 == rule { next }
	/^[ \t]*$/ { if (skip || blank) next; blank = 1; print; next }
	{ if (skip) print ""; skip = 0; blank = 0; print }
	END {
		if (!done && !blank) print ""
		put()
		if (want && !rules) { print "[RULES]"; print ""; print rule; print "" }
	}' "$FW"
}

pve_write() {
	[ "$(wc -c < "$1")" -lt 1000000 ] || fail "cluster.fw would be over 1 MB, the limit for files in /etc/pve. Use a smaller list; nothing was changed."
	if cmp -s "$1" "$FW"; then return 0; fi
	cat "$1" > "$FW.vetter.tmp" && mv -f "$FW.vetter.tmp" "$FW" || { rm -f /etc/pve/firewall/cluster.fw.vetter.tmp; fail "could not write $FW (is the cluster quorate?)."; }
}

before_entries() { [ -s "$BEFORE" ] && sed '1d' "$BEFORE" | grep -v '^[[:space:]]*\(#\|$\)'; }

pve_refresh() {
	[ -f "$FW" ] || fail "$FW does not exist; turn on the datacenter firewall first."
	get_list "${1:-}"
	pve_check_owner
	before_entries > "$T/mine"
	{
		printf '[IPSET blacklist] # Vetter, refreshed hourly by node %s - do not edit, use /etc/vetter/allow\n\n' "$NODE"
		cat "$T/mine"
		sed -n 's/^A[46] /!/p' "$T/ok" | grep -vxF -f "$T/mine"
		sed -n 's/^L[46] //p' "$T/ok" | grep -vxF -f "$T/mine"
		echo
	} > "$T/section"
	w=0; nft_nodes && w=1
	pve_lock
	pve_rewrite "$T/section" "$w" > "$T/new"
	pve_write "$T/new"
	rmdir "$LOCKD" 2>/dev/null
	save_list
	grep -qi '^enable:[[:space:]]*1' "$FW" || say "warning: the datacenter firewall is off, so the blacklist is not enforced yet."
	say "blacklist set updated: $counts ($st)."
}

# Put cluster.fw back: the blacklist set as it was before Vetter, or none.
pve_remove() {
	[ -f "$FW" ] || return 0
	T=$(mktemp -d) || fail "mktemp failed."
	if [ -s "$BEFORE" ]; then
		awk '{ a[NR] = $0 } END { n = NR; while (n > 0 && a[n] ~ /^[ \t]*$/) n--; for (i = 1; i <= n; i++) print a[i]; print "" }' "$BEFORE"
	fi > "$T/section"
	pve_lock
	pve_rewrite "$T/section" 0 > "$T/new"
	pve_write "$T/new"
	rmdir "$LOCKD" 2>/dev/null
	rm -rf "${T:?}"
}

pve_status() {
	if grep -qi '^\[ipset[[:space:]][[:space:]]*blacklist\].*Vetter' "$FW" 2>/dev/null; then
		say "datacenter blacklist set: $(grep -c '^L4' "$STATE/list") IPv4 and $(grep -c '^L6' "$STATE/list") IPv6 entries, $(grep -c '^A' "$STATE/list") allowed, refreshed by node $(pve_owner)."
		say "list: $LIST, last loaded $(date -r "$STATE/list" '+%Y-%m-%d %H:%M %Z')."
		grep -qi '^enable:[[:space:]]*1' "$FW" || say "warning: the datacenter firewall is off, so the blacklist is not enforced."
		if nft_nodes; then
			grep -qxF "$RULE" "$FW" && say "nftables nodes: datacenter drop rule in place." || say "nftables nodes: drop rule missing; run: vetter-pve refresh"
		fi
		command -v ipset >/dev/null 2>&1 && ipset list PVEFW-0-blacklist-v4 -t >/dev/null 2>&1 &&
			say "this node: $(ipset list PVEFW-0-blacklist-v4 -t | sed -n 's/^Number of entries: //p') IPv4 entries in PVEFW-0-blacklist-v4."
	else
		say "the Vetter blacklist set is not in $FW. Run: vetter-pve refresh"
	fi
	systemctl list-timers --all --no-pager vetter-pve-refresh.timer 2>/dev/null | sed -n '1,2p'
}

case "${1:-}" in
	refresh) if [ "$MODE" = datacenter ]; then pve_refresh "${2:-}"; else nft_refresh "${2:-}"; fi ;;
	restore) [ "$MODE" = datacenter ] || restore ;;
	status) if [ "$MODE" = datacenter ]; then pve_status; else nft_status; fi ;;
	remove-datacenter) pve_remove ;;
	*) fail "usage: vetter-pve refresh|restore|status" ;;
esac
VETTER_HELPER
}

case "${1:-install}" in
	install) install ;;
	uninstall|remove) uninstall ;;
	status) status ;;
	*) fail "usage: sh proxmox.sh [install|status|uninstall]" ;;
esac
