$ErrorActionPreference='Stop'
$app=(Get-Content win11\Apps.json -Raw|ConvertFrom-Json)|Where-Object {$_.id -eq 'WPS'}
$url=$app.source
$n=[long]$app.bytes
$dir='D:\Pinned'
New-Item $dir -ItemType Directory -Force|Out-Null
$range=curl.exe -q -fsSL -r '0-0' --max-filesize 1 --max-time 40 -o "$dir\rangetest" -w "%{http_code}" $url
if ($range -eq '206') {
  $chunk=[long][Math]::Ceiling($n/8)
  0..7 | ForEach-Object -Parallel {
    $start=$_*$using:chunk
    $end=[math]::Min([long]$using:n-1,[long]($start+$using:chunk-1))
    $result=curl.exe -q -fsSL -r "$start-$end" --max-time 585 --connect-timeout 25 -o "$using:dir\part$_" -w "%{http_code}" $using:url
    if ($result -ne '206' -or (Get-Item "$using:dir\part$_").Length -ne 1+$end-$start){throw "Range $_ incomplete"}
  } -ThrottleLimit 8
  $dest=[IO.File]::Create("$dir\WPS.exe")
  try {foreach ($i in 0..7){
    $file=[IO.File]::OpenRead("$dir\part$i")
    try {$file.CopyTo($dest)}finally{$file.Dispose()}
  }}finally{$dest.Dispose()}
} else {
  curl.exe -q -fsSL --max-time 600 -o "$dir\WPS.exe" $url
  if($LASTEXITCODE){throw 'WPS download failed'}
}
if((Get-FileHash "$dir\WPS.exe").Hash -ne $app.sha256){throw 'WPS mismatch'}
Write-Host 'WPS full SHA-256 OK'
