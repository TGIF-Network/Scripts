#!/bin/sh
############################################################
#  Get User ID Database from radioid.net                   #
#  Pi-Star 4: save it to /usr/local/etc/stripped.csv       #
#    stripped2.csv / users.csv: 'United States' -> 'USA',  #
#    Australia -> Aus, Canada -> Can                       #
#  Pi-Star 4: also to /home/nextion-screen/user.csv, the   #
#    same file in the same place as on Pi-Star 5           #
#  Pi-Star 5 has no /usr/local/etc: nextion-screen keeps   #
#    /home/nextion-screen/user.csv (MMDVM-Host's own list) #
#    and the TGIFSpot scripts read that one.               #
#                                                          #
#  VE3RD                                      2022-01-12   #
#  VE3RD  plain sh, Pi-Star 4 and 5; download checked     #
#         before anything is replaced         2026-12-20   #
#  VE3RD  Pi-Star 4: /home/nextion-screen/user.csv as on   #
#         Pi-Star 5 (was a broken copy line)   2026-12-28   #
#  VE3RD  sets the nightly job (cron.daily) to run this   #
#         script, replacing an old copy        2026-12-28   #
############################################################
E=/usr/local/etc
URL=https://database.radioid.net/static/user.csv

if [ ! -d "$E" ]; then
    echo "Pi-Star 5: the ID database is kept by nextion-screen"
    exit 0
fi

echo "Started Update Sequence for Stripped.csv"

TMP=/tmp/user.csv.$$
wget -q -O "$TMP" "$URL" || { echo "ERROR: download failed"; rm -f "$TMP"; exit 1; }
lines=$(wc -l < "$TMP")
if [ "$lines" -lt 1000 ]; then
    echo "ERROR: download incomplete ($lines lines), old files kept"
    rm -f "$TMP"
    exit 1
fi

sudo mount -o remount,rw /

# stripped2.csv: country names shortened
sudo cp "$TMP" "$E/stripped2.csv"
sudo sed -i -e 's/United States/USA/g' -e 's/Australia/Aus/g' -e 's/Canada/Can/g' "$E/stripped2.csv"

# stripped.csv: as downloaded, two state names shortened
sudo cp "$TMP" "$E/stripped.csv"
sudo sed -i -e 's/North Carolina/NC/g' -e 's/South Carolina/SC/g' "$E/stripped.csv"
rm -f "$TMP"

if [ -f "$E/groups.txt" ]; then
    sudo sed -i -e 's/DMR Mental Ward/TGIF Mothership/g' -e 's/DMR Campfire/TGIF Mothership/g' "$E/groups.txt"
fi

sudo cp "$E/stripped2.csv" "$E/users.csv"

# The same list in the same place as Pi-Star 5: /home/nextion-screen/user.csv,
# which the TGIFSpot scripts read first. Older scripts keep reading /usr/local/etc.
N=/home/nextion-screen
sudo mkdir -p "$N"
if sudo cp "$E/stripped2.csv" "$N/user.csv.new" && sudo mv "$N/user.csv.new" "$N/user.csv"; then
    sudo chmod 644 "$N/user.csv"
    echo "ID list also in $N/user.csv"
    # NextionDriver reads its list only at start, or again on USR1
    if pidof NextionDriver >/dev/null 2>&1; then
        sudo kill -USR1 $(pidof NextionDriver) 2>/dev/null && echo "NextionDriver: ID list reloaded"
    fi
else
    sudo rm -f "$N/user.csv.new"
    echo "ERROR: could not write $N/user.csv (the /usr/local/etc copies are fine)"
fi

# Nightly job (cron.daily, 03:16): runs this script from Scripts, so a Scripts update
# also updates it. An old copy of getstripped.sh put there by IND.sh is replaced.
J=/etc/cron.daily/getstripped
if ! grep -q 'Scripts/getstripped.sh' "$J" 2>/dev/null; then
    printf '%s\n' '#!/bin/sh' \
        '# nightly ID list update: runs the current Scripts/getstripped.sh (set by IND.sh)' \
        '[ -f /home/pi-star/Scripts/getstripped.sh ] && sh /home/pi-star/Scripts/getstripped.sh >/dev/null 2>&1' \
        'exit 0' | sudo tee "$J" >/dev/null && sudo chmod 755 "$J" && echo "Nightly update set: $J runs Scripts/getstripped.sh"
fi
sudo mount -o remount,ro /
