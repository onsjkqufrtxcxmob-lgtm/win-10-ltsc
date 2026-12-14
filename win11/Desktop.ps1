function Get-DesktopPackages([string]$Root) {
    $info=Read-WebJson 'https://persistent.oaistatic.com/codex-app-prod/windows-store-update.json'
    if ($info.storeProductId -ne '9PLM9XGG6VKS' -or $info.packageIdentity -ne 'OpenAI.Codex' -or $info.buildVersion -notmatch '^\d+\.\d+\.\d+\.\d+$') {throw 'Unknown Codex desktop identity'}
    Receive-File "https://persistent.oaistatic.com/codex-app-prod/releases/$($info.buildVersion)/ChatGPT-x64.msix" "$Root\Codex.msix"
    Receive-File 'https://claude.ai/api/desktop/win32/x64/msix/latest/redirect' "$Root\Claude.msix" '' 'Anthropic'
    foreach ($app in 'Codex','Claude') {
        $file=Join-Path $Root "$app.msix"
        if((Get-AuthenticodeSignature $file).Status -ne 'Valid'){throw "Invalid signature: $app"}
        [xml]$manifest=(tar.exe -xOf $file AppxManifest.xml) -join ' '
        $id=$manifest.Package.Identity
        if ($id.ProcessorArchitecture -ne 'x64'){throw "Wrong architecture: $app"}
        if ($app -eq 'Codex' -and ($id.Name -ne 'OpenAI.Codex' -or $id.Version -ne $info.buildVersion -or $id.Publisher -ne 'CN=50BDFD77-8903-4850-9FFE-6E8522F64D5B')){throw 'Unexpected OpenAI MSIX identity'}
        if ($app -eq 'Claude' -and $id.Name -ne 'Claude'){throw 'Unexpected Claude MSIX identity'}
        Write-Host $id.Name $id.Version $id.Publisher
        $manifest.Package.Dependencies.ChildNodes | ForEach-Object { Write-Host $_.OuterXml }
    }
}
