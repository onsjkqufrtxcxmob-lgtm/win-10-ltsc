# This entire check runs against a separate, disposable virtual disk, never the captured WIM.
$ErrorActionPreference='Stop'
$work='D:\OfficeBuild'
$src="$work\Output\install.wim"
$drive="$work\TestDeployment.vhdx"
New-VHD -Dynamic -SizeBytes 110GB -Path $drive|Out-Null
function Mount-TestDisk {
    $d=Mount-VHD -Path $drive -NoDriveLetter -Passthru|Get-Disk
    if($d.IsBoot -or $d.IsSystem -or $d.BusType -ne 'File Backed Virtual' -or (Get-VHD $drive).DiskNumber -ne $d.Number){throw 'Wrong test disk'}
    $d
}
try{
    $d=Mount-TestDisk
    if($d.PartitionStyle -ne 'RAW'){throw 'Test disk was not blank'}
    $d|Initialize-Disk -PartitionStyle GPT
    $esp=New-Partition -DiskNumber $d.Number -Size 300MB -GptType '{C12A7328-F81F-11D2-BA4B-00A0C93EC93B}' -AssignDriveLetter
    $esp|Format-Volume -FileSystem FAT32 -Confirm:$false|Out-Null
    $os=New-Partition -DiskNumber $d.Number -UseMaximumSize -AssignDriveLetter
    $os|Format-Volume -FileSystem NTFS -NewFileSystemLabel TESTONLY -Confirm:$false|Out-Null
    if(!$os.DriveLetter -or !$esp.DriveLetter){throw 'Missing drive letters'}
    $v="$($os.DriveLetter):"
    dism.exe /English /Apply-Image "/ImageFile:$src" /Index:1 "/ApplyDir:$v\" /CheckIntegrity /Verify|Out-Null
    if ($LASTEXITCODE){throw 'Apply failed'}
    . "$PSScriptRoot\..\win11\Privacy.ps1"
    Test-FactoryPrivacy $v
    bcdboot.exe "$v\Windows" /s "$($esp.DriveLetter):" /f UEFI
    if($LASTEXITCODE){throw 'Test boot files failed'}
    $secret=[guid]::NewGuid().ToString('N')+'!Z3q'
    New-Item "$v\Smoke" -ItemType Directory | Out-Null
    foreach($file in 'Test-FirstBoot.ps1','Apps.json'){
        Copy-Item "$PSScriptRoot\..\win11\$file" "$v\Smoke"
    }
    @'
$ErrorActionPreference='Stop'
try{
    Start-Sleep 45
    & C:\Smoke\Test-FirstBoot.ps1
    'PASS'|Set-Content C:\Smoke\result.txt
}catch{
    ('FAIL line '+$_.InvocationInfo.ScriptLineNumber+' '+$_.Exception.Message)|Set-Content C:\Smoke\result.txt
}
Stop-Computer -Force
'@ |Set-Content "$v\Smoke\Check.ps1" -Encoding UTF8
    @"
<unattend xmlns="urn:schemas-microsoft-com:unattend" xmlns:wcm="http://schemas.microsoft.com/WMIConfig/2002/State">
 <settings pass="oobeSystem">
  <component name="Microsoft-Windows-Shell-Setup" processorArchitecture="amd64" publicKeyToken="31bf3856ad364e35" language="neutral" versionScope="nonSxS">
   <OOBE><HideEULAPage>true</HideEULAPage><HideOnlineAccountScreens>true</HideOnlineAccountScreens><HideWirelessSetupInOOBE>true</HideWirelessSetupInOOBE><ProtectYourPC>3</ProtectYourPC></OOBE>
   <UserAccounts><LocalAccounts><LocalAccount wcm:action="add"><Name>SmokeTest</Name><Group>Administrators</Group><Password><Value>$secret</Value><PlainText>true</PlainText></Password></LocalAccount></LocalAccounts></UserAccounts>
   <AutoLogon><Enabled>true</Enabled><LogonCount>1</LogonCount><Username>SmokeTest</Username><Password><Value>$secret</Value><PlainText>true</PlainText></Password></AutoLogon>
   <FirstLogonCommands><SynchronousCommand wcm:action="add"><Order>1</Order><CommandLine>powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File C:\Smoke\Check.ps1</CommandLine></SynchronousCommand></FirstLogonCommands>
  </component>
 </settings>
</unattend>
"@ |Set-Content "$v\Windows\Panther\unattend.xml" -Encoding UTF8
} finally {if((Get-VHD $drive).Attached){Dismount-VHD $drive}}
$vm=New-VM -Name Win11Validation -Generation 2 -MemoryStartupBytes 6GB -Path $work -VHDPath $drive
Set-VM -VM $vm -ProcessorCount 4 -AutomaticCheckpointsEnabled $false
Get-VMNetworkAdapter -VM $vm | Remove-VMNetworkAdapter
Set-VMKeyProtector -VMName Win11Validation -NewLocalKeyProtector
Enable-VMTPM -VMName Win11Validation
Start-VM -VM $vm
$limit=(Get-Date).AddMinutes(25)
do{Start-Sleep 15;if((Get-Date) -gt $limit){throw 'Fresh-user test did not complete'}}while((Get-VM Win11Validation).State -ne 'Off')
try {
    $d=Mount-TestDisk
    $os=Get-Partition -DiskNumber $d.Number|Where-Object { $_.Size -gt 80GB }
    if(!$os.DriveLetter){$os|Add-PartitionAccessPath -AssignDriveLetter}
    $vol=Get-Partition -DiskNumber $d.Number -PartitionNumber $os.PartitionNumber|Get-Volume
    if($vol.FileSystemLabel -ne 'TESTONLY'){throw 'Not test disk'}
    $result=Get-Content "$($vol.DriveLetter):\Smoke\result.txt"
    if($result -ne 'PASS'){throw $result}
    Write-Host 'Fresh-user validation passed on a separate application of the captured WIM'
}finally{if((Get-VHD $drive).Attached){Dismount-VHD $drive}}
