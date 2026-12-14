#!/bin/bash
set -euo pipefail
cd "$RUNNER_TEMP/reference"
test "$GITHUB_ACTIONS" = true
test ! -f qpid || ! kill -0 "$(cat qpid)" 2>/dev/null
dev=$(sudo losetup --partscan --find --show disk.raw)
[[ "$dev" == /dev/loop* && "$(sudo losetup -nO BACK-FILE "$dev")" == "$PWD/disk.raw" ]]
sudo udevadm settle
function mountOs {
  sudo ntfs-3g -o windows_names,uid="$(id -u)",gid="$(id -g)" "${dev}p3" os
  trap 'sudo umount os && sudo losetup -d "$dev"' EXIT
}
mountOs
python3 "$GITHUB_WORKSPACE/ci/kvm/check.py"
sudo umount os
trap 'sudo losetup -d "$dev"' EXIT
mkdir output
sudo wimlib-imagex capture "${dev}p3" output/install.wim 'Windows 11 Pro' 'Windows 11 Pro zh-CN x64' --flags=Professional --compress=LZX --check --quiet
sudo chown "$(id -u):$(id -g)" output/install.wim
wimlib-imagex info output/install.wim 1 | tee captured.txt
grep -iq 'Professional' captured.txt
grep -iq 'zh-CN' captured.txt
wimlib-imagex verify output/install.wim --quiet
df -h .
# This volume was created only for this isolated workflow. Keep the WIM read-only during the test.
test "$(sudo blkid -s LABEL -o value "${dev}p3")" = REFOS
sudo mkntfs -Q -F -L VERIFY "${dev}p3" >/dev/null
sudo wimlib-imagex apply output/install.wim 1 "${dev}p3" --quiet
mountOs
test ! -d os/Factory
mkdir os/Smoke
cp "$GITHUB_WORKSPACE/win11/"{Test-FirstBoot.ps1,Apps.json} os/Smoke
python3 - <<'PY'
import os,uuid
from pathlib import Path
s=(Path(os.environ['GITHUB_WORKSPACE'])/'ci/Smoke.ps1').read_text()
def put(rel,txt):
    Path('os',rel).write_text(txt.strip().replace('\n','\r\n')+'\r\n',encoding='utf-8-sig')
put('Smoke/Check.ps1',s.replace(r'Set-Content C:\Smoke\result.txt',r'Set-Content -Encoding Unicode C:\Smoke\result.txt').split("@'\n",1)[1].split("\n'@ |Set-Content",1)[0])
put('Windows/Panther/unattend.xml',s.split('@"\n',1)[1].split('\n"@ |Set-Content',1)[0].replace('$secret',uuid.uuid4().hex+'!Z3q'))
PY
