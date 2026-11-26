# Profile: lab

Research lab. The attacker (ether4, 10.20.20.0/24) has to cross the router to reach the targets (ether3 + Wi-Fi `LAB-hAP`, 10.10.10.0/24). Every new connection is logged, flow-exported and sniffable.
Experiments: `docs/PLAN.md` §4.

| Script | Effect |
|---|---|
| `lab-internet-on/off` | targets get / lose internet (default off = air-gapped) |
| `sniff-start/stop` | stream LAB packets to Wireshark on 10.99.0.10 (TZSP) |
| `lab-reset` | clear the `scanners` / `scan-router` detection lists |

Also included: port-scan detection (`psd`) into address lists, and a rogue DHCP alert on the LAB bridge.
