# Profile: sensor

Passive. Nothing in this profile transmits on behalf of users.

**Wi-Fi:** wlan1 is a station that can never associate. It's used for:
- `sensor-scan` (scheduler, every `SENSOR_SCAN_INTERVAL`). It logs `WSCAN` lines (a survey) and raises a **`ROGUE-AP` warning** when a BSSID it doesn't know advertises one of `SENSOR_WATCH_SSIDS`. Allowed BSSIDs go in `SENSOR_KNOWN_BSSIDS`.
- `wsniff-start/stop`: streams raw 802.11 frames to Wireshark (TZSP), hopping channels or fixed on `SENSOR_SNIFF_FREQ`. Scans pause while sniffing.

**Wired:** ether3 ⇄ ether4 is a transparent bridge with no IP. Put it inline between a device and its network.
- `sniff-start/stop` streams the bridged packets.
- NetFlow exports bridged flows (`TAP_FLOW=yes` routes bridge traffic through the IP firewall to count it, which costs CPU).

Only watch networks and devices you own, or are authorized to monitor. Probe requests and MACs are personal data.
