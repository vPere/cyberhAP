# Runs BEFORE the common firewall head: a transparent tap must pass everything,
# including mid-stream ("invalid") connections that existed before the tap was inserted.
/interface ethernet
set [find default-name=ether3] comment="TAP side A"
set [find default-name=ether4] comment="TAP side B"
/interface bridge add name=br-tap protocol-mode=none comment="inline tap ether3<->ether4 (no IP)"
/interface bridge port
add bridge=br-tap interface=ether3
add bridge=br-tap interface=ether4
/ip firewall filter
add chain=forward action=accept in-interface=br-tap comment="tap: pass all bridged traffic"
