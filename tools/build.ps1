$ErrorActionPreference='Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
New-Item -Force -ItemType Directory bin|Out-Null
$csc=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$common=@('/nologo','/optimize+','/platform:x64','/codepage:65001','/reference:System.Drawing.dll','/reference:System.Windows.Forms.dll','/reference:System.Web.Extensions.dll')
$src=(Get-ChildItem -Path downloader -Filter '*.cs').FullName
& $csc @common /target:winexe /out:bin\Win11-Pro-Downloader.exe @src
if($LASTEXITCODE){throw 'Build failed'}
& $csc @common /main:Tests /target:exe /out:bin\Tests.exe @src tools\Tests.cs
if($LASTEXITCODE){throw 'Test build failed'}
python tools/pack.py bin/fixture --fixture
if($LASTEXITCODE){throw 'Test catalog failed'}
.\bin\Tests.exe
if($LASTEXITCODE){throw 'Downloader testing failed'}
Get-FileHash bin\Win11-Pro-Downloader.exe | Format-List
