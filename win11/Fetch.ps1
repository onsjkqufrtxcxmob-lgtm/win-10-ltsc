# These functions never read a host browser, Git, npm or cloud profile.
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
function Receive-File([string]$Url,[string]$Path,[string]$Hash='', [string]$Publisher='') {
    if ($Url -notmatch '^https://') { throw 'HTTPS required' }
    $parent=Split-Path $Path
    if (!(Test-Path -LiteralPath $parent)) { New-Item -Path $parent -ItemType Directory -Force | Out-Null }
    if (!(Test-Path -LiteralPath $Path)) {
        $tmp=$Path+'.partial'
        & curl.exe -q --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --retry 5 --retry-all-errors --speed-limit 16384 --speed-time 65 --connect-timeout 35 --output $tmp $Url
        if ($LASTEXITCODE) { throw "Download failed: $(Split-Path $Path -Leaf)" }
        Move-Item -LiteralPath $tmp -Destination $Path
    }
    if ($Hash -and (Get-FileHash -LiteralPath $Path).Hash -ne $Hash) { throw "Wrong checksum: $Path" }
    if ($Publisher) {
        $sig=Get-AuthenticodeSignature -LiteralPath $Path
        if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notmatch $Publisher) {throw "Invalid signer: $Path"}
    }
}
function Read-WebJson($Url) {
    $json=& curl.exe -q -fsSL --proto '=https' --retry 3 --connect-timeout 30 $Url
    if ($LASTEXITCODE){throw "No metadata from $([uri]::new($Url).Host)"}
    ($json -join [Environment]::NewLine) | ConvertFrom-Json
}
function Expand-NpmPackage($Info,$Name,$Root) {
    $url=$Info.dist.tarball
    if($url -notmatch '^https://registry\.npmjs\.org/@openai/codex/' -or $Info.dist.integrity -notlike 'sha512-*'){throw 'Unexpected Codex package'}
    $tgz=Join-Path $Root "$Name.tgz"
    Receive-File $url $tgz
    $sha=[BitConverter]::ToString([Convert]::FromBase64String($Info.dist.integrity.Substring(7))).Replace('-','')
    if((Get-FileHash $tgz -Algorithm SHA512).Hash -ne $sha){throw 'npm package digest mismatch'}
    $out=Join-Path $Root "Codex\node_modules\@openai\$Name"
    New-Item $out -ItemType Directory -Force|Out-Null
    & tar.exe -xzf $tgz -C $out --strip-components 1
    if($LASTEXITCODE){throw "Extraction failed: $Name"}
}
function Get-CodexCLI($Root) {
    $pkg=Read-WebJson 'https://registry.npmjs.org/@openai/codex/latest'
    $ref=$pkg.optionalDependencies.'@openai/codex-win32-x64'
    if($ref -notmatch '^npm:@openai/codex@([0-9.]+-win32-x64)$'){throw "Unexpected platform package ($ref)"}
    $native=Read-WebJson "https://registry.npmjs.org/@openai/codex/$($Matches[1])"
    Expand-NpmPackage $pkg codex $Root
    Expand-NpmPackage $native codex-win32-x64 $Root
    '@echo off','"%ProgramFiles%\nodejs\node.exe" "%~dp0node_modules\@openai\codex\bin\codex.js" %*' | Set-Content "$Root\Codex\codex.cmd" -Encoding ASCII
}
