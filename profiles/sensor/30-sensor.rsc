# =================== PROFILE: sensor ===================
# ---- wired: ether3 <-> ether4 transparent bump-in-the-wire (no IP on it) ----
#@if TAP_FLOW
/interface bridge settings set use-ip-firewall=yes
#@endif
/ip traffic-flow set enabled=yes interfaces=br-tap active-flow-timeout=1m inactive-flow-timeout=15s
/ip traffic-flow target add dst-address=@@COLLECTOR_IP@@ port=2055 version=9
:do { /tool sniffer set streaming-enabled=yes streaming-server=@@COLLECTOR_IP@@:37008 filter-interface=br-tap file-name="" } \
  on-error={ :do { /tool sniffer set streaming-enabled=yes streaming-server=@@COLLECTOR_IP@@ filter-interface=br-tap } on-error={} }

# ---- wireless: station that can never associate (scan / sniff only) ----
/interface wireless security-profiles
add name=nojoin mode=dynamic-keys authentication-types=wpa2-psk wpa2-pre-shared-key="hap-sensor-never-joins-@@BUILD_ID@@"
:do {
  /interface wireless set [find default-name=wlan1] mode=station band=2ghz-b/g/n channel-width=20mhz \
      country="@@COUNTRY@@" installation=indoor ssid="nojoin-@@BUILD_ID@@" \
      security-profile=nojoin wps-mode=disabled disabled=no
  /interface wireless connect-list add interface=wlan1 connect=no comment="sensor: never associate"
} on-error={ :log error "hap: wlan1 sensor config failed" }

# ---- rogue AP / evil twin watcher ----
/system script
add name=sensor-scan comment="scan 2.4 GHz, alert on unknown BSSIDs for watched SSIDs" source={
  :local watch [:toarray "@@SENSOR_WATCH_SSIDS@@"]
  :local known [:toarray "@@SENSOR_KNOWN_BSSIDS@@"]
  :local logAll "@@SENSOR_LOG_ALL@@"
  :local res
  :do {
    :set res [/interface wireless scan wlan1 duration=@@SENSOR_SCAN_DURATION@@ as-value]
  } on-error={ :log error "hap: sensor scan failed"; :error "scan failed" }
  :local n 0
  :foreach r in=$res do={
    :local mac [:tostr ($r->"address")]
    :local ssid [:tostr ($r->"ssid")]
    :local ch [:tostr ($r->"channel")]
    :local sig [:tostr ($r->"sig")]
    :set n ($n + 1)
    :if ($logAll = "yes") do={ :log info ("WSCAN bssid=" . $mac . " ssid=\"" . $ssid . "\" ch=" . $ch . " sig=" . $sig) }
    :if ([:typeof [:find $watch $ssid]] != "nil" and [:typeof [:find $known $mac]] = "nil") do={
      :log warning ("ROGUE-AP ssid=\"" . $ssid . "\" bssid=" . $mac . " ch=" . $ch . " sig=" . $sig)
    }
  }
  :log info ("hap: sensor scan done, " . $n . " BSSIDs")
}
/system scheduler add name=sensor-scan interval=@@SENSOR_SCAN_INTERVAL@@ start-time=startup \
    on-event="/system script run sensor-scan" comment="periodic rogue AP scan"

# ---- 802.11 sniffer to Wireshark (TZSP) ----
:do {
#@if SENSOR_SNIFF_HOP==yes
  /interface wireless sniffer set streaming-enabled=yes streaming-server=@@COLLECTOR_IP@@ multiple-channels=yes \
      channel-time=200ms only-headers=no receive-errors=no file-name=""
#@else
  /interface wireless sniffer set streaming-enabled=yes streaming-server=@@COLLECTOR_IP@@ multiple-channels=no \
      only-headers=no receive-errors=no file-name=""
#@endif
} on-error={ :log warning "hap: wireless sniffer config failed" }

/system script
add name=wsniff-start comment="pause scans, stream 802.11 frames to collector" source={
  /system scheduler disable [find name=sensor-scan]
#@if SENSOR_SNIFF_HOP!=yes
  /interface wireless set wlan1 frequency=@@SENSOR_SNIFF_FREQ@@
#@endif
  :execute script="/interface wireless sniffer sniff wlan1"
  :log info "hap: 802.11 sniffer started -> @@COLLECTOR_IP@@ (udp/37008)"
}
add name=wsniff-stop source={
  :foreach j in=[/system script job find where type="command"] do={ :do { /system script job remove $j } on-error={} }
  :do { /interface wireless sniffer stop } on-error={}
  /system scheduler enable [find name=sensor-scan]
  :log info "hap: 802.11 sniffer stopped, scans resumed"
}
add name=sniff-start source={ /tool sniffer start; :log info "hap: tap sniffer streaming" }
add name=sniff-stop  source={ /tool sniffer stop; :log info "hap: tap sniffer stopped" }
