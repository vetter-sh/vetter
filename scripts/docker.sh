#!/bin/sh
# Vetter for Docker hosts (Docker Engine on Linux, iptables or nftables backend)
#
#   Install:    curl -fsSL https://vetter.sh/install/docker.sh | sudo sh
#   Status:     curl -fsSL https://vetter.sh/install/docker.sh | sudo sh -s status
#   Uninstall:  curl -fsSL https://vetter.sh/install/docker.sh | sudo sh -s uninstall
#
# Adds a separate nftables table, inet vetter, that drops addresses on the
# Vetter 7-day list (https://vetter.sh), IPv4 and IPv6. Its forward chain runs
# before Docker's own filtering, so published container ports are covered;
# its input chain covers the host itself. Docker never changes other tables,
# so restarts of Docker keep the table, and it works the same with Docker's
# iptables and nftables backends. Docker's own rules are not changed.
# The list is swapped in atomically every hour; if a download fails, the list
# in use stays. The last good list loads again at boot. Addresses in
# /etc/vetter/allow are never blocked.
# Running it again is safe. Uninstall removes everything it added.
#
# Another list:  curl -fsSL https://vetter.sh/install/docker.sh | sudo VETTER_LIST=https://vetter.sh/lists/vetter-all-30d.txt sh
#
# Source and changes: https://github.com/vetter-sh/vetter
# Lists are free for use on your own systems: https://vetter.sh/terms.html

NAME=vetter-docker
SCRIPT=docker

check() {
	check_base
	command -v dockerd >/dev/null 2>&1 || fail "Docker Engine was not found on this host (no dockerd)."
	backend=$(docker info --format '{{.FirewallBackend.Driver}}' 2>/dev/null) || backend=
	case "$backend" in *iptables*|*nftables*) ;; *) backend=iptables ;; esac
}

migrate() {
	# Undo the ipset setup from the manual guide (part A), if it is there.
	if [ -f "$UNITS/vetter-docker.service" ] && grep -q 'PartOf=docker.service' "$UNITS/vetter-docker.service"; then
		systemctl disable vetter-docker.service >/dev/null 2>&1
	fi
	if [ -f /etc/cron.d/vetter-docker ]; then
		rm -f /etc/cron.d/vetter-docker
		say "Vetter: the cron job from the manual guide (/etc/cron.d/vetter-docker) is replaced by a systemd timer."
	fi
	if command -v ipset >/dev/null 2>&1 && ipset list -n 2>/dev/null | grep -qx 'vetter[46]'; then
		for f in 4 6; do
			ipt=iptables; [ "$f" = 6 ] && ipt=ip6tables
			for c in DOCKER-USER INPUT; do
				while "$ipt" -D "$c" -m set --match-set "vetter$f" src -j DROP 2>/dev/null; do :; done
			done
			ipset destroy "vetter$f" 2>/dev/null; ipset destroy "vetter$f-new" 2>/dev/null
		done
		say "Vetter: the ipset rules from the manual guide were removed; the nftables table replaces them."
	fi
}

notes() {
	say "Vetter is protecting published container ports and this host (nftables table inet vetter, Docker $backend backend)."
}

set -u
BIN=/usr/local/sbin/$NAME
UNITS=/etc/systemd/system
DROPIN=$UNITS/nftables.service.d/vetter.conf
CONF=/etc/vetter/vetter.conf
ALLOW=/etc/vetter/allow
STATE=/var/lib/vetter
URL=https://vetter.sh/install/$SCRIPT.sh

say()  { printf '%s\n' "$*"; }
fail() { printf 'Vetter: %s\n' "$*" >&2; exit 1; }

check_base() {
	[ "$(id -u)" = 0 ] || fail "run this as root (with sudo)."
	[ -d /run/systemd/system ] || fail "this script needs a system running systemd."
}

csf_refuse() {
	if [ -e /etc/csf/csf.conf ] || command -v csf >/dev/null 2>&1; then
		fail "CSF is installed on this server. Use the CSF guide instead, it loads the list into CSF itself: https://vetter.sh/setup/csf/"
	fi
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
		curl -A vetter-setup/docker -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 20 --max-time 120 --retry 2 -o "$2" "$1"
	elif command -v wget >/dev/null 2>&1; then
		wget -U vetter-setup/docker -q --https-only -T 60 -t 2 -O "$2" "$1"
	else
		fail "curl or wget is needed."
	fi
}

need_nft() {
	command -v nft >/dev/null 2>&1 && return 0
	say "Vetter: installing the nft command (package nftables)..."
	was=$(systemctl is-enabled nftables.service 2>/dev/null)
	if command -v apt-get >/dev/null 2>&1; then
		export DEBIAN_FRONTEND=noninteractive
		apt-get install -y -q --no-install-recommends nftables >/dev/null 2>&1 ||
			{ apt-get update -q >/dev/null 2>&1 && apt-get install -y -q --no-install-recommends nftables >/dev/null; }
	elif command -v dnf >/dev/null 2>&1; then
		dnf install -y -q nftables >/dev/null
	elif command -v yum >/dev/null 2>&1; then
		yum install -y -q nftables >/dev/null
	fi
	command -v nft >/dev/null 2>&1 || fail "could not install nftables. Install it, then run this again."
	# nftables.service flushes the whole ruleset when it starts or stops. Never
	# leave it enabled because we installed the package.
	if [ "$was" != enabled ] && [ "$(systemctl is-enabled nftables.service 2>/dev/null)" = enabled ]; then
		systemctl disable nftables.service >/dev/null 2>&1
	fi
}

write_files() {
	mkdir -p /etc/vetter "$STATE" || fail "could not create /etc/vetter."
	list=${VETTER_LIST:-}
	if [ -z "$list" ] && [ -r "$CONF" ]; then list=$(sed -n 's/^LIST=//p' "$CONF" | tail -n 1); fi
	[ -n "$list" ] || list=https://vetter.sh/lists/vetter-all-7d.txt
	case "$list" in https://*) ;; *) fail "the list URL must start with https:// ($list)" ;; esac
	cat > "$CONF" <<-X
	# Vetter settings. After a change, run: $NAME refresh
	# The list to load (https only). All lists: https://vetter.sh/lists/
	LIST=$list
	X
	if [ ! -f "$ALLOW" ]; then
		cat > "$ALLOW" <<-X
		# Addresses and networks Vetter never blocks, one per line: IPv4 or IPv6,
		# a single address or CIDR. Comments start with #.
		# After a change, run: $NAME refresh
		X
	fi
	write_helper > "$BIN.new" && chmod 755 "$BIN.new" && mv -f "$BIN.new" "$BIN" || fail "could not write $BIN."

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
	cat > "$UNITS/$NAME-refresh.service" <<-X
	[Unit]
	Description=Vetter blocklist: download and swap in the current list
	Documentation=https://vetter.sh
	After=network-online.target $NAME.service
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
	# Starting or reloading nftables.service flushes the whole ruleset first
	# (cPanel keeps its rules in it on AlmaLinux, Rocky and CloudLinux). Load
	# the last good list again straight after.
	mkdir -p "${DROPIN%/*}"
	cat > "$DROPIN" <<-X
	# Added by $URL
	[Service]
	ExecStartPost=-$BIN restore
	ExecReload=-$BIN restore
	X
	systemctl daemon-reload
}

protect_ssh() {
	ip=$(ssh_client)
	[ -n "$ip" ] || return 0
	if grep -qxF "$ip" "$1" && ! grep -qxF "$ip" "$ALLOW"; then
		printf '%s    # your SSH address, on the list at install time\n' "$ip" >> "$ALLOW"
		say "Vetter: your SSH address $ip is on the list. It was added to $ALLOW so you are not locked out."
	fi
}

install() {
	check
	need_nft
	migrate
	write_files
	T=$(mktemp -d) || fail "mktemp failed."
	trap 'rm -rf "${T:?}"' EXIT
	say "Vetter: downloading the list..."
	fetch "$(sed -n 's/^LIST=//p' "$CONF" | tail -n 1)" "$T/list" || fail "could not download the list. Check that this server can reach https://vetter.sh, then run this again."
	protect_ssh "$T/list"
	"$BIN" refresh "$T/list" || fail "the list did not load; see the message above."
	systemctl enable "$NAME.service" >/dev/null 2>&1
	systemctl start "$NAME.service" >/dev/null 2>&1
	systemctl enable --now "$NAME-refresh.timer" >/dev/null 2>&1 || fail "could not start $NAME-refresh.timer."
	notes
	say "Refreshes hourly and loads again at boot. Never blocked: $ALLOW"
	say "Check any time with: $NAME status"
	say "To remove: curl -fsSL $URL | sudo sh -s uninstall"
}

uninstall() {
	[ "$(id -u)" = 0 ] || fail "run this as root (with sudo)."
	systemctl disable --now "$NAME-refresh.timer" >/dev/null 2>&1
	systemctl disable "$NAME.service" >/dev/null 2>&1
	systemctl stop "$NAME.service" >/dev/null 2>&1
	rm -f "${UNITS:?}/${NAME:?}.service" "$UNITS/$NAME-refresh.service" "$UNITS/$NAME-refresh.timer" "${DROPIN:?}" "${BIN:?}" "/run/$NAME.lock"
	rmdir "${DROPIN%/*}" 2>/dev/null
	systemctl daemon-reload 2>/dev/null
	command -v nft >/dev/null 2>&1 && nft delete table inet vetter 2>/dev/null
	rm -rf /var/lib/vetter
	rm -f /etc/vetter/vetter.conf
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
# Vetter blocklist for Docker: keeps the nftables table "inet vetter" filled
# with the Vetter list. Installed by https://vetter.sh/install/docker.sh;
# remove with that script's "uninstall".
#
#   vetter-docker refresh   download the list and swap it in (hourly, vetter-docker-refresh.timer)
#   vetter-docker restore   load the last good list (at boot, after nftables.service reloads)
#   vetter-docker status    show what is loaded
#
# Settings: /etc/vetter/vetter.conf. Never blocked: /etc/vetter/allow.

set -u
umask 022
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
LIST=https://vetter.sh/lists/vetter-all-7d.txt
MIN=100
CHAINS="input forward"
ALLOW=/etc/vetter/allow
STATE=/var/lib/vetter
[ -r /etc/vetter/vetter.conf ] && . /etc/vetter/vetter.conf

say()  { printf 'Vetter: %s\n' "$*"; }
fail() { printf 'Vetter: %s\n' "$*" >&2; exit 1; }

lock() {
	command -v flock >/dev/null 2>&1 || return 0
	exec 9>/run/vetter-docker.lock
	flock -w 300 9 || fail "another run is still busy."
}

fetch() {
	case "$1" in https://*) ;; *) fail "LIST in /etc/vetter/vetter.conf must start with https://" ;; esac
	if command -v curl >/dev/null 2>&1; then
		curl -A vetter-setup/docker -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 20 --max-time 120 --retry 2 -o "$2" "$1"
	elif command -v wget >/dev/null 2>&1; then
		wget -U vetter-setup/docker -q --https-only -T 60 -t 2 -O "$2" "$1"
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
		say "the inet vetter table is not loaded. Run: vetter-docker refresh"
	fi
	systemctl list-timers --all --no-pager vetter-docker-refresh.timer 2>/dev/null | sed -n '1,2p'
	loaded
}

case "${1:-}" in
	refresh) nft_refresh "${2:-}" ;;
	restore) restore ;;
	status) nft_status ;;
	*) fail "usage: vetter-docker refresh|restore|status" ;;
esac
VETTER_HELPER
}

case "${1:-install}" in
	install) install ;;
	uninstall|remove) uninstall ;;
	status) status ;;
	*) fail "usage: sh $SCRIPT.sh [install|status|uninstall]" ;;
esac
