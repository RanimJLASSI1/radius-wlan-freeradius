# radius-lab : WPA2-Enterprise avec FreeRADIUS (lab virtuel)

Démonstration d'un réseau Wi-Fi d'entreprise (802.1X / PEAP-MSCHAPv2) entièrement simulé sur une seule machine Linux, avec :
- **FreeRADIUS** : serveur d'authentification ;
- **hostapd** : point d'accès (`wlan0`) ;
- **wpa_supplicant** : station cliente (`wlan1`) ;
- **mac80211_hwsim** : radios Wi-Fi virtuelles.

> ⚠️ Lab pédagogique. Les identifiants (`alice` / `alice123`, secret `testing123`) et les certificats « Example Inc. » sont des valeurs de **test** : ne jamais les utiliser en production.

## Structure
| Dossier | Contenu |
|---|---|
| `conf/` | `hostapd.conf`, `wpa_supplicant.conf` |
| `config-radius/` | `ca.pem`, `server.crt` + exemples d'extraits de config FreeRADIUS (`examples/`) |
| `scripts/` | `start-lab.sh` (radios virtuelles), `demo_final.sh` (démo guidée en 5 étapes) |
| `docs/` | Architecture et déroulement d'une connexion |
| `evidence/` | Captures et logs nettoyés |


## Prérequis
Linux (testé sous openSUSE) avec : `freeradius`, `hostapd`, `wpa_supplicant`, `iw`, `NetworkManager (nmcli)`, `rfkill`, et le module `mac80211_hwsim` (paquet `kernel-default-extra` sous openSUSE). Droits root requis.

## Installation
1. Copier le dépôt dans `~/radius-lab`.
2. Copier les certificats : `sudo cp config-radius/ca.pem config-radius/server.crt /etc/raddb/certs/` (la clé privée du serveur reste sur la machine, elle n'est pas dans ce dépôt).
3. Appliquer les extraits de `config-radius/examples/` dans `/etc/raddb/` (`clients.conf`, `mods-config/files/authorize`, `mods-enabled/eap`).

## Utilisation
```bash
sudo ~/radius-lab/scripts/demo_final.sh
```
La démo : 0) création du Wi-Fi virtuel, 1) serveur RADIUS, 2) point d'accès, 3) choix/création d'un utilisateur, 4) test `radtest`, 5) connexion Wi-Fi (bon puis mauvais mot de passe).

## Notes
- Les certificats de test expirent le **23 janvier 2027** : à régénérer (`/etc/raddb/certs`, `make`) après cette date.
- Ne jamais publier `server.key` (déjà exclu par `.gitignore`).
