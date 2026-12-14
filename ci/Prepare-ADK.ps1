$ErrorActionPreference='Stop'
$p='C:\Program Files (x86)\Windows Kits\10\Assessment and Deployment Kit\Deployment Tools\amd64\Oscdimg\oscdimg.exe'
if(!(Test-Path $p)){
    . "$PSScriptRoot\..\win11\Fetch.ps1"
    Receive-File 'https://go.microsoft.com/fwlink/?linkid=2289980' 'D:\adksetup.exe' '' 'Microsoft Corporation'
    $r=Start-Process D:\adksetup.exe -ArgumentList '/quiet /norestart /features OptionId.DeploymentTools' -PassThru -Wait
    if($r.ExitCode -notin 0,3010){throw 'ADK deployment tools setup failed'}
}
if(!(Test-Path $p)){throw 'Oscdimg missing'}
