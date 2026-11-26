# ---------- hardening ----------
# Each step is retried once and never aborts the deploy (a boot-time service change timed out once on 7.25).
:do { /ip service set [find name~"telnet|ftp|www|api"] disabled=yes } on-error={ :delay 3s; :do { /ip service set [find name~"telnet|ftp|www|api"] disabled=yes } on-error={ :log error "hap: hardening step failed: /ip service" } }
:do { /ip service set ssh    available-from=10.99.0.0/24 } on-error={ :delay 3s; :do { /ip service set ssh    available-from=10.99.0.0/24 } on-error={ :log error "hap: hardening step failed: /ip service" } }
:do { /ip service set winbox available-from=10.99.0.0/24 } on-error={ :delay 3s; :do { /ip service set winbox available-from=10.99.0.0/24 } on-error={ :log error "hap: hardening step failed: /ip service" } }
:do { /ip ssh set strong-crypto=yes } on-error={ :delay 3s; :do { /ip ssh set strong-crypto=yes } on-error={ :log error "hap: hardening step failed: /ip ssh" } }
:do { /ip neighbor discovery-settings set discover-interface-list=MGMT } on-error={ :delay 3s; :do { /ip neighbor discovery-settings set discover-interface-list=MGMT } on-error={ :log error "hap: hardening step failed: /ip neighbor discovery-settings" } }
:do { /tool mac-server set allowed-interface-list=MGMT } on-error={ :delay 3s; :do { /tool mac-server set allowed-interface-list=MGMT } on-error={ :log error "hap: hardening step failed: /tool mac-server" } }
:do { /tool mac-server mac-winbox set allowed-interface-list=MGMT } on-error={ :delay 3s; :do { /tool mac-server mac-winbox set allowed-interface-list=MGMT } on-error={ :log error "hap: hardening step failed: /tool mac-server mac-winbox" } }
:do { /tool mac-server ping set enabled=no } on-error={ :delay 3s; :do { /tool mac-server ping set enabled=no } on-error={ :log error "hap: hardening step failed: /tool mac-server ping" } }
:do { /tool bandwidth-server set enabled=no } on-error={ :delay 3s; :do { /tool bandwidth-server set enabled=no } on-error={ :log error "hap: hardening step failed: /tool bandwidth-server" } }
:do { /ip proxy set enabled=no } on-error={ :delay 3s; :do { /ip proxy set enabled=no } on-error={ :log error "hap: hardening step failed: /ip proxy" } }
:do { /ip socks set enabled=no } on-error={ :delay 3s; :do { /ip socks set enabled=no } on-error={ :log error "hap: hardening step failed: /ip socks" } }
:do { /ip upnp set enabled=no } on-error={ :delay 3s; :do { /ip upnp set enabled=no } on-error={ :log error "hap: hardening step failed: /ip upnp" } }
:do { /ip cloud set ddns-enabled=auto update-time=no } on-error={ :delay 3s; :do { /ip cloud set ddns-enabled=auto update-time=no } on-error={ :log error "hap: hardening step failed: /ip cloud" } }
:do { /ip settings set tcp-syncookies=yes rp-filter=loose } on-error={ :delay 3s; :do { /ip settings set tcp-syncookies=yes rp-filter=loose } on-error={ :log error "hap: hardening step failed: /ip" } }
