# Only downloaded installers, no user profiles or package manager configuration.
Get-DesktopPackages $store.FullName
Get-DevPackages $factory.FullName
Receive-File 'https://github.com/dscharrer/innoextract/releases/download/1.9/innoextract-1.9-windows.zip' "$Work\inno.zip" '6989342C9B026A00A72A38F23B62A8E6A22CC5DE69805CF47D68AC2FEC993065'
Expand-Archive "$Work\inno.zip" -DestinationPath "$Work\inno"
Copy-Item "$Work\inno\innoextract.exe" $factory.FullName
foreach($name in 'Install.ps1','Apps.json','DoubaoKeyboard.cmd'){Copy-Item "$PSScriptRoot\$name" $factory.FullName}
$packageList=Get-Content "$factory\Apps.json" -Raw -Encoding UTF8 | ConvertFrom-Json
foreach($app in $packageList){
    Write-Host "Verify package" $app.id
    $pkg=Join-Path $factory.FullName $app.file
    if($PackageCache){
        $cacheFile=Join-Path $PackageCache (Split-Path $app.file -Leaf)
        if(Test-Path -LiteralPath $cacheFile -PathType Leaf){
            if((Get-FileHash -LiteralPath $cacheFile).Hash -ne $app.sha256){throw "Wrong local package: $($app.id)"}
            New-Item (Split-Path $pkg) -ItemType Directory -Force|Out-Null
            [IO.File]::WriteAllBytes($pkg,[IO.File]::ReadAllBytes($cacheFile))
        }
    }
    Receive-File $app.source $pkg $app.sha256 $app.publisher
}
if ($PackageCache) {
    foreach($leaf in 'Kugou.exe','TBTool.exe'){
        $f=Join-Path $PackageCache $leaf
        if(Test-Path $f){[IO.File]::WriteAllBytes("$factory\$leaf",[IO.File]::ReadAllBytes($f))}
    }
}
Receive-File 'https://download.kugou.com/download/kugou_pc' "$factory\Kugou.exe" '' 'Guangzhou KuGou Computer Technology'
Receive-File 'https://apac.tualatin.club/%E5%9B%BE%E5%90%A7%E5%B7%A5%E5%85%B7%E7%AE%B1202608%E5%AE%89%E8%A3%85%E5%8C%85.exe' "$factory\TBTool.exe" 'A7C707D8714791990613B2D20EB59C8E7854D5C0AE20FE616B583175B3436768'
