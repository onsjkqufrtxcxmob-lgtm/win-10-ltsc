#!/bin/bash
# All disk operations target a new sparse file attached to this build's private loop device.
set -euo pipefail
test "$RUNNER_OS" = Linux && test "$GITHUB_ACTIONS" = true
mkdir -p "$RUNNER_TEMP/reference"
cd "$RUNNER_TEMP/reference"
sudo apt-get update -qq
sudo apt-get install -qq --no-install-recommends qemu-system-x86 ovmf swtpm wimtools ntfs-3g mtools dosfstools gdisk genisoimage imagemagick >/dev/null
sudo setfacl -m u:"$(whoami)":rw /dev/kvm
ls -lh /usr/share/OVMF/
df -h .
url=http://dl.delivery.mp.microsoft.com/filestreamingservice/files/ed2f2f41-c845-41d6-869f-efed82548193/26300.10251.261209-2346.26h2_ge_release_svc_refresh_CLIENTCONSUMER_RET_x64FRE_zh-cn.esd
curl -fsSL --retry 3 --retry-all-errors -o source.esd "$url"
echo '07ee677f2656fd56fdf76ef3e7e41ba21f3631c6cc5c1e7f2434f434805a595d  source.esd'|sha256sum -c
wimlib-imagex info source.esd 7|tee edition
grep -iq 'Professional' edition
grep -iq 'zh-CN' edition
test ! -e disk.raw
truncate -s 105G disk.raw
sgdisk -n1:2048:+300M -t1:ef00 -n2:0:+16M -t2:0c01 -n3:0:0 -t3:0700 disk.raw
dev=$(sudo losetup --partscan --find --show disk.raw)
[[ "$dev" == /dev/loop* && "$(sudo losetup -nO BACK-FILE "$dev")" == "$PWD/disk.raw" ]]
trap 'sudo losetup -d "$dev"' EXIT
sudo udevadm settle
sudo mkfs.fat -F32 -n WINBOOT "${dev}p1"
sudo mkntfs -Q -F -L REFOS "${dev}p3" >/dev/null
sudo wimlib-imagex apply source.esd 7 "${dev}p3" --quiet
sudo losetup -d "$dev"
trap - EXIT
wimlib-imagex apply source.esd 1 setup --quiet
wimlib-imagex export source.esd 3 setup/sources/boot.wim --boot --compress=LZX --quiet
cat > init.cmd <<'CMD'
@echo off
wpeinit
echo WINDOWS-PE
(echo select disk 0
echo select partition 1
echo assign letter=S
echo select partition 3
echo assign letter=W
)>X:\letters.txt
diskpart /s X:\letters.txt
if not exist W:\Windows\System32\config\SYSTEM goto fail
echo PE >W:\Factory\pe.txt
bcdboot W:\Windows /s S: /f UEFI
if errorlevel 1 goto fail
if not exist W:\Factory\reference-only goto ready
mkdir W:\Factory\Scratch
for %%a in (Codex Claude) do (
  echo PREP-%%a >>W:\Factory\pe.txt
  dism /English /Image:W:\ /Add-ProvisionedAppxPackage /PackagePath:W:\Factory\MSIX\%%a.msix /SkipLicense /ScratchDir:W:\Factory\Scratch >>W:\Factory\pe.txt 2>&1
  if errorlevel 1 goto fail
)
:ready
echo BOOT-OK >>W:\Factory\pe.txt
wpeutil shutdown
:fail
echo BOOT-FAIL >>W:\Factory\pe.txt
ping -n 25 127.0.0.1 >nul
wpeutil shutdown
CMD
printf '[LaunchApps]\r\n%%SYSTEMROOT%%\\System32\\cmd.exe, "/c X:\\init.cmd"\r\n' > winpeshl.ini
sed -i 's/$/\r/' init.cmd
wimlib-imagex update setup/sources/boot.wim 1 --command='add init.cmd /init.cmd'
wimlib-imagex update setup/sources/boot.wim 1 --command='add winpeshl.ini /Windows/System32/winpeshl.ini'
efi=efi/microsoft/boot/efisys.bin
if test -f setup/efi/microsoft/boot/efisys_noprompt.bin;then efi=efi/microsoft/boot/efisys_noprompt.bin;fi
genisoimage -quiet -udf -J -joliet-long -iso-level 3 -V BOOTPREP -o pe.iso -e "$efi" -no-emul-boot setup
cp /usr/share/OVMF/OVMF_VARS_4M.ms.fd vars.fd
df -h .
