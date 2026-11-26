# ---------- firewall tail ----------
/ip firewall filter
add chain=input   action=add-src-to-address-list address-list=scan-router address-list-timeout=1d \
    protocol=tcp psd=21,3s,3,1 comment="detect: port scan against router"
add chain=input   action=log log-prefix="IN-DROP " limit=30/1m,10:packet comment="in: log drops"
add chain=input   action=drop comment="in: default drop"
add chain=forward action=accept in-interface-list=MGMT comment="fwd: MGMT reaches everything"
add chain=forward action=log log-prefix="FWD-DROP " limit=30/1m,10:packet comment="fwd: log drops"
add chain=forward action=drop comment="fwd: default drop"
/ip firewall nat add chain=srcnat action=masquerade out-interface-list=WAN comment="NAT to uplinks"
