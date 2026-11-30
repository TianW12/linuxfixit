#!/bin/bash
# Runs as root (pkexec) from the "Check for updates" button.
# Asks our own APT repository for a newer linuxfixit and installs it.
set -euo pipefail

LIST="/etc/apt/sources.list.d/linuxfixit.list"
SETUP="/usr/share/linuxfixit/setup-repo.sh"

if ! installed=$(dpkg-query -W -f='${Version}' linuxfixit 2>/dev/null) || [ -z "$installed" ]; then
    echo "LinuxFixIt is not installed as a package on this PC, so it cannot update itself."
    exit 1
fi
echo "Installed version: $installed"

# First time on this PC: subscribe to the update address.
if [ ! -f "$LIST" ]; then
    if [ ! -f "$SETUP" ]; then
        echo "This PC does not know the update address yet, and $SETUP is missing."
        exit 1
    fi
    echo "This PC does not know the update address yet. Setting it up..."
    bash "$SETUP" > /dev/null
fi

echo "Checking for a newer version..."
# Refresh ONLY our repository: quick, and other broken repos cannot get in the way.
apt-get update \
    -o Dir::Etc::sourcelist="$LIST" \
    -o Dir::Etc::sourceparts="-" \
    -o APT::Get::List-Cleanup="0" > /dev/null

newest=$(apt-cache policy linuxfixit | awk '/Candidate:/ {print $2}')

if [ -n "$newest" ] && dpkg --compare-versions "$newest" gt "$installed"; then
    echo "New version found: $newest. Installing..."
    DEBIAN_FRONTEND=noninteractive apt-get install -y --only-upgrade linuxfixit
    echo ""
    echo "Updated to $newest. Close LinuxFixIt and open it again to use the new version."
else
    echo "You already have the newest version."
fi
