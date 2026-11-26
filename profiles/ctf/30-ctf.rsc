# =================== PROFILE: ctf ===================
# STU 10.30.30.0/24 : wlan1 "@@CTF_SSID@@" + ether4 (wired seats via switch)
# LAB 10.10.10.0/24 : ether3 -> challenge VMs / CTFd on the teacher laptop
/interface ethernet
set [find default-name=ether3] comment="CTF challenge VMs"
set [find default-name=ether4] comment="STU wired seats"
/interface bridge add name=br-stu protocol-mode=rstp comment="STU: students"
/interface list
add name=STU
add name=LAB

/interface wireless security-profiles
add name=students mode=dynamic-keys authentication-types=wpa2-psk unicast-ciphers=aes-ccm group-ciphers=aes-ccm \
    wpa2-pre-shared-key="@@CTF_PSK@@" management-protection=allowed
:do {
  /interface wireless set [find default-name=wlan1] mode=ap-bridge band=2ghz-b/g/n channel-width=20mhz \
      frequency=auto ssid="@@CTF_SSID@@" country="@@COUNTRY@@" installation=indoor wireless-protocol=802.11 \
      security-profile=students wps-mode=disabled tx-power-mode=all-rates-fixed tx-power=@@TX_POWER@@ \
      default-forwarding=no max-station-count=@@CTF_MAX_STATIONS@@ disabled=no
} on-error={ :log error "hap: ctf wireless config failed" }

/interface bridge port
add bridge=br-stu interface=wlan1 horizon=1
add bridge=br-stu interface=ether4
/interface list member
add list=STU interface=br-stu
add list=LAB interface=ether3

/ip address
add address=10.30.30.1/24 interface=br-stu comment=STU
add address=10.10.10.1/24 interface=ether3 comment=LAB
/ip pool
add name=pool-stu ranges=10.30.30.100-10.30.30.199
add name=pool-lab ranges=10.10.10.100-10.10.10.150
/ip dhcp-server
add name=dhcp-stu interface=br-stu address-pool=pool-stu lease-time=3h
add name=dhcp-lab interface=ether3 address-pool=pool-lab lease-time=3h

# ---- CHALLENGE R1: flag in DHCP option 224 ----
/ip dhcp-server option add name=ctf-flag code=224 value="'@@CTF_FLAG_DHCP@@'"
/ip dhcp-server network
add address=10.30.30.0/24 gateway=10.30.30.1 dns-server=10.30.30.1 domain=ctf.lab dhcp-option=ctf-flag comment=STU
add address=10.10.10.0/24 gateway=10.10.10.1 dns-server=10.10.10.1 domain=ctf.lab comment=LAB

# ---- CHALLENGES R2/R3: DNS ----
/ip dns static
add name=ctf.lab            address=10.10.10.10 comment="CTFd scoreboard"
add name=flag.ctf.lab       type=TXT text="@@CTF_FLAG_DNS@@" comment="R2"
add name=intranet.ctf.lab   address=10.10.10.20
add name=backup-old.ctf.lab address=10.10.10.66 comment="R3: find with a DNS wordlist"

# ---- CHALLENGE R4: SNMP default community ----
:do {
  /snmp set enabled=yes contact="@@CTF_FLAG_SNMP@@" location="@@CTF_ROOM@@"
  /snmp community set [find default=yes] read-access=yes write-access=no addresses=10.30.30.0/24
} on-error={ :log error "hap: snmp config failed" }

# ---- fair share per student ----
/queue type
add name=pcq-stu-down kind=pcq pcq-classifier=dst-address pcq-rate=@@CTF_RATE@@
add name=pcq-stu-up   kind=pcq pcq-classifier=src-address pcq-rate=@@CTF_RATE@@
/queue simple add name=students target=10.30.30.0/24 queue=pcq-stu-up/pcq-stu-down max-limit=@@CTF_TOTAL@@/@@CTF_TOTAL@@

# ---- firewall ----
/ip firewall filter
add chain=input action=accept in-interface-list=STU protocol=udp dst-port=53,67,161 comment="in: stu dns/dhcp/snmp"
add chain=input action=accept in-interface-list=STU protocol=tcp dst-port=53
add chain=input action=accept in-interface-list=LAB protocol=udp dst-port=53,67 comment="in: lab dns/dhcp"
add chain=input action=accept in-interface-list=LAB protocol=tcp dst-port=53
# CHALLENGE R5: port knocking @@CTF_KNOCK1@@ -> @@CTF_KNOCK2@@ -> @@CTF_KNOCK3@@
add chain=input action=add-src-to-address-list in-interface-list=STU protocol=tcp dst-port=@@CTF_KNOCK1@@ \
    address-list=knock1 address-list-timeout=15s comment="R5 knock 1"
add chain=input action=add-src-to-address-list in-interface-list=STU protocol=tcp dst-port=@@CTF_KNOCK2@@ \
    src-address-list=knock1 address-list=knock2 address-list-timeout=15s comment="R5 knock 2"
add chain=input action=add-src-to-address-list in-interface-list=STU protocol=tcp dst-port=@@CTF_KNOCK3@@ \
    src-address-list=knock2 address-list=knocked address-list-timeout=5m comment="R5 knock 3 -> unlocked"
add chain=forward action=drop in-interface-list=STU protocol=tcp dst-address=@@CTF_KNOCK_TARGET_IP@@ \
    dst-port=@@CTF_KNOCK_TARGET_PORT@@ src-address-list=!knocked comment="R5 knock-protected service"
add chain=forward action=drop in-interface-list=STU disabled=yes comment="toggle: pause"
add chain=forward action=add-src-to-address-list address-list=scanners address-list-timeout=1h \
    protocol=tcp psd=21,3s,3,1 comment="detect: port scan crossing router"
add chain=forward action=accept in-interface-list=STU out-interface-list=LAB log=yes log-prefix="STU>LAB " comment="students -> challenges"
add chain=forward action=accept in-interface-list=STU out-interface-list=WAN disabled=yes comment="toggle: internet"
add chain=forward action=accept in-interface-list=LAB out-interface-list=WAN disabled=yes comment="toggle: lab-internet"

# ---- telemetry ----
/ip traffic-flow set enabled=yes interfaces=br-stu,ether3 active-flow-timeout=1m inactive-flow-timeout=15s
/ip traffic-flow target add dst-address=@@COLLECTOR_IP@@ port=2055 version=9
:do { /tool sniffer set streaming-enabled=yes streaming-server=@@COLLECTOR_IP@@:37008 filter-interface=ether3 file-name="" } \
  on-error={ :do { /tool sniffer set streaming-enabled=yes streaming-server=@@COLLECTOR_IP@@ filter-interface=ether3 } on-error={} }

# ---- toggles ----
/system script
add name=ctf-pause  comment="freeze: students lose access to challenges" source={ /ip firewall filter enable  [find comment="toggle: pause"]; :log warning "CTF: PAUSED" }
add name=ctf-resume source={ /ip firewall filter disable [find comment="toggle: pause"]; :log warning "CTF: resumed" }
add name=ctf-internet-on  source={ /ip firewall filter enable  [find comment="toggle: internet"]; :log warning "CTF: student internet ON" }
add name=ctf-internet-off source={ /ip firewall filter disable [find comment="toggle: internet"]; :log warning "CTF: student internet OFF" }
add name=ctf-lab-internet-on  source={ /ip firewall filter enable  [find comment="toggle: lab-internet"]; :log warning "CTF: lab internet ON" }
add name=ctf-lab-internet-off source={ /ip firewall filter disable [find comment="toggle: lab-internet"]; :log warning "CTF: lab internet OFF" }
add name=ctf-reset comment="between sessions" source={
  /ip firewall address-list remove [find where list~"knock|scanners|scan-router"]
  /ip dhcp-server lease remove [find where dynamic and server="dhcp-stu"]
  :log info "CTF: session reset done"
}
add name=ctf-students comment="list connected students" source={
  :foreach l in=[/ip dhcp-server lease find where server="dhcp-stu"] do={
    :put ([/ip dhcp-server lease get $l address] . "  " . [/ip dhcp-server lease get $l mac-address] . "  " . \
      [:tostr [/ip dhcp-server lease get $l host-name]])
  }
}
add name=sniff-start source={ /tool sniffer start; :log info "hap: sniffer streaming (LAB side)" }
add name=sniff-stop  source={ /tool sniffer stop; :log info "hap: sniffer stopped" }
