#!/bin/bash
# =====================================================================
#  RADIUS WLAN DEMO  -  one terminal, 5 steps, YOU type the credentials
#  Usage:  sudo ~/radius-lab/scripts/demo_final.sh
# =====================================================================

if [ "$EUID" -ne 0 ]; then
  echo "Run with: sudo $0"
  exit 1
fi

USERHOME=$(getent passwd "${SUDO_USER:-root}" | cut -d: -f6)
DIR="$USERHOME/radius-lab"
HCONF="$DIR/conf/hostapd.conf"
[ -f "$HCONF" ] || HCONF="$DIR/hostapd.conf"
RLOG="/tmp/radius.log"
WLOG="/tmp/wpa_demo.log"
CONF="/tmp/wpa_demo.conf"
USERS="/etc/raddb/mods-config/files/authorize"

B=$'\e[1;34m'; G=$'\e[1;32m'; R=$'\e[1;31m'; Y=$'\e[1;33m'; D=$'\e[0;90m'; N=$'\e[0m'

title() {
  clear
  echo "${B}============================================================${N}"
  echo "${B}  $1${N}"
  echo "${B}============================================================${N}"
  echo
  echo "${Y}$2${N}"
  echo
}
ok()    { echo "${G}[OK] $1${N}"; }
ko()    { echo "${R}[X]  $1${N}"; }
show()  { echo "${D}\$ $*${N}"; }
pause() { echo; read -r -p "${D}[Press Enter to continue]${N} " _; }

# Text input (username)
ask() {
  local v
  while true; do
    read -r -p "$1: " v
    case "$v" in
      "")                         echo "  Empty. Try again." ;;
      *[\"\$\\\`[:space:]]*)      echo "  No spaces, quotes, \$ or backslash please." ;;
      *)                          break ;;
    esac
  done
  printf -v "$2" '%s' "$v"
}

# Password input: each key shows as *
ask_pass() {
  local prompt="$1" pw ch
  while true; do
    pw=""
    printf "%s: " "$prompt"
    while IFS= read -r -s -n1 ch; do
      [ -z "$ch" ] && break
      if [ "$ch" = $'\x7f' ] || [ "$ch" = $'\b' ]; then
        if [ -n "$pw" ]; then pw="${pw%?}"; printf '\b \b'; fi
      else
        pw+="$ch"; printf '*'
      fi
    done
    echo
    case "$pw" in
      "")                         echo "  Empty. Try again." ;;
      *[\"\$\\\`[:space:]]*)      echo "  No spaces, quotes, \$ or backslash please." ;;
      *)                          break ;;
    esac
  done
  printf -v "$2" '%s' "$pw"
}

# New password: typed twice, must match
ask_new_pass() {
  local p1 p2
  while true; do
    ask_pass "New password" p1
    ask_pass "Confirm password" p2
    if [ "$p1" = "$p2" ]; then
      break
    fi
    ko "Passwords do not match. Try again."
  done
  printf -v "$1" '%s' "$p1"
}

user_exists() {
  awk -v u="$1" '$1==u {f=1} END {exit !f}' "$USERS"
}

last_log() {
  grep -E "$1" "$RLOG" 2>/dev/null | tail -1
}

stop_station() { pkill -f "wpa_supplicant.*-i wlan1" 2>/dev/null; sleep 1; }

start_radius() {
  : > "$RLOG"; chmod 666 "$RLOG"
  stdbuf -oL radiusd -X > "$RLOG" 2>&1 &
  for i in $(seq 1 20); do
    grep -q "Ready to process requests" "$RLOG" && return 0
    sleep 1
  done
  return 1
}

cleanup() {
  stop_station
  pkill -x hostapd 2>/dev/null
  pkill -x radiusd 2>/dev/null
  rm -f "$CONF" "$WLOG"
  sleep 1
}
trap cleanup EXIT
trap 'exit 130' INT

show_handshake() {
  echo "${B}How the connection was built:${N}"
  echo
  echo "  Phase 1  Discovery        The station finds the network and associates."
  echo "  Phase 2  Authentication   EAP: TLS tunnel, then login and password inside."
  echo "  Phase 3  4-way handshake  The AP and the station create the keys:"
  echo "             Message 1  AP  -> STA   random number of the AP (ANonce)"
  echo "             Message 2  STA -> AP    random number of the STA (SNonce) + proof (MIC)"
  echo "             Message 3  AP  -> STA   group key (GTK), encrypted"
  echo "             Message 4  STA -> AP    confirmation: keys installed"
  echo "  Phase 4  Data             Traffic is encrypted (CCMP / AES)."
  echo
  echo "Seen in the station log:"
  grep -E "Associated with|CTRL-EVENT-EAP-STARTED|CTRL-EVENT-EAP-PEER-CERT|CTRL-EVENT-EAP-SUCCESS|RX message 1 of 4-Way|Sending EAPOL-Key 2/4|RX message 3 of 4-Way|Sending EAPOL-Key 4/4|Key negotiation completed" "$WLOG" 2>/dev/null | awk '!s[$0]++' | cut -c1-110
}

try_login() {
  local U="$1" P="$2" T="$3" L0
  L0=$(wc -l < "$RLOG")
  stop_station
  : > "$WLOG"; chmod 600 "$WLOG"
  cat > "$CONF" << EOT
ctrl_interface=/var/run/wpa_supplicant
network={
    ssid="ENTERPRISE-WLAN"
    key_mgmt=WPA-EAP
    eap=PEAP
    anonymous_identity="anonymous@lab.tn"
    identity="$U"
    password="$P"
    phase2="auth=MSCHAPV2"
    ca_cert="/etc/raddb/certs/ca.pem"
}
EOT
  chmod 600 "$CONF"
  show "wpa_supplicant -i wlan1 -c <config for $U>"
  stdbuf -oL wpa_supplicant -d -i wlan1 -c "$CONF" > "$WLOG" 2>&1 &
  echo "Connecting, please wait..."
  for i in $(seq 1 "$T"); do
    wpa_cli -i wlan1 status 2>/dev/null | grep -q "wpa_state=COMPLETED" && break
    tail -n +$((L0 + 1)) "$RLOG" | grep -qE "Login incorrect|Sent Access-Reject" && break
    sleep 1
  done
  sleep 1
  echo
  if wpa_cli -i wlan1 status 2>/dev/null | grep -q "wpa_state=COMPLETED"; then
    ok "ACCESS GRANTED: the station is connected as '$U'"
    echo
    echo "Station side (all phases done):"
    wpa_cli -i wlan1 status | grep "^wpa_state"
    echo
    echo "Access point side:"
    iw dev wlan0 station dump | grep -E "^[[:space:]]*(authenticated|associated|authorized):"
    echo
    echo "Server side:"
    last_log "Login OK|Sent Access-Accept"
    echo
    show_handshake
    return 0
  else
    ko "ACCESS DENIED: the station is NOT connected"
    echo
    wpa_cli -i wlan1 status 2>/dev/null | grep "^wpa_state"
    echo
    echo "Server side:"
    last_log "Login incorrect|Sent Access-Reject"
    return 1
  fi
}

# =====================================================================
title "Step 0/5 - Preparation" "I create a virtual Wi-Fi. No hardware needed."
stop_station
pkill -x hostapd 2>/dev/null
pkill -x radiusd 2>/dev/null
sleep 1
show "modprobe mac80211_hwsim radios=2"
modprobe -r mac80211_hwsim 2>/dev/null
modprobe mac80211_hwsim radios=2
sleep 2
nmcli device set wlan0 managed no 2>/dev/null
nmcli device set wlan1 managed no 2>/dev/null
rfkill unblock all
echo
if iw dev | grep -q "Interface wlan0" && iw dev | grep -q "Interface wlan1"; then
  ok "wlan0 (access point) and wlan1 (station) are ready"
else
  ko "Virtual Wi-Fi not created. Try: sudo zypper install kernel-default-extra"
  exit 1
fi
pause

# =====================================================================
title "Step 1/5 - The RADIUS server" "This is the heart of the project. It decides who can enter."
echo "Before starting it, here is what I configured."
echo
echo "${B}1) The access point is a RADIUS client${N}   (clients.conf)"
sed -n '/^client localhost {/,/^}/p' /etc/raddb/clients.conf | grep -vE '^[[:space:]]*#' | grep -E "client localhost|ipaddr|secret"
echo "   The access point may ask the server. They share a secret."
echo
echo "${B}2) The users${N}   (authorize)"
grep -E '^[A-Za-z0-9_.@-]+[[:space:]]+Cleartext-Password' "$USERS" | sed 's/"[^"]*"/"******"/'
echo "   The list of users. Passwords are hidden."
echo
echo "${B}3) The method${N}   (mods-enabled/eap)"
grep -m1 "default_eap_type" /etc/raddb/mods-enabled/eap
echo "   PEAP: a TLS tunnel, then the password inside."
echo
echo "${B}4) The certificates${N}   (certs/)"
ls /etc/raddb/certs | grep -E "^(ca|server)\.pem$"
echo "   The server proves who it is with its certificate."
pause
title "Step 1/5 - The RADIUS server" "Now I start it."
show "radiusd -X"
if start_radius; then
  ok "RADIUS server is ready (port 1812)"
else
  ko "RADIUS server did not start. Last log lines:"
  tail -8 "$RLOG"
  exit 1
fi
echo
echo "Users known by the server (passwords hidden):"
grep -E '^[A-Za-z0-9_.@-]+[[:space:]]+Cleartext-Password' "$USERS" | sed 's/"[^"]*"/"******"/'
pause

# =====================================================================
title "Step 2/5 - The access point" "The access point broadcasts the Wi-Fi. It knows no password. It asks the server."
show "hostapd hostapd.conf"
hostapd -B "$HCONF" >/dev/null 2>&1
for i in $(seq 1 15); do
  iw dev wlan0 info 2>/dev/null | grep -q "type AP" && break
  sleep 1
done
if iw dev wlan0 info 2>/dev/null | grep -q "type AP"; then
  ok "Access point is on"
  iw dev wlan0 info | grep -E "ssid|channel"
else
  ko "Access point did not start. Check $HCONF"
  exit 1
fi
pause

# =====================================================================
title "Step 3/5 - Choose a user" "Create a new user, or use an existing one."
while true; do
  echo "  1) Create a NEW user"
  echo "  2) Use an EXISTING user"
  echo
  read -r -p "Your choice [1/2]: " CH
  case "$CH" in
    1|2) break ;;
    *)   ko "Type 1 or 2."; echo ;;
  esac
done
echo
if [ "$CH" = "1" ]; then
  while true; do
    ask "New username" NU
    if ! [[ "$NU" =~ ^[A-Za-z0-9_.@-]+$ ]]; then
      ko "Use only letters, digits and . _ @ -"
      continue
    fi
    if user_exists "$NU"; then
      ko "User '$NU' already exists. Choose another name."
      continue
    fi
    break
  done
  ask_new_pass NP
  sed -i "1i $NU  Cleartext-Password := \"$NP\"" "$USERS"
  echo
  ok "User '$NU' saved in the user file (permanent)"
  echo
  echo "The server reads its user list at startup: I restart it."
  stop_station
  pkill -x radiusd 2>/dev/null
  sleep 1
  if start_radius; then
    ok "RADIUS server restarted"
  else
    ko "RADIUS server did not restart. Last log lines:"
    tail -8 "$RLOG"
    exit 1
  fi
  echo
  echo "Users known by the server (passwords hidden):"
  grep -E '^[A-Za-z0-9_.@-]+[[:space:]]+Cleartext-Password' "$USERS" | sed 's/"[^"]*"/"******"/'
else
  echo "Existing users (passwords hidden):"
  grep -E '^[A-Za-z0-9_.@-]+[[:space:]]+Cleartext-Password' "$USERS" | sed 's/"[^"]*"/"******"/'
  echo
  echo "You will type the username and its password in the next steps."
fi
pause

# =====================================================================
title "Step 4/5 - Test the server alone" "Right password: accepted. Wrong password: rejected."
echo "Test a user with the RIGHT password, then with a WRONG password."
while true; do
  echo
  ask "Username" U
  ask_pass "Password" P
  show "radtest $U ****** 127.0.0.1 0 testing123"
  out=$(radtest "$U" "$P" 127.0.0.1 0 testing123 0 127.0.0.1 2>&1 | grep Received)
  case "$out" in
    *Accept*) ok "$out" ;;
    *Reject*) ko "$out" ;;
    *)        ko "No answer from the server" ;;
  esac
  echo
  read -r -p "Test another one? [y/N] " a
  case "$a" in [Yy]*) ;; *) break ;; esac
done
pause

# =====================================================================
title "Step 5/5 - Wi-Fi access request" "The station asks for access. The server decides."
echo "Type a username and a password."
echo "Use the right password first, then a wrong one."
while true; do
  echo
  ask "Username" U
  ask_pass "Password" P
  echo
  try_login "$U" "$P" 25
  echo
  read -r -p "Try another access? [y/N] " a
  case "$a" in [Yy]*) ;; *) break ;; esac
done
pause

# =====================================================================
title "Summary" "Three sentences to remember."
echo "  1. The access point knows no password."
echo "  2. The RADIUS server decides who enters."
echo "  3. Right password: access. Wrong password: refused."
echo
echo "Everything will now be stopped. Users you created are saved."
pause
