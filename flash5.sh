#!/bin/sh
####################################################################
#  flash5.sh: flash the screen with no menu and no questions,      #
#  so the screen itself can start it:                              #
#     sudo /home/pi-star/Scripts/flash5.sh                         #
#  TFT: the screen's TFT in /home/pi-star/TGIFSpot (Pi-Star 4 and  #
#  5): NX4832K035.tft (3.5") or NX8048P070.tft (7"), whichever     #
#  the installed package holds. 2.4" (Pi-Star 4, original layout): #
#  /usr/local/etc/NX3224K024.tft                                   #
#  With a menu and a y/n question: flash5b.sh                      #
#                                                                  #
#  The load is WB3IHY's nxflash.sh (+ nxload) in /home/pi-star/    #
#  nxflash, unchanged (installed once by                           #
#  sudo sh netlock-setup.sh screen-load). It stops what holds the   #
#  screen -- NextionDriver on Pi-Star 4, the listener on Pi-Star   #
#  5, i.e. what started this script -- so the load runs on its own #
#  first: systemd-run (Pi-Star 4) or setsid (Pi-Star 5). The       #
#  hotspot restarts when the load worked. Log: /tmp/flash5.log     #
#  Same file on Pi-Star 4 and Pi-Star 5.                           #
#  ... VE3RD 2026-12-22, 7" (model from the TFT) 2026-12-23        #
#  ... 2.4" from /usr/local/etc 2026-12-28                         #
####################################################################
DIR=/home/pi-star/TGIFSpot
LOADER=/home/pi-star/nxflash/nxflash.sh
LOG=/tmp/flash5.log
SELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")

# the screen's TFT: each package holds one
MODEL=
for m in NX4832K035 NX8048P070 NX8048K070; do
    [ -f "$DIR/$m.tft" ] && { MODEL=$m; break; }
done
# the 2.4" keeps its original layout (Pi-Star 4): the TFT gitcopy put in
# /usr/local/etc for NextionDriver, the one the old Flash button loaded
if [ -z "$MODEL" ] && [ -d /usr/local/etc/Nextion_Support ] && [ -f /usr/local/etc/NX3224K024.tft ]; then
    MODEL=NX3224K024
    DIR=/usr/local/etc
fi
FILE=$DIR/${MODEL:-NX4832K035}.tft

[ "$(id -u)" = 0 ] || { echo "Run with sudo"; exit 1; }
[ -n "$MODEL" ] || { echo "No screen TFT in $DIR: nothing was changed"; exit 1; }
[ -f "$LOADER" ] || { echo "Screen loader not installed: sudo sh netlock-setup.sh screen-load"; exit 1; }

if [ "${1:-}" != --run ]; then
    # leave the program that started us: it is stopped during the load
    if [ -d /run/systemd/system ] && command -v systemd-run >/dev/null 2>&1; then
        systemd-run --quiet --collect /bin/sh "$SELF" --run || exit 1
    else
        setsid nohup /bin/sh "$SELF" --run >/dev/null 2>&1 </dev/null &
    fi
    # one short line: the screen shows it (result01 holds 50 characters)
    echo "Flashing ${FILE##*/} started"
    exit 0
fi

# --run: on our own now. nxflash.sh asks "Load it now?": the answer is yes
{
    echo "$(date '+%Y-%m-%d %H:%M:%S') flash5.sh: $FILE ($(date -r "$FILE" '+%Y-%m-%d %H:%M'))"
    echo y | NXF_MODEL=$MODEL sh "$LOADER" "$FILE"
    rc=$?
    echo "$(date '+%Y-%m-%d %H:%M:%S') nxflash.sh ended, rc=$rc"
} >"$LOG" 2>&1
