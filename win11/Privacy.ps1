# Offline check only. No logging of file contents or user/account names.
function Test-FactoryPrivacy([string]$Volume) {
    $users=Join-Path $Volume 'Users'
    if(!(Test-Path "$users\Default\NTUSER.DAT")){throw 'Not a Windows image'}
    $profiles=Get-ChildItem -LiteralPath $users -Directory -Force | Where-Object { !($_.Attributes -band [IO.FileAttributes]::ReparsePoint) }
    if(@($profiles|Where-Object {$_.Name -notin @('Default','Public')}).Count){throw 'Other user profile found'}
    $sensitive=@('auth.json','credentials.json','credentials','id_rsa','id_ed25519','id_ecdsa','.git-credentials','.gitconfig','.npmrc','.netrc','.pypirc','.condarc','Cookies','Login Data','Login Data For Account','Web Data','History','*.pfx','*.p12','*.ppk','*.kdbx','*.rdp','.env','*.ovpn','*.pem','*.key','NTUSER.DAT.bak','ConsoleHost_history.txt','hosts.yml','unattend.xml','autounattend.xml')
    $forbidden=@('.codex','.claude','.ssh','.aws','.azure','.kube','.gnupg','WeChat Files','xwechat_files','Tencent Files','OneAuth','IdentityCache','tdata')
    $roots=@($users,"$Volume\Windows\System32\config\systemprofile","$Volume\Windows\ServiceProfiles","$Volume\ProgramData\ToDesk","$Volume\Program Files\ToDesk","$Volume\Windows\Panther")
    $todo=New-Object 'System.Collections.Generic.Stack[string]'
    foreach($item in $roots){if(Test-Path -LiteralPath $item){$todo.Push($item)}}
    while($todo.Count){
        $current=$todo.Pop()
        foreach($obj in Get-ChildItem -LiteralPath $current -Force -ErrorAction Stop) {
            if($obj.Attributes -band [IO.FileAttributes]::ReparsePoint){continue}
            if($obj.PSIsContainer){
                if($obj.Name -in $forbidden){throw 'Account data folder detected'}
                $todo.Push($obj.FullName)
            } else {
                foreach($pattern in $sensitive){if($obj.Name -like $pattern){throw 'Potential secret, login history or answer file detected'}}
                if($obj.FullName -match '\\(Credentials|Vault|TokenBroker|Network\\Downloader|Wlansvc\\Profiles|Remote Desktop Connection Manager)\\'){throw 'Credential storage found'}
                if($obj.FullName -match '\\ToDesk\\.*\.(ini|conf|db|sqlite|log)$'){throw 'ToDesk state detected'}
            }
        }
    }
    if (Get-ChildItem "$Volume\ProgramData\Microsoft\Wlansvc\Profiles\Interfaces" -Recurse -Filter '*.xml' -ErrorAction SilentlyContinue){throw 'Wi-Fi profile present'}
    foreach ($d in @('Default','Public')) {
        foreach ($name in @('Downloads','Documents','Pictures','Desktop','Videos','Music')){
            $path=Join-Path $users "$d\$name"
            if(Test-Path $path){
                $extra=Get-ChildItem $path -File -Force | Where-Object { $_.Name -ne 'desktop.ini' -and $_.Extension -ne '.lnk' }
                if($extra){throw 'Unexpected personal file in default or shared folder'}
            }
        }
    }
}
function Set-DefaultProfile([string]$Volume) {
    $hive='Factory'+[guid]::NewGuid().ToString('N')
    & reg.exe load "HKLM\$hive" "$Volume\Users\Default\NTUSER.DAT" | Out-Null
    if ($LASTEXITCODE){throw 'Cannot load offline Default registry'}
    try {
        $base="HKLM\$hive\Software\Microsoft\Windows\CurrentVersion"
        & reg.exe add "$base\RunOnce" /v SetupKeyboard /t REG_SZ /d 'C:\Windows\Setup\Scripts\DoubaoKeyboard.cmd' /f|Out-Null
        if($LASTEXITCODE){throw 'Keyboard preference failed'}
        foreach($ui in 'ClassicStartMenu','NewStartPanel'){
            & reg.exe add "$base\Explorer\HideDesktopIcons\$ui" /v '{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}' /t REG_DWORD /d 1 /f|Out-Null
            if($LASTEXITCODE){throw 'Desktop preference failed'}
        }
    } finally {
        & reg.exe unload "HKLM\$hive"|Out-Null
        if($LASTEXITCODE){throw 'Cannot unload offline Default registry'}
    }
}
