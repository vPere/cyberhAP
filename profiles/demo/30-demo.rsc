# =================== PROFILE: demo ===================
# CAFE 10.50.50.0/24 : wlan1 (open) + wlan-weak (weak WPA2) + ether4 (attacker, same L2)
# SRV  10.10.10.0/24 : ether3 untagged   - fictional AcmeCorp servers (intranet, files, mail, "bank")
# USR  10.20.20.0/24 : ether3 VLAN @@DEMO_USR_VLAN@@ - fictional AcmeCorp workstations (victim VMs)
# Starts VULNERABLE (flat, no L2 guards). Run demo-hardened / individual toggles live.
/interface ethernet
set [find default-name=ether3] comment="ACME: SRV untagged + USR vlan @@DEMO_USR_VLAN@@"
set [find default-name=ether4] comment="CAFE attacker port"

/interface bridge add name=br-cafe protocol-mode=rstp arp=enabled comment="CAFE"
/interface vlan add name=vl-usr vlan-id=@@DEMO_USR_VLAN@@ interface=ether3 comment="ACME workstations"
/interface list
add name=CAFE
add name=SRV
add name=USR
add name=DEMO

/interface wireless security-profiles
add name=open mode=none
add name=weak mode=dynamic-keys authentication-types=wpa2-psk unicast-ciphers=aes-ccm group-ciphers=aes-ccm \
    wpa2-pre-shared-key="@@DEMO_WEAK_PSK@@" management-protection=disabled
:do {
  /interface wireless set [find default-name=wlan1] mode=ap-bridge band=2ghz-b/g/n channel-width=20mhz \
      frequency=2437 ssid="@@DEMO_OPEN_SSID@@" country="@@COUNTRY@@" installation=indoor wireless-protocol=802.11 \
      security-profile=open wps-mode=disabled tx-power-mode=all-rates-fixed tx-power=@@TX_POWER@@ \
      default-forwarding=yes disabled=no
  /interface wireless add name=wlan-weak master-interface=wlan1 ssid="@@DEMO_WEAK_SSID@@" \
      security-profile=weak default-forwarding=yes wps-mode=disabled disabled=no
} on-error={ :log error "hap: demo wireless config failed" }

/interface bridge port
add bridge=br-cafe interface=wlan1
add bridge=br-cafe interface=wlan-weak
add bridge=br-cafe interface=ether4
/interface list member
add list=CAFE interface=br-cafe
add list=SRV  interface=ether3
add list=USR  interface=vl-usr
add list=DEMO interface=br-cafe
add list=DEMO interface=ether3
add list=DEMO interface=vl-usr

/ip address
add address=10.50.50.1/24 interface=br-cafe comment=CAFE
add address=10.10.10.1/24 interface=ether3  comment=SRV
add address=10.20.20.1/24 interface=vl-usr  comment=USR
/ip pool
add name=pool-cafe ranges=10.50.50.100-10.50.50.199
add name=pool-srv  ranges=10.10.10.100-10.10.10.150
add name=pool-usr  ranges=10.20.20.100-10.20.20.150
/ip dhcp-server
add name=dhcp-cafe interface=br-cafe address-pool=pool-cafe lease-time=30m
add name=dhcp-srv  interface=ether3  address-pool=pool-srv  lease-time=1h
add name=dhcp-usr  interface=vl-usr  address-pool=pool-usr  lease-time=1h
/ip dhcp-server network
add address=10.50.50.0/24 gateway=10.50.50.1 dns-server=10.50.50.1 domain=cafe.lab  comment=CAFE
add address=10.10.10.0/24 gateway=10.10.10.1 dns-server=10.10.10.1 domain=acme.lab  comment=SRV
add address=10.20.20.0/24 gateway=10.20.20.1 dns-server=10.20.20.1 domain=acme.lab  comment=USR
:do {
  /ip dhcp-server alert add interface=br-cafe on-alert=":log warning \"ROGUE-DHCP detected on CAFE\"" disabled=no
  /ip dhcp-server alert add interface=vl-usr  on-alert=":log warning \"ROGUE-DHCP detected on USR\"" disabled=no
} on-error={}

# ---- fictional DNS world (NEVER real brands) ----
/ip dns static
add name=intranet.acme.lab address=10.10.10.20 comment="demo: intranet"
add name=files.acme.lab    address=10.10.10.22 comment="demo: SMB share"
add name=mail.acme.lab     address=10.10.10.21 comment="demo: mail"
add name=www.banc-aula.lab address=10.10.10.30 comment="demo: fictional bank"
add name=acme-intranet-login.lab address=@@DEMO_ATTACKER_IP@@ comment="demo: lookalike phishing domain"
add name=banc-aula-secure.lab    address=@@DEMO_ATTACKER_IP@@ comment="demo: lookalike phishing domain"

# ---- firewall ----
/ip firewall address-list
add list=demo-nets address=10.50.50.0/24
add list=demo-nets address=10.10.10.0/24
add list=demo-nets address=10.20.20.0/24
add list=acme-web  address=10.10.10.20
add list=acme-web  address=10.10.10.30
add list=acme-mail address=10.10.10.21
add list=acme-files address=10.10.10.22

/ip firewall filter
add chain=input action=accept in-interface-list=DEMO protocol=udp dst-port=53,67 comment="in: demo dns/dhcp"
add chain=input action=accept in-interface-list=DEMO protocol=tcp dst-port=53
add chain=input action=drop protocol=tcp tcp-flags=syn connection-state=new connection-limit=30,32 \
    log=yes log-prefix="SYNGUARD-IN " disabled=yes comment="toggle: synguard"
add chain=forward action=drop protocol=tcp tcp-flags=syn connection-state=new connection-limit=30,32 \
    log=yes log-prefix="SYNGUARD " disabled=yes comment="toggle: synguard"
add chain=forward action=add-src-to-address-list address-list=scanners address-list-timeout=1d \
    protocol=tcp psd=21,3s,3,1 comment="detect: port scan crossing router"
# FLAT (vulnerable): everything between demo networks allowed and logged
add chain=forward action=accept src-address-list=demo-nets dst-address-list=demo-nets log=yes log-prefix="FLAT " \
    comment="toggle: flat"
# SEGMENTED (hardened): least privilege between zones
add chain=forward action=accept in-interface-list=CAFE out-interface-list=SRV dst-address-list=acme-web \
    protocol=tcp dst-port=80,443 disabled=yes comment="toggle: segmented"
add chain=forward action=accept in-interface-list=USR out-interface-list=SRV dst-address-list=acme-web \
    protocol=tcp dst-port=80,443 disabled=yes comment="toggle: segmented"
add chain=forward action=accept in-interface-list=USR out-interface-list=SRV dst-address-list=acme-mail \
    protocol=tcp dst-port=25,587,993 disabled=yes comment="toggle: segmented"
add chain=forward action=accept in-interface-list=USR out-interface-list=SRV dst-address-list=acme-files \
    protocol=tcp dst-port=445 disabled=yes comment="toggle: segmented"
add chain=forward action=log log-prefix="SEG-BLOCK " src-address-list=demo-nets dst-address-list=demo-nets \
    disabled=yes comment="toggle: segmented"
add chain=forward action=drop src-address-list=demo-nets dst-address-list=demo-nets \
    disabled=yes comment="toggle: segmented"
# Internet (off by default)
add chain=forward action=accept src-address-list=demo-nets out-interface-list=WAN disabled=yes comment="toggle: internet"

# ---- telemetry ----
/ip traffic-flow set enabled=yes interfaces=br-cafe,ether3,vl-usr active-flow-timeout=1m inactive-flow-timeout=15s
/ip traffic-flow target add dst-address=@@COLLECTOR_IP@@ port=2055 version=9
:do { /tool sniffer set streaming-enabled=yes streaming-server=@@COLLECTOR_IP@@:37008 filter-interface=br-cafe file-name="" } \
  on-error={ :do { /tool sniffer set streaming-enabled=yes streaming-server=@@COLLECTOR_IP@@ filter-interface=br-cafe } on-error={} }

# ---- toggles: each defense on its own, plus two presets ----
/system script
add name=demo-segment-on  source={ /ip firewall filter disable [find comment="toggle: flat"]; /ip firewall filter enable [find comment="toggle: segmented"]; :log warning "DEMO: segmentation ON" }
add name=demo-segment-off source={ /ip firewall filter disable [find comment="toggle: segmented"]; /ip firewall filter enable [find comment="toggle: flat"]; :log warning "DEMO: segmentation OFF (flat)" }
add name=demo-l2guard-on  comment="router ARP table only from DHCP + DHCP snooping on CAFE" source={
  /ip dhcp-server set [find name=dhcp-cafe] add-arp=yes
  /interface bridge set [find name=br-cafe] arp=reply-only dhcp-snooping=yes arp-inspection=yes
  :log warning "DEMO: L2 guard ON (arp reply-only, dhcp snooping, arp inspection)"
}
add name=demo-l2guard-off source={
  /interface bridge set [find name=br-cafe] arp=enabled dhcp-snooping=no arp-inspection=no
  /ip dhcp-server set [find name=dhcp-cafe] add-arp=no
  :log warning "DEMO: L2 guard OFF"
}
add name=demo-isolation-on comment="cafe clients cannot talk to each other (wifi + wired)" source={
  /interface wireless set [find name~"wlan"] default-forwarding=no
  /interface bridge port set [find bridge=br-cafe] horizon=1
  :log warning "DEMO: client isolation ON"
}
add name=demo-isolation-off source={
  /interface wireless set [find name~"wlan"] default-forwarding=yes
  /interface bridge port set [find bridge=br-cafe] horizon=none
  :log warning "DEMO: client isolation OFF"
}
add name=demo-synguard-on  source={ /ip firewall filter enable  [find comment="toggle: synguard"]; :log warning "DEMO: SYN guard ON" }
add name=demo-synguard-off source={ /ip firewall filter disable [find comment="toggle: synguard"]; :log warning "DEMO: SYN guard OFF" }
add name=demo-dns-hijack-on comment="intranet.acme.lab -> attacker clone" source={
  /ip dns static set [find name="intranet.acme.lab"] address=@@DEMO_ATTACKER_IP@@
  /ip dns cache flush
  :log warning "DEMO: DNS hijack ON (intranet.acme.lab -> @@DEMO_ATTACKER_IP@@)"
}
add name=demo-dns-hijack-off source={
  /ip dns static set [find name="intranet.acme.lab"] address=10.10.10.20
  /ip dns cache flush
  :log warning "DEMO: DNS hijack OFF"
}
add name=demo-phishblock-on comment="sinkhole lookalike domains" source={
  :foreach d in={"acme-intranet-login.lab";"banc-aula-secure.lab"} do={
    /ip dns static set [find name=$d] type=NXDOMAIN
  }
  /ip dns cache flush
  :log warning "DEMO: phishing domains sinkholed"
}
add name=demo-phishblock-off source={
  :foreach d in={"acme-intranet-login.lab";"banc-aula-secure.lab"} do={
    /ip dns static set [find name=$d] type=A address=@@DEMO_ATTACKER_IP@@
  }
  /ip dns cache flush
  :log warning "DEMO: phishing domains resolve again"
}
add name=demo-internet-on  source={ /ip firewall filter enable  [find comment="toggle: internet"]; :log warning "DEMO: internet ON" }
add name=demo-internet-off source={ /ip firewall filter disable [find comment="toggle: internet"]; :log warning "DEMO: internet OFF" }
add name=demo-vulnerable comment="preset: everything off" source={
  :foreach s in={"demo-segment-off";"demo-l2guard-off";"demo-isolation-off";"demo-synguard-off";"demo-phishblock-off"} do={ /system script run $s }
  :log warning "DEMO: === VULNERABLE preset ==="
}
add name=demo-hardened comment="preset: every defense on" source={
  :foreach s in={"demo-segment-on";"demo-l2guard-on";"demo-isolation-on";"demo-synguard-on";"demo-phishblock-on";"demo-dns-hijack-off"} do={ /system script run $s }
  :log warning "DEMO: === HARDENED preset ==="
}
add name=demo-reset comment="clear detections and cafe leases" source={
  /ip firewall address-list remove [find where list~"scanners|scan-router"]
  /ip dhcp-server lease remove [find where dynamic and server="dhcp-cafe"]
  :log info "DEMO: reset done"
}
add name=sniff-start source={ /tool sniffer start; :log info "hap: sniffer streaming (CAFE)" }
add name=sniff-stop  source={ /tool sniffer stop; :log info "hap: sniffer stopped" }
