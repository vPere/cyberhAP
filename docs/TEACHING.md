# hAP lite in the Classroom: CTFs and Live Attack Demos

Companion to `PLAN.md`. Profiles: `profiles/ctf/` (CTF) and `profiles/demo/` (live demos), deployed with `./hap deploy ctf|demo`.

## 1. Classroom architecture

```
   Projector  ◄── teacher laptop (Kali) ── ether2 MGMT   ← ntopng / Wireshark / Wazuh "blue screen"
                     │  VMs bridged via USB-NIC
                     └──────────────── ether3 LAB        ← targets: CTFd, Metasploitable, DVWA,
                                                            flag servers, fictional "company" apps
   Demo attacker VM / Pi ────────────── ether4 ATK        ← you, live on the projector
   Students' laptops ~~~ "CTF-Students" Wi-Fi  STU       ← isolated from each other, no internet,
                                                            only reach LAB
```

**Run the heavy services on the laptop and keep the router as plumbing.** Put the challenge VMs and Docker containers (CTFd at `ctf.lab`) on the teacher laptop. The hAP does DHCP, DNS, segmentation, rate limits, logging, and a few challenges hosted on the router itself.

**Capacity limits:** it's 2.4 GHz only, with a 650 MHz CPU and 32 MB RAM.
- Plan for about 20 to 25 students on Wi-Fi.
- Ask students to scan politely (`nmap -T3`, no `-p- --min-rate 10000` from 20 laptops at once). the ctf profile already limits each student to about 3 Mbps.
- For bigger groups, add a cheap unmanaged switch on ether3 or ether4 for wired seats, or have students attack in teams of 2 or 3.

## 2. Challenges hosted on the router itself (in `profiles/ctf/`)

| # | Challenge | Skill taught | Where the flag is | Typical solve |
|---|---|---|---|---|
| R1 | *"The network told you already"* | DHCP internals | DHCP option 224 | Wireshark on DHCP, or `nmap --script broadcast-dhcp-discover` |
| R2 | *"TXT me"* | DNS record types | TXT record `flag.ctf.lab` | `dig TXT flag.ctf.lab @10.30.30.1` |
| R3 | *"Forgotten server"* | DNS brute-force / recon | `backup-old.ctf.lab` → a VM serving the flag | `gobuster dns`, `dnsrecon -D wordlist` |
| R4 | *"Public knowledge"* | SNMP default communities | SNMP `sysContact` | `snmpwalk -v2c -c public 10.30.30.1` |
| R5 | *"Knock knock"* | Port knocking / firewall logic | tcp/8080 on 10.10.10.50 opens after knocking 31337 → 1337 → 4242 | Hint is hidden in R4 or a web page. `knock` or `nmap -Pn -p` in order. |

More router-native ideas you can add:
- **SSID steganography:** a second virtual AP with a base64 or ROT13 hint as its SSID. SSIDs are limited to 32 characters, so put a hint there, not the whole flag.
- **Hidden SSID:** a hidden network whose name students must recover from probe responses when *your* device connects.
- **Captive portal:** `/ip hotspot` on a separate SSID. The flag is behind the login, and the solution is a bypass (MAC cloning of an "authorized" device you put there, or DNS tunneling with `iodine` if you allow it).
- **Weak WPA2:** a separate SSID with a wordlist-crackable PSK. Students get a **pre-captured handshake `.pcap`** (see §6). Cracking it gives the PSK, and joining that network reveals the flag server.
- **Banner and identity:** the flag goes in `/system identity`, which is visible via MNDP (`mndp`, Winbox neighbors) on a dedicated "recon" port.
- **Syslog leak:** a VM "accidentally" sends its logs to a host students can reach. The logs contain a token.

## 3. Challenges hosted on the laptop that use the lab network

- **Forensics from your own demos:** record every live demo with the TZSP sniffer and NetFlow. The capture becomes next week's challenge: *"What did the attacker steal? Which host was patient zero? What was the C2 interval?"* Every demo produces new material.
- **NetFlow-only hunt:** give students `nfdump` files without payloads and ask them to find the beaconing host, the scan, and the exfiltration.
- **Firewall log puzzle:** give students an export of RouterOS firewall logs and ask them to reconstruct the attack timeline.
- **Config review challenge:** give students a deliberately misconfigured `/export`, with things like Winbox open to WAN, an empty admin password, or a missing default-drop. Find the 5 mistakes.
- **Pivoting:** a LAB VM with two NICs (LAB and a hidden 10.40.40.0/24 network). Students compromise it and pivot with `chisel`, `ligolo-ng` or SSH `-D` to reach the hidden flag.
- **King of the Hill:** one VM; teams keep their name in `/var/www/king.txt`, and a scoring script polls it.
- **Red vs Blue:** half the class attacks the LAB VMs. The other half only sees the projector dashboards and syslog, and must write the incident report. Then swap.

## 4. Live attack demos ("show the consequence")

Each demo follows five beats: **Setup → Attack (projector) → Consequence (the "oh no" moment) → Detection (blue screen) → Defense, then re-attack and watch it fail.**
All victims are your own VMs or devices. Use *fictional* brands only (e.g. "Banc de l'Aula", "AcmeCorp intranet").

| # | Demo | Attack | Consequence shown | Detection | Defense to show |
|---|---|---|---|---|---|
| D1 | **Coffee-shop Wi-Fi** | ARP spoofing (`bettercap`) between victim VM and gateway | Plain-HTTP login to the fictional intranet appears in cleartext | `/ip arp` changes, duplicate MAC in logs | HTTPS + HSTS, `arp=reply-only`, client isolation |
| D2 | **DNS hijack** | Attacker answers DNS / poisons static entry | Victim types the right URL and lands on a cloned *fictional* login page | DNS logs show a different resolver or answer | DNSSEC concept, DoH, locked DNS on the router |
| D3 | **Rogue DHCP** | Attacker DHCP server hands out itself as gateway | All the victim's traffic flows through the attacker | `/ip dhcp-server alert` fires | Bridge DHCP snooping + trusted ports |
| D4 | **Evil twin** | Your laptop with `hostapd` cloning the lab SSID, captive page "re-enter Wi-Fi password" | The victim device you control hands over the PSK | Rogue-AP scanner (PLAN §C16) alerts | WPA2/3-Enterprise with cert validation, user awareness |
| D5 | **Weak Wi-Fi password** | Reconnect *your own* phone to capture a handshake (no deauth needed), then `hashcat` | `Summer2024` cracks in seconds. A 5-word passphrase shows an "ETA: heat death of the universe" | — | Long passphrases, WPA3-SAE |
| D6 | **Kill chain in 10 minutes** | `nmap` → vulnerable service on Metasploitable → shell → loot | "Customer database" CSV appears on the attacker screen | Scan in `scanners` list, `ATK>LAB` logs, flow spike in ntopng | Patch, close ports, segmentation |
| D7 | **Password spraying / SSH brute force** | `hydra` against a VM with a weak user | Account takeover | Log flood. Router adds the source to the auto-block list | Keys, MFA, fail2ban, rate limits |
| D8 | **Ransomware & segmentation** | Harmless script encrypts *dummy* files on an SMB share VM and tries to spread to a second VM | Files become `.locked` with a ransom note | NetFlow: SMB fan-out from one host | Flip the firewall rule between two LAB VMs and re-run: spread stops. Restore from backup. |
| D9 | **IoT that phones home** | None. Just plug in a cheap smart plug with internet toggled on | NetFlow shows who it talks to and how often | ntopng | IoT VLAN, egress filtering |
| D10 | **Small router DoS** | SYN flood from ATK to the router | `/tool profile` CPU at 100% on the projector, Winbox laggy | Connection-tracking count explodes | `tcp-syncookies`, `connection-limit`, rate limits |
| D11 | **Flat vs segmented network** | Same lateral movement twice | Flat network: everything falls. Segmented: it stops at the firewall | Dropped logs `FWD-DROP` | Design lesson: segmentation + default deny |
| D12 | **Cleartext protocols** | Sniff Telnet/FTP/HTTP-basic logins between two VMs | Wireshark "Follow TCP stream" shows the password | — | SSH/SFTP/TLS |

The demo that sticks best is **D6 + D11 back-to-back**: attack a flat network, then the segmented one, with the "blue screen" dashboard on the second projector half.

## 5. Session formats
- **45-min lecture spice:** one demo (D1, D5 or D12) with before and after.
- **2-hour lab:** a jeopardy CTF in CTFd with R1–R5 plus 5 or 6 VM challenges.
- **Full day:** a morning of guided demos, then an afternoon Red vs Blue. The next session is forensics on the captured traffic.
- **Exam / assessment:** students get a config, a pcap and logs, and must explain the attack and propose mitigations.

## 6. Logistics checklist

**Before class:**
- [ ] Reset the router, then `./hap deploy ctf` (or `demo`), with **new flags and PSK every course**.
- [ ] Start the VMs and CTFd. Check that `ctf.lab` resolves from a test client.
- [ ] Pre-capture the handshake pcaps for Wi-Fi challenges. That way students never do live Wi-Fi attacks in the room.
- [ ] Start the collectors (rsyslog, nfcapd, ntopng) and the sniffer if you plan to record.
- [ ] Bring a power bank + USB charger, spare cables, and printed rules plus the Wi-Fi QR code.

**During class:** watch `/interface wireless registration-table` and `/queue simple` for students who use too much bandwidth.

**After class:** run `./hap run ctf-reset`. Archive the pcaps and flows as material for future forensics challenges.

## 7. Ethics, legal, and campus rules
- **Talk to your university IT first.** Campus WLAN systems often run wireless intrusion prevention (WIPS) that may flag your SSID as rogue and *contain* it (deauth your clients). They may also need to whitelist it.
- Students sign a short **rules-of-engagement sheet**: only targets in `10.10.10.0/24`, no attacks on the router or on each other, no Wi-Fi attacks against anything except provided pcaps or designated SSIDs.
- **Students' personal devices:** if they join with their own laptops or phones, don't run the sniffer on the STU segment. Tell them that logging is active (firewall logs and flows record their IP/MAC, which is personal data under GDPR). Keep student internet OFF so no private traffic crosses your box. Delete the logs after the course or anonymize them before reuse.
- **No live deauth or jamming in class.** It's illegal radio interference and affects neighbors on 2.4 GHz. For handshakes, reconnect your own device or use pcaps.
- **Probe-request and MAC demos:** use only your own devices, or show aggregate counts. Bystanders' devices are personal data too.
- **Phishing and clone pages:** use only fictional organizations. Never clone the university's or a real bank's login page.
- Keep vulnerable VMs and any malware-like simulations on the LAB segment with internet off.
