#!/usr/bin/env python3
"""Render a hAP profile into a single RouterOS .rsc script.

Sources (sorted together by filename, so profiles can interleave with common/):
    common/*.rsc  +  profiles/<name>/*.rsc

Variables (later overrides earlier):
    common/defaults.env < profiles/<name>/profile.env < config/secrets.env < process env

Template syntax:
    @@VAR@@             value, escaped for use INSIDE a RouterOS "double-quoted" string
    @@!GEN_VAR@@        raw generated snippet (only GEN_* variables)
    #@if VAR            line block kept if VAR is non-empty and not "no"
    #@if VAR==value     / #@if VAR!=value
    #@else / #@endif    (nestable)
"""
import argparse
import datetime
import ipaddress
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOKEN = re.compile(r"@@(!?)([A-Z0-9_]+)@@")


def die(msg):
    print(f"render: ERROR: {msg}", file=sys.stderr)
    sys.exit(1)


def load_env(path, env, required=False):
    if not path.exists():
        if required:
            die(f"missing {path.relative_to(ROOT)} (copy config/secrets.env.example)")
        return
    for n, line in enumerate(path.read_text().splitlines(), 1):
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        if "=" not in line:
            die(f"{path}:{n}: expected KEY=VALUE")
        k, v = line.split("=", 1)
        k, v = k.strip(), v.strip()
        if len(v) >= 2 and v[0] == v[-1] and v[0] in "'\"":
            v = v[1:-1]
        env[k] = v


def ros_escape(value):
    return value.replace("\\", "\\\\").replace('"', '\\"').replace("$", "\\$")


# ---------------------------------------------------------------- WireGuard
def parse_wg(path, env):
    if not path.exists():
        die(f"WireGuard config not found: {path} (set WG_CONF or drop it in config/wireguard/)")
    section, data = None, {"interface": {}, "peer": {}}
    for line in path.read_text().splitlines():
        line = line.split("#", 1)[0].strip()
        if not line:
            continue
        if line.startswith("["):
            section = line.strip("[]").strip().lower()
            if section == "peer" and data["peer"]:
                print("render: WARNING: only the first [Peer] is used", file=sys.stderr)
                section = "ignored"
            continue
        if "=" in line and section in data:
            k, v = line.split("=", 1)
            data[section][k.strip().lower()] = v.strip()
    i, p = data["interface"], data["peer"]
    for need, src in (("privatekey", i), ("address", i), ("publickey", p), ("endpoint", p)):
        if need not in src:
            die(f"WireGuard config lacks '{need}'")

    v4 = []
    for a in i["address"].split(","):
        a = a.strip()
        try:
            iface = ipaddress.ip_interface(a)
        except ValueError:
            die(f"bad WireGuard Address '{a}'")
        if iface.version == 4:
            v4.append(a if "/" in a else a + "/32")
    if not v4:
        die("WireGuard config has no IPv4 Address (IPv6-only not supported by this profile)")

    ep = p["endpoint"]
    m = re.match(r"^\[(.+)\]:(\d+)$", ep) or re.match(r"^(.+):(\d+)$", ep)
    if not m:
        die(f"bad Endpoint '{ep}'")

    allowed = []
    for a in p.get("allowedips", "0.0.0.0/0").split(","):
        a = a.strip()
        if a and ipaddress.ip_network(a, strict=False).version == 4:
            allowed.append(str(ipaddress.ip_network(a, strict=False)))
    full = "0.0.0.0/0" in allowed

    dns = ""
    for d in i.get("dns", "").split(","):
        d = d.strip()
        try:
            if ipaddress.ip_address(d).version == 4:
                dns = d
                break
        except ValueError:
            continue

    env.update({
        "WG_PRIVATE_KEY": i["privatekey"],
        "WG_ADDRESS": v4[0],
        "WG_MTU": i.get("mtu", "1420"),
        "WG_DNS": dns,
        "WG_PEER_PUBLIC_KEY": p["publickey"],
        "WG_PSK": p.get("presharedkey", ""),
        "WG_ENDPOINT_HOST": m.group(1),
        "WG_ENDPOINT_PORT": m.group(2),
        "WG_ALLOWED": ",".join(allowed) if allowed else "0.0.0.0/0",
        "WG_KEEPALIVE": (p.get("persistentkeepalive", "25") or "25") + "s",
        "WG_FULL_TUNNEL": "yes" if full else "no",
        "GEN_WG_SPLIT_ROUTES": "\n".join(
            f'/ip route add dst-address={a} gateway=wg-home comment="wg split route"'
            for a in allowed if a != "0.0.0.0/0"),
    })


# ---------------------------------------------------------------- template
def cond_true(expr, env):
    expr = expr.strip()
    for op in ("==", "!="):
        if op in expr:
            k, v = (s.strip() for s in expr.split(op, 1))
            if k not in env:
                die(f"#@if references undefined variable {k}")
            return (env[k] == v) if op == "==" else (env[k] != v)
    if expr not in env:
        die(f"#@if references undefined variable {expr}")
    return env[expr] not in ("", "no")


def render_file(path, env, used):
    out, stack = [], []          # stack of (parent_active, this_branch_active)
    active = True
    for n, line in enumerate(path.read_text().splitlines(), 1):
        s = line.strip()
        if s.startswith("#@if "):
            stack.append((active, None))
            res = active and cond_true(s[5:], env)
            stack[-1] = (active, res)
            active = res
            continue
        if s == "#@else":
            if not stack:
                die(f"{path}:{n}: #@else without #@if")
            parent, res = stack[-1]
            active = parent and not res
            continue
        if s == "#@endif":
            if not stack:
                die(f"{path}:{n}: #@endif without #@if")
            active = stack.pop()[0]
            continue
        if not active:
            continue

        def sub(m):
            raw, key = m.group(1) == "!", m.group(2)
            if key not in env:
                die(f"{path.relative_to(ROOT)}:{n}: undefined variable {key}")
            if raw and not key.startswith("GEN_"):
                die(f"{path}:{n}: raw substitution only allowed for GEN_* variables")
            used.add(key)
            return env[key] if raw else ros_escape(env[key])

        out.append(TOKEN.sub(sub, line))
    if stack:
        die(f"{path}: unterminated #@if")
    return out


def validate(env, used):
    for k in used:
        v = env[k]
        if k.endswith("_PSK") and k != "WG_PSK" and v and not (8 <= len(v) <= 63):
            die(f"{k} must be 8..63 characters for WPA2")
        if k in ("ADMIN_PASS",) and not v:
            die(f"{k} must be set in config/secrets.env")
        if k.startswith("CTF_FLAG") and "CHANGE-ME" in v:
            print(f"render: WARNING: {k} still contains CHANGE-ME", file=sys.stderr)
        if "CHANGE-ME" in v and not k.startswith("CTF_FLAG"):
            die(f"{k} still contains CHANGE-ME")
    if env.get("ADMIN_USER") == "admin":
        die("ADMIN_USER must not be 'admin' (the built-in admin gets disabled)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("profile")
    ap.add_argument("-o", "--output")
    ap.add_argument("--secrets", default=str(ROOT / "config" / "secrets.env"))
    a = ap.parse_args()

    pdir = ROOT / "profiles" / a.profile
    if not pdir.is_dir():
        die(f"unknown profile '{a.profile}' (see profiles/)")

    env = {}
    load_env(ROOT / "common" / "defaults.env", env, required=True)
    load_env(pdir / "profile.env", env)
    load_env(Path(a.secrets), env, required=True)
    for k in list(env):
        if k in os.environ:
            env[k] = os.environ[k]

    env["PROFILE"] = a.profile
    env["BUILD_ID"] = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
    for k in ("SENSOR_KNOWN_BSSIDS", "COLLECTOR_MAC"):
        if k in env:
            env[k] = env[k].upper()
    if env.get("COLLECTOR_MAC") == "AUTO":
        env["COLLECTOR_MAC"] = ""          # hap fills this in; empty = no static lease

    if env.get("NEEDS_WG") == "yes":
        wg = Path(env.get("WG_CONF", "config/wireguard/home.conf"))
        parse_wg(wg if wg.is_absolute() else ROOT / wg, env)
        if env.get("TRAVEL_ENDPOINT"):
            ep = env["TRAVEL_ENDPOINT"]
            host, _, port = ep.rpartition(":") if ep.count(":") == 1 else (ep, "", "")
            env["WG_ENDPOINT_HOST"] = host or ep
            if port:
                env["WG_ENDPOINT_PORT"] = port   # e.g. 192.168.1.252:51820 for testing from home
        if env.get("TRAVEL_DNS"):
            env["WG_DNS"] = env["TRAVEL_DNS"]   # override the conf's DNS= (e.g. home Pi-hole)

    files = sorted(list((ROOT / "common").glob("*.rsc")) + list(pdir.glob("*.rsc")),
                   key=lambda p: p.name)
    used, body = set(), []
    for f in files:
        body.append(f"# ---- {f.relative_to(ROOT)} ----")
        body.extend(render_file(f, env, used))
    validate(env, used)

    header = [
        f"# hAP profile '{a.profile}' build {env['BUILD_ID']}  (generated by tools/render.py)",
        "# CONTAINS SECRETS - do not share. Applied via reset-configuration run-after-reset.",
    ]
    text = "\n".join(header + body) + "\n"
    if a.output:
        out = Path(a.output)
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(text)
        out.chmod(0o600)
        print(f"render: wrote {out} ({len(text)} bytes, {len(files)} parts)", file=sys.stderr)
    else:
        sys.stdout.write(text)


if __name__ == "__main__":
    main()
