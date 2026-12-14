function Get-DevPackages([string]$Out) {
    $releases=Read-WebJson 'https://nodejs.org/dist/index.json'
    $node=($releases | Where-Object { $_.lts -and $_.files -contains 'win-x64-msi' } | Select-Object -First 1).version
    if($node -notmatch '^v\d+\.\d+\.\d+$'){throw 'No Node.js LTS for Windows x64'}
    $base="https://nodejs.org/dist/$node"
    $file="node-$node-x64.msi"
    $line=& curl.exe -q -fsSL "$base/SHASUMS256.txt" | Where-Object { $_.EndsWith("  $file") }
    if(!$line -or $line -notmatch '^[0-9a-f]{64} '){throw 'Missing Node.js digest'}
    Receive-File "$base/$file" "$Out\Node.msi" $line.Substring(0,64) 'OpenJS Foundation|Node.js Foundation'
    Receive-File 'https://www.python.org/ftp/python/3.13.12/python-3.13.12-amd64.exe' "$Out\Python.exe" '' 'Python Software Foundation'
    Receive-File 'https://update.code.visualstudio.com/latest/win32-x64/stable' "$Out\VSCode.exe" '' 'Microsoft Corporation'
    $anaconda='Anaconda3-2026.07-1-Windows-x86_64.exe'
    $table=(Invoke-WebRequest -UseBasicParsing 'https://repo.anaconda.com/archive/').Content
    $entry=[regex]::Match($table,([regex]::Escape($anaconda)+'(?:(?!</tr>)[\s\S])*?\b([0-9a-fA-F]{64})\b'))
    if(!$entry.Success){throw 'Missing Anaconda digest'}
    Receive-File "https://repo.anaconda.com/archive/$anaconda" "$Out\Anaconda.exe" $entry.Groups[1].Value
    Get-CodexCLI $Out
    $base='https://downloads.claude.ai/claude-code-releases'
    $version=(& curl.exe -q -fsSL "$base/latest").Trim()
    if ($version -notmatch '^\d+\.\d+\.\d+$'){throw 'No Claude Code release'}
    $info=Read-WebJson "$base/$version/manifest.json"
    $hash=$info.platforms.'win32-x64'.checksum
    if ($hash -notmatch '^[a-f0-9]{64}$'){throw 'Missing Claude Code checksum'}
    Receive-File "$base/$version/win32-x64/claude.exe" "$Out\claude.exe" $hash
    $g=Read-WebJson 'https://api.github.com/repos/git-for-windows/git/releases/latest'
    $git=$g.assets|Where-Object {$_.name -match '^Git-[\d.]+-64-bit.exe$'}|Select-Object -First 1
    if (!$git -or $git.digest -notmatch '^sha256:[a-f0-9]{64}$'){throw 'Missing Git for Windows checksum'}
    Receive-File $git.browser_download_url "$Out\Git.exe" $git.digest.Substring(7)
}
