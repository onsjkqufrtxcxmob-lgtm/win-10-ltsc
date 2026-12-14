function Get-ProSource([string]$Root) {
    $body=@{Products='PN=Windows.Products.Cab.amd64&V=0.0.0.0';DeviceAttributes='DUScan=1;OSVersion=10.0.26100.1'} | ConvertTo-Json -Compress
    $meta=Invoke-RestMethod -Method Post -ContentType 'application/json' -Uri 'https://fe3.delivery.mp.microsoft.com/UpdateMetadataService/updates/search/v1/bydeviceinfo/' -Body $body
    $file=$meta.FileLocations | Where-Object { $_.FileName -like '*.cab' } | Select-Object -First 1
    if(!$file){throw 'no products cab'}
    if(([uri]$file.Url).Host -notmatch '\.(microsoft|windowsupdate)\.com$'){throw 'Unexpected catalog location'}
    $hash=[BitConverter]::ToString([Convert]::FromBase64String($file.Digest)).Replace('-','')
    if ($hash -notmatch '^[0-9a-f]{64}$') {throw 'Missing catalog SHA-256'}
    $dir=Join-Path $Root $hash
    New-Item $dir -ItemType Directory -Force|Out-Null
    $path=Join-Path $dir 'products.cab'
    & curl.exe -q -fsSL --retry 2 -o $path $file.Url
    if ($LASTEXITCODE -or (Get-FileHash $path).Hash -ne $hash){throw 'Microsoft CAB integrity check failed'}
    $dest=New-Item "$dir\expanded" -ItemType Directory -Force
    & expand.exe '-F:*' $path $dest.FullName | Out-Null
    $xmlFile=Get-ChildItem $dest.FullName -File | Sort-Object Length -Descending | Select-Object -First 1
    if(!$xmlFile){throw 'Microsoft CAB extraction failed'}
    [xml]$catalog=Get-Content $xmlFile.FullName -Raw -Encoding UTF8
    $choice=$catalog.SelectNodes("//*[local-name()='File']")|Where-Object { $_.LanguageCode -eq 'zh-cn' -and $_.Architecture -eq 'x64' -and $_.Edition -eq 'Professional' -and $_.FileName -like '*CLIENTCONSUMER_RET_x64FRE_zh-cn.esd' } | Select-Object -First 1
    if(!$choice -or $choice.Sha256 -notmatch '^[0-9a-f]{64}$' -or ([uri]$choice.FilePath).Host -notmatch '\.delivery\.mp\.microsoft\.com$'){throw 'Missing Microsoft Pro x64 zh-CN metadata'}
    $choice
}

function Get-WindowsESD([string]$Root) {
    $media=Get-ProSource $Root
    $esd="$Root\Windows11.esd"
    if(!(Test-Path $esd)){
        # The Microsoft catalog specifies the transport. Require its SHA-256 before any use.
        & curl.exe -q -fsSL --retry 3 --retry-all-errors --speed-limit 32768 --speed-time 90 --connect-timeout 45 --output "$esd.partial" $media.FilePath
        if($LASTEXITCODE -or (Get-FileHash "$esd.partial").Hash -ne $media.Sha256){throw 'Microsoft ESD transfer or hash check failed'}
        Move-Item -LiteralPath "$esd.partial" -Destination $esd
    }
    if((Get-Item $esd).Length -ne [long]$media.Size -or (Get-FileHash $esd).Hash -ne $media.Sha256){throw 'Invalid or outdated ESD'}
    $esd
}

function Get-ProfessionalIndex([string]$ImagePath){
    $matchesPro=@(foreach($item in Get-WindowsImage -ImagePath $ImagePath){
        if ($item.ImageIndex -lt 4){continue}
        $info=Get-WindowsImage -ImagePath $ImagePath -Index $item.ImageIndex
        if($info.EditionId -eq 'Professional'){
            Write-Host 'Windows Pro' $info.ImageIndex $info.EditionId $info.Architecture $info.DefaultLanguage $info.Languages
            if([string]$info.Architecture -notin @('9','x64','amd64') -or @($info.Languages) -notcontains 'zh-CN'){throw 'Wrong Pro platform or language'}
            [int]$item.ImageIndex
        }
    })
    if ($matchesPro.Count -ne 1){throw 'No unique Pro edition'}
    $matchesPro[0]
}
