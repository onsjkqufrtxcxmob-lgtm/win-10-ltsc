#!/bin/bash
set -euo pipefail
cd "$RUNNER_TEMP/reference"
source "$GITHUB_WORKSPACE/ci/kvm/machine.sh"
runGuest
for i in $(seq 1 90); do
  sleep 15
  if ! test -f qpid || ! kill -0 "$(cat qpid)" 2>/dev/null; then break; fi
done
test ! -f qpid || ! kill -0 "$(cat qpid)" 2>/dev/null
dev=$(sudo losetup --partscan --find --show --read-only disk.raw)
[[ "$dev" == /dev/loop* && "$(sudo losetup -nO BACK-FILE "$dev")" == "$PWD/disk.raw" ]]
sudo udevadm settle
sudo ntfs-3g -o ro,uid="$(id -u)",gid="$(id -g)" "${dev}p3" os
trap 'sudo umount os && sudo losetup -d "$dev"' EXIT
if ! iconv -f UTF-16LE -t UTF-8 os/Smoke/result.txt | grep -q 'PASS';then
  iconv -f UTF-16LE -t UTF-8 os/Smoke/result.txt | grep -oE 'FAIL line [0-9]+' || true
  exit 1
fi
echo 'New local account on validation disk passed'
sudo umount os
sudo losetup -d "$dev"
trap - EXIT
# Reclaim only the newly generated test drive in this temporary job.
test "$PWD" = "$RUNNER_TEMP/reference" && test -f output/install.wim && truncate -s 0 disk.raw
df -h .
