# ---------- identity / time ----------
/system identity set name="@@HOSTNAME@@-@@PROFILE@@"
/system clock set time-zone-name="@@TIMEZONE@@"

# ---------- interface lists ----------
/interface list
add name=WAN comment="uplinks"
add name=MGMT comment="trusted admin segment"

/interface ethernet
set [find default-name=ether1] comment="WAN / uplink"
set [find default-name=ether2] comment="MGMT (always)"

# ---------- MGMT: ether2 in br-mgmt, 10.99.0.1/24 in EVERY profile ----------
/interface bridge add name=br-mgmt protocol-mode=none comment="MGMT"
/interface bridge port add bridge=br-mgmt interface=ether2
/interface list member
add list=WAN  interface=ether1
add list=MGMT interface=br-mgmt

/ip address add address=10.99.0.1/24 interface=br-mgmt comment=MGMT
/ip pool add name=pool-mgmt ranges=10.99.0.100-10.99.0.199
/ip dhcp-server add name=dhcp-mgmt interface=br-mgmt address-pool=pool-mgmt lease-time=1h
#@if MGMT_GATEWAY==yes
/ip dhcp-server network add address=10.99.0.0/24 gateway=10.99.0.1 dns-server=10.99.0.1 comment=MGMT
#@else
# Address only: no gateway/DNS, so the laptop keeps its own internet (Wi-Fi) even while the hAP reboots.
/ip dhcp-server network add address=10.99.0.0/24 comment=MGMT
#@endif
#@if COLLECTOR_MAC
/ip dhcp-server lease add server=dhcp-mgmt mac-address=@@COLLECTOR_MAC@@ address=@@COLLECTOR_IP@@ comment="collector laptop"
#@endif

# ---------- uplink ----------
/ip dhcp-client add interface=ether1 add-default-route=yes use-peer-dns=yes disabled=no comment="WAN ether1"
/ip dns set allow-remote-requests=yes cache-size=1024KiB
:do { /system ntp client set enabled=yes servers="@@NTP_SERVERS@@" } on-error={ :log warning "hap: ntp config failed" }
