#!/usr/bin/env python3
"""Vetter list sync for Cisco Meraki MX (ALPHA: in testing, try it on one test network first).

Meraki MX cannot load an IP list from a URL. This script downloads the Vetter
list and keeps it in the network's Layer 7 firewall as "deny, remote IP range"
rules, through the Meraki Dashboard API. Python 3.8+, standard library only.

Two modes, depending on how your servers are published:
  --mode l7       (default) port forwarding or 1:1 NAT. Layer 7 "deny, remote
                  IP range" rules, one per address.
  --mode inbound  routed public IPs with NAT Exceptions (No NAT), MX 26.1 or
                  later, where you already use the inbound firewall. Deny rules
                  at the top of the inbound table, 100 addresses per rule. The
                  script never turns the inbound firewall on and never adds or
                  changes an allow rule.

What it does on each run:
  1. Downloads the strongest N attacker IPv4 addresses from vetter.sh.
  2. Reads the network's current Layer 7 rules.
  3. Keeps every rule it did not add itself, drops the Vetter rules from the
     last run, and adds the new Vetter rules.
  4. Shows the change. Nothing is written unless you pass --apply.
  5. With --apply: saves a backup of the current rules, then writes the new table.

In l7 mode it remembers which rules are its own in a state file per network
(~/.vetter-meraki/<network>.json). In inbound mode its rules carry the comment
"Vetter blocklist". Your own rules are never removed in either mode.

Usage:
  export MERAKI_API_KEY=...            # an org admin key; it stays on this machine
  python3 meraki.py --list             # show your organizations and networks
  python3 meraki.py --network N_123    # dry run: show what would change
  python3 meraki.py --network N_123 --apply
  python3 meraki.py --network N_123 --size 1000 --apply
  python3 meraki.py --network N_123 --remove --apply    # take the Vetter rules out
  python3 meraki.py --network N_123 --mode inbound          # dry run, inbound firewall

Start with --size 200 (the default) and go up in steps: Meraki does not
document a maximum number of Layer 7 rules. Run it hourly from cron once it
works for you. Free for use on your own systems: https://vetter.sh/terms.html
"""
import argparse
import ipaddress
import json
import os
import sys
import time
import urllib.error
import urllib.request

API = os.environ.get("MERAKI_API_BASE", "https://api.meraki.com/api/v1")
LIST_URL = os.environ.get("VETTER_LIST_URL", "https://vetter.sh/lists/vetter-all-7d.top{size}.txt")
SIZES = (200, 1000, 2000, 5000, 10000)
STATE_DIR = os.path.expanduser(os.environ.get("VETTER_MERAKI_STATE", "~/.vetter-meraki"))
UA = "vetter-setup/meraki"


def die(msg):
    print("error: " + msg, file=sys.stderr)
    sys.exit(1)


def api(method, path, key, body=None, tries=6):
    """One Dashboard API call. Waits and retries on 429 (rate limit), as Meraki asks."""
    data = json.dumps(body).encode() if body is not None else None
    for attempt in range(tries):
        req = urllib.request.Request(API + path, data=data, method=method, headers={
            "Authorization": "Bearer " + key, "Content-Type": "application/json",
            "Accept": "application/json", "User-Agent": UA})
        try:
            with urllib.request.urlopen(req, timeout=90) as r:
                raw = r.read().decode() or "null"
                return json.loads(raw)
        except urllib.error.HTTPError as e:
            if e.code == 429 and attempt < tries - 1:
                time.sleep(min(60, int(e.headers.get("Retry-After", "2") or 2)))
                continue
            detail = e.read().decode(errors="replace")[:300]
            die(f"Meraki API {method} {path} returned {e.code}: {detail}")
        except urllib.error.URLError as e:
            die(f"cannot reach the Meraki API: {e.reason}")
    die("Meraki API kept answering 429 (rate limited)")


def download(size):
    """The strongest `size` IPv4 addresses, in list order. Refuses a short or odd download."""
    url = LIST_URL.format(size=size)
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            text = r.read().decode("utf-8", "replace")
    except (urllib.error.URLError, OSError) as e:
        die(f"could not download {url}: {e}. Nothing was changed.")
    ips = []
    for line in text.splitlines():
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        try:
            ip = ipaddress.ip_address(line)
        except ValueError:
            die(f"unexpected line in the list: {line[:40]!r}. Nothing was changed.")
        if ip.version != 4:
            continue                                  # Layer 7 IP range rules are used for IPv4 here
        if not ip.is_global:
            die(f"the list contains a non-public address ({ip}). Nothing was changed.")
        ips.append(str(ip))
    if len(ips) < max(50, size // 2):
        die(f"the list is too short ({len(ips)} addresses for size {size}). Nothing was changed.")
    return ips


def state_path(network):
    return os.path.join(STATE_DIR, "".join(c for c in network if c.isalnum() or c in "_-") + ".json")


def load_state(network):
    try:
        with open(state_path(network)) as f:
            return set(json.load(f).get("values", []))
    except (OSError, ValueError):
        return set()


def save_state(network, values):
    os.makedirs(STATE_DIR, mode=0o700, exist_ok=True)
    tmp = state_path(network) + ".tmp"
    with open(tmp, "w") as f:
        json.dump({"network": network, "updated": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                   "values": sorted(values)}, f)
    os.replace(tmp, state_path(network))


def is_ours(rule, ours):
    return rule.get("policy") == "deny" and rule.get("type") == "ipRange" and rule.get("value") in ours


def plan(existing, ours_before, new_ips):
    """Returns (rules to write, rules kept, how many of ours were there before)."""
    kept = [r for r in existing if not is_ours(r, ours_before)]
    kept_values = {r.get("value") for r in kept if r.get("type") == "ipRange"}
    values = [ip + "/32" for ip in new_ips if ip + "/32" not in kept_values and ip not in kept_values]
    rules = kept + [{"policy": "deny", "type": "ipRange", "value": v} for v in values]
    return rules, kept, values, sum(1 for r in existing if is_ours(r, ours_before))


def do_list(key):
    orgs = api("GET", "/organizations", key)
    for o in orgs:
        print(f"organization {o['id']}  {o.get('name', '')}")
        try:
            nets = api("GET", f"/organizations/{o['id']}/networks?perPage=1000", key)
        except SystemExit:
            continue
        for n in nets:
            if "appliance" in n.get("productTypes", []):
                bound = "  (bound to a template)" if n.get("configTemplateId") else ""
                print(f"    network {n['id']}  {n.get('name', '')}{bound}")


def sync(network, key, size, apply, remove):
    path = f"/networks/{network}/appliance/firewall/l7FirewallRules"
    existing = (api("GET", path, key) or {}).get("rules", [])
    ours_before = load_state(network)
    new_ips = [] if remove else download(size)
    rules, kept, values, had = plan(existing, ours_before, new_ips)
    before = {r["value"] for r in existing if is_ours(r, ours_before)}
    added, dropped = len(set(values) - before), len(before - set(values))
    print(f"network {network}: {len(existing)} Layer 7 rules now ({had} from Vetter, {len(kept)} your own)")
    print(f"  after this run: {len(rules)} rules ({len(values)} from Vetter, {len(kept)} your own); "
          f"{added} added, {dropped} removed")
    if not apply:
        print("  dry run: nothing was changed. Add --apply to write it.")
        return
    if added == 0 and dropped == 0:
        print("  already up to date.")
        return
    os.makedirs(STATE_DIR, mode=0o700, exist_ok=True)
    backup = os.path.join(STATE_DIR, f"{os.path.basename(state_path(network))[:-5]}-backup-{time.strftime('%Y%m%dT%H%M%SZ', time.gmtime())}.json")
    with open(backup, "w") as f:
        json.dump({"rules": existing}, f)
    stem = os.path.basename(state_path(network))[:-5] + "-backup-"
    old_backups = sorted(n for n in os.listdir(STATE_DIR) if n.startswith(stem))
    for n in old_backups[:-20]:                       # keep the last 20 backups per network
        os.remove(os.path.join(STATE_DIR, n))
    api("PUT", path, key, {"rules": rules})
    save_state(network, values)
    check = (api("GET", path, key) or {}).get("rules", [])
    got = {r.get("value") for r in check if r.get("type") == "ipRange"}
    missing = [v for v in values if v not in got]
    print(f"  written. Backup of the previous rules: {backup}")
    if missing:
        print(f"  warning: {len(missing)} of {len(values)} Vetter rules are not in the table Meraki returned. "
              f"Try a smaller --size.", file=sys.stderr)
        sys.exit(2)
    print(f"  confirmed: Meraki now holds all {len(values)} Vetter rules.")


MARK = "Vetter blocklist"
PER_RULE = 100


def sync_inbound(network, key, size, apply, remove):
    """Inbound firewall (NAT Exceptions / No NAT): deny rules at the top, found again by their comment."""
    path = f"/networks/{network}/appliance/firewall/inboundFirewallRules"
    existing = (api("GET", path, key) or {}).get("rules", [])
    if existing and str(existing[-1].get("comment", "")).strip().lower() == "default rule":
        existing = existing[:-1]                      # Meraki adds the default rule itself; it is not sent back
    ours = [r for r in existing if str(r.get("comment", "")).startswith(MARK)]
    kept = [r for r in existing if not str(r.get("comment", "")).startswith(MARK)]
    if not kept and not ours and not remove:
        print(f"network {network}: you have no existing rules in the inbound firewall. This mode is only for "
              f"networks that already use the inbound firewall (NAT Exceptions). Use --mode l7 otherwise.")
    new_ips = [] if remove else download(size)
    chunks = [new_ips[i:i + PER_RULE] for i in range(0, len(new_ips), PER_RULE)]
    rules = [{"comment": f"{MARK} {i + 1}/{len(chunks)} (managed by meraki.py)", "policy": "deny", "protocol": "any",
              "srcPort": "Any", "srcCidr": ",".join(c), "destPort": "Any", "destCidr": "Any", "syslogEnabled": False}
             for i, c in enumerate(chunks)]
    def addrs(rs):
        return {a.strip().split("/")[0] for r in rs for a in str(r.get("srcCidr", "")).split(",") if a.strip()}
    before, after = addrs(ours), set(new_ips)
    print(f"network {network}: {len(existing)} inbound rules now ({len(ours)} from Vetter holding {len(before)} addresses, {len(kept)} your own)")
    print(f"  after this run: {len(rules) + len(kept)} rules ({len(rules)} from Vetter holding {len(after)} addresses, "
          f"{len(kept)} your own); {len(after - before)} addresses added, {len(before - after)} removed")
    if not apply:
        print("  dry run: nothing was changed. Add --apply to write it.")
        return
    if before == after:
        print("  already up to date.")
        return
    os.makedirs(STATE_DIR, mode=0o700, exist_ok=True)
    stem = "".join(c for c in network if c.isalnum() or c in "_-") + "-inbound-backup-"
    backup = os.path.join(STATE_DIR, stem + time.strftime("%Y%m%dT%H%M%SZ", time.gmtime()) + ".json")
    with open(backup, "w") as f:
        json.dump({"rules": existing}, f)
    for n in sorted(x for x in os.listdir(STATE_DIR) if x.startswith(stem))[:-20]:
        os.remove(os.path.join(STATE_DIR, n))
    api("PUT", path, key, {"rules": rules + kept})    # Vetter deny rules first, then your rules in their order
    check = (api("GET", path, key) or {}).get("rules", [])
    got = addrs([r for r in check if str(r.get("comment", "")).startswith(MARK)])
    mine = [r for r in check if not str(r.get("comment", "")).startswith(MARK)
            and str(r.get("comment", "")).strip().lower() != "default rule"]
    print(f"  written. Backup of the previous rules: {backup}")
    if got != after or len(mine) != len(kept):
        print(f"  warning: Meraki returned {len(got)} of {len(after)} Vetter addresses and {len(mine)} of "
              f"{len(kept)} of your own rules. Check the dashboard; restore from the backup if needed.", file=sys.stderr)
        sys.exit(2)
    print(f"  confirmed: Meraki now holds {len(got)} Vetter addresses in {len(rules)} rules, and all {len(kept)} of your rules.")


def main():
    ap = argparse.ArgumentParser(description="Sync the Vetter IP list into Meraki MX firewall rules (alpha).")
    ap.add_argument("--list", action="store_true", help="show organizations and MX networks this key can reach")
    ap.add_argument("--network", action="append", default=[], help="network ID (repeat for several)")
    ap.add_argument("--mode", choices=("l7", "inbound"), default="l7",
                    help="l7: port forwarding or 1:1 NAT (default). inbound: NAT Exceptions with the inbound firewall")
    ap.add_argument("--size", type=int, default=200, choices=SIZES, help="how many addresses, strongest first (default 200)")
    ap.add_argument("--apply", action="store_true", help="write the change (without it, only a dry run)")
    ap.add_argument("--remove", action="store_true", help="remove the Vetter rules from the network")
    a = ap.parse_args()
    key = os.environ.get("MERAKI_API_KEY", "").strip()
    if not key:
        die("set MERAKI_API_KEY in the environment first")
    if a.list:
        return do_list(key)
    if not a.network:
        die("give at least one --network ID (see --list)")
    for n in a.network:
        (sync_inbound if a.mode == "inbound" else sync)(n, key, a.size, a.apply, a.remove)


if __name__ == "__main__":
    main()
