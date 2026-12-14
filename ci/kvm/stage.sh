#!/bin/bash
# Run only on the private loop device made in prepare.sh.
set -euo pipefail
cd "$RUNNER_TEMP/reference"
test "$GITHUB_ACTIONS" = true
test -f disk.raw && test -f vars.fd && test ! -e qpid
pkg="$GITHUB_WORKSPACE/payload"
scripts="$GITHUB_WORKSPACE/win11"
test -d "$pkg"
(cd "$pkg" && sha256sum --quiet -c "$GITHUB_WORKSPACE/ci/kvm/Digests.txt")
dev=$(sudo losetup --partscan --find --show disk.raw)
[[ "$dev" == /dev/loop* && "$(sudo losetup -nO BACK-FILE "$dev")" == "$PWD/disk.raw" ]]
sudo udevadm settle
mkdir -p os
sudo ntfs-3g -o windows_names,uid="$(id -u)",gid="$(id -g)" "${dev}p3" os
trap 'sudo umount os && sudo losetup -d "$dev"' EXIT
test -d os/Windows/System32/config
mkdir os/Factory
while read -r hash rel; do
  [[ "$rel" == *..* || "$rel" == /* ]] && exit 1
  [[ "$rel" == *.tgz ]] && continue
  mkdir -p "os/Factory/$(dirname "$rel")"
  cp "$pkg/$rel" "os/Factory/$rel"
  echo "$hash  os/Factory/$rel"|sha256sum -c --quiet
done < "$GITHUB_WORKSPACE/ci/kvm/Digests.txt"
cp "$scripts"/{Install.ps1,DoubaoKeyboard.cmd,Apps.json,Privacy.ps1} os/Factory/
touch os/Factory/reference-only os/Factory/serial
mkdir -p os/Windows/Panther
cp "$scripts/Answer.xml" os/Windows/Panther/unattend.xml
df -h .
