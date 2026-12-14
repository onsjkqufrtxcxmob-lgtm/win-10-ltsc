#!/bin/bash
set -euo pipefail
cd "$RUNNER_TEMP/reference"
mkdir -p tpm
swtpm socket --tpm2 --tpmstate dir=tpm --ctrl type=unixio,path=tpm/sock --daemon
function runGuest() {
  qemu-system-x86_64 -machine q35,accel=kvm,smm=on -cpu host,hv_relaxed,hv_vapic,hv_spinlocks=0x1fff -smp 4 -m 8G -nodefaults -display none -vga std -nic none \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.ms.fd -drive if=pflash,format=raw,file=vars.fd \
    -global driver=cfi.pflash01,property=secure,value=on -chardev socket,id=chrtpm,path=tpm/sock -tpmdev emulator,id=tpm0,chardev=chrtpm -device tpm-tis,tpmdev=tpm0 \
    -device qemu-xhci -device usb-kbd -device usb-tablet -drive file=disk.raw,if=none,id=hdd,format=raw,discard=unmap,cache=none -device ide-hd,bus=ide.0,drive=hdd \
    -serial file:serial.txt -monitor unix:mon,server=on,wait=off -daemonize -pidfile qpid "$@"
}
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
  sendMonitor 'screendump screen.ppm'
  convert screen.ppm -resize '650x420>' -colors 32 screen.png
  echo "THUMB $(base64 -w0 screen.png)"
}
runGuest -drive file=pe.iso,if=none,id=dvd,format=raw,media=cdrom,readonly=on -device ide-cd,bus=ide.1,drive=dvd,bootindex=1
for i in $(seq 1 130);do
  sleep 2
  if ! test -f qpid || ! kill -0 "$(cat qpid)" 2>/dev/null; then break; fi
  if ((i<12));then sendMonitor 'sendkey spc';fi
  if ((i%20==0));then shot || break;fi
done
strings serial.txt | tail -8
grep -a -q BOOT-OK serial.txt
test ! -f qpid || ! kill -0 "$(cat qpid)" 2>/dev/null
swtpm socket --tpm2 --tpmstate dir=tpm --ctrl type=unixio,path=tpm/sock --daemon
runGuest
for i in 1 2 3 4;do sleep 45;shot;done
sendMonitor quit
