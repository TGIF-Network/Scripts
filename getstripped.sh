#!/bin/sh
############################################################
#  Get User ID Database from radioid.net                   #
#  Pi-Star 4: save it to /usr/local/etc/stripped.csv       #
#    stripped2.csv / users.csv: 'United States' -> 'USA',  #
#    Australia -> Aus, Canada -> Can                       #
#  Pi-Star 5 has no /usr/local/etc: nextion-screen keeps   #
#    /home/nextion-screen/user.csv (MMDVM-Host's own list) #
#    and the TGIFSpot scripts read that one.               #
#                                                          #
#  VE3RD                                      2022-01-12   #
#  VE3RD  plain sh, Pi-Star 4 and 5; download checked     #
#         before anything is replaced         2026-12-20   #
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
sudo mount -o remount,ro /
