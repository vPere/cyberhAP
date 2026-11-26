# ---------- hardening ----------
/ip service set [find name~"telnet|ftp|www|api"] disabled=yes
/ip service set ssh    available-from=10.99.0.0/24
/ip service set winbox available-from=10.99.0.0/24
:do { /ip ssh set strong-crypto=yes } on-error={}
/ip neighbor discovery-settings set discover-interface-list=MGMT
/tool mac-server set allowed-interface-list=MGMT
/tool mac-server mac-winbox set allowed-interface-list=MGMT
/tool mac-server ping set enabled=no
/tool bandwidth-server set enabled=no
/ip proxy set enabled=no
/ip socks set enabled=no
/ip upnp set enabled=no
/ip cloud set ddns-enabled=auto update-time=no
/ip settings set tcp-syncookies=yes rp-filter=loose
