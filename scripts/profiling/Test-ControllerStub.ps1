# Test-only process interception: never launches an executable.
param($Controller,$Source,$Runtime,$Timing)
$ErrorActionPreference='Stop'
$global:ExpectedTiming=$Timing
$global:FakeExitAt=[DateTimeOffset]::UtcNow.AddSeconds(5)
$env:LARP_GPU_TIMING='1'
function global:Get-Process { param($Name,$ErrorAction) return $null }
function global:Start-Process {
 param($FilePath,$ArgumentList,[switch]$NoNewWindow,[switch]$PassThru,$RedirectStandardOutput,$RedirectStandardError)
 if ($env:LARP_GPU_TIMING) {throw 'Serializing GPU timing leaked into measurement.'}
 if (($env:LARP_CARD_TIMES -eq '1') -ne ($global:ExpectedTiming -eq 'On')) {throw 'Incorrect timestamp mode.'}
 if ($env:LARP_RESOLUTION -ne '5120x2160') {throw 'Incorrect resolution.'}
 if ($env:LARP_DATA_DIR -notlike '*\profile\data') {throw 'Source save directory was not isolated.'}
 if ($ArgumentList[1] -notmatch '^".*game with spaces.*"$') {throw 'Game path quoting failed.'}
 [IO.File]::WriteAllText($RedirectStandardOutput,'')
 [IO.File]::WriteAllText($RedirectStandardError,'')
 $fake=New-Object PSObject -Property @{Handle=1;ExitCode=0}
 $fake|Add-Member -MemberType ScriptProperty -Name HasExited -Value { [DateTimeOffset]::UtcNow -ge $global:FakeExitAt }
 return $fake
}
& $Controller -SourceRuntimeDir $Source -RuntimeDir $Runtime -Timing $Timing -Ready -Quiet -CountdownSeconds 0 -StationarySeconds 1 -RouteSeconds 1