$ErrorActionPreference='Stop'
Get-ChildItem $PSScriptRoot -Filter *.ps1 | ForEach-Object {
    $tokens=$null
    $errors=$null
    $null=[System.Management.Automation.Language.Parser]::ParseFile($_.FullName,[ref]$tokens,[ref]$errors)
    if($errors.Count){throw "$($_.Name): $($errors[0].Message) at $($errors[0].Extent.StartLineNumber)"}
}
[xml]$answer=Get-Content "$PSScriptRoot\Answer.xml" -Raw
if($answer.OuterXml -match 'Password|AutoLogon|UserAccounts|ProductKey|DiskConfiguration|CopyProfile'){throw 'Forbidden setup setting'}
$apps=Get-Content "$PSScriptRoot\Apps.json" -Raw -Encoding UTF8|ConvertFrom-Json
if($apps.Count -ne 14 -or ($apps.id -match 'DingTalk|WeCom')){throw 'Unexpected base packages'}
foreach($app in $apps){
    if($app.sha256 -notmatch '^[a-f0-9]{64}$' -or $app.source -notlike 'https://*'){throw 'Unpinned legacy package'}
}
. "$PSScriptRoot\Privacy.ps1"
$testRoot=Join-Path $env:TEMP ([guid]::NewGuid().ToString('N'))
$profile=New-Item "$testRoot\Users\Default" -ItemType Directory -Force
New-Item "$profile\NTUSER.DAT" -ItemType File |Out-Null
Test-FactoryPrivacy $testRoot
foreach ($file in 'Users\RealUser\unexpected','Users\Default\.codex\auth.json','Users\Default\.claude\settings.json','Users\Default\AppData\Local\Chrome\Cookies','Users\Public\Desktop\private.docx','ProgramData\ToDesk\config.ini','Users\Default\.ssh\id_rsa','Windows\Panther\unattend.xml'){
    $newFile=Join-Path $testRoot $file
    $folder=Split-Path $newFile
    New-Item $folder -ItemType Directory -Force|Out-Null
    New-Item $newFile -ItemType File|Out-Null
    $blocked=$false
    try { Test-FactoryPrivacy $testRoot } catch { $blocked=$true }
    if(!$blocked){throw "Privacy check failed $file"}
    Remove-Item -LiteralPath $folder -Recurse -Force
    Test-FactoryPrivacy $testRoot
}
Remove-Item -LiteralPath $testRoot -Recurse -Force
Write-Host 'PowerShell, configuration and 8 negative privacy fixtures passed'
