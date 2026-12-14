#!/bin/bash
set -euo pipefail
cd "$RUNNER_TEMP/reference"
wimlib-imagex apply source.esd 1 final --quiet
wimlib-imagex export source.esd 2 final/sources/boot.wim --compress=LZX --quiet
wimlib-imagex export source.esd 3 final/sources/boot.wim --boot --quiet
ln output/install.wim final/sources/install.wim
printf '[EditionID]\r\nProfessional\r\n[Channel]\r\nRetail\r\n[VL]\r\n0\r\n' >final/sources/ei.cfg
iso=output/Win11-Pro-zh-CN-x64.iso
genisoimage -quiet -udf -allow-limited-size -J -joliet-long -iso-level 3 -V WIN11PRO -o "$iso" -b boot/etfsboot.com -no-emul-boot -boot-load-size 8 -eltorito-alt-boot -e efi/microsoft/boot/efisys.bin -no-emul-boot final
mkdir mounted
sudo mount -o loop,ro -t udf "$iso" mounted
trap 'sudo umount mounted' EXIT
test -f mounted/efi/boot/bootx64.efi
cmp output/install.wim mounted/sources/install.wim
cmp final/sources/boot.wim mounted/sources/boot.wim
python3 "$GITHUB_WORKSPACE/tools/pack.py" output Release
