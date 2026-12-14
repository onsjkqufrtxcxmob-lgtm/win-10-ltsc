# Only called by Build.ps1 with its new, stopped and isolated VM.
if(!$vmName -or !$diskFile -or (Get-VM $vmName).State -ne 'Off' -or
   (Get-VMHardDiskDrive -VMName $vmName).Path -ne $diskFile){throw 'Unexpected virtual disk'}
try {
    $disk=Connect-FactoryDisk
    $os=Get-Partition -DiskNumber $disk.Number|Where-Object { $_.Size -gt 80GB }
    if(@($os).Count -ne 1){throw 'Unexpected layout'}
    if(!$os.DriveLetter){$os|Add-PartitionAccessPath -AssignDriveLetter}
    $os=Get-Partition -DiskNumber $disk.Number -PartitionNumber $os.PartitionNumber
    if(!$os.DriveLetter -or ($os|Get-Volume).FileSystemLabel -ne 'REFOS'){throw 'Not the reference partition'}
    $v="$($os.DriveLetter):"
    if(!(Test-Path "$v\Factory\reference-only")){throw 'Missing build marker'}
    if(Test-Path "$v\Factory\steps.txt"){Get-Content "$v\Factory\steps.txt"}
    if(Test-Path "$v\Factory\FAIL.txt"){Get-Content "$v\Factory\FAIL.txt";throw 'Audit install failed'}
    if(!(Test-Path "$v\Factory\installed.flag")){throw 'No audit completion record'}
    $state=Get-Content "$v\Windows\Setup\State\State.ini" -Raw
    if($state -notmatch 'IMAGE_STATE_GENERALIZE_RESEAL_TO_OOBE'){throw 'Sysprep did not generalize this image for OOBE'}
    if(!(Select-String -Path "$v\Windows\System32\Sysprep\Panther\setupact.log" -Pattern 'Successfully executed|Successfully completed' -Quiet)){throw 'No Sysprep success evidence'}
    # Delete only staging paths within the newly made offline reference disk.
    foreach($rel in 'Factory','Windows\Panther\unattend.xml','Windows\Panther\Unattend\Unattend.xml','Windows\System32\Sysprep\unattend.xml','ProgramData\ToDesk','Users\Administrator','Users\defaultuser0'){
        $path=Join-Path "$v\" $rel
        if(Test-Path -LiteralPath $path){
            if((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint){throw 'Unexpected link'}
            Remove-Item -LiteralPath $path -Recurse -Force
        }
    }
    foreach($ext in '*.ini','*.db','*.log','*.conf','*.sqlite'){
        Get-ChildItem -LiteralPath "$v\Program Files\ToDesk" -Filter $ext -File -Recurse -Force|Remove-Item -Force
    }
    Set-DefaultProfile $v
    Test-FactoryPrivacy $v
    $expected=@('Program Files\nodejs\node.exe','Python313\python.exe','Anaconda3\python.exe','Program Files\Microsoft VS Code\Code.exe','Program Files\CodexCLI\codex.cmd','Program Files\ClaudeCode\claude.exe','Windows\Setup\Scripts\DoubaoKeyboard.cmd')
    foreach($app in (Get-Content "$PSScriptRoot\Apps.json" -Raw -Encoding UTF8|ConvertFrom-Json)){
        if($app.exe){$expected+=$app.exe.Substring(3)}
    }
    foreach($file in $expected){if(!(Test-Path -LiteralPath "$v\$file" -PathType Leaf)){throw "Missing $file"}}
    foreach($packageName in 'OpenAI.Codex','Claude'){
        if((Get-AppxProvisionedPackage -Path "$v\").DisplayName -notcontains $packageName){throw "Provisioning lost: $packageName"}
    }
    $wim="$out\install.wim"
    Invoke-DismChecked @('/Capture-Image',"/CaptureDir:$v\","/ImageFile:$wim",'/Name:Windows 11 Pro','/Description:Windows 11 Pro zh-CN x64','/Compress:max','/CheckIntegrity','/Verify')
    $check=Get-WindowsImage -ImagePath $wim -Index 1
    if($check.EditionId -ne 'Professional' -or @($check.Languages) -notcontains 'zh-CN'){throw 'Wrong image edition or language'}
} finally {
    if((Get-VHD $diskFile).Attached){Dismount-VHD $diskFile}
}
if(!$WimOnly){
    New-Item -ItemType HardLink -Path "$media\sources\install.wim" -Target $wim |Out-Null
    '[EditionID]','Professional','[Channel]','Retail','[VL]','0'|Set-Content "$media\sources\ei.cfg" -Encoding ASCII
    $iso="$out\Win11-Pro-zh-CN-x64.iso"
    & $Oscdimg '-m' '-o' '-u2' '-udfver102' '-lWIN11PRO' "-bootdata:2#p0,e,b$media\boot\etfsboot.com#pEF,e,b$media\efi\microsoft\boot\efisys.bin" $media.FullName $iso
    if($LASTEXITCODE){throw 'ISO creation failed'}
    try{
        $vol=Mount-DiskImage -ImagePath $iso -PassThru|Get-Volume
        $drive="$($vol.DriveLetter):"
        if(!(Test-Path "$drive\efi\boot\bootx64.efi") -or (Get-FileHash "$drive\sources\install.wim").Hash -ne (Get-FileHash $wim).Hash){throw 'ISO verification failed'}
    }finally{
        if((Get-DiskImage -ImagePath $iso).Attached){Dismount-DiskImage -ImagePath $iso|Out-Null}
    }
}
Get-ChildItem $out.FullName -File|Get-FileHash|ForEach-Object {"$($_.Hash)  $(Split-Path $_.Path -Leaf)"}|Set-Content "$out\SHA256.txt" -Encoding ASCII
Write-Host "Local files in $out. No upload was performed."
