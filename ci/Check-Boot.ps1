# Fresh, offline, unpersonalized image. Keep diagnostics limited to the guest's initial boot.
$ErrorActionPreference='Stop'
. "$PSScriptRoot\..\win11\Media.ps1"
$work='D:\RunBoot'
New-Item $work -ItemType Directory |Out-Null
if($env:BOOT_SOURCE -eq '25H2'){
    $esd="$work\Windows11.esd"
    $url='http://dl.delivery.mp.microsoft.com/filestreamingservice/files/06947912-0f3c-4098-b6d3-05f51d27373a/26200.8875.260711-1836.25h2_ge_release_svc_refresh_CLIENTCONSUMER_RET_x64FRE_zh-cn.esd'
    curl.exe -q -fsSL --retry 3 $url -o $esd
    if ($LASTEXITCODE -or (Get-FileHash $esd).Hash -ne '9af007141812ab958a957d12378e79c29da712ed979697e182548dcdb5cb3d78'){throw '25H2 verification failed'}
}elseif($env:BOOT_SOURCE -eq 'MicrosoftCurrent'){
    $esd="$work\Windows11.esd"
    $url='http://dl.delivery.mp.microsoft.com/filestreamingservice/files/ed2f2f41-c845-41d6-869f-efed82548193/26300.10251.261209-2346.26h2_ge_release_svc_refresh_CLIENTCONSUMER_RET_x64FRE_zh-cn.esd'
    curl.exe -q -fsSL --retry 3 $url -o $esd
    if ($LASTEXITCODE -or (Get-FileHash $esd).Hash -ne '07ee677f2656fd56fdf76ef3e7e41ba21f3631c6cc5c1e7f2434f434805a595d'){throw '26H2 verification failed'}
}else{$esd=Get-WindowsESD $work}
$idx=Get-ProfessionalIndex $esd
$diskFile="$work\Test.vhdx"
New-VHD -Dynamic -SizeBytes 100GB -Path $diskFile|Out-Null
$disk=Mount-VHD -Path $diskFile -NoDriveLetter -PassThru|Get-Disk
if ($disk.IsSystem -or $disk.IsBoot -or $disk.PartitionStyle -ne 'RAW' -or $disk.Number -ne (Get-VHD -Path $diskFile).DiskNumber){throw 'VHD safety check failed'}
$disk|Initialize-Disk -PartitionStyle GPT
$esp=New-Partition -DiskNumber $disk.Number -Size 300MB -GptType '{C12A7328-F81F-11D2-BA4B-00A0C93EC93B}' -AssignDriveLetter
$esp|Format-Volume -FileSystem FAT32 -Confirm:$false|Out-Null
$os=New-Partition -DiskNumber $disk.Number -UseMaximumSize -AssignDriveLetter
$os|Format-Volume -FileSystem NTFS -NewFileSystemLabel BOOTTEST -Confirm:$false|Out-Null
if(!$os.DriveLetter -or !$esp.DriveLetter){throw 'Missing reference volume letters'}
$volume="$($os.DriveLetter):\"
dism.exe /English /Apply-Image "/ImageFile:$esd" "/Index:$idx" "/ApplyDir:$volume" /CheckIntegrity|Out-Null
if($LASTEXITCODE){throw 'DISM failed'}
bcdboot.exe "$volume\Windows" /s "$($esp.DriveLetter):" /f UEFI
if($LASTEXITCODE){throw 'bcdboot failed'}
$store="$($esp.DriveLetter):\EFI\Microsoft\Boot\BCD"
bcdedit.exe /store $store /set '{default}' nocrashautoreboot Yes
bcdedit.exe /store $store /set '{default}' bootlog Yes
Dismount-VHD $diskFile
$vm=New-VM -Name BootTest -Generation 2 -MemoryStartupBytes 6GB -Path $work -VHDPath $diskFile
Set-VM -VM $vm -ProcessorCount 2 -AutomaticCheckpointsEnabled $false -AutomaticStartAction Nothing
# Keep one disconnected adapter. Windows never has access to an external switch.
Get-VMNetworkAdapter -VM $vm|Disconnect-VMNetworkAdapter
if((Get-VMNetworkAdapter -VM $vm).SwitchName){throw 'Not isolated'}
Set-VMKeyProtector -VMName BootTest -NewLocalKeyProtector
Enable-VMTPM -VMName BootTest
Set-VMFirmware -VMName BootTest -EnableSecureBoot On -SecureBootTemplate MicrosoftWindows -FirstBootDevice (Get-VMHardDiskDrive -VM $vm)
function Show-InitialBoot {
    try{
        $ns='root/virtualization/v2'
        $machine=Get-CimInstance -Namespace $ns -ClassName Msvm_ComputerSystem -Filter "Name='$($vm.Id)'"
        $setting=Get-CimAssociatedInstance -InputObject $machine -ResultClassName Msvm_VirtualSystemSettingData|Where-Object VirtualSystemType -eq 'Microsoft:Hyper-V:System:Realized'|Select-Object -First 1
        $svc=Get-CimInstance -Namespace $ns -ClassName Msvm_VirtualSystemManagementService
        $res=Invoke-CimMethod -InputObject $svc -MethodName GetVirtualSystemThumbnailImage -Arguments @{TargetSystem=$setting;WidthPixels=[uint16]560;HeightPixels=[uint16]360}
        if($res.ReturnValue -ne 0){Write-Host 'thumbnail unavailable' $res.ReturnValue;return}
        $mem=New-Object IO.MemoryStream
        $zip=New-Object IO.Compression.GzipStream($mem,[IO.Compression.CompressionMode]::Compress)
        $zip.Write($res.ImageData,0,$res.ImageData.Length)
        $zip.Dispose()
        $s=[Convert]::ToBase64String($mem.ToArray())
        if($s.Length -lt 60000){Write-Host "THUMB $s"}
    }catch{Write-Host $_.Exception.Message}
}
Start-VM -VM $vm
for($k=0;$k -lt 45;$k++){
    Start-Sleep 4
    $view=Get-VM BootTest
    Write-Host $view.Uptime $view.Heartbeat $view.CPUUsage
    if($view.Heartbeat -match '^Ok'){Write-Host 'HEARTBEAT OK';break}
    if($k -in 2,6,14,33){Show-InitialBoot}
}
Stop-VM -VMName BootTest -TurnOff -Force
if($view.Heartbeat -notmatch '^Ok'){
    $attached=Mount-VHD $diskFile -ReadOnly -PassThru|Get-Disk
    try{
        $vol=Get-Partition -DiskNumber $attached.Number|Get-Volume|Where-Object FileSystemLabel -eq BOOTTEST
        if($vol.DriveLetter){
            $dir="$($vol.DriveLetter):\Windows"
            foreach($name in 'ntbtlog.txt','MEMORY.DMP','Panther\setupact.log','Panther\setuperr.log'){
                $file=Join-Path $dir $name
                if(Test-Path $file){Write-Host $name (Get-Item $file).Length}
            }
            if(Test-Path "$dir\ntbtlog.txt"){Get-Content "$dir\ntbtlog.txt" -Tail 8}
            foreach($name in 'System','Application'){
                $file="$dir\System32\winevt\Logs\$name.evtx"
                if(Test-Path $file){Get-WinEvent -Path $file -MaxEvents 12 -ErrorAction SilentlyContinue|Select-Object ProviderName,Id,LevelDisplayName|Format-Table}
            }
        }
    }finally{Dismount-VHD $diskFile}
    throw 'No guest heartbeat'
}
