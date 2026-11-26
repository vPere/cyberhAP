# Profile: travel

Your devices (ether2-4, Wi-Fi `hAP-travel`) → 10.99.0.0/24 → **WireGuard to home**. Parsed from `config/wireguard/home.conf`.

- **Full tunnel** (`AllowedIPs` includes `0.0.0.0/0`) uses policy routing. The router itself reaches the endpoint over the uplink, and LAN traffic uses table `via-wg`. With `KILL_SWITCH=yes`, LAN traffic **never** leaks if the tunnel drops.
- **Split tunnel** adds routes only for `AllowedIPs`.
- LAN DNS = `TRAVEL_DNS` (default **192.168.1.250, your home Pi-hole**), or the conf's `DNS=` if empty. It's reached through the tunnel, so you get Pi-hole filtering away from home. IPv6 is disabled to avoid leaks.
  - Pi-hole must answer queries that arrive from the tunnel: Settings → DNS → *Interface settings* → "Permit all origins" (fine as long as port 53 isn't exposed to the internet). Alternatively, the WireGuard server can masquerade VPN clients into the LAN.
  - The home WireGuard server must forward tunnel traffic to 192.168.1.0/24.
- Uplink: `UPLINK=ether` (ether1: hotel cable, or phone USB/Ethernet tether, hAP runs an AP) or `UPLINK=wifi` (wlan1 joins `UPLINK_WIFI_SSID`, no local AP: single radio).

| Script | Effect |
|---|---|
| `captive-on` | temporarily route the LAN outside the tunnel and redirect DNS to the router, so you can log into a hotel portal |
| `captive-off` | back into the tunnel (run as soon as you're logged in) |
| `wg-status` | peer endpoint, last handshake, rx/tx |

Home side: create a **dedicated peer** for the hAP. If the home server doesn't NAT VPN clients, make sure it routes the tunnel IP. (The hAP masquerades the LAN into its tunnel address, so the home side only ever sees that single IP.)
