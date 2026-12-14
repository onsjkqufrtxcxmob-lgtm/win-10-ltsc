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
. "$PSScriptRoot\Payload.ps1"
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
Set-VMFirmware -VMName $vmName -EnableSecureBoot On -SecureBootTemplate MicrosoftWindows -FirstBootDevice (Get-VMHardDiskDrive -VM $vm)
. "$PSScriptRoot\VMState.ps1"
Start-VM -VM $vm
$startTime=Get-Date
$started=$false
do {
    Start-Sleep 20
    $state=Get-VM $vmName
    if($state.State -eq 'Off'){break}
    $elapsed=(Get-Date)-$startTime
    if ($state.Heartbeat -match '^Ok'){$started=$true}
    Write-Host $state.State $state.Uptime $state.CPUUsage $state.Heartbeat (Get-AuditStage $vmName)
    if((!$started -and $elapsed.TotalMinutes -gt 6) -or $elapsed.TotalMinutes -gt 105){
        if ($env:GITHUB_ACTIONS -eq 'true' -and (Get-VMHardDiskDrive -VMName $vmName).Path -eq $diskFile){
            Stop-VM -VM $vm -TurnOff -Force
            try{
                $disk=Connect-FactoryDisk
                $part=Get-Partition -DiskNumber $disk.Number | Where-Object Size -gt 80GB
                if(!$part.DriveLetter){$part|Add-PartitionAccessPath -AssignDriveLetter}
                $vol=Get-Partition -DiskNumber $disk.Number -PartitionNumber $part.PartitionNumber|Get-Volume
                if($vol.FileSystemLabel -eq 'REFOS'){Write-GuestStatus "$($vol.DriveLetter):"}
            }finally{if((Get-VHD $diskFile).Attached){Dismount-VHD $diskFile}}
        }
        throw "Reference VM timed out. No capture was made."
    }
}while($true)
. "$PSScriptRoot\Capture.ps1"
