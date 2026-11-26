# =================== PROFILE: lab ===================
# ether3 + wlan1 = LAB 10.10.10.0/24 (targets)   ether4 = ATK 10.20.20.0/24 (attacker)
/interface ethernet
set [find default-name=ether3] comment="LAB targets"
set [find default-name=ether4] comment="ATK attacker"

/interface bridge add name=br-lab protocol-mode=rstp comment="LAB: ether3 + wlan1"
/interface list
add name=LAB
add name=ATK

/interface wireless security-profiles
add name=lab-wpa2 mode=dynamic-keys authentication-types=wpa2-psk unicast-ciphers=aes-ccm \
    group-ciphers=aes-ccm wpa2-pre-shared-key="@@LAB_PSK@@" management-protection=allowed
:do {
  /interface wireless set [find default-name=wlan1] mode=ap-bridge band=2ghz-b/g/n channel-width=20mhz \
      frequency=2437 ssid="@@LAB_SSID@@" country="@@COUNTRY@@" installation=indoor wireless-protocol=802.11 \
      security-profile=lab-wpa2 wps-mode=disabled tx-power-mode=all-rates-fixed tx-power=@@TX_POWER@@ \
      default-forwarding=yes disabled=no
} on-error={ :log error "hap: wlan1 config failed" }

/interface bridge port
add bridge=br-lab interface=ether3
add bridge=br-lab interface=wlan1
/interface list member
add list=LAB interface=br-lab
add list=ATK interface=ether4

/ip address
add address=10.10.10.1/24 interface=br-lab comment=LAB
add address=10.20.20.1/24 interface=ether4 comment=ATK
/ip pool
add name=pool-lab ranges=10.10.10.100-10.10.10.199
add name=pool-atk ranges=10.20.20.100-10.20.20.150
/ip dhcp-server
add name=dhcp-lab interface=br-lab address-pool=pool-lab lease-time=1h
add name=dhcp-atk interface=ether4 address-pool=pool-atk lease-time=1h
/ip dhcp-server network
add address=10.10.10.0/24 gateway=10.10.10.1 dns-server=10.10.10.1 comment=LAB
add address=10.20.20.0/24 gateway=10.20.20.1 dns-server=10.20.20.1 comment=ATK
:do { /ip dhcp-server alert add interface=br-lab on-alert=":log warning \"ROGUE-DHCP on br-lab\"" disabled=no } on-error={}

/ip firewall filter
add chain=input action=accept in-interface-list=LAB protocol=udp dst-port=53,67 comment="in: lab dns/dhcp"
add chain=input action=accept in-interface-list=LAB protocol=tcp dst-port=53
add chain=input action=accept in-interface-list=ATK protocol=udp dst-port=53,67 comment="in: atk dns/dhcp"
add chain=input action=accept in-interface-list=ATK protocol=tcp dst-port=53
add chain=forward action=add-src-to-address-list address-list=scanners address-list-timeout=1d \
    protocol=tcp psd=21,3s,3,1 comment="detect: port scan crossing router"
add chain=forward action=accept in-interface-list=ATK out-interface-list=LAB log=yes log-prefix="ATK>LAB " \
    comment="attacker -> targets (new conns logged)"
add chain=forward action=accept in-interface-list=ATK out-interface-list=WAN comment="attacker internet"
add chain=forward action=accept in-interface-list=LAB out-interface-list=WAN disabled=yes \
    comment="toggle: lab-internet"

# Telemetry (no fasttrack anywhere: everything stays visible)
/ip traffic-flow set enabled=yes interfaces=br-lab,ether4 active-flow-timeout=1m inactive-flow-timeout=15s
/ip traffic-flow target add dst-address=@@COLLECTOR_IP@@ port=2055 version=9
:do { /tool sniffer set streaming-enabled=yes streaming-server=@@COLLECTOR_IP@@:37008 filter-interface=br-lab file-name="" } \
  on-error={ :do { /tool sniffer set streaming-enabled=yes streaming-server=@@COLLECTOR_IP@@ filter-interface=br-lab } on-error={} }

# Toggles
/system script
add name=lab-internet-on  source={ /ip firewall filter enable  [find comment="toggle: lab-internet"]; :log info "hap: lab internet ON" }
add name=lab-internet-off source={ /ip firewall filter disable [find comment="toggle: lab-internet"]; :log info "hap: lab internet OFF" }
add name=sniff-start source={ /tool sniffer start; :log info "hap: sniffer streaming to @@COLLECTOR_IP@@" }
add name=sniff-stop  source={ /tool sniffer stop; :log info "hap: sniffer stopped" }
add name=lab-reset   source={ /ip firewall address-list remove [find where list~"scanners|scan-router"]; :log info "hap: detections cleared" }
