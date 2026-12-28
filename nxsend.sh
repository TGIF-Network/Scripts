#!/bin/sh
# nxsend.sh - send data to, or read a value from, a Nextion screen (busybox/ash safe)
#
# Usage:
#   nxsend.sh [options] FIELD VALUE     set FIELD.txt="VALUE" (or .val with -n)
#   nxsend.sh -q [options] FIELD        read FIELD.txt (or .val with -n) and print it
#   nxsend.sh -r 'RAW COMMAND'          send a raw Nextion command as-is
#   nxsend.sh -g PAGE                   switch to PAGE
#   nxsend.sh -c COMPONENT              trigger COMPONENT's touch-press event
#
# Options:
#   -p PAGE   address the field on PAGE without switching to it (PAGE.FIELD)
#   -g PAGE   switch to PAGE first (a page change re-runs its Preinitialize)
#   -c COMP   after sending the data, run "click COMP,1" (e.g. S0). The component
#             must be on the page currently showing. Data and click go out in one
#             locked write, so nothing else can slip in between them
#   -q        query: read the value of FIELD and print it (exit 4 if no reply).
#             The degree sign is removed from text replies (49.2C, not 49.2°C)
#   -n        numeric: send FIELD.val=VALUE (integer), or with -q read FIELD.val
#   -r        raw: the single argument is a full Nextion command
#   -d DEV    serial device   (default /dev/ttyUSB0, or $NX_DEV)
#   -b BAUD   baud rate       (default 115200,      or $NX_BAUD)
#   -v        show the screen's reply (01 ff ff ff = ok, 1a ff ff ff = bad name)
#
# Examples:
#   nxsend.sh -p MMDVM t5 "40.0F|40.0C"
#   nxsend.sh -n -p MMDVM n0 42
#   nxsend.sh -p MMDVM -c S0 t53 "06:35/0.4|DMR"     set t53, then fire S0
#   nxsend.sh -q -p MMDVM t448                       print the text in t448
#   nxsend.sh -q -n -p MMDVM n0                      print the number in n0
#   nxsend.sh -c S0                                  fire S0 only
#   nxsend.sh -g Info
#   nxsend.sh -r 'dim=60'
#
# Needs root or membership of the dialout group to open the serial port.
# Callers are serialised with a lock (/tmp/nxsend.lock) so commands from
# different scripts can't interleave on the port.

DEV=${NX_DEV:-/dev/ttyUSB0}
BAUD=${NX_BAUD:-115200}
LOCK=/tmp/nxsend.lock
PAGE=
GOTO=
CLICK=
NUM=0
RAW=0
VERB=0
QUERY=0

usage() {
    awk 'NR>1 && /^#/ { sub(/^# ?/, ""); print; next } NR>1 { exit }' "$0" >&2
    exit 1
}

# Decode a reply captured in file $1: 70 = string, 71 = 4-byte number (little endian)
# The degree sign is dropped from strings (UTF-8 c2 b0, or a lone b0).
parse_reply() {
    hex=$(od -An -v -tx1 "$1" | tr -d '\n')
    set -- $hex
    prev=ff
    typ=
    while [ $# -gt 0 ]; do
        if [ "$1" = 70 ] || [ "$1" = 71 ]; then
            if [ "$prev" = ff ]; then
                typ=$1
                shift
                break
            fi
        fi
        prev=$1
        shift
    done

    if [ "$typ" = 70 ]; then
        out=
        while [ $# -ge 3 ]; do
            if [ "$1" = ff ] && [ "$2" = ff ] && [ "$3" = ff ]; then break; fi
            case $1 in
                c2|b0) shift; continue ;;      # degree sign: skip it
            esac
            ch=$(printf '%o' $((0x$1)))
            out="$out$(printf '%b' "\\0$ch")"
            shift
        done
        printf '%s\n' "$out"
        return 0
    elif [ "$typ" = 71 ] && [ $# -ge 4 ]; then
        v=$(( 0x$1 + 0x$2 * 256 + 0x$3 * 65536 + 0x$4 * 16777216 ))
        [ "$v" -ge 2147483648 ] && v=$((v - 4294967296))
        echo "$v"
        return 0
    fi

    case " $hex " in
        *" 1a ff ff ff "*) echo "nxsend: screen says invalid page/field name" >&2 ;;
        *)                 echo "nxsend: no reply from the screen" >&2 ;;
    esac
    return 4
}

while getopts "p:g:c:d:b:nrvqh" o; do
    case $o in
        p) PAGE=$OPTARG ;;
        g) GOTO=$OPTARG ;;
        c) CLICK=$OPTARG ;;
        d) DEV=$OPTARG ;;
        b) BAUD=$OPTARG ;;
        n) NUM=1 ;;
        r) RAW=1 ;;
        v) VERB=1 ;;
        q) QUERY=1 ;;
        *) usage ;;
    esac
done
shift $((OPTIND - 1))

[ -e "$DEV" ] || { echo "nxsend: $DEV not found" >&2; exit 2; }

# Work out the command to send
CMD=
if [ "$QUERY" -eq 1 ]; then
    [ $# -ge 1 ] || usage
    FIELD=$1
    [ -n "$PAGE" ] && FIELD=$PAGE.$FIELD
    if [ "$NUM" -eq 1 ]; then
        CMD="get $FIELD.val"
    else
        CMD="get $FIELD.txt"
    fi
elif [ "$RAW" -eq 1 ]; then
    [ $# -ge 1 ] || usage
    CMD=$1
elif [ $# -ge 2 ]; then
    FIELD=$1
    VAL=$2
    [ -n "$PAGE" ] && FIELD=$PAGE.$FIELD
    if [ "$NUM" -eq 1 ]; then
        case "$VAL" in
            ''|*[!0-9-]*) echo "nxsend: -n needs an integer, got '$VAL'" >&2; exit 3 ;;
        esac
        CMD="$FIELD.val=$VAL"
    else
        # escape backslashes and double quotes for the Nextion string
        ESC=$(printf '%s' "$VAL" | sed 's/\\/\\\\/g; s/"/\\"/g')
        CMD="$FIELD.txt=\"$ESC\""
    fi
elif [ -z "$GOTO" ] && [ -z "$CLICK" ]; then
    usage
fi

# Take the lock (mkdir is atomic). Gives up after about 5 seconds and sends
# anyway, so a crashed script can never block the screen for good.
n=0
until mkdir "$LOCK" 2>/dev/null; do
    n=$((n + 1))
    if [ "$n" -gt 50 ]; then
        rmdir "$LOCK" 2>/dev/null          # stale lock: clear it and carry on
        mkdir "$LOCK" 2>/dev/null
        break
    fi
    sleep 0.1
done
trap 'rmdir "$LOCK" 2>/dev/null' EXIT INT TERM

stty -F "$DEV" "$BAUD" raw -echo || { echo "nxsend: cannot open $DEV (need root/dialout?)" >&2; exit 2; }

# send one command: leading terminator clears any garbage, trailing one ends it
send() { printf '\377\377\377%s\377\377\377' "$1"; }

REPLY=
if [ "$VERB" -eq 1 ] || [ "$QUERY" -eq 1 ]; then
    REPLY=/tmp/nxsend.$$
    timeout 1 cat "$DEV" > "$REPLY" &
    sleep 0.3
fi

{
    [ "$VERB" -eq 1 ] && send "bkcmd=3"
    [ -n "$GOTO" ] && send "page $GOTO"
    [ -n "$CMD" ] && send "$CMD"
    [ -n "$CLICK" ] && send "click $CLICK,1"
} > "$DEV"

if [ -n "$REPLY" ]; then
    wait
    if [ "$QUERY" -eq 1 ]; then
        parse_reply "$REPLY"
        rc=$?
        rm -f "$REPLY"
        exit $rc
    fi
    od -An -tx1 "$REPLY"
    rm -f "$REPLY"
fi
