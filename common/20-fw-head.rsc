# ---------- firewall head (profiles insert rules after this, tail closes) ----------
/ip firewall filter
add chain=input   action=accept connection-state=established,related,untracked comment="in: est/rel"
add chain=input   action=drop   connection-state=invalid comment="in: invalid"
add chain=input   action=accept protocol=icmp comment="in: icmp"
add chain=input   action=accept in-interface-list=MGMT comment="in: MGMT full access"
add chain=forward action=accept connection-state=established,related,untracked comment="fwd: est/rel"
add chain=forward action=drop   connection-state=invalid comment="fwd: invalid"
add chain=forward action=drop   in-interface-list=!MGMT out-interface-list=MGMT log=yes log-prefix="TO-MGMT " comment="fwd: protect MGMT"
