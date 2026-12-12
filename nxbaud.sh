#!/bin/sh
# nxbaud.sh  VE3RD  2026-12-12
# Show or set the Nextion screen's speed.
#   sudo sh nxbaud.sh                        menu
#   sudo sh nxbaud.sh [port] show            show the speed  (default port /dev/ttyUSB0)
#   sudo sh nxbaud.sh [port] set 115200      set it (saved in the screen with bauds=) and check
# If a known display program has the port open, it is paused for each test and resumed right after.
P=/dev/ttyUSB0; NEW=""; MODE=""
while [ $# -gt 0 ]; do
  case "$1" in
    /dev/*) P=$1 ;;
    show)   MODE=show ;;
    set)    MODE=set; NEW=$2; [ -n "$NEW" ] || { echo "set needs a speed, e.g. set 115200"; exit 1; }; shift ;;
    *)      echo "usage: sudo sh $0 [port] [show | set SPEED]   (no arguments = menu)"; exit 1 ;;
  esac
  shift
done
SPEEDS="9600 19200 38400 57600 115200 230400 250000 256000 512000 921600 2400 4800 31250"
T=/tmp/nxbaud.$$
[ "$(id -u)" = 0 ] || { echo "run with sudo"; exit 1; }

valid_speed() { case " $SPEEDS " in *" $1 "*) return 0 ;; esac; echo "speed $1 not supported by Nextion; use one of: $SPEEDS"; return 1; }

# Programs that may hold the screen's port. They are PAUSED (kill -STOP) during the test, not stopped:
# a paused program keeps the port open but does not read it, and its supervisor (pistar-mcp on
# Pi-Star 5, systemd/watchdog on Pi-Star 4) does not restart it. kill -CONT resumes it after.
known() {
  case "$1" in
    *MMDVM-Display*|*nxlistener*|*nextion-screen*) return 0 ;;   # Pi-Star 5
    *NextionDriver*|*MMDVMHost*)                   return 0 ;;   # Pi-Star 4
  esac
  return 1
}
users() { fuser "$P" 2>/dev/null; }

PAUSED=""; SAVED=""
release() {   # put the port back and resume the paused programs
  rm -f $T
  [ -n "$SAVED" ] && stty -F "$P" "$SAVED" 2>/dev/null
  for p in $PAUSED; do kill -CONT $p 2>/dev/null && echo "resumed $(name_of $p)"; done
  PAUSED=""; SAVED=""
}
name_of() { tr '\0' ' ' < /proc/$1/cmdline 2>/dev/null | cut -d' ' -f1; }
trap release EXIT
trap 'exit 1' INT TERM HUP

grab() {      # pause what holds the port; fails (with everything put back) if it can't
  [ -e "$P" ] || { echo "no such port: $P"; return 1; }
  SAVED=$(stty -F "$P" -g 2>/dev/null)
  for p in $(users); do
    args=$(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null)
    known "$args" || { echo "port used by pid $p ($args) - unknown program, nothing done"; release; return 1; }
    echo "pausing $(name_of $p) (pid $p)"
    kill -STOP $p && PAUSED="$PAUSED $p"
  done
  [ -n "$PAUSED" ] && sleep 0.3
  return 0
}

ask() {       # ask at one speed; sets REPORTED to the screen's answer, or fails
  REPORTED=""
  stty -F $P $1 raw -echo -hupcl 2>/dev/null || return 1
  cat $P > $T & c=$!
  sleep 0.2
  printf '\377\377\377get baud\377\377\377' > $P
  sleep 0.5
  kill $c 2>/dev/null; wait $c 2>/dev/null
  r=$(od -An -tx1 $T | tr -d ' \n')
  case "$r" in
    *71????????ffffff*)
      v=${r#*71}; v=$(echo $v | cut -c1-8)
      REPORTED=$(printf '%d' 0x$(echo $v | cut -c7-8)$(echo $v | cut -c5-6)$(echo $v | cut -c3-4)$(echo $v | cut -c1-2))
      return 0 ;;
  esac
  return 1
}

find_speed() {  # sets CUR, or fails
  CUR=""
  for s in $SPEEDS; do ask $s && { CUR=$s; break; }; done
  [ -n "$CUR" ] || { echo "no answer at any speed - check the port and the screen's power/wiring"; return 1; }
  echo "screen answers at $CUR  (screen reports baud=$REPORTED)"
}

do_show() {
  grab || return 1
  find_speed; rc=$?
  release; return $rc
}

do_set() {    # do_set SPEED
  grab || return 1
  find_speed || { release; return 1; }
  [ "$CUR" = "$1" ] && echo "already at $1 - saving it anyway (bauds=$1) so it is used at power-up"
  stty -F $P $CUR raw -echo -hupcl
  printf '\377\377\377bauds=%s\377\377\377' "$1" > $P
  sleep 1
  if ask $1; then
    echo "done: screen now answers at $1  (screen reports baud=$REPORTED)"
    echo "the program that talks to the screen must use $1 too"
    rc=0
  else
    echo "FAILED: no answer at $1 after bauds=$1 - use Show to find the speed"; rc=1
  fi
  release; return $rc
}

# command-line use
case "$MODE" in
  show) do_show; exit $? ;;
  set)  valid_speed "$NEW" || exit 1; do_set "$NEW"; exit $? ;;
esac
[ -t 0 ] || { do_show; exit $?; }   # no terminal: just show

# menu
pick_port() {
  echo; echo "Serial ports on this hotspot:"
  i=0; for d in /dev/ttyUSB* /dev/ttyACM* /dev/ttyAMA* /dev/ttyS*; do
    [ -e "$d" ] || continue; i=$((i+1)); eval "port_$i=$d"
    u=""; for p in $(fuser "$d" 2>/dev/null); do u="$u $(tr '\0' ' ' < /proc/$p/cmdline 2>/dev/null | cut -d' ' -f1)"; done
    echo "  $i) $d${u:+   (in use by$u)}"
  done
  [ $i -gt 0 ] || { echo "  none found"; return; }
  printf "Choose 1-%s (Enter = keep %s): " $i "$P"; read -r a
  [ -z "$a" ] && return
  case "$a" in *[!0-9]*) echo "no such choice"; return ;; esac
  eval "d=\${port_$a}"
  [ -n "$d" ] && { P=$d; echo; menu_show; } || echo "no such choice"
}

menu_show() {   # find the speed and remember it for the menu heading
  if do_show; then SHOWN=$CUR; else SHOWN="no answer"; fi
}

set_115200() {
  printf "Save 115200 in the screen (used at every power-up)? y/n: "; read -r a
  case "$a" in
    y|Y) echo; if do_set 115200; then SHOWN=115200; else SHOWN="unknown - use 1"; fi ;;
    *) echo "cancelled" ;;
  esac
}

SHOWN="unknown"
echo; menu_show
while :; do
  echo
  echo "Nextion screen   port: $P   speed: $SHOWN"
  echo "  1) Show the screen's speed"
  echo "  2) Set the screen's speed to 115200"
  echo "  3) Change port"
  echo "  q) Quit"
  printf "Choose: "; read -r a || exit 0
  case "$a" in
    1) echo; menu_show ;;
    2) set_115200 ;;
    3) pick_port ;;
    q|Q) exit 0 ;;
    *) echo "choose 1, 2, 3 or q" ;;
  esac
done
