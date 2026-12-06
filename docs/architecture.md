# Architecture du lab

```
 wlan1 (station)            wlan0 (point d'accès)           RADIUS
 wpa_supplicant  <--Wi-Fi-->    hostapd       <--UDP 1812-->  FreeRADIUS
 (client EAP)       virtuel    (authenticator)  127.0.0.1     (serveur d'authentification)
```

Le Wi-Fi est simulé par le module noyau `mac80211_hwsim` (2 radios virtuelles) : aucun matériel n'est nécessaire.

## Étapes d'une connexion (WPA2-Enterprise, PEAP/MSCHAPv2)
1. **Découverte** : la station trouve le SSID `ENTERPRISE-WLAN` et s'associe.
2. **Authentification EAP** : tunnel TLS (certificat serveur vérifié avec `ca.pem`), puis login/mot de passe dans le tunnel.
3. **4-way handshake** : ANonce, SNonce + MIC, GTK, confirmation. Les clés sont installées.
4. **Données** : trafic chiffré (CCMP / AES).

Le point d'accès ne connaît aucun mot de passe : il relaie tout au serveur RADIUS.
