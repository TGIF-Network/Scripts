# Scripts — TGIF Network tools for Pi-Star hotspots

Scripts for Pi-Star hotspots on the TGIF DMR network, mostly for the
TGIF Nextion touch screens. They live in `/home/pi-star/Scripts`.

**Where each one runs** (the "Runs on" column):

- **4 + 5**: the same file works on Pi-Star 4 (Raspberry Pi OS) and Pi-Star 5 (Alpine / BusyBox).
- **4**: Pi-Star 3/4 only (bash, systemd, `/etc/mmdvmhost` as a file).
- **5**: Pi-Star 5 only.

On Pi-Star 4 the card is read-only, so the scripts make it writable
(`sudo mount -o remount,rw /`) before they change anything.

**Keeping Scripts up to date:** `sudo /home/pi-star/Scripts/update.sh` installs
the newest release (tag). `gitcopy.sh` also does this before it installs a
screen package.

---

## Start here

| Script | Runs on | What it does |
|--------|---------|--------------|
| `tgif-install.sh` | 4 + 5 | **One-line installer for a new or old hotspot.** Brings Scripts to the newest release. On Pi-Star 5 it can install the NetLock gateway (optional, asks y/n) and WB3IHY's screen support. Installs WB3IHY's screen loader and tests the screen (changes nothing). Installs the newest screen package, then asks "Load it now? (y/n)". It stops at the first step that fails and says why. Default model NX4832K035 (3.5"); give `NX8048P070`, `NX8048K070` (7") or `NX3224K024` (2.4", Pi-Star 4 only) for the others. Command: `cd /tmp && wget -q https://raw.githubusercontent.com/TGIF-Network/Scripts/main/tgif-install.sh && sudo sh tgif-install.sh` |
| `update.sh` | 4 + 5 | Brings `/home/pi-star/Scripts` to the newest Scripts release (tag), then refreshes the ID list (`getstripped.sh`). `update.sh Main` = newest untagged work (testing only). If anything in Scripts was changed by hand it stops and changes nothing. |
| `install-screen.sh` | 5 | Downloads WB3IHY's current `netlock-setup.sh` and runs its `screen` task (screen support for Pi-Star 5). `sudo sh install-screen.sh` |

---

## Screen package download

| Script | Runs on | What it does |
|--------|---------|--------------|
| `gitcopy.sh` | 4 + 5 | **The current one; the screen's Git Copy button runs it.** Downloads the screen package from TGIF-Network on GitHub and installs it in `/home/pi-star/TGIFSpot`. The old one is kept as `TGIFSpot.prev`. Your profiles, passwords and `ColorThemes.ini` are always kept. The release tag goes in `TGIFSpot/tag.txt`. Models: NX4832K035 (3.5"), NX8048P070 / NX8048K070 (7"), NX3224K024 (2.4"). The 2.4" keeps its original layout in `/usr/local/etc/Nextion_Support` and runs on Pi-Star 4 only. On Pi-Star 4 the TFT is also copied to NextionDriver's folder (`/usr/local/etc`) for the Flash button. Brings Scripts up to date first. Log: `/home/pi-star/gc.log`. Example: `gitcopy.sh NX4832K035 Upgrade` (newest release); add `FF` to see progress. |
| `copydata.sh` | 4 | Copies `ColorThemes.ini`, `profiles.ini` or `wifiprofiles.ini` from `Nextion_Temp` to `/etc`. `copydata.sh Colors`, `Profiles` or `WiFi`. Old layout. |
| `nfudt.sh` | 4 | Old layout: `git pull` in `Nextion_Temp`, then copies it into `/usr/local/etc/Nextion_Support`. |
| `gitcopy-orig.sh` | 4 | The 2021 gitcopy (KF6S/VE3RD), kept for reference. |
| `gitcopy2.sh`, `gitcopy3.sh` | 4 | Older menu versions (EA7KDO / VE3ZRD 2.4" and 3.5"). `gitcopy3.sh` starts `gitcopy2.sh` as root. |
| `gitcopy9.sh`, `gitcopygrok.sh` | 4 | Trial rewrites of gitcopy (old `/usr/local/etc` layout). Not used. |
| `gitcopyps5.sh` | 5 | The first Pi-Star 5 gitcopy. Replaced by `gitcopy.sh`. |
| `gitcopytest.sh` | 4 | Downloads the NX4832K035-KDO-Test package. Testing only. |
| `gitzrd.sh` | 4 | Downloads the VE3ZRD packages (NX4832K035-ZRD, NX4024K032-ZRD). |

---

## Loading (flashing) the screen

| Script / file | Runs on | What it does |
|---------------|---------|--------------|
| `flash5.sh` | 4 + 5 | **Fast load with no questions; the screen's Flash button runs it.** Finds the screen's TFT (`TGIFSpot/NX4832K035.tft`, `NX8048P070.tft`, `NX8048K070.tft`, or the 2.4" `/usr/local/etc/NX3224K024.tft`). Loads it with WB3IHY's `nxflash` loader (`/home/pi-star/nxflash`), running on its own so it can stop the program that started it. The hotspot restarts when the load worked. Log: `/tmp/flash5.log`. |
| `flash5b.sh` | 4 + 5 | The same fast loader from the command line. It lists every TFT it finds, newest first (1 = the screen's own), then asks y/n. `sudo sh flash5b.sh` or `sudo sh flash5b.sh FILE.tft` |
| `flash.sh` | 4 | The old slow loader (Python 3, `nextion.py`). Menu of the TFTs in `/usr/local/etc`; stops the services, loads, reboots. |
| `flash-bak.sh` | 4 | Older `flash.sh` (Python 2). |
| `flashP5.sh` | 5 | Slow loader for Pi-Star 5 (`nextionP5.py`). Menu of the TFTs in TGIFSpot. |
| `flashnextion.sh` | 5 | Same as `flashP5.sh`, using `TGIFSpot/nextion.py`. |
| `nextion.py` | 4 + 5 | The Python TFT uploader (Alex Koren, Python 3 by MW0MWZ, GPL). |
| `nextionP5.py` | 5 | `nextion.py` with a longer wait and 512-byte writes, for Pi-Star 5's serial port. |

Fast loading needs WB3IHY's loader, installed once with
`sudo sh netlock-setup.sh screen-load` (`tgif-install.sh` does this for you).

---

## Screen tools

| Script | Runs on | What it does |
|--------|---------|--------------|
| `nxinfo.sh` | 4 + 5 | Asks the screen what it is and reports it: model, firmware, serial number, flash size, speed. `-f` = full report with all its settings, `-y` = no question first. Read-only: it changes nothing in the screen. Pi-Star 4: the radio is off for about half a minute. Pi-Star 5: the radio stays on. Report also in `/tmp/nxinfo.txt`. `sudo sh nxinfo.sh -f` |
| `nxbaud.sh` | 4 + 5 | Shows or sets the screen's serial speed. `sudo sh nxbaud.sh` (menu), `... show`, `... set 115200`. The program using the screen is paused during the test. |
| `nxsend.sh` | 4 + 5 | Sends a value to the screen, reads one back, or sends a raw command. Examples: `nxsend.sh -p MMDVM t5 "40.0F"`, `nxsend.sh -q -p MMDVM t448` (read), `nxsend.sh -g Info` (change page), `nxsend.sh -r 'dim=60'`. `-n` = number field, `-c S0` = press a component. Needs root or the dialout group. |
| `nslog.sh` | 4 | Sets NextionDriver's log level: `nslog.sh 2` (normal) or `nslog.sh 4` (debug). |

---

## NextionDriver (Pi-Star 3/4)

| Script / file | Runs on | What it does |
|---------------|---------|--------------|
| `IND.sh` | 4 | **NextionDriver installer (menu).** Can update Pi-Star first and continue after the reboot, or install without the update. Sets the port (USB or GPIO pins), temperature unit (F or C) and the firewall rule, and installs the ID list. Option 7 downloads the screen files with `gitcopy.sh`. |
| `INDGrok.sh` | 4 | A tidier rewrite of `IND.sh`, doing the same job. |
| `installND127.sh` | 4 | Puts the included `NextionDriver` (1.27, patched) into `/usr/local/bin` and restarts it. |
| `NextionDriver` | 4 | NextionDriver 1.27 program (ARM), used by `installND127.sh`. |
| `updatend.sh` | 4 | Builds NextionDriver from ON7LDS's source on GitHub, installs it and shows the new version. With any argument the build runs quietly. |
| `setfw.sh` | 4 | Firewall rule that lets the hotspot reach TCP port 5040 (the TGIF API), then runs `pistar-firewall`. |

---

## DMR ID list

| Script / file | Runs on | What it does |
|---------------|---------|--------------|
| `getstripped.sh` | 4 + 5 | Downloads the RadioID user list. Pi-Star 4: saves `/usr/local/etc/stripped.csv`, makes `stripped2.csv` with short names (United States → USA, Canada → Can, Australia → Aus) and copies it to `/home/nextion-screen/user.csv` (the same place as Pi-Star 5). Sets the nightly job to run this script. The download is checked before anything is replaced. Pi-Star 5: nothing to do, nextion-screen keeps the list. |
| `queryradioid.sh` | 4 + 5 | Looks up one call sign on RadioID.net and prints it as CSV. `queryradioid.sh VE3RD` |
| `user.csv` | — | A copy of the RadioID user list (NextionDriver 1.27 reads this name). |
| `stripped2.csv`, `DMRIds.dat` | — | The same list in the shortened form (the two files are identical). |
| `country.csv` | — | Country names with their 2- and 3-letter codes. |
| `groups.txt` | — | TGIF talk group numbers and names (JSON). |

---

## DMR networks and host files (Pi-Star 3/4)

| Script / file | Runs on | What it does |
|---------------|---------|--------------|
| `releasetg.sh` | 4 | Drops the current TGIF talk group (links to TG 4000) through the TGIF API. Finds your DMR ID in `/etc/mmdvmhost`, or in `/etc/dmrgateway` when DMRGateway is used. `releasetg.sh [slot]`; default slot 2. |
| `prime.sh` | 4 | Adds the TGIF Prime server to `/root/DMR_Hosts.txt`, using the 16-character security password given on the command line or found in `/home/pi-star/Prime.txt`, then updates the host files. |
| `mnet.sh` | 4 | The same for MNet_Network (`mnetdmr.com`, 15-character password or `/home/pi-star/MNet.txt`). |
| `mnetcom.sh` | 4 | Changes the old MNet address `mnet.hopto.org` to `mnetdmr.com` in `/etc/DMR_Hosts.txt` (keeps a `.bak`). |
| `p25mnet.sh` | 4 | Adds the MNet P25 talk groups 10210 and 10211 to `/root/P25Hosts.txt`, then updates the host files. |
| `nss.sh`, `nss2.sh` | 4 | Old menu editors for a DMR host entry (`nss2.sh` looks for `prime`). Help text in `nss.info` / `nss2.info`. Obsolete. |
| `uhf.sh` | 4 | Runs Pi-Star's host file update (`HostFilesUpdate.sh`). |
| `netlock-setup.sh` | 5 | A copy of WB3IHY's DMRGateway-RD-NetLock setup (menu or a task name: `install`, `settings`, `rebuild`, `reinstall`, `restore`, `screen`, `screen-load`, `screen-probe`). Never asks for or changes passwords. `tgif-install.sh` and `install-screen.sh` download the current copy. |

---

## Pi-Star settings

| Script | Runs on | What it does |
|--------|---------|--------------|
| `hsconfig.sh` | 4 | Big menu to view and edit MMDVMHost: modes, DMR master servers, DMRGateway networks, timers, running services, log files. |
| `modes.sh` | 4 | Tick list to turn D-Star, DMR, YSF, NXDN and P25 on or off in `/etc/mmdvmhost`. |
| `lookup.sh` | 4 | Sets the dashboard call sign lookup: `lookup.sh Q` (QRZ, default) or `lookup.sh R` (RadioID). |
| `restartMMDVM.sh` | 4 + 5 | Pi-Star 4: restarts MMDVMHost. Pi-Star 5: does nothing (MMDVM-Host is run by pistar-mcp) and says so. |
| `getversions.sh` | 4 | Shows the Pi-Star version (`/etc/pistar-release`). |
| `encodepw.sh` | 4 + 5 | Stores the Pi-Star password (Base64; encoded, not encrypted) in `TGIFSpot/profiles/pspass`, root only, for the screen scripts that need it. |

---

## WiFi

| Script | Runs on | What it does |
|--------|---------|--------------|
| `wifi.sh` | 4 | Scans for WiFi networks, lets you pick one, asks for the password, connects with `nmcli`. `wifi.sh Home` / `wifi.sh Phone` connect to two preset networks. |
| `createwpasupplicant.sh` | 4 | Asks for an SSID and password and writes `/home/pi-star/wpa_supplicant.conf`. Add `install` to copy it to `/etc/wpa_supplicant/`. Run with sudo. |
| `startwifi.sh` | 4 | Template: put your SSID and password in it, then it connects with `nmcli`. |

---

## P25 reflector

| Script / file | Runs on | What it does |
|---------------|---------|--------------|
| `P25R-Install.sh` | 4 | Downloads g4klx's P25Clients, builds P25Reflector, installs it with its `.ini`. |
| `p25reflector.service` | 4 | Start / stop / restart / status script for P25Reflector. |

---

## Dashboard

| File | What it is |
|------|------------|
| `functions.php` | A patched Pi-Star 4 dashboard `functions.php` (fixes the P25 "Not Linked" display). Copy it over the dashboard's own file. |

---

## Backups and leftovers

These are old copies kept for reference. Nothing runs them:
`*.bak-YYYYMMDD`, `*.save` (`getversions.sh.save`, `gitcopyps5.sh.save`) and `0` (an empty file).
