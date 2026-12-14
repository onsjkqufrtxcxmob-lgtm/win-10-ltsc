#!/bin/bash
set -euo pipefail
cd "$RUNNER_TEMP/reference"
mkdir -p tpm
swtpm socket --terminate --tpm2 --tpmstate dir=tpm --ctrl type=unixio,path=tpm/sock --daemon
function runGuest() {
  sudo setfacl -m u:"$(id -un)":rw /dev/kvm
  qemu-system-x86_64 -smbios "type=1,manufacturer=CI,product=Virtual Machine" -machine q35,accel=kvm,smm=on -cpu host,hv_relaxed,hv_vapic,hv_spinlocks=0x1fff -smp 4 -m 8G -nodefaults -display none -vga std -nic none \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/OVMF/OVMF_CODE_4M.ms.fd -drive if=pflash,format=raw,file=vars.fd \
    -global driver=cfi.pflash01,property=secure,value=on -chardev socket,id=chrtpm,path=tpm/sock -tpmdev emulator,id=tpm0,chardev=chrtpm -device tpm-tis,tpmdev=tpm0 \
    -device qemu-xhci -device usb-kbd -device usb-tablet -drive file=disk.raw,if=none,id=hdd,format=raw,discard=unmap,cache=none -device ide-hd,bus=ide.0,drive=hdd \
    -serial file:serial.txt -monitor unix:mon,server=on,wait=off -daemonize -pidfile qpid "$@"
}
