#!/bin/sh
#################################################################
#  Flash a TFT file into the Nextion screen                      #
#  VE3RD  (Alpine / BusyBox port)                                #
#  Everything it needs is in this folder; only the NX*.tft is    #
#  read from TGIFSpot.                                           #
#################################################################
ver="20261128"

SCRIPTDIR=$(cd "$(dirname "$0")" && pwd)
PY="$SCRIPTDIR/nextionP5.py"
TFTDIR=/home/pi-star/TGIFSpot
PORT=/dev/ttyUSB0

command -v dialog >/dev/null || { echo "Missing dialog:  sudo apk add dialog"; exit 1; }
python3 -c "import serial" 2>/dev/null || { echo "Missing pyserial:  sudo apk add py3-pyserial"; exit 1; }
[ -f "$PY" ] || { echo "Missing $PY"; exit 1; }
[ -e "$PORT" ] || { echo "Serial port $PORT not found"; exit 1; }

[ -f ~/.dialogrc ] || dialog --create-rc ~/.dialogrc
sed -i '/use_colors = /c\use_colors = ON' ~/.dialogrc
sed -i '/screen_color = /c\screen_color = (WHITE,BLUE,ON)' ~/.dialogrc
sed -i '/title_color = /c\title_color = (YELLOW,RED,ON)' ~/.dialogrc

cleanup() {
    sed -i '/use_colors = /c\use_colors = OFF' ~/.dialogrc
    printf '\033[0m'
    clear
}

fail() {
    cleanup
    echo "Script Execution Failed"
    echo "$1"
    exit 1
}

killservices() {
    echo "Stopping services"
    for s in pistar-watchdog raspine-watchdog mmdvmhost crond; do
        sudo rc-service "$s" stop >/dev/null 2>&1
    done
}

files=""
n=0
for f in "$TFTDIR"/NX*.tft; do
    [ -f "$f" ] || continue
    n=$((n + 1))
    files="$files $f"
done
[ "$n" -eq 0 ] && fail "Cannot find a screen file (NX*.tft) in $TFTDIR"

set --
i=0
for f in $files; do
    i=$((i + 1))
    set -- "$@" "$i" "$f"
done

CHOICE=$(dialog --clear \
    --backtitle "Nextion Screen Flash Tool - VE3RD $ver" \
    --title "Flash Selected Screen Type" \
    --menu "Select your Screen Type from List Found" \
    15 70 "$n" "$@" 2>&1 >/dev/tty) || { cleanup; echo "Quit - script aborted"; exit 0; }

i=0
scn=""
for f in $files; do
    i=$((i + 1))
    [ "$i" = "$CHOICE" ] && scn="$f"
done
[ -f "$scn" ] || fail "File $scn not found - flash aborted"

dialog --clear \
    --backtitle "Nextion Screen Flash Tool - VE3RD $ver" \
    --title "Flash $scn" \
    --yesno "Flash this screen file now?" 8 70 2>/dev/tty \
    || { cleanup; echo "You chose to abort"; exit 0; }

cleanup
echo "Flashing $scn"
killservices

sudo python3 "$PY" "$scn" "$PORT"
rc=$?

if [ "$rc" -eq 0 ]; then
    echo "Flash OK - rebooting ......"
    sleep 3
    sudo reboot
else
    echo
    echo "Flash FAILED (exit code $rc) - not rebooting."
    echo "Power-cycle the screen, then run this script again."
    echo "To restart the radio services:  sudo rc-service mmdvmhost start"
    exit 1
fi
