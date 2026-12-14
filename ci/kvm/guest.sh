#!/bin/bash
source "$GITHUB_WORKSPACE/ci/kvm/machine.sh"
function sendMonitor() {
  python3 - "$1" <<'PY'
import socket,sys,time
s=socket.socket(socket.AF_UNIX)
s.connect("mon")
s.sendall((sys.argv[1]+"\n").encode())
time.sleep(.3)
s.close()
PY
}
function shot() {
  sendMonitor "screendump $PWD/screen.ppm"
  test -s screen.ppm || return 1
  convert screen.ppm -resize '650x420>' -colors 32 screen.png
  echo "THUMB $(base64 -w0 screen.png)"
}
runGuest -drive file=pe.iso,if=none,id=dvd,format=raw,media=cdrom,readonly=on -device ide-cd,bus=ide.1,drive=dvd,bootindex=1
for i in $(seq 1 260);do
  sleep 2
  if ! test -f qpid || ! kill -0 "$(cat qpid)" 2>/dev/null; then break; fi
  if ((i<12));then sendMonitor 'sendkey spc';fi
  if ((i%20==0));then shot || true;fi
done
test ! -f qpid || ! kill -0 "$(cat qpid)" 2>/dev/null
sleep 2
dev=$(sudo losetup --partscan --find --show --read-only disk.raw)
[[ "$dev" == /dev/loop* && "$(sudo losetup -nO BACK-FILE "$dev")" == "$PWD/disk.raw" ]]
sudo udevadm settle
trap 'sudo losetup -d "$dev"' EXIT
sudo ntfscat "${dev}p3" /Factory/pe.txt | grep -aE '^(PE|PREP-|BOOT-|Error:)' | head -15 || true
sudo ntfscat "${dev}p3" /Factory/pe.txt | grep -a 'BOOT-OK'
sudo losetup -d "$dev"
trap - EXIT
swtpm socket --terminate --tpm2 --tpmstate dir=tpm --ctrl type=unixio,path=tpm/sock --daemon
runGuest
if [[ "${BUILD_APPS:-no}" != yes ]];then
  for i in 1 2 3 4;do sleep 45;shot;done
  sendMonitor quit
  exit
fi
for i in $(seq 1 325);do
  sleep 20
  if ! test -f qpid || ! kill -0 "$(cat qpid)" 2>/dev/null; then break; fi
  grep -aoE 'STAGE [A-Za-z0-9_.-]{1,50}' serial.txt | tail -1 || true
  if ((i==4 || i==12 || i==20));then shot || true;fi
  if ((i%12==0));then
    shot || true
    state=$(sha256sum screen.ppm | cut -d' ' -f1)
    if [[ "$state" == "${previous:-}" ]];then idle=$((idle+1));else idle=0;fi
    previous=$state
    if ((idle>=3)) && ! grep -aq STAGE serial.txt;then
      echo 'No install events and unchanged boot screen for twelve minutes'
      sendMonitor quit || true
      sleep 6
      break
    fi
  fi
done
test ! -f qpid || ! kill -0 "$(cat qpid)" 2>/dev/null
df -h .
