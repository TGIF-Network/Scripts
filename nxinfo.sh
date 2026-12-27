#!/bin/sh
# nxinfo.sh - ask the Nextion screen what it is and how it is set, and report it all.
# Changes nothing in the screen: it only reads. Works the same on Pi-Star 4 and Pi-Star 5.
#
#   sudo sh nxinfo.sh                 the screen only: model, firmware, serial number, flash, speed
#   sudo sh nxinfo.sh -f              full report: the screen and all its settings
#   sudo sh nxinfo.sh -y              no question first (with or without -f)
#   sudo sh nxinfo.sh -f -y MMDVM.t5.txt Main.n0.val    also read these screen fields
#
# Pi-Star 4: MMDVMHost and NextionDriver are stopped for about half a minute (radio off),
#            then started again in the right order.
# Pi-Star 5: the screen program is paused and the listener stopped; the radio stays on.
# The report is also written to /tmp/nxinfo.txt

OS=
if [ -f /etc/pistar-os-release ]; then OS=5; elif [ -f /etc/pistar-release ]; then OS=4; fi
if [ "$OS" = 4 ]; then INI=/etc/mmdvmhost; else INI=/etc/mmdvmhost/MMDVM-Display.ini; fi
SERVICES="pistar-watchdog.timer pistar-watchdog.service mmdvmhost.timer cron.service mmdvmhost.service nextiondriver.service"
JOB=/etc/periodic/15min/nextion-screen
OUT=/tmp/nxinfo.txt
R=/tmp/nxinfo.$$
BAUDS="115200 9600 57600 38400 19200 230400 921600 4800 2400"

say() { printf '%s\n' "$*"; }
die() { say "ERROR: $*" >&2; exit 1; }
put() { printf '  %-10s %-22s %s\n' "$1" "$2" "$3" | tee -a "$OUT"; }

[ "$(id -u)" = 0 ] || die "run this with sudo"
[ -n "$OS" ] || die "this is not Pi-Star"
yes= full=
while [ $# -gt 0 ]; do
	case "$1" in
		-y) yes=1 ;;
		-f) full=1 ;;
		-fy|-yf) yes=1; full=1 ;;
		-*) die "unknown option $1 (use -f for the full report, -y for no question)" ;;
		*) break ;;
	esac
	shift
done
FIELDS="$*"

ini_port() { sed -n "/^\[$1\]/,/^\[/s/^Port=//p" "$INI" 2>/dev/null | tail -1 | tr -d '\r '; }
port=
[ "$OS" != 4 ] || port=$(ini_port NextionDriver)
[ -n "$port" ] || port=$(ini_port Nextion)
[ -n "$port" ] && [ "$port" != modem ] || die "no screen on a serial port of its own is set up"
[ -e "$port" ] || die "no screen port $port"

[ -n "$full" ] || say "This shows the screen only. For all its settings too: sudo sh nxinfo.sh -f"
say "Screen port: $port"
if [ -z "$yes" ]; then
	if [ "$OS" = 4 ]; then say "The radio is off for about half a minute while the screen is read."
	else say "The screen stops for about half a minute while it is read. The radio stays on."; fi
	printf 'Read it now? (y/n) [y]: '
	read -r a || a=
	case "$a" in "" | y | Y) ;; *) die "nothing was done" ;; esac
fi

stopped= held= listener= job= rp=
start_again() {
	back=
	for s in $stopped; do back="$s $back"; done
	for s in $back; do systemctl start "$s" >/dev/null 2>&1 || say "Start it with: sudo systemctl start $s"; done
}
cleanup() {
	trap - EXIT
	set +e
	[ -z "$rp" ] || kill "$rp" 2>/dev/null
	exec 3>&- 2>/dev/null
	rm -f "$R"
	for p in $held; do kill "$p" 2>/dev/null; kill -CONT "$p" 2>/dev/null; done
	[ "$OS" != 4 ] || start_again
	[ -z "$job" ] || chmod +x "$JOB"
	[ -z "$listener" ] || rc-service nextion-screen start >/dev/null 2>&1 || say "Start the listener with: sudo rc-service nextion-screen start"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

# free the port, as nxflash.sh does
if [ "$OS" = 4 ]; then
	for s in $SERVICES; do
		systemctl is-active --quiet "$s" 2>/dev/null || continue
		stopped="$stopped $s"
		systemctl stop "$s" >/dev/null 2>&1 || say "Could not stop $s"
	done
else
	[ -x "$JOB" ] && { job=1; chmod -x "$JOB"; }
	if rc-service nextion-screen status >/dev/null 2>&1; then
		listener=1
		rc-service nextion-screen stop >/dev/null 2>&1 || die "the screen listener would not stop"
	fi
	for p in $(pidof MMDVM-Display); do kill -STOP "$p" 2>/dev/null && held="$held $p"; done
fi
sleep 1
real=$(readlink -f "$port")
for fd in /proc/[0-9]*/fd/*; do
	[ "$(readlink "$fd" 2>/dev/null)" = "$real" ] || continue
	p=${fd#/proc/}; p=${p%%/*}
	case "$(sed -n 's/^State:[[:space:]]*//p' /proc/$p/status 2>/dev/null)" in
		T*) ;;
		*) die "another program ($(cat /proc/$p/comm 2>/dev/null)) still has $port open" ;;
	esac
done

exec 3<>"$port" || die "cannot open $port"

# send one command and keep what comes back in $R
ask() {
	: >"$R"
	cat <&3 >"$R" &
	rp=$!
	sleep 0.05
	printf '%s\377\377\377' "$1" >&3
	# wait for the whole answer (it ends in ff ff ff), at most about a second
	n=0
	while [ "$n" -lt 20 ]; do
		sleep 0.05
		od -An -v -tx1 "$R" | tr -d '\n' | grep -q 'ff ff ff' && break
		n=$((n + 1))
	done
	sleep 0.02
	kill "$rp" 2>/dev/null
	wait "$rp" 2>/dev/null
	rp=
}

# the answer to a get: a number, "text", or why there is none
answer() {
	set -- $(od -An -v -tx1 "$R")
	prev=ff
	while [ $# -gt 0 ]; do
		if [ "$prev" = ff ]; then
			case $1 in
				71) shift
				    [ $# -ge 4 ] || break
				    v=$(( 0x$1 + 0x$2 * 256 + 0x$3 * 65536 + 0x$4 * 16777216 ))
				    [ "$v" -ge 2147483648 ] && v=$((v - 4294967296))
				    echo "$v"; return 0 ;;
				70) shift; s=
				    while [ $# -gt 0 ] && [ "$1" != ff ]; do
				        case $1 in 2[0-9a-f]|[3-6][0-9a-f]|7[0-9a-e]) s="$s$(printf "\\$(printf '%03o' $((0x$1)))")" ;; *) s="$s?" ;; esac
				        shift
				    done
				    echo "\"$s\""; return 0 ;;
				1a) echo "- (not on this screen)"; return 1 ;;
				00|1b|1c|1e|1f|20|23|24) echo "- (refused, code $1)"; return 1 ;;
			esac
		fi
		prev=$1
		shift
	done
	echo "- (no answer)"
	return 1
}

: >"$OUT"
say "Nextion screen report, $(date '+%Y-%m-%d %H:%M'), Pi-Star $OS, port $port" | tee -a "$OUT"
say "" | tee -a "$OUT"

# find the speed: the screen answers "comok ..." to connect at its own speed only
found= comok=
for b in $BAUDS; do
	stty -F "$port" "$b" raw -echo -hupcl 2>/dev/null || continue
	ask ""                       # ends any half-sent command; its answer is thrown away
	for try in 1 2; do
		ask connect
		comok=$(tr '\377' '\n' <"$R" | grep -a '^comok' | head -1)
		[ -z "$comok" ] || break
	done
	[ -n "$comok" ] && { found=$b; break; }
done
[ -n "$found" ] || die "the screen did not answer at any speed ($BAUDS). Is it connected and switched on?"

# comok TOUCH,RESERVED,MODEL,FIRMWARE,MCU,SERIAL,FLASH
f=${comok#comok }
old=$IFS; IFS=,; set -- $f; IFS=$old
case "$1" in 1) touch="yes" ;; 0) touch="no" ;; *) touch="$1" ;; esac
flash=$7
[ -n "$flash" ] && [ "$flash" -gt 0 ] 2>/dev/null && flash="$7 bytes ($(( $7 / 1048576 )) MB)"
say "The screen" | tee -a "$OUT"
put "speed"    "$found"   "the speed it answered at"
put "model"    "$3"       "model and hardware revision"
put "touch"    "$touch"   "touch panel"
put "firmware" "$4"       "firmware version"
put "mcu"      "$5"       "processor code"
put "serial"   "$6"       "serial number"
put "flash"    "$flash"   "memory for the design"
put "reserved" "$2"       ""
put "raw"      "$comok"   ""
say "" | tee -a "$OUT"

# label and name of each system value; a screen without it answers "not on this screen"
show() {
	title=$1; shift
	say "$title" | tee -a "$OUT"
	while [ $# -ge 2 ]; do
		ask "get $1"
		put "$1" "$(answer)" "$2"
		shift 2
	done
	say "" | tee -a "$OUT"
}

if [ -n "$full" ]; then
show "Now" \
	dp     "page shown now (number)" \
	dim    "brightness now, 0-100" \
	baud   "speed now" \
	sleep  "1 = asleep" \
	bkcmd  "replies sent: 0 none, 1 ok, 2 errors, 3 all" \
	sendxy "1 = sends touch positions" \
	recmod "0 = normal, 1 = active parsing"

show "Kept after power off" \
	dims   "brightness at power on" \
	bauds  "speed at power on"

show "Sleep and wake" \
	thsp   "sleep after this many seconds without touch (0 never)" \
	ussp   "sleep after this many seconds without serial data (0 never)" \
	thup   "1 = a touch wakes it" \
	usup   "1 = serial data wakes it" \
	wup    "page shown on waking (255 = the same page)" \
	lowpower "1 = deep sleep (P series)"

show "Touch" \
	tch0 "x of the touch now" \
	tch1 "y of the touch now" \
	tch2 "x of the last touch" \
	tch3 "y of the last touch" \
	thc  "touch drawing colour" \
	thdra "1 = touch drawing on"

show "Text" \
	spax "space between letters" \
	spay "space between lines"

show "Clock (K and P only)" \
	rtc0 "year" rtc1 "month" rtc2 "day" rtc3 "hour" rtc4 "minute" rtc5 "second" rtc6 "weekday (0 = Sunday)"

show "Sound (K and P only)" \
	volume "volume, 0-100" \
	audio0 "channel 0: 0 stop, 1 play, 2 pause" \
	audio1 "channel 1: 0 stop, 1 play, 2 pause" \
	eql "low tone" eqm "middle tone" eqh "high tone"

show "Pins (K and P only)" \
	pio0 "" pio1 "" pio2 "" pio3 "" pio4 "" pio5 "" pio6 "" pio7 "" \
	pwm4 "duty %" pwm5 "duty %" pwm6 "duty %" pwm7 "duty %" pwmf "PWM frequency"

show "Other" \
	addr   "screen address (0 = none)" \
	crcval "last checksum" \
	sys0   "free system value used by the design" \
	sys1   "free system value used by the design" \
	sys2   "free system value used by the design"
fi

if [ -n "$FIELDS" ]; then
	say "Fields asked for" | tee -a "$OUT"
	for v in $FIELDS; do
		ask "get $v"
		put "$v" "$(answer)" ""
	done
	say "" | tee -a "$OUT"
fi

say "Report written to $OUT"
