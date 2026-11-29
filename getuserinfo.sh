#!/bin/sh
############################################################
#  Look up a name record by call sign or DMR ID            #
#  $1 = call sign or ID, $2 = field selector               #
#  KF6S/VE3RD  2020-11-24  (BusyBox/Alpine port)           #
############################################################

[ -z "$1" ] && exit

CSV=/home/pi-star/Scripts/stripped2.csv
[ -f "$CSV" ] || { echo "CSV not found"; exit; }

# strip /suffix and -suffix from the call sign
key=${1%%/*}
key=${key%%-*}

# first line where the ID or call field matches exactly
mt=$(awk -F, -v k="$key" '$1==k || $2==k {print; exit}' "$CSV")

if [ -z "$mt" ]; then
    echo "Not Found"
    exit
fi

Id=$(echo "$mt" | cut -d, -f1)
Callsign=$(echo "$mt" | cut -d, -f2)
Name1=$(echo "$mt" | cut -d, -f3)
Name2=$(echo "$mt" | cut -d, -f4)
City=$(echo "$mt" | cut -d, -f5)
State=$(echo "$mt" | cut -d, -f6)
Country=$(echo "$mt" | cut -d, -f7)

case "$2" in
    1)    echo "$Id" ;;
    2)    echo "$Callsign" ;;
    3)    echo "$Name1" ;;
    4)    echo "$Name2" ;;
    5)    echo "$City" ;;
    6)    echo "$State" ;;
    7)    echo "$Country" ;;
    34)   echo "$Name1|$Name2" ;;
    567)  echo "$City|$State|$Country" ;;
    3567) echo "$Name1|$City|$State|$Country" ;;
esac
