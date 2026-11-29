#!/bin/sh
#################################################################
#  Flash a TFT file into the Nextion screen (python3 nextion.py) #
#  VE3RD 2024/02/11  (Alpine / BusyBox port)                     #
#################################################################
ver="20261128"

TFTDIR=/home/pi-star/TGIFSpot      # where the NX*.tft files live
PY1=/home/pi-star/TGIFSpot/nextion.py
PY2=/home/pi-star/TGIFSpot/nextion.py

PORT=/dev/ttyUSB0

# --- requirements (install once with apk, not on every run) ---
command -v dialog >/dev/null || { echo "Missing dialog:  sudo apk add dialog"; exit 1; }
python3 -c "import serial" 2>/dev/null || { echo "Missing pyserial:  sudo apk add py3-pyserial"; exit 1; }

# --- dialog colours (as in the original) ---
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
    echo "Stopping services - reboot required after this script finishes"
    for s in pistar-watchdog raspine-watchdog mmdvmhost nextiondriver crond; do
        sudo rc-service "$s" stop >/dev/null 2>&1
    done
    echo "Services stopped"
}

flashscreen() {
    if [ -f "$PY1" ]; then
        sudo python3 "$PY1" "$scn" "$PORT"
    elif [ -f "$PY2" ]; then
        sudo python3 "$PY2" "$scn" "$PORT"
    else
        fail "nextion.py not found in $PY1 or $PY2"
    fi
    echo "Rebooting ......"
    sudo reboot
}

printf '\033[1;44m'
clear

# --- find the screen files ---
files=""
n=0
for f in "$TFTDIR"/NX*.tft; do
    [ -f "$f" ] || continue
    n=$((n + 1))
    files="$files $f"
done

[ "$n" -eq 0 ] && fail "Cannot find a screen file (NX*.tft) in $TFTDIR"

# --- build the dialog menu: 1 file1  2 file2 ... ---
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

# --- confirm ---
dialog --clear \
    --backtitle "Nextion Screen Flash Tool - VE3RD $ver" \
    --title "Flash $scn" \
    --yesno "Flash this screen file now?" 8 70 2>/dev/tty \
    || { cleanup; echo "You chose to abort"; exit 0; }

echo "Flashing $scn"
killservices
flashscreen

