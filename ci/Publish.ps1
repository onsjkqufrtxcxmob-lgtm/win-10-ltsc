# This step requires an earlier successful deployment and new-user test.
$ErrorActionPreference='Stop'
$tag='win11-pro-v1'
$folder=if ($env:RUNNER_OS -eq 'Linux'){"$env:RUNNER_TEMP/reference/Release"}else{'D:\OfficeBuild\Release'}
$manifest=Get-Content "$folder/win11-media.json" -Raw|ConvertFrom-Json
function Get-ReleaseAssets {
    $r=gh api "repos/$env:GH_REPO/releases/tags/$tag" | ConvertFrom-Json
    if($LASTEXITCODE -or $r.tag_name -ne $tag -or !$r.prerelease){ throw 'Unexpected release state' }
    $r.assets
}
$assets=Get-ReleaseAssets
if($assets.name -contains 'win11-media.json'){throw 'Media already published'}
foreach($part in $manifest.parts){
    $f=Join-Path $folder $part.name
    if((Get-FileHash $f).Hash -ne $part.sha256){throw 'Invalid local fragment'}
    if ($assets.name -notcontains $part.name) {
        gh release upload $tag $f
        if($LASTEXITCODE){throw 'Asset upload failed'}
    }
}
$assets=Get-ReleaseAssets
foreach ($part in $manifest.parts){
    $remote=$assets|Where-Object name -eq $part.name
    if($remote.state -ne 'uploaded' -or $remote.size -ne $part.size -or $remote.digest -ne ('sha256:'+$part.sha256)){throw 'Remote fragment incomplete'}
}
gh release upload $tag "$folder/win11-media.json"
if ($LASTEXITCODE){throw 'Manifest upload failed'}
