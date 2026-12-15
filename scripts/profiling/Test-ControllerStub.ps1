# Test-only process interception: never launches an executable.
param($Controller,$Source,$Runtime,$Timing,$InputBackend='vodka',[switch]$InputProfiling,[switch]$FreshSaveCopy)
$ErrorActionPreference='Stop'
$global:ExpectedTiming=$Timing
$global:ExpectedBackend=$InputBackend
$global:ExpectedProfile=[bool]$InputProfiling
$global:ExpectedFresh=[bool]$FreshSaveCopy
$global:FakeExitAt=[DateTimeOffset]::UtcNow.AddSeconds(5)
$env:LARP_GPU_TIMING='1'
function global:Get-Process { param($Name,$ErrorAction) return $null }
function global:Start-Process {
 param($FilePath,$ArgumentList,[switch]$NoNewWindow,[switch]$PassThru,$RedirectStandardOutput,$RedirectStandardError)
 if ($env:LARP_GPU_TIMING) {throw 'Serializing GPU timing leaked into measurement.'}
 if (($env:LARP_CARD_TIMES -eq '1') -ne ($global:ExpectedTiming -eq 'On')) {throw 'Incorrect timestamp mode.'}
 if ($env:LARP_INPUT_BACKEND -ne $global:ExpectedBackend) {throw 'Incorrect input backend.'}
 if (($ArgumentList -contains '--input-profile') -ne $global:ExpectedProfile) {throw 'Incorrect input timing argument.'}
 if ($global:ExpectedProfile) {
  $csv=$ArgumentList[([array]::IndexOf($ArgumentList,'--input-profile')+1)].Trim('"')
  [IO.File]::WriteAllText($csv,"StartUnixUs,EndUnixUs,Zone,DurationUs`n")
  [IO.File]::WriteAllText(([IO.Path]::ChangeExtension($csv,'status.json')),'{"writtenSamples":0,"droppedSamples":0,"complete":true}')
 }
 if ($env:LARP_RESOLUTION -ne '5120x2160') {throw 'Incorrect resolution.'}
 if ($global:ExpectedFresh -and $env:LARP_DATA_DIR -notlike '*\measurements\*\data') {throw 'Fresh save copy was not isolated.'}
 if (-not $global:ExpectedFresh -and $env:LARP_DATA_DIR -notlike '*\profile\data') {throw 'Source save directory was not isolated.'}
 if ($ArgumentList[1] -notmatch '^".*game with spaces.*"$') {throw 'Game path quoting failed.'}
 [IO.File]::WriteAllText($RedirectStandardOutput,'')
 [IO.File]::WriteAllText($RedirectStandardError,'')
 $fake=New-Object PSObject -Property @{Handle=1;ExitCode=0}
 $fake|Add-Member -MemberType ScriptProperty -Name HasExited -Value { [DateTimeOffset]::UtcNow -ge $global:FakeExitAt }
 return $fake
}
& $Controller -SourceRuntimeDir $Source -RuntimeDir $Runtime -Timing $Timing -InputBackend $InputBackend -InputProfiling:$InputProfiling -FreshSaveCopy:$FreshSaveCopy -Ready -Quiet -CountdownSeconds 0 -StationarySeconds 1 -RouteSeconds 1