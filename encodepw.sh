#!/bin/sh
#######################################################################
# encodepw.sh - store the Pi-Star password for resetpw.sh and
# updatepiconfig.sh, Base64 encoded (encoding only, not encryption).
# Runs on Pi-Star 4 (dash) and Pi-Star 5 (BusyBox sh).
#
# Stored in /home/pi-star/TGIFSpot/profiles/pspass, root only:
#   - not /etc (Pi-Star 5 rebuilds /etc at every reboot)
#   - not TGIFSpot itself (TGIFSpot/* is copied to GitHub)
#
# VE3RD  /etc/pspass -> TGIFSpot/profiles/pspass, plain sh   2026-12-08
#######################################################################
PSPASS=/home/pi-star/TGIFSpot/profiles/pspass

sudo mount -o remount,rw / 2>/dev/null

echo "Please enter your pi-star password (ie raspberry):"
read user_input

# Empty input: use the default
if [ -z "$user_input" ]; then
    user_input=raspberry
    echo "Using raspberry"
fi

echo "Encoding '$user_input'..."
encoded=$(printf '%s' "$user_input" | base64)

sudo mkdir -p "${PSPASS%/*}"
echo "$encoded" | sudo tee "$PSPASS" >/dev/null
sudo chmod 600 "$PSPASS"
echo "Password Encoded and Stored"
