# =================== PROFILE: travel ===================
# LAN = br-mgmt (ether2, ether3, ether4 [+ wlan1 AP]) 10.99.0.0/24 -> WireGuard -> home
/interface ethernet
set [find default-name=ether3] comment="LAN"
set [find default-name=ether4] comment="LAN"
/interface bridge port
add bridge=br-mgmt interface=ether3
add bridge=br-mgmt interface=ether4
:do { /ipv6 settings set disable-ipv6=yes } on-error={}

# ---- Wi-Fi: one radio, two modes ----
#  AP mode (default): wlan1 = "@@TRAVEL_SSID@@" for your devices; uplink = ether1 cable.
#  Hotel mode: wlan1 = station to the hotel Wi-Fi (WAN), wlan-ap = virtual AP "@@TRAVEL_SSID@@".
#  RouterOS only beacons the virtual AP while the station is connected, so a watchdog falls
#  back to AP mode after ~2 min without a hotel connection (you can never be locked out).
/interface wireless security-profiles
add name=travel mode=dynamic-keys authentication-types=wpa2-psk unicast-ciphers=aes-ccm group-ciphers=aes-ccm \
    wpa2-pre-shared-key="@@TRAVEL_PSK@@" management-protection=allowed
add name=hotel mode=none comment="@@HOTEL_SSID@@"
#@if HOTEL_PSK
/interface wireless security-profiles set [find name=hotel] mode=dynamic-keys authentication-types=wpa-psk,wpa2-psk \
    unicast-ciphers=aes-ccm,tkip group-ciphers=aes-ccm,tkip wpa-pre-shared-key="@@HOTEL_PSK@@" wpa2-pre-shared-key="@@HOTEL_PSK@@"
#@endif
:do {
  /interface wireless set [find default-name=wlan1] mode=ap-bridge band=2ghz-b/g/n channel-width=20mhz \
      frequency=auto ssid="@@TRAVEL_SSID@@" country="@@COUNTRY@@" installation=indoor wireless-protocol=802.11 \
      security-profile=travel wps-mode=disabled tx-power-mode=all-rates-fixed tx-power=@@TX_POWER@@ disabled=no
  /interface wireless add name=wlan-ap master-interface=wlan1 ssid="@@TRAVEL_SSID@@" security-profile=travel \
      wps-mode=disabled disabled=yes comment="travel AP while in hotel mode"
} on-error={ :log error "hap: travel wireless config failed" }
/interface bridge port
add bridge=br-mgmt interface=wlan1 comment="travel: AP mode"
add bridge=br-mgmt interface=wlan-ap comment="travel: hotel mode"
/interface list member add list=WAN interface=wlan1 comment="hotel Wi-Fi uplink"
/ip dhcp-client add interface=wlan1 add-default-route=yes default-route-distance=2 use-peer-dns=yes disabled=yes comment="WAN hotel Wi-Fi"

/system script
add name=travel-ap-mode comment="radio = cyberhAP AP only" source={
  /ip dhcp-client disable [find interface=wlan1]
  /interface wireless disable [find name=wlan-ap]
  /interface wireless set [find default-name=wlan1] mode=ap-bridge ssid="@@TRAVEL_SSID@@" security-profile=travel frequency=auto
  /interface bridge port enable [find interface=wlan1]
  :global hotelFails 0
  :log warning "hap: Wi-Fi = AP mode (@@TRAVEL_SSID@@), uplink = ether1 cable"
}
add name=travel-hotel-mode comment="radio = station to saved hotel Wi-Fi + virtual AP" source={
  :local s [/interface wireless security-profiles get [find name=hotel] comment]
  :if ([:len $s] = 0) do={ :log warning "hap: no hotel Wi-Fi saved, use \$hotel \"SSID\" \"password\""; :error "no hotel wifi saved" }
  /interface bridge port disable [find interface=wlan1]
  /interface wireless set [find default-name=wlan1] mode=station ssid=$s security-profile=hotel
  /interface wireless enable [find name=wlan-ap]
  /ip dhcp-client enable [find interface=wlan1]
  :global hotelFails 0
  :log warning ("hap: joining hotel Wi-Fi \"" . $s . "\" (falls back to AP mode if it fails)")
}
add name=travel-watchdog comment="hotel mode without connection for ~2 min -> AP mode" source={
  :global hotelFails
  :if ([:typeof $hotelFails] != "num") do={ :set hotelFails 0 }
  :local w [/interface wireless find default-name=wlan1]
  :if ([/interface wireless get $w mode] = "station") do={
    :if ([/interface wireless get $w running]) do={ :set hotelFails 0 } else={
      :set hotelFails ($hotelFails + 1)
      :if ($hotelFails >= 6) do={
        :log warning "hap: hotel Wi-Fi not connected for 2 min - back to AP mode. Retry with \$hotel retry"
        /system script run travel-ap-mode
      }
    }
  }
}
add name=hap-functions comment="defines \$hotel \$hotelscan \$captive for the terminal (phone app)" source={
  :global hotel do={
    :if ([:len $1] = 0) do={
      :put "usage:  \$hotel \"SSID\" \"password\"   join a hotel Wi-Fi (omit password if open)"
      :put "        \$hotel retry                  re-join the saved hotel Wi-Fi"
      :put "        \$hotel off                    back to AP mode (cable uplink)"
      :put "        \$hotel status"
      :return ""
    }
    :if ($1 = "off") do={ /system script run travel-ap-mode; :put "AP mode"; :return "" }
    :if ($1 = "retry") do={ /system script run travel-hotel-mode; :put "joining... reconnect to the travel Wi-Fi in ~20 s"; :return "" }
    :if ($1 = "status") do={
      :local w [/interface wireless find default-name=wlan1]
      :put ("mode=" . [/interface wireless get $w mode] . " ssid=" . [/interface wireless get $w ssid] . " connected=" . [/interface wireless get $w running])
      :foreach c in=[/ip dhcp-client find where interface~"ether1|wlan1"] do={
        :put ([/ip dhcp-client get $c interface] . ": " . [/ip dhcp-client get $c status] . " " . [:tostr [/ip dhcp-client get $c address]])
      }
      :return ""
    }
    :local p [/interface wireless security-profiles find name=hotel]
    :if ([:len $2] = 0) do={
      /interface wireless security-profiles set $p mode=none comment=$1
    } else={
      :if ([:len $2] < 8) do={ :put "WPA passwords are at least 8 characters"; :return "" }
      /interface wireless security-profiles set $p mode=dynamic-keys authentication-types=wpa-psk,wpa2-psk \
          unicast-ciphers=aes-ccm,tkip group-ciphers=aes-ccm,tkip wpa-pre-shared-key=$2 wpa2-pre-shared-key=$2 comment=$1
    }
    :put ("saved \"" . $1 . "\" - switching now. Your phone drops for ~20 s, then rejoin the travel Wi-Fi.")
    :put "If it can't connect within 2 min, the hAP returns to AP mode by itself."
    :execute script="/system script run travel-hotel-mode"
  }
  :global hotelscan do={
    :put "scanning 5 s (the travel Wi-Fi blinks briefly)..."
    :local r [/interface wireless scan [find default-name=wlan1] duration=5 as-value]
    :foreach a in=$r do={ :put ([:tostr ($a->"sig")] . " dBm  " . ($a->"ssid") . "  (" . ($a->"channel") . ")") }
  }
  :global captive do={
    :if ($1 = "on") do={ /system script run captive-on; :put "captive mode ON: log in to the portal, then \$captive off"; :return "" }
    :if ($1 = "off") do={ /system script run captive-off; :put "back through the VPN"; :return "" }
    :put "usage: \$captive on | \$captive off"
  }
}
/system scheduler
add name=hap-functions start-time=startup interval=0 on-event="/system script run hap-functions" comment="terminal helpers"
add name=travel-watchdog start-time=startup interval=20s on-event="/system script run travel-watchdog"
#@if HOTEL_SSID
add name=travel-hotel-boot start-time=startup interval=0 on-event=":delay 15s; /system script run travel-hotel-mode" \
    comment="preseeded hotel Wi-Fi from secrets"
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
# Full tunnel. The router itself (WG handshake, its own DNS) uses the main table and the uplink.
# LAN traffic is marked in prerouting and routed by table via-wg. (On RouterOS 7.25,
# /routing rule src-address did NOT steer forwarded LAN traffic: verified leak, so we use mangle.)
/routing table add name=via-wg fib
/ip route add dst-address=0.0.0.0/0 gateway=wg-home routing-table=via-wg comment="wg: full tunnel"
#@if KILL_SWITCH==yes
/ip route add dst-address=0.0.0.0/0 blackhole routing-table=via-wg distance=250 comment="travel: kill switch"
#@endif
/ip firewall mangle add chain=prerouting src-address=10.99.0.0/24 dst-address=!10.99.0.0/24 dst-address-type=!local \
    action=mark-routing new-routing-mark=via-wg passthrough=yes comment="travel: LAN via tunnel" place-before=0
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
:do { /system script run hap-functions } on-error={}
/system script
add name=captive-on comment="temporarily bypass tunnel to log into a hotel captive portal" source={
  /ip firewall mangle disable [find comment="travel: LAN via tunnel"]
  /ip firewall connection remove [find where src-address~"^10\\.99\\.0\\."]
  /ip firewall nat add chain=dstnat src-address=10.99.0.0/24 dst-address=!10.99.0.1 protocol=udp dst-port=53 \
      action=redirect to-ports=53 comment="captive: dns to router" place-before=0
  /ip firewall nat add chain=dstnat src-address=10.99.0.0/24 dst-address=!10.99.0.1 protocol=tcp dst-port=53 \
      action=redirect to-ports=53 comment="captive: dns to router" place-before=0
  :log warning "hap: CAPTIVE MODE ON - traffic NOT protected by VPN. Run captive-off when logged in."
}
add name=captive-off source={
  /ip firewall mangle enable [find comment="travel: LAN via tunnel"]
  /ip firewall connection remove [find where src-address~"^10\\.99\\.0\\."]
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
