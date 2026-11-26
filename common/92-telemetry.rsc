#@if COLLECTOR
# ---------- telemetry to collector laptop @@COLLECTOR_IP@@ ----------
/system logging action
add name=collector target=remote remote=@@COLLECTOR_IP@@ remote-port=514 remote-log-format=syslog syslog-time-format=bsd-syslog syslog-facility=local0
/system logging
add topics=firewall action=collector
add topics=account  action=collector
add topics=critical action=collector
add topics=error    action=collector
add topics=warning  action=collector
add topics=wireless action=collector
add topics=dhcp     action=collector
add topics=script   action=collector
#@endif
