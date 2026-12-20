#!/bin/sh
############################################################
#  This script will automate the process of                #
#  Updating the Scripts Directory                          #
#  Like gitcopy.sh Upgrade: the NEWEST TAG of the Scripts  #
#  repo, never untagged work.  "update.sh Main" = newest   #
#  main (testing).  Then the ID database (getstripped.sh). #
#  git runs as pi-star, so Scripts/.git stays pi-star's.   #
#                                                          #
#  VE3RD                                      2020/04/08   #
#  VE3RD  plain sh, Pi-Star 4 and 5, newest tag 2026-12-20 #
############################################################
D=/home/pi-star/Scripts

# git as pi-star, also when the screen runs this with sudo
g() {
    if [ "$(id -u)" = "0" ]; then
        sudo -u pi-star -H git -C "$D" "$@"
    else
        git -C "$D" "$@"
    fi
}

command -v git >/dev/null 2>&1 || { echo "ERROR: git is not installed"; exit 1; }
[ -d "$D/.git" ] || { echo "ERROR: $D is not a git clone"; exit 1; }

# Pi-Star 4 runs read-only; Pi-Star 5 is already read-write
sudo mount -o remount,rw / 2>/dev/null

# earlier versions ran git as root: give it back to pi-star
sudo chown -R pi-star:pi-star "$D"

# never throw away changes made here
if [ -n "$(g status --porcelain --untracked-files=no)" ]; then
    echo "ERROR: Scripts has local changes, not updated"
    exit 1
fi

g fetch -q --tags --force origin || { echo "ERROR: download failed"; exit 1; }

if [ "$(echo "$1" | tr '[:lower:]' '[:upper:]')" = "MAIN" ]; then
    g checkout -q main && g merge -q --ff-only origin/main || { echo "ERROR: update to main failed"; exit 1; }
    tag="main-$(g describe --tags --always)"
else
    tag=$(g describe --tags --abbrev=0 origin/main 2>/dev/null)
    [ -n "$tag" ] || { echo "ERROR: no tagged release of Scripts"; exit 1; }
    g checkout -q --detach "refs/tags/$tag" || { echo "ERROR: update to $tag failed"; exit 1; }
fi

sudo "$D/getstripped.sh" >/dev/null 2>&1

# back to read-only on Pi-Star 4 (getstripped.sh does that too)
command -v systemctl >/dev/null 2>&1 && sudo mount -o remount,ro / 2>/dev/null

echo "Scripts Directory Updated: $tag"
