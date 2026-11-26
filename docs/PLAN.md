# hAP lite Portable Security Lab: Plan

## 1. Know the box (and its limits)

| Spec | hAP lite (RB941-2nD) | What it means for the lab |
|---|---|---|
| CPU | QCA9533 MIPSBE, 650 MHz, 1 core | Software firewall, sniffing and flow export all use the CPU. Expect tens of Mbps when inspecting, not line rate. |
| RAM / Flash | 32 MB / 16 MB | No containers (MIPSBE isn't supported), only small DNS adlists, few files stored locally. **Send logs and captures off the box.** |
| Ethernet | 4 × 10/100 | Enough for a lab. Hardware switch chip supports port mirroring. |
| Wi-Fi | 2.4 GHz 802.11b/g/n 2×2, legacy `wireless` driver | AP, station, scan, snooper, frequency monitor, 802.11 sniffer to Wireshark. |
| Power | micro-USB 5 V | **Runs from a power bank.** This is what makes it portable. |
| License | Level 4 | WireGuard, hotspot, firewall: all included. |

**What it's good at:** a small, cheap, powered-from-USB "network in a bag". It splits your lab into segments, forces attacker traffic through a firewall you control, and sends logs, flows and packets to your Kali laptop.
**What it's not:** an IDS, a monitor-mode injection platform, or a 5 GHz/WPA3 test bed. Do the heavy analysis on the laptop.

## 2. Architecture

```
            [Venue / home network or phone tether]
                          │
                       ether1  WAN (DHCP client + NAT)
                   ┌──────┴──────────────────┐
  Kali collector ──┤ether2  MGMT 10.99.0.0/24│  (syslog, NetFlow, TZSP, Winbox/SSH)
                   │                         │
  Target VMs/IoT ──┤ether3 ┐                 │
  Wi-Fi clients ~~~┤wlan1  ┘ LAB 10.10.10/24 │  ← "victims", internet OFF by default
                   │                         │
  Attacker box ────┤ether4  ATK 10.20.20/24  │  ← all ATK→LAB traffic is routed + logged
                   └─────────────────────────┘
```

Design principles:
- **Out-of-band management.** You can only administer the router from ether2.
- **The attacker and the targets are on different subnets**, so every attack has to cross the router's firewall, sniffer and flow exporter. That's your telemetry source.
- **The lab is air-gapped by default.** One firewall rule toggles LAB→Internet.
- **No fasttrack.** Every packet stays visible.
- **Low Wi-Fi TX power (5 dBm)** keeps the RF footprint small.

Config: `profiles/lab/` (deploy with `./hap deploy lab`; all profiles: `README.md`).

## 3. Phased setup

### Phase 0: Preparation (≈1 h)
1. Inventory: `/system resource print`, `/system routerboard print`, `/system package print`.
2. Upgrade to **RouterOS v7 stable**, then `/system routerboard upgrade` and reboot (firmware).
   On a 16 MB device, if the upgrade won't fit, use **Netinstall** from Kali (`netinstall-cli`).
   Make sure the `wireless` package is installed.
3. Learn the recovery procedure *before* you need it: hold the reset button at power-on (reset or Netinstall mode).
4. `/system reset-configuration no-defaults=yes skip-backup=yes`

### Phase 1: Baseline config (≈15 min)
1. `cp config/secrets.env.example config/secrets.env` and fill it in (set `COUNTRY` if you're not in Spain).
2. Connect the laptop to ether2 and run `./hap bootstrap` (once), then `./hap deploy lab`.
3. The laptop on ether2 automatically gets 10.99.0.10 (static lease). The deploy creates `labadmin` and disables `admin`.
4. Every deploy saves an `/export` to `backups/`. `./hap backup golden` saves one whenever you like.

### Phase 2: Collector stack on Kali (≈1 h)
| Feed | Router side | Kali side |
|---|---|---|
| Syslog | `/system logging` → udp/514 | `rsyslog` with a UDP input, or Wazuh / Graylog |
| NetFlow v9 | `/ip traffic-flow` → udp/2055 | `nfcapd -p 2055 -w ~/flows` + `nfdump`, or `ntopng` |
| Packets | `/tool sniffer start` → TZSP udp/37008 | `wireshark -k -i eth0 -f "udp port 37008"` (TZSP is decoded automatically). For Zeek/Suricata, decapsulate with `tzsp2pcap`. |
| 802.11 frames | `/interface wireless sniffer` (sensor mode) | Wireshark (TZSP) |

### Phase 3: Experiments (see §4)

### Phase 4: Make it a kit
- A pouch with the hAP, a 10,000 mAh power bank, 3 short cables (color-coded per port), a USB-Ethernet adapter, and a small USB monitor-mode Wi-Fi card for the laptop.
- Label the ports on the case (WAN / MGMT / LAB / ATK).
- Everything lives in this repo: `./hap deploy <profile>` switches modes in about 2 minutes, and `backups/` keeps an export from before every deploy.

## 4. Experiments and uses

Each experiment follows the same loop: **attack from ATK → observe on the router → detect on Kali → mitigate on the router → re-attack and verify.**

### A. Network defense and monitoring
1. **Port-scan detection.** Run `nmap -sS/-sT/-sU/-T0..5` from ATK against LAB. Watch the `scanners` address list fill up (`psd` rule). Which timings evade `psd=21,3s,3,1`? Tune it.
2. **Firewall log → SIEM pipeline.** Ship the `ATK>LAB`, `FWD-DROP` and `IN-DROP` logs to Wazuh/Graylog. Write alerts: new host, scan, connection to a forbidden port.
3. **NetFlow threat hunting.** Generate traffic (scans, beaconing every N seconds, data exfil over DNS/HTTP) and find it in `nfdump` alone, without payloads. Good practice for "metadata-only" detection.
4. **Remote packet capture.** Stream TZSP into Wireshark or Zeek and compare what flow data shows with what the full packets show.
5. **DNS sinkhole and logging.** Add `/ip dns static` entries for "malicious" lab domains, or a small `/ip dns adlist` (v7.15+, keep it small for 32 MB RAM). Log the queries (`/system logging add topics=dns`), then simulate malware DNS lookups.
6. **Honeypot redirection.** `dst-nat` unused LAB ports, or a whole "dark" IP, to a Cowrie/OpenCanary instance on the laptop. Watch the attacker hit it.
7. **Auto-blocking.** Turn detections into a dynamic drop list (`address-list` + timeout). Measure false positives.
8. **Threat-intel blocklist.** A scheduled script fetches a *small* IP list into an address-list. Mind flash wear and RAM.

### B. Layer-2 attacks in your own LAN (and the defenses)
9. **Rogue DHCP.** Start a rogue DHCP server on a LAB host. Detect it with `/ip dhcp-server alert` and block it with bridge `dhcp-snooping=yes` plus trusted ports.
10. **ARP spoofing / MITM.** Run `arpspoof`/`bettercap` between two LAB hosts. Mitigate with `arp=reply-only` on `br-lab` and `add-arp-for-leases=yes` on the DHCP server. Log `/ip arp` changes with a script.
11. **DHCP starvation** (`yersinia`, `dhcpig`). Mitigate with short lease time, pool size and snooping.
12. **MAC flooding and STP manipulation** against the bridge. Observe how RouterOS behaves, then try bridge `horizon` and BPDU guard (`bpdu-guard=yes` on edge ports).
13. **Wireless client isolation.** With `default-forwarding=no`, confirm that two Wi-Fi clients can't reach each other.

### C. Wi-Fi security (2.4 GHz, your own AP only)
14. **WPA2-PSK handshake / PMKID capture** against `LAB-hAP` with your laptop's monitor-mode adapter (`hcxdumptool`, `aircrack-ng`). Crack a deliberately weak passphrase with `hashcat`. This shows concretely why passphrase length matters.
15. **802.11w (PMF) on vs. off.** Compare `management-protection=disabled/allowed/required` and test client compatibility. Do deauth tests only if they're legal where you are, at minimum TX power, and ideally in a shielded box or an isolated location (see §5).
16. **Rogue AP / evil-twin detection (defense project).** Put the hAP in *sensor mode* (wlan1 not serving clients). A scheduled script runs `/interface wireless scan` and alerts via syslog when a BSSID it doesn't know advertises your SSID. Test it by spinning up a twin on your laptop (`hostapd`).
17. **RF survey and spectrum.** Use `/interface wireless frequency-monitor`, `scan` and `snooper` to map channel usage, hidden SSIDs and noisy channels at a venue (passive only).
18. **802.11 frame sniffing.** `/interface wireless sniffer` streams to Wireshark, so you can study beacons, probe requests (device privacy and MAC randomization) and association flows.
19. **Captive portal security.** Enable `/ip hotspot` on LAB and test bypass techniques (MAC cloning, DNS tunneling with `iodine`), then harden against them. Also useful for phishing-awareness demos with *consenting* participants.
20. **WPS / legacy settings.** Show why `wps-mode=disabled`, no TKIP and no WEP matter.

### D. RouterOS itself as a research target
21. **Hardening audit.** Run `nmap -sV -p-` and `mndp`/`mac-telnet` discovery from LAB and ATK, then compare with MGMT. Is anything exposed that shouldn't be?
22. **Config review.** Write a small script on Kali that parses `/export` output and checks it against a hardening baseline (services, users, neighbor discovery, firewall default-drop).
23. **Historical CVE study.** Netinstall an old, vulnerable RouterOS version (for example the Winbox CVE-2018-14847 era). Do this **only on an air-gapped LAB segment**, study the exploit and its detection signatures, then re-flash the current version.
24. **Backup security.** Compare unencrypted and encrypted `.backup` files, and what an attacker can extract from `/export show-sensitive`.

### E. Practical portable uses
25. **Travel firewall / VPN.** Put wlan1 in `station` mode toward hotel Wi-Fi (or ether1 to a cable) and add a **WireGuard** tunnel home. Your laptop stays behind your own firewall on untrusted networks.
26. **CTF / workshop network.** An instant isolated LAN with DHCP/DNS for teaching sessions.
27. **IoT device analysis.** Put a smart plug or camera on LAB with internet ON, then use NetFlow and the sniffer to see where it phones home. Block it and see what breaks.
28. **Authorized assessment uplink.** During engagements *with written scope*, it gives you a segmented, logged network for your own tools.

## 5. Rules of engagement
- Only test networks and devices you own, or ones you have written permission for.
- Jamming and deauthenticating third-party networks is illegal in the EU/Spain (radio interference). Keep active Wi-Fi attacks to your own AP, at low power, away from others.
- Keep `country=` correct. Don't exceed legal TX power.
- Keep the LAB air-gapped when running vulnerable images or malware samples.

## 6. Suggested order
Week 1: Phases 0–2, then experiments 1, 2 and 4. Week 2: 9–13 (L2). Week 3: 14–18 (Wi-Fi). Week 4: 21–23, then build the travel profile (25).
