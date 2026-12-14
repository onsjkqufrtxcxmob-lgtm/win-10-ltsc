# Run manually in a disposable, newly deployed test VM, before opening any account.
$ErrorActionPreference='Stop'
if ((Get-CimInstance Win32_OperatingSystem).OperatingSystemSKU -ne 48){throw 'Expected Windows Professional'}
if(Test-Path C:\Factory){throw 'Staging directory still present'}
foreach ($rel in '.codex\auth.json','.claude\.credentials.json','.ssh\id_rsa','.git-credentials','.npmrc','AppData\Roaming\GitHub CLI\hosts.yml'){
    if(Test-Path -LiteralPath (Join-Path $env:USERPROFILE $rel)){throw 'Unexpected user credentials'}
}
$apps=Get-Content "$PSScriptRoot\Apps.json" -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($app in $apps){
    if($app.exe -and !(Test-Path -LiteralPath $app.exe)){throw "Missing $($app.id)"}
}
foreach ($unwanted in 'C:\Program Files (x86)\WXWork\WXWork.exe','C:\Program Files (x86)\DingDing\DingtalkLauncher.exe'){
    if(Test-Path $unwanted){throw 'Unexpected office app'}
}
$desktopApps=Get-AppxPackage
foreach ($app in 'OpenAI.Codex','Claude'){
    $installed=$desktopApps|Where-Object {$_.Name -eq $app}
    if(!$installed -or $installed.Status -ne 'Ok'){throw "Missing or unhealthy package: $app"}
}
$ws=New-Object -ComObject WScript.Shell
foreach($item in 'KuGou','图吧工具箱','Visual Studio Code'){
    $file="C:\Users\Public\Desktop\$item.lnk"
    if(!(Test-Path -LiteralPath $file) -or !(Test-Path -LiteralPath ($ws.CreateShortcut($file).TargetPath))){throw "Broken shortcut: $item"}
}
if((Get-Command python.exe).Source -ne 'C:\Python313\python.exe'){throw 'Python PATH conflict'}
foreach($tool in 'python.exe','node.exe','npm.cmd','code.cmd','git.exe','claude.exe','codex.cmd','C:\Anaconda3\Scripts\conda.exe'){
    & $tool --version
    if($LASTEXITCODE){throw "Program check failed: $tool"}
}
& python.exe -m pip --version
if($LASTEXITCODE){throw 'pip failed'}
& 'C:\Anaconda3\python.exe' -c "import sys; assert sys.prefix.lower()==r'c:\anaconda3'"
if($LASTEXITCODE){throw 'Anaconda Python failed'}
Write-Host 'New-user smoke tests passed. Check the graphical apps and verify they are signed out.'
