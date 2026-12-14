"""Inspect the stopped, dedicated reference disk. Never import profiles from the host."""
from pathlib import Path
import os,re,sys,shutil,json,fnmatch
root=Path('os')
if not os.path.ismount(root) or not (root/'Factory/reference-only').is_file():
    raise SystemExit('Missing VM marker')
def read(file):
    if not file.exists():return ''
    b=file.read_bytes()
    return b.decode('utf-16' if b.startswith((b'\xff\xfe',b'\xfe\xff')) else 'utf-8-sig','replace')
for step in read(root/'Factory/steps.txt').splitlines():
    if re.fullmatch(r'[a-zA-Z0-9_.-]{1,50}',step):print('Step',step)
if not (root/'Factory/installed.flag').exists():
    failure=read(root/'Factory/FAIL.txt')
    if re.match('^(No executable: |Installer returned |Timeout: |Not found for all users: |Failed check: |Hash mismatch: |Missing package )',failure):print(failure[:160])
    for file in ('Factory/audit.log','Windows/Panther/setuperr.log','Windows/Panther/UnattendGC/setuperr.log'):
        print(file,(root/file).exists(),re.findall('0x[0-9a-fA-F]{8}',read(root/file))[-8:])
    raise SystemExit('Install incomplete')
if 'IMAGE_STATE_GENERALIZE_RESEAL_TO_OOBE' not in read(root/'Windows/Setup/State/State.ini'):
    print('Sysprep status codes',re.findall('0x[0-9a-fA-F]{8}',read(root/'Windows/System32/Sysprep/Panther/setuperr.log'))[-10:])
    raise SystemExit('Not generalized')
if 'sysprep' not in read(root/'Windows/System32/Sysprep/Panther/setupact.log').lower():raise SystemExit('Missing Sysprep log')
for rel in ('Factory','Windows/Panther/unattend.xml','Windows/Panther/Unattend/Unattend.xml','Windows/System32/Sysprep/unattend.xml','ProgramData/ToDesk','Users/Administrator','Users/defaultuser0'):
    p=root/rel
    if p.is_symlink() or not p.resolve().is_relative_to(root.resolve()):raise SystemExit('Unexpected reparse point')
    if p.is_dir():shutil.rmtree(p)
    elif p.exists():p.unlink()
for p in (root/'Program Files/ToDesk').rglob('*'):
    if p.is_file() and p.suffix.lower() in ('.ini','.db','.log','.conf','.sqlite'):p.unlink()
if not (root/'Users/Default/NTUSER.DAT').is_file():raise SystemExit('Default hive missing')
for p in (root/'Users').iterdir():
    if not p.is_symlink() and p.is_dir() and p.name not in ('Default','Public'):raise SystemExit('Unexpected account')
sensitive='auth.json|credentials.json|credentials|id_rsa|id_ed25519|id_ecdsa|.git-credentials|.gitconfig|.npmrc|.netrc|.pypirc|.condarc|cookies|login data|login data for account|web data|history|*.pfx|*.p12|*.ppk|*.kdbx|*.rdp|.env|*.ovpn|*.pem|*.key|ntuser.dat.bak|consolehost_history.txt|hosts.yml|unattend.xml|autounattend.xml'.split('|')
deny='.codex|.claude|.ssh|.aws|.azure|.kube|.gnupg|wechat files|xwechat_files|tencent files|oneauth|identitycache|tdata'.split('|')
for area in ['Users','Windows/System32/config/systemprofile','Windows/ServiceProfiles','ProgramData/ToDesk','Program Files/ToDesk','Windows/Panther','ProgramData/Microsoft/Wlansvc/Profiles/Interfaces']:
    def onerror(e):raise e
    for folder,dirs,files in os.walk(root/area,onerror=onerror) if (root/area).exists() else []:
        if any(d.lower() in deny for d in dirs):raise SystemExit('Identity directory found in '+area)
        for f in files:
            if any(fnmatch.fnmatchcase(f.lower(),x) for x in sensitive):raise SystemExit('Potential credentials in '+area)
            if re.search('/(credentials|vault|tokenbroker|network/downloader|wlansvc/profiles|remote desktop connection manager)/',folder.lower()+'/'):raise SystemExit('State found in '+area)
            if re.search('/users/(public|default)/(downloads|documents|pictures|desktop|videos|music)$',folder.lower()) and f.lower()!='desktop.ini' and not f.lower().endswith('.lnk'):raise SystemExit('Personal data found')
expected=['Program Files/nodejs/node.exe','Python313/python.exe','Anaconda3/python.exe','Program Files/Microsoft VS Code/Code.exe','Program Files/CodexCLI/codex.cmd','Program Files/ClaudeCode/claude.exe','Windows/Setup/Scripts/DoubaoKeyboard.cmd']
for app in json.loads((Path(os.environ['GITHUB_WORKSPACE'])/'win11/Apps.json').read_text()):
    if app.get('exe'):expected.append(app['exe'][3:].replace(chr(92),'/'))
for file in expected:
    p=root
    for part in file.split('/'):
        p=next((x for x in p.iterdir() if x.name.lower()==part.lower()),None)
        if p is None:raise SystemExit('Missing '+file)
    if not p.is_file():raise SystemExit('Expected a regular executable')
print('Sysprep state, profile check and preinstalled file checks passed')
