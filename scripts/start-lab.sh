#!/bin/bash
# Recrée les radios virtuelles et les isole de NetworkManager
modprobe -r mac80211_hwsim 2>/dev/null
modprobe mac80211_hwsim radios=2
sleep 2
nmcli device set wlan0 managed no
nmcli device set wlan1 managed no
rfkill unblock all
ip link set hwsim0 up
iw dev | grep -E "Interface|type"
