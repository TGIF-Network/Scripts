
cat > getuserdb.sh << 'END_OF_SCRIPT'
#!/bin/sh
############################################################
#  Get User ID Database from radioid.net                   #
#  Saves it to /home/pi-star/Scripts/stripped2.csv         #
#  (the file getuserinfo.sh reads)                         #
#  VE3RD  2022-01-12  (BusyBox/Alpine port)                #
############################################################

URL=https://database.radioid.net/static/user.csv
OUT=/home/pi-star/ScriptsP5/stripped2.csv
TMP=/tmp/user.csv.$$

wget -q -O "$TMP" "$URL" || {
    echo "Download failed"
    rm -f "$TMP"
    exit 1
}

lines=$(wc -l < "$TMP")
if [ "$lines" -lt 1000 ]; then
    echo "Download looks incomplete ($lines lines), keeping the old file"
    rm -f "$TMP"
    exit 1
fi

sudo cp "$TMP" "$OUT" && sudo chmod 644 "$OUT"
rm -f "$TMP"
echo "Saved $lines records to $OUT"
END_OF_SCRIPT
chmod +x getuserdb.sh
./getuserdb.sh
