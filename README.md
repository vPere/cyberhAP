# hAP lite Portable Security Lab

MikroTik hAP lite (RB941-2nD, RouterOS v7, 2.4 GHz) as a multi-mode lab box.
Each mode is a **profile**. `./hap deploy <profile>` resets the router and applies it in about 2 minutes.

```
hAP/
├── hap                      ← the only command you need
├── common/                  ← layers shared by every profile (users, MGMT, firewall head/tail, hardening, telemetry)
├── profiles/
│   ├── lab/                 research: attacker vs targets, routed and logged
│   ├── travel/              WireGuard to home, kill switch, captive-portal helper
│   ├── sensor/              passive: rogue-AP watch, 802.11 sniffer, inline wired tap
│   ├── demo/                classroom attack demos (cafe Wi-Fi, fictional AcmeCorp), vulnerable ⇄ hardened
│   └── ctf/                 classroom CTF: student Wi-Fi, router-hosted flags, rate limits
├── tools/render.py          template renderer (variables, #@if blocks, WireGuard parser)
├── config/
│   ├── secrets.env.example  → copy to secrets.env (gitignored)
│   ├── wireguard/home.conf  ← your WireGuard client config (gitignored)
│   └── keys/                deploy SSH key (gitignored, created by bootstrap)
├── docs/PLAN.md, docs/TEACHING.md
├── build/                   rendered scripts (contain secrets, gitignored)
└── backups/                 automatic /export before every deploy (gitignored)
```

## Port map

**ether2 is the management port in every profile** (10.99.0.1, DHCP). Your laptop always lives there and gets **10.99.0.10** via a static lease, so it can also act as the log/flow/packet collector.

| Profile | ether1 | ether2 | ether3 | ether4 | Wi-Fi (wlan1) |
|---|---|---|---|---|---|
| **lab** | WAN | MGMT | LAB targets 10.10.10/24 | ATK attacker 10.20.20/24 | `LAB-hAP` WPA2 → LAB |
| **travel** | WAN (cable/tether) | LAN | LAN | LAN | `cyberhAP` AP → LAN; optionally also joins hotel Wi-Fi (`$hotel`) |
| **sensor** | WAN (optional) | MGMT | TAP side A | TAP side B | passive scanner/sniffer, never associates |
| **demo** | WAN | MGMT | AcmeCorp SRV 10.10.10/24 + USR VLAN 20 (10.20.20/24) | CAFE attacker 10.50.50/24 | `Cafe-Demo-OPEN` + `Demo-WeakPSK` → CAFE |
| **ctf** | WAN | MGMT (teacher) | challenge VMs 10.10.10/24 | wired students 10.30.30/24 | `CTF-Students` → STU (isolated) |

## Quick start

```bash
# 1. secrets
cp config/secrets.env.example config/secrets.env && chmod 600 config/secrets.env
$EDITOR config/secrets.env                 # ADMIN_PASS, PSKs, flags
cp ~/somewhere/hap-peer.conf config/wireguard/home.conf   # travel only

# 2. one time: laptop on ether2 of the factory-default router, then
./hap bootstrap                            # 192.168.88.1 / admin (asks password twice)

# 3. any time
./hap list
./hap check lab                            # syntax dry-run on the router, changes nothing
./hap deploy lab                           # or travel / sensor / demo / ctf (runs check first)
./hap status
./hap run demo-hardened                    # toggles listed by `status`
```

`deploy` does the following:
1. Renders the profile.
2. Backs up the current config.
3. Uploads the profile and your deploy key.
4. Runs a **pre-flight dry-run** (`/import … verbose=yes dry-run`). On any syntax error it stops, and the router is left untouched.
5. Runs `/system reset-configuration no-defaults=yes keep-users=yes run-after-reset=…`.
6. Waits for the router to come back on 10.99.0.1.
7. Checks for the "applied OK" marker and shows any errors.

**Lockout safety:**
- `keep-users=yes` and the "admin user first" layer (`common/05-users.rsc`) mean your deploy account always exists.
- MGMT is configured before anything risky, and fragile commands are wrapped in `:do {} on-error={}`.
- If IPv4 is gone, `hap` finds the router by **IPv6 link-local** on your wired NIC automatically.
- Laptop tip: give the lab cable a NetworkManager profile that keeps the link up and holds the link-local address when DHCP fails:
  `nmcli connection add type ethernet ifname eth0 con-name hap-mgmt ipv4.method auto ipv4.may-fail yes ipv4.dhcp-timeout infinity ipv6.method link-local connection.autoconnect-priority 10`
- Worst case, Winbox → Neighbors → connect by MAC on ether2, or reset-button and `./hap bootstrap` again.

## Customizing

Variables are merged in this order, later winning: `common/defaults.env` < `profiles/<p>/profile.env` < `config/secrets.env` < environment.
```bash
HOTEL_SSID="Hotel Guest" HOTEL_PSK="..." ./hap deploy travel   # preseed a hotel Wi-Fi
TX_POWER=11 ./hap deploy lab
```
Template syntax (see `tools/render.py`): `@@VAR@@`, `#@if VAR` / `#@if VAR==x` / `#@else` / `#@endif`.
Files from `common/` and the profile directory are merged **by filename**. A profile can inject rules before the firewall head with `15-*.rsc` (sensor does this) or after the tail with `85-*.rsc`.

**New profile:** `mkdir profiles/foo`, add `profile.env` (with `DESCRIPTION=`) and `30-foo.rsc`, then run `./hap build foo`.

## Collector (on the laptop, 10.99.0.10)

| Feed | Port | Kali side |
|---|---|---|
| syslog | udp/514 | `rsyslog` UDP input, Wazuh, Graylog |
| NetFlow v9 | udp/2055 | `nfcapd -p 2055 -w ~/flows`, `ntopng -i udp://:2055` (nProbe) |
| TZSP packets | udp/37008 | `wireshark -k -i <if> -f "udp port 37008"` after `./hap run sniff-start` |

## Status

Validated on a hAP lite r3 (smips) running RouterOS **7.25.2**, 2026-11-26:

| Profile | Status |
|---|---|
| lab | deployed and verified (Wi-Fi AP, firewall, services, telemetry, laptop gets 10.99.0.10) |
| demo | deployed; `demo-hardened` / `demo-vulnerable` presets tested |
| ctf | deployed; DHCP option, SNMP, queue and DNS challenges verified (`dig TXT flag.ctf.lab`) |
| sensor | deployed; `sensor-scan` tested (scan + rogue matching). Live 802.11 sniffer not tested yet |
| travel | deployed and verified: tunnel, Pi-hole DNS via tunnel, kill switch, hotel-mode fallback (real hotel join and MikroTik app not tested yet) |

RouterOS 7.25 changes handled: `/ip service available-from=`, `/ip cloud ddns-enabled=yes|auto`,
`/system logging action remote-log-format=syslog`, bridge `arp-inspection` (used in demo L2 guard), SSIDs max 32 chars.
