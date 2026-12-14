# Report only stage codes written by this build's offline reference guest.
function Get-AuditStage([string]$Name) {
    $vm=Get-VM -Name $Name
    $machine=Get-CimInstance -Namespace root/virtualization/v2 -ClassName Msvm_ComputerSystem -Filter "Name='$($vm.Id)'"
    if(!$machine){return 'Unknown'}
    $exchange=Get-CimAssociatedInstance -InputObject $machine -ResultClassName Msvm_KvpExchangeComponent
    foreach($text in $exchange.GuestExchangeItems){
        if($text -match 'FactoryStage'){
            [xml]$item=$text
            $value=($item.INSTANCE.PROPERTY|Where-Object NAME -eq Data).VALUE
            if($value -match '^[A-Za-z0-9_.-]{1,50}$'){return $value}
        }
    }
    return 'Booting'
}
function Write-GuestStatus([string]$Path) {
    if(!(Test-Path "$Path\Factory\reference-only")){throw 'Not an isolated test volume'}
    if(Test-Path "$Path\Factory\steps.txt"){
        Get-Content "$Path\Factory\steps.txt"|Where-Object {$_ -match '^[a-zA-Z0-9_.-]+$'}|Select-Object -Last 35|Write-Host
    }
    foreach($rel in 'Windows\Setup\State\State.ini','Factory\installed.flag','Factory\audit.log','Factory\started.flag'){
        Write-Host $rel (Test-Path (Join-Path $Path $rel))
    }
    if(Test-Path "$Path\Windows\Setup\State\State.ini"){Get-Content "$Path\Windows\Setup\State\State.ini"|Select-String 'ImageState='}
}
