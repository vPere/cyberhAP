# Profile: travel

Your devices (ether2-4, Wi-Fi **`cyberhAP`**) → 10.99.0.0/24 → **WireGuard to home** (from `config/wireguard/home.conf`) → internet, with DNS from your home Pi-hole.

## Uplinks (both at once; the ether1 cable wins when plugged in)
- **ether1 cable** (Airbnb, hotel room socket, phone USB/Ethernet tether): DHCP client, route distance 1.
- **Hotel Wi-Fi**: wlan1 becomes a station (route distance 2), and `cyberhAP` keeps running as a virtual AP (`wlan-ap`) on the hotel's channel.
  - RouterOS only broadcasts the virtual AP while the station is connected. `travel-watchdog` (every 20 s) returns to **AP mode** after about 2 minutes without a hotel connection, so you're never locked out (tested).

## From the phone (MikroTik app → 10.99.0.1, `labadmin` → Terminal, or any SSH app)
| Command | Effect |
|---|---|
| `$hotel "SSID" "password"` | save + join a hotel Wi-Fi (omit the password for an open network). The phone drops for ~20 s, then rejoin `cyberhAP` |
| `$hotel status` | radio mode, SSID, connected?, DHCP state of ether1/wlan1 |
| `$hotel retry` / `$hotel off` | re-join the saved hotel network / back to plain AP mode |
| `$hotelscan` | list nearby networks (the AP blinks ~5 s) |
| `$captive on` / `$captive off` | bypass the tunnel to log into a captive portal (DNS redirected to the router), then back |

Don't use the app's *Quick Set* (it rewrites the whole config), and don't edit wlan1 by hand. `$hotel` also moves bridge ports, DHCP and the virtual AP.
Optional preseed: `HOTEL_SSID` / `HOTEL_PSK` in `config/secrets.env` join that network at boot.

## Tunnel and kill switch
- Full tunnel: a mangle `mark-routing` (prerouting, src 10.99.0.0/24) sends LAN traffic to table `via-wg`. The router itself (WG handshake, its own DNS) uses the main table and the uplink.
  - On RouterOS 7.25, a `/routing rule src-address=…` did **not** steer forwarded LAN traffic. It leaked out ether1 (found by inspecting the phone's connections), which is why we mark with mangle.
- Kill switch: a blackhole default route in `via-wg` (distance 250). With the tunnel down, the LAN gets nothing (tested with real phone traffic).
- LAN DNS = `TRAVEL_DNS` (**192.168.1.250, Pi-hole**) through the tunnel. Pi-hole sees the queries from **.252** (the WG server masquerades). Needs "Permit all origins" in Pi-hole.
- `TRAVEL_ENDPOINT=host[:port]` overrides the conf's Endpoint (only needed at home if the router lacks NAT loopback; yours has it).
- IPv6 is disabled to avoid leaks. Split-tunnel configs (no `0.0.0.0/0`) get routes only for `AllowedIPs`.

| Script | Effect |
|---|---|
| `wg-status` | peer endpoint, last handshake, rx/tx |
| `captive-on` / `captive-off` | same as `$captive` |
| `travel-ap-mode` / `travel-hotel-mode` | what `$hotel off` / `$hotel retry` run |

Expect a few tens of Mbps through the tunnel (650 MHz CPU).
