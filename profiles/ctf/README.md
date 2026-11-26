# Profile: ctf

Students (Wi-Fi `CTF-Students` plus ether4 wired seats via a switch, 10.30.30.0/24) can reach **only** the challenge network (ether3, 10.10.10.0/24, CTFd at `ctf.lab` → 10.10.10.10).
- Wi-Fi clients are isolated from each other.
- Each student is capped at `CTF_RATE`, with `CTF_TOTAL` overall.
- No internet by default.

Router-hosted challenges (flags in `config/secrets.env`, change them every course):

| # | Challenge | Solve |
|---|---|---|
| R1 | DHCP option 224 | Wireshark / `nmap --script broadcast-dhcp-discover` |
| R2 | TXT `flag.ctf.lab` | `dig TXT flag.ctf.lab @10.30.30.1` |
| R3 | `backup-old.ctf.lab` → 10.10.10.66 | DNS brute force |
| R4 | SNMP `public` sysContact | `snmpwalk -v2c -c public 10.30.30.1` |
| R5 | knock 31337 → 1337 → 4242 on 10.30.30.1 unlocks 10.10.10.50:8080 for 5 min | `knock`, `nmap -Pn -p` in order |

| Script | Effect |
|---|---|
| `ctf-pause` / `ctf-resume` | freeze all student access (announcements, end of round) |
| `ctf-internet-on/off`, `ctf-lab-internet-on/off` | internet for students / challenge VMs |
| `ctf-students` | list student leases (IP, MAC, hostname) |
| `ctf-reset` | between sessions: clear knocks, detections, student leases |
| `sniff-start/stop` | record challenge-side traffic |
