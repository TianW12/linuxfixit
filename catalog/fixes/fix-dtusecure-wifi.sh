#!/usr/bin/env bash

# The shebang — tells the system "run this file with bash." /usr/bin/env bash finds bash wherever it's installed.

# Three safety switches so the script fails loudly instead of silently doing the wrong thing:

# -e → stop immediately if any command fails.
# -u → error if you use a variable that was never set (catches typos).
# -o pipefail → if any command in a pipe fails, the whole pipe counts as failed.

set -euo pipefail

# Every DTU Wi-Fi network that logs in with your DTU password.
# The KDE Wallet prompt comes back if ANY of them still keeps its password
# in the wallet. Fixing only DTUsecure is not enough: when eduroam connects
# first, it asks the wallet for its password and the prompt appears again.
CONNS=("DTUsecure" "eduroam")

# The network we want to win when several are in range.
MAIN="DTUsecure"

# Returns success if a saved connection with exactly this name exists.
connection_exists() {
  nmcli -g NAME connection show | grep -Fxq "$1"
}

# 1. Ask for the password via a GUI box — NOTHING is stored in this file
# kdialog --password "..." → pops the GUI password box.
# $( ... ) → command substitution: runs the command and captures its output.
# || exit 1 → "or exit": if you click Cancel, the script stops cleanly.
# [ -z "$PASSWORD" ] → "is the password empty?" — never store a blank password.
PASSWORD="$(kdialog --password "Enter your DTU password (used for DTUsecure and eduroam):")" || exit 1
if [ -z "$PASSWORD" ]; then
  echo "No password entered — aborting."
  exit 1
fi

# 2. Move each secret OUT of KDE Wallet into NetworkManager's root-only system file
# password-flags 0 = "NetworkManager stores it itself", not the wallet.
# This is the line that kills the wallet prompt — it must be done for every network.
FIXED=0
for CONN in "${CONNS[@]}"; do
  if ! connection_exists "$CONN"; then
    echo "• ${CONN}: not saved on this laptop — skipped."
    continue
  fi
  nmcli connection modify "$CONN" \
    802-1x.password-flags 0 \
    802-1x.password "$PASSWORD"
  # Read the flag back so we report what is really stored, not what we hoped.
  FLAGS="$(nmcli -g 802-1x.password-flags connection show "$CONN")"
  echo "• ${CONN}: password now stored by the system (flags: ${FLAGS})."
  FIXED=$((FIXED + 1))
done
unset PASSWORD   # don't leave it lying in memory

if [ "$FIXED" -eq 0 ]; then
  echo "Found neither DTUsecure nor eduroam. Connect to DTUsecure once by hand, then run this again."
  exit 1
fi

# 3. Decide who wins when several networks are in range
# Higher autoconnect-priority wins (default is 0).
# DTUsecure 10 > eduroam 5 → the laptop picks DTUsecure on campus.
if connection_exists "$MAIN"; then
  nmcli connection modify "$MAIN" connection.autoconnect-priority 10
fi
if connection_exists "eduroam"; then
  nmcli connection modify eduroam connection.autoconnect-priority 5
fi
# Stop the open guest network from stealing the connection.
if connection_exists "DTUguest"; then
  nmcli connection modify DTUguest connection.autoconnect no
fi

# 4. Reconnect now, and say honestly whether it worked
if connection_exists "$MAIN"; then
  if nmcli connection up "$MAIN"; then
    echo "Done — ${MAIN} is connected. It will connect at startup with no wallet prompt."
  else
    echo "Settings saved, but ${MAIN} did not connect right now."
    echo "Check that your password is correct and that you are on campus, then run this again."
    exit 1
  fi
else
  echo "Done — eduroam will connect at startup with no wallet prompt."
fi
