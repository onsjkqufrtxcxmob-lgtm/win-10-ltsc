#Requires -RunAsAdministrator
#Requires -Version 5.1
#Requires -Modules Hyper-V,Dism,Storage
param([Parameter(Mandatory=$true)][string]$Work,
      [string]$Oscdimg="$(Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe')",
      [string]$PackageCache,
      [switch]$WimOnly)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\Test.ps1"
. "$PSScriptRoot\Fetch.ps1"
. "$PSScriptRoot\Dev.ps1"
. "$PSScriptRoot\Media.ps1"
. "$PSScriptRoot\Desktop.ps1"
. "$PSScriptRoot\Privacy.ps1"
if(!$WimOnly -and !(Test-Path $Oscdimg)){throw 'Windows ADK Deployment Tools required for ISO'}
if($Work -notmatch '^[A-Za-z]:\\[a-zA-Z0-9_-]+$' -or (Test-Path -LiteralPath $Work)){throw 'Use a NEW directory such as D:\Win11Build'}
$target=Get-Volume -DriveLetter $Work.Substring(0,1)
if($target.FileSystem -ne 'NTFS' -or $target.SizeRemaining -lt 120GB){throw 'At least 120 GiB free space on NTFS required'}
if(!(Get-Command New-VM) -or !(Get-VMHost)){throw 'Hyper-V is unavailable'}
New-Item $Work -ItemType Directory | Out-Null
$out=New-Item "$Work\Output" -ItemType Directory
$factory=New-Item "$Work\Factory" -ItemType Directory
$media=New-Item "$Work\Media" -ItemType Directory
$store=New-Item "$Work\MSIX" -ItemType Directory
$vmName='Reference-'+[guid]::NewGuid().ToString('N').Substring(0,10)
$diskFile="$Work\Reference.vhdx"
function Invoke-DismChecked([string[]]$Options){
    & dism.exe /English @Options |Out-Host
    if($LASTEXITCODE -ne 0){throw "DISM failed with $LASTEXITCODE"}
}
$esd=Get-WindowsESD $Work
$idx=Get-ProfessionalIndex $esd
if(!$WimOnly){
    Invoke-DismChecked @('/Apply-Image',"/ImageFile:$esd",'/Index:1',"/ApplyDir:$media",'/CheckIntegrity')
    if(!(Test-Path "$media\boot\etfsboot.com") -or !(Test-Path "$media\efi\microsoft\boot\efisys.bin")){throw 'Unexpected media layout'}
    foreach($num in 2,3){
        $params=@('/Export-Image',"/SourceImageFile:$esd","/SourceIndex:$num","/DestinationImageFile:$media\sources\boot.wim",'/Compress:max','/CheckIntegrity')
        if($num -eq 3){$params+='/Bootable'}
        Invoke-DismChecked $params
    }
}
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
Get-ChildItem $factory.FullName,$store.FullName -Recurse -File|Get-FileHash|Select-Object Hash,@{n='File';e={Split-Path $_.Path -Leaf}}|Export-Csv "$Work\PackageHashes.csv" -NoTypeInformation
New-VHD -Dynamic -SizeBytes 140GB -Path $diskFile|Out-Null
function Connect-FactoryDisk {
    $image=Mount-VHD -Path $diskFile -NoDriveLetter -PassThru
    $disk=$image | Get-Disk
    if ($disk.IsSystem -or $disk.IsBoot -or $disk.BusType -ne 'File Backed Virtual' -or $disk.Number -ne (Get-VHD -Path $diskFile).DiskNumber){throw 'VHD safety check failed'}
    $disk
}
try {
    $disk=Connect-FactoryDisk
    if($disk.PartitionStyle -ne 'RAW'){throw 'Not a blank VHD'}
    $disk|Initialize-Disk -PartitionStyle GPT
    $esp=New-Partition -DiskNumber $disk.Number -Size 300MB -GptType '{C12A7328-F81F-11D2-BA4B-00A0C93EC93B}' -AssignDriveLetter
    $esp|Format-Volume -FileSystem FAT32 -Confirm:$false|Out-Null
    if(!(Get-Partition -DiskNumber $disk.Number|Where-Object {$_.Type -eq 'Reserved'})){
        New-Partition -DiskNumber $disk.Number -Size 16MB -GptType '{E3C9E316-0B5C-4DB8-817D-F92DF00215AE}'|Out-Null
    }
    $os=New-Partition -DiskNumber $disk.Number -UseMaximumSize -AssignDriveLetter
    $os|Format-Volume -FileSystem NTFS -NewFileSystemLabel REFOS -Confirm:$false|Out-Null
    if(!$os.DriveLetter -or !$esp.DriveLetter){throw 'Missing reference volume letters'}
    $volume="$($os.DriveLetter):\"
    Invoke-DismChecked @('/Apply-Image',"/ImageFile:$esd","/Index:$idx","/ApplyDir:$volume",'/CheckIntegrity','/Verify')
    foreach($pkg in 'Codex','Claude'){
        Add-AppxProvisionedPackage -Path $volume -PackagePath "$store\$pkg.msix" -SkipLicense -ErrorAction Stop |Out-Null
    }
    $provisioned=Get-AppxProvisionedPackage -Path $volume
    foreach ($packageName in 'OpenAI.Codex','Claude'){
        if($provisioned.DisplayName -notcontains $packageName){throw "Missing provisioned package $packageName"}
    }
    New-Item "$volume\Windows\Panther" -ItemType Directory -Force|Out-Null
    Copy-Item "$PSScriptRoot\Answer.xml" "$volume\Windows\Panther\unattend.xml"
    Copy-Item $factory.FullName "$volume\Factory" -Recurse
    New-Item "$volume\Factory\reference-only" -ItemType File|Out-Null
    bcdboot.exe "$volume\Windows" /s "$($esp.DriveLetter):" /f UEFI
    if ($LASTEXITCODE){throw 'Failed to create reference VM boot files'}
} finally {
    if((Get-VHD $diskFile).Attached){Dismount-VHD $diskFile}
}
$vm=New-VM -Name $vmName -Generation 2 -MemoryStartupBytes 8GB -Path $Work -VHDPath $diskFile
Set-VM -VM $vm -ProcessorCount 4 -AutomaticCheckpointsEnabled $false -AutomaticStartAction Nothing
Get-VMNetworkAdapter -VM $vm | Remove-VMNetworkAdapter
if(@(Get-VMNetworkAdapter -VM $vm).Count){throw 'Reference VM must be offline'}
Set-VMKeyProtector -VMName $vmName -NewLocalKeyProtector
Enable-VMTPM -VMName $vmName
Set-VMFirmware -VMName $vmName -EnableSecureBoot On -SecureBootTemplate MicrosoftWindows
Start-VM -VM $vm
$deadline=(Get-Date).AddMinutes(65)
do {
    Start-Sleep 20
    Get-VM $vmName|Select-Object State,Uptime,CPUUsage,Heartbeat|Format-Table
    if((Get-Date) -gt $deadline){throw "Inspect offline reference VM $vmName. No capture was made."}
} while ((Get-VM $vmName).State -ne 'Off')
. "$PSScriptRoot\Capture.ps1"
