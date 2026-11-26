# Profile: demo

A classroom attack theatre with fictional organisations only.

| Zone | Where | Subnet | Role |
|---|---|---|---|
| CAFE | Wi-Fi `Cafe-Demo-OPEN` (open), `Demo-WeakPSK` (weak WPA2), ether4 | 10.50.50.0/24 | public hotspot: victims + attacker on the same L2 |
| SRV | ether3 untagged | 10.10.10.0/24 | AcmeCorp servers: intranet .20, mail .21, files .22, "Banc de l'Aula" .30 |
| USR | ether3 VLAN 20 | 10.20.20.0/24 | AcmeCorp workstations (victim VMs) |

Attacker VM/Pi: static **10.50.50.66** on ether4. DNS: `*.acme.lab`, `www.banc-aula.lab`. The lookalike domains `acme-intranet-login.lab` and `banc-aula-secure.lab` point to the attacker.

**Boots VULNERABLE.** Show the attack, then flip the defense live:

| Script | Demo it pairs with |
|---|---|
| `demo-segment-on/off` | flat vs segmented: kill chain, ransomware spread (D6, D8, D11) |
| `demo-l2guard-on/off` | ARP spoofing / rogue DHCP (D1, D3): `arp=reply-only`, DHCP snooping and **ARP inspection** (dynamic ARP inspection against DHCP bindings, RouterOS 7.25) |
| `demo-isolation-on/off` | client isolation: Wi-Fi and wired CAFE clients can't see each other (D1) |
| `demo-synguard-on/off` | SYN flood against the router (D10) |
| `demo-dns-hijack-on/off` | DNS hijack: `intranet.acme.lab` → attacker clone (D2) |
| `demo-phishblock-on/off` | sinkhole the lookalike phishing domains (NXDOMAIN) |
| `demo-internet-on/off` | internet for demo nets (default off) |
| `demo-vulnerable` / `demo-hardened` | presets: all defenses off / on |
| `demo-reset` | clear detections and CAFE leases |
| `sniff-start/stop` | stream CAFE to Wireshark (and record material for forensics challenges) |

Always on: rogue DHCP alert on CAFE/USR, port-scan detection, every inter-zone flow logged with `FLAT` / `SEG-BLOCK`.
Laptop VLAN for USR VMs: `sudo ip link add link <usb-nic> name <usb-nic>.20 type vlan id 20 && sudo ip link set <usb-nic>.20 up`, then bridge the VMs to it.
Demo scripts: `docs/TEACHING.md` §4.
