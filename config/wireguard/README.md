Put your WireGuard client config here as `home.conf` (wg-quick format). It's gitignored.

Use a **dedicated peer for the hAP** on your home server: its own key pair and tunnel IP.
Don't reuse your phone's or laptop's config, because two devices with the same key keep kicking each other off.

Supported: `[Interface]` PrivateKey, Address (IPv4), DNS, MTU; first `[Peer]` PublicKey, PresharedKey,
Endpoint, AllowedIPs, PersistentKeepalive. AllowedIPs containing `0.0.0.0/0` gives a full tunnel with a kill switch.
Anything else gives a split tunnel (routes only for AllowedIPs).
