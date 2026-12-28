#!/bin/sh
####################################################################
#  flash5b.sh: flash the screen: pick a TFT, confirm y/n, done     #
#     sudo sh flash5b.sh              list the TFTs, pick one      #
#     sudo sh flash5b.sh FILE.tft     that one (no list)           #
#  The list: every .tft of 100 KB or more in /home/pi-star,        #
#  TGIFSpot, nxflash, Nextion_Temp and /usr/local/etc, newest      #
#  first. 1 (Enter) = the screen's TFT in /home/pi-star/TGIFSpot   #
#  (NX4832K035.tft or NX8048P070.tft, Pi-Star 4 and 5).           #
#  Without menu and questions: flash5.sh                           #
#  The load itself is WB3IHY's nxflash.sh (+ nxload), unchanged:   #
#  it asks "Load it now? (y/n)", stops what holds the screen,      #
#  loads it, puts everything back and restarts the hotspot when    #
#  the load worked. Installed once in /home/pi-star/nxflash by     #
#     sudo sh netlock-setup.sh screen-load                          #
#  Same file on Pi-Star 4 and Pi-Star 5.                           #
#  ... VE3RD 2026-12-22, 7" (model from the TFT) 2026-12-23        #
#  ... 2.4" (Pi-Star 4): 1 = /usr/local/etc/NX3224K024.tft 2026-12-28#
####################################################################
HOME_PS=/home/pi-star
# the screen's TFT: each package holds one
MODEL=NX4832K035
usual=
for m in NX4832K035 NX8048P070 NX8048K070; do
    [ -f "$HOME_PS/TGIFSpot/$m.tft" ] && { MODEL=$m; usual=$HOME_PS/TGIFSpot/$m.tft; break; }
done
# the 2.4" keeps its original layout (Pi-Star 4): its TFT is in /usr/local/etc
if [ -z "$usual" ] && [ -d /usr/local/etc/Nextion_Support ] && [ -f /usr/local/etc/NX3224K024.tft ]; then
    MODEL=NX3224K024
    usual=/usr/local/etc/NX3224K024.tft
fi
[ -n "$usual" ] || usual=$HOME_PS/TGIFSpot/$MODEL.tft
LOADER=$HOME_PS/nxflash/nxflash.sh

[ "$(id -u)" = 0 ] || { echo "Run with sudo: sudo sh $0 [FILE.tft]"; exit 1; }
if [ ! -f "$LOADER" ]; then
    echo "The loader is not installed. Install it once with:"
    echo "    sudo sh $HOME_PS/netlock-setup.sh screen-load"
    exit 1
fi

stamp() { date -r "$1" '+%Y-%m-%d %H:%M'; }

if [ -n "${1:-}" ]; then
    file=$1
else
    # every TFT, newest first, each file once; the usual one is number 1
    list=$( { [ -f "$usual" ] && echo "$usual"
              for d in $HOME_PS $HOME_PS/TGIFSpot $HOME_PS/nxflash $HOME_PS/Nextion_Temp /usr/local/etc; do
                  for f in "$d"/*.tft; do
                      if [ -f "$f" ] && [ "$(wc -c <"$f")" -ge 100000 ]; then
                          echo "$(date -r "$f" '+%Y%m%d%H%M%S') $f"
                      fi
                  done
              done | sort -r | cut -d' ' -f2-
            } | awk '!seen[$0]++')
    [ -n "$list" ] || { echo "No TFT found: nothing was changed"; exit 1; }
    echo
    echo "TFT files on this hotspot (1 = the screen's, $usual):"
    n=0
    echo "$list" | while IFS= read -r f; do
        n=$((n + 1))
        printf '  %2d  %s  %9s  %s\n' "$n" "$(stamp "$f")" "$(wc -c <"$f")" "$f"
    done
    count=$(echo "$list" | wc -l)
    echo
    printf 'Number of the TFT [1], or Q to quit: '
    read -r pick || pick=q
    case "$pick" in
        "") pick=1 ;;
        q|Q) echo "Nothing was changed"; exit 0 ;;
    esac
    case "$pick" in
        *[!0-9]*) echo "\"$pick\" is not on the list: nothing was changed"; exit 1 ;;
    esac
    if [ "$pick" -lt 1 ] || [ "$pick" -gt "$count" ]; then
        echo "\"$pick\" is not on the list: nothing was changed"; exit 1
    fi
    file=$(echo "$list" | sed -n "${pick}p")
fi
case "$file" in /*) ;; *) file="$PWD/$file" ;; esac
[ -f "$file" ] || { echo "No file $file: nothing was changed"; exit 1; }

echo
echo "Flashing $file ($(stamp "$file"))"
# nxflash.sh asks "Load it now? (y/n) [n]": only y goes ahead
# the model from the file's name if it is one (else the screen's)
case "${file##*/}" in NX????????.tft) MODEL=${file##*/}; MODEL=${MODEL%.tft} ;; esac
NXF_MODEL=$MODEL sh "$LOADER" "$file"
