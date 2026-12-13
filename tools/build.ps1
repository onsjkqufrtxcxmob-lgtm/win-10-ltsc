$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
New-Item -Force -ItemType Directory bin | Out-Null
$zip = Join-Path $PWD 'bin/gh.zip'
$expected = 'c3614688f33174151507c695fecdcf6cb66455106a6c6bcd765d6b1ef71c2135'
if (-not (Test-Path $zip)) {
    Invoke-WebRequest -UseBasicParsing 'https://github.com/cli/cli/releases/download/v2.107.0/gh_2.107.0_windows_amd64.zip' -OutFile $zip
}
if ((Get-FileHash -Algorithm SHA256 -LiteralPath $zip).Hash -ne $expected) { throw 'Unexpected GitHub CLI download' }
$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
$shared = @('/nologo', '/optimize+', '/platform:x64', '/codepage:65001', '/reference:System.Windows.Forms.dll', '/reference:System.Drawing.dll', '/reference:System.IO.Compression.dll','/resource:bin/gh.zip,gh.zip')
$src = (Get-ChildItem -Path downloader -Filter '*.cs').FullName
& $csc @shared '/target:winexe' '/out:bin/LTSC-Downloader.exe' @src
if ($LASTEXITCODE -ne 0) {throw 'Build failed'}
& $csc @shared '/target:exe' '/main:Tests' '/define:WINTEST' '/out:bin/Tests.exe' @src 'tools/Tests.cs'
if ($LASTEXITCODE -ne 0) {throw 'Test build failed'}
Get-FileHash bin/LTSC-Downloader.exe
