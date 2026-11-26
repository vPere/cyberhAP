# =================== PROFILE: travel ===================
# LAN = br-mgmt (ether2, ether3, ether4 [+ wlan1 AP]) 10.99.0.0/24 -> WireGuard -> home
/interface ethernet
set [find default-name=ether3] comment="LAN"
set [find default-name=ether4] comment="LAN"
/interface bridge port
add bridge=br-mgmt interface=ether3
add bridge=br-mgmt interface=ether4
:do { /ipv6 settings set disable-ipv6=yes } on-error={}

#@if UPLINK==ether
# ---- local AP for your devices ----
/interface wireless security-profiles
add name=travel mode=dynamic-keys authentication-types=wpa2-psk unicast-ciphers=aes-ccm group-ciphers=aes-ccm \
    wpa2-pre-shared-key="@@TRAVEL_PSK@@" management-protection=allowed
:do {
  /interface wireless set [find default-name=wlan1] mode=ap-bridge band=2ghz-b/g/n channel-width=20mhz \
      frequency=auto ssid="@@TRAVEL_SSID@@" country="@@COUNTRY@@" installation=indoor wireless-protocol=802.11 \
      security-profile=travel wps-mode=disabled tx-power-mode=all-rates-fixed tx-power=@@TX_POWER@@ disabled=no
} on-error={ :log error "hap: wlan1 AP config failed" }
/interface bridge port add bridge=br-mgmt interface=wlan1
#@else
# ---- wlan1 joins the hotel/venue Wi-Fi as WAN ----
#@if UPLINK_WIFI_PSK
/interface wireless security-profiles
add name=uplink mode=dynamic-keys authentication-types=wpa-psk,wpa2-psk unicast-ciphers=aes-ccm,tkip \
    group-ciphers=aes-ccm,tkip wpa-pre-shared-key="@@UPLINK_WIFI_PSK@@" wpa2-pre-shared-key="@@UPLINK_WIFI_PSK@@"
#@else
/interface wireless security-profiles add name=uplink mode=none
#@endif
:do {
  /interface wireless set [find default-name=wlan1] mode=station band=2ghz-b/g/n country="@@COUNTRY@@" \
      installation=indoor ssid="@@UPLINK_WIFI_SSID@@" security-profile=uplink wps-mode=disabled disabled=no
} on-error={ :log error "hap: wlan1 station config failed" }
/interface list member add list=WAN interface=wlan1
/ip dhcp-client add interface=wlan1 add-default-route=yes default-route-distance=1 use-peer-dns=yes disabled=no comment="WAN wlan1"
/ip dhcp-client set [find interface=ether1] default-route-distance=5
#@endif

# ---- WireGuard to home ----
/interface wireguard add name=wg-home private-key="@@WG_PRIVATE_KEY@@" mtu=@@WG_MTU@@ comment="home VPN"
/interface wireguard peers add interface=wg-home public-key="@@WG_PEER_PUBLIC_KEY@@" \
    endpoint-address="@@WG_ENDPOINT_HOST@@" endpoint-port=@@WG_ENDPOINT_PORT@@ \
    allowed-address=@@WG_ALLOWED@@ persistent-keepalive=@@WG_KEEPALIVE@@ comment="home"
#@if WG_PSK
/interface wireguard peers set [find comment="home"] preshared-key="@@WG_PSK@@"
#@endif
/ip address add address=@@WG_ADDRESS@@ interface=wg-home comment="wg tunnel address"
/interface list member add list=WAN interface=wg-home
/ip firewall mangle add chain=forward action=change-mss new-mss=clamp-to-pmtu protocol=tcp tcp-flags=syn \
    out-interface=wg-home passthrough=yes comment="wg: clamp MSS"

#@if WG_FULL_TUNNEL==yes
# Full tunnel via policy routing: the router itself (WG handshake, DNS for the endpoint) uses
# the main table -> uplink; LAN clients use table via-wg -> tunnel.
/routing table add name=via-wg fib
/ip route add dst-address=0.0.0.0/0 gateway=wg-home routing-table=via-wg comment="wg: full tunnel"
/routing rule
add src-address=10.99.0.0/24 dst-address=10.99.0.0/24 action=lookup-only-in-table table=main comment="travel: LAN local"
#@if KILL_SWITCH==yes
add src-address=10.99.0.0/24 action=lookup-only-in-table table=via-wg comment="travel: LAN via tunnel"
#@else
add src-address=10.99.0.0/24 action=lookup table=via-wg comment="travel: LAN via tunnel"
#@endif
#@else
# Split tunnel: only AllowedIPs go home
@@!GEN_WG_SPLIT_ROUTES@@
#@endif

#@if WG_DNS
# LAN clients resolve through the tunnel (home DNS); the router keeps uplink DNS for itself.
/ip dhcp-server network set [find comment=MGMT] dns-server=@@WG_DNS@@
#@endif

# ---- firewall: LAN -> anywhere is covered by "fwd: MGMT reaches everything" ----

# ---- helpers ----
/system script
add name=captive-on comment="temporarily bypass tunnel to log into a hotel captive portal" source={
  /routing rule disable [find comment="travel: LAN via tunnel"]
  /ip firewall nat add chain=dstnat src-address=10.99.0.0/24 dst-address=!10.99.0.1 protocol=udp dst-port=53 \
      action=redirect to-ports=53 comment="captive: dns to router" place-before=0
  /ip firewall nat add chain=dstnat src-address=10.99.0.0/24 dst-address=!10.99.0.1 protocol=tcp dst-port=53 \
      action=redirect to-ports=53 comment="captive: dns to router" place-before=0
  :log warning "hap: CAPTIVE MODE ON - traffic NOT protected by VPN. Run captive-off when logged in."
}
add name=captive-off source={
  /routing rule enable [find comment="travel: LAN via tunnel"]
  /ip firewall nat remove [find comment="captive: dns to router"]
  :log info "hap: captive mode off - LAN back through tunnel"
}
add name=wg-status source={
  :foreach p in=[/interface wireguard peers find] do={
    :put ("peer " . [/interface wireguard peers get $p comment] . " endpoint=" . \
      [/interface wireguard peers get $p endpoint-address] . " last-handshake=" . \
      [/interface wireguard peers get $p last-handshake] . " rx=" . [/interface wireguard peers get $p rx] . \
      " tx=" . [/interface wireguard peers get $p tx])
  }
}
