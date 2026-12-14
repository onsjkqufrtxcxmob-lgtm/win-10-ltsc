# Run in the offline reference VM only.
$ErrorActionPreference='Stop'
$root='C:\Factory'
Set-Location $root
if(!(Test-Path "$root\reference-only") -or !(Get-CimInstance Win32_ComputerSystem).Model.Contains('Virtual Machine') -or
   ([System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value -notlike '*-500') -or
   @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue).Count){throw 'Must run on the dedicated offline audit VM'}
function Write-Stage([string]$Code){
    if($Code -notmatch '^[A-Za-z0-9_.-]{1,50}$'){throw 'Invalid progress event'}
    $Code | Add-Content C:\Factory\steps.txt
    if(Test-Path C:\Factory\serial){
        cmd.exe /d /c "echo STAGE $Code >COM1"
    }else{
        $key='HKLM:\SOFTWARE\Microsoft\Virtual Machine\Guest'
        if(Test-Path $key){Set-ItemProperty -Path $key -Name FactoryStage -Value $Code -ErrorAction SilentlyContinue}
    }
}
function Install-PackageFile($path,$arguments,[int]$minutes=20) {
    Write-Host "Installing $path"
    Write-Stage (Split-Path $path -Leaf)
    $p=Start-Process $path -ArgumentList $arguments -PassThru
    if (!$p.WaitForExit(60000*$minutes)){throw "Timeout: $path"}
    if($p.ExitCode -notin @(0,3010,1638)){throw "Installer returned $($p.ExitCode): $path"}
}
function Add-Link($name,$exe,$folder='C:\Users\Public\Desktop',$arguments='') {
    if (!(Test-Path -LiteralPath $exe -PathType Leaf)){throw "No executable: $exe"}
    $shell=New-Object -ComObject WScript.Shell
    $shortcut=$shell.CreateShortcut((Join-Path $folder $name))
    $shortcut.TargetPath=$exe
    $shortcut.Arguments=$arguments
    $shortcut.WorkingDirectory=Split-Path $exe
    $shortcut.Save()
}
try {
    Write-Stage AuditUser
    Start-Transcript C:\Factory\audit.log
    $apps=Get-Content "$root\Apps.json" -Raw -Encoding UTF8|ConvertFrom-Json
    $start='C:\ProgramData\Microsoft\Windows\Start Menu\Programs'
    foreach($app in $apps){
        Write-Stage $app.id
        $exe=Join-Path $root $app.file
        if((Get-FileHash $exe).Hash -ne $app.sha256){throw "Hash mismatch: $($app.id)"}
        if($app.flags -eq 'msi'){Install-PackageFile msiexec.exe "/i $exe /qn /norestart ALLUSERS=1"}
        elseif($app.id -eq 'Quark'){
            # Avoid per-user setup under the temporary administrator.
            $quarkDir='C:\Program Files\QuarkCloudDrive'
            & "$root\innoextract.exe" -s -d "$root\Quark" "$exe"
            if(Test-Path "$root\Quark\app\app-3.24.0\QuarkCloudDrive.exe"){
                Copy-Item "$root\Quark\app" $quarkDir -Recurse
            }else{
                Install-PackageFile $exe '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /ALLUSERS /DIR="C:\Program Files\QuarkCloudDrive"' 4
            }
        } else { Install-PackageFile $exe $app.flags }
        if(!$app.exe){continue}
        for($wait=0; $wait -lt 25 -and !(Test-Path $app.exe); $wait++){Start-Sleep 2}
        if($app.id -eq 'Baidu' -and !(Test-Path $app.exe) -and (Test-Path "$env:APPDATA\baidunetdisk\BaiduNetdisk.exe")){
            Stop-Process -Name BaiduNetdisk -ErrorAction SilentlyContinue
            Copy-Item "$env:APPDATA\baidunetdisk" (Split-Path $app.exe) -Recurse
        }
        if($app.desktop){Add-Link $app.link $app.exe}
        else{Add-Link $app.link $app.exe $start}
    }
    Install-PackageFile msiexec.exe '/i C:\Factory\Node.msi /qn /norestart'
    Install-PackageFile .\Python.exe '/quiet InstallAllUsers=1 TargetDir=C:\Python313 PrependPath=1 Include_pip=1 Include_test=0 Include_launcher=1 InstallLauncherAllUsers=1'
    Install-PackageFile .\Anaconda.exe '/InstallationType=AllUsers /AddToPath=0 /RegisterPython=0 /S /D=C:\Anaconda3' 70
    Install-PackageFile .\Git.exe '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-'
    Install-PackageFile .\VSCode.exe '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /MERGETASKS="addtopath,!runcode"'
    Add-Link 'Visual Studio Code.lnk' 'C:\Program Files\Microsoft VS Code\Code.exe'
    Add-Link 'Anaconda Prompt.lnk' "$env:SystemRoot\System32\cmd.exe" $start '/K C:\Anaconda3\Scripts\activate.bat C:\Anaconda3'
    if(Test-Path C:\Anaconda3\Scripts\anaconda-navigator.exe){
        Add-Link 'Anaconda Navigator.lnk' 'C:\Anaconda3\Scripts\anaconda-navigator.exe'
    }
    Copy-Item .\Codex 'C:\Program Files\CodexCLI' -Recurse
    $cli=New-Item 'C:\Program Files\ClaudeCode' -ItemType Directory
    Copy-Item .\claude.exe $cli.FullName
    $mp=[Environment]::GetEnvironmentVariable('Path','Machine')
    $mp='C:\Python313;C:\Python313\Scripts;C:\Program Files\CodexCLI;C:\Program Files\ClaudeCode;C:\Program Files\nodejs;C:\Program Files\Git\cmd;'+$mp
    [Environment]::SetEnvironmentVariable('Path',$mp,'Machine')
    $env:Path=$mp
    foreach($cmd in 'node.exe','npm.cmd','python.exe','codex.cmd','claude.exe','git.exe','C:\Anaconda3\python.exe','C:\Anaconda3\Scripts\conda.exe'){
        & $cmd --version
        if ($LASTEXITCODE){throw "Failed check: $cmd"}
    }
    foreach($format in '7z','zip'){
        & 'C:\Program Files\7-Zip\7z.exe' a "-t$format" "$root\test.$format" "$root\Apps.json"
        if($LASTEXITCODE){throw "Archive creation failed: $format"}
        & 'C:\Program Files\7-Zip\7z.exe' t "$root\test.$format"
        if($LASTEXITCODE){throw "Archive verification failed: $format"}
    }
    Install-PackageFile .\Kugou.exe '/S'
    Install-PackageFile .\TBTool.exe '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /DIR=C:\TBTool' 5
    foreach($target in 'KuGou.exe','图吧工具箱.exe'){
        $path=Get-ChildItem 'C:\Program Files','C:\Program Files (x86)','C:\TBTool','C:\KuGou','C:\图吧工具箱' -File -Filter $target -Recurse -ErrorAction SilentlyContinue|Select-Object -First 1
        if(!$path){throw "Not found for all users: $target"}
        Add-Link ($path.BaseName+'.lnk') $path.FullName
    }
    # No user profiles are copied to Default. Only enable the installed Chinese keyboard.
    New-Item C:\Windows\Setup\Scripts -ItemType Directory -Force | Out-Null
    Copy-Item .\DoubaoKeyboard.cmd 'C:\Windows\Setup\Scripts\DoubaoKeyboard.cmd' -Force
    Stop-Service -Name ToDesk_Service -Force -ErrorAction SilentlyContinue
    Get-Process -Name ToDesk,ToDesk_Service -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    if(Test-Path "$root\serial"){
        . "$root\Privacy.ps1"
        Set-DefaultProfile 'C:'
        $provisioned=Get-AppxProvisionedPackage -Online
        foreach($packageName in 'OpenAI.Codex','Claude'){
            if($provisioned.DisplayName -notcontains $packageName){throw "Missing package $packageName"}
        }
    }
    Write-Stage Sysprep
    Stop-Transcript
    'User applications ready'|Set-Content .\installed.flag
    Start-Sleep 10
    if(Test-Path C:\Windows\Panther\unattend.xml){Remove-Item C:\Windows\Panther\unattend.xml -Force}
    $clean='C:\Windows\System32\Sysprep\Sysprep.exe'
    Start-Process $clean -ArgumentList '/generalize /oobe /shutdown /quiet'
} catch {
    Write-Stage "ErrorLine$($_.InvocationInfo.ScriptLineNumber)"
    $_.Exception.Message|Set-Content "$root\FAIL.txt"
    Write-Error $_ -ErrorAction Continue
    Stop-Computer -Force
}
