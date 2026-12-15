[CmdletBinding()]
param([Parameter(Mandatory)][string]$RunDir)
$ErrorActionPreference='Stop'
$state=Get-Content -LiteralPath (Join-Path $RunDir 'measurement.json') -Raw|ConvertFrom-Json
$status=Get-Content -LiteralPath (Join-Path $RunDir 'input-timings.status.json') -Raw|ConvertFrom-Json
$samples=@(Import-Csv -LiteralPath (Join-Path $RunDir 'input-timings.csv'))
$rows=@()
$epoch=[datetime]::new(1970,1,1,0,0,0,[DateTimeKind]::Utc)
foreach($phase in @($state.phases|Where-Object endUtc)) {
 $start=(([DateTimeOffset]$phase.startUtc).UtcDateTime.Ticks-$epoch.Ticks)/10
 $end=(([DateTimeOffset]$phase.endUtc).UtcDateTime.Ticks-$epoch.Ticks)/10
 $inside=@($samples|Where-Object { [double]$_.StartUnixUs -ge $start -and [double]$_.EndUnixUs -le $end })
 foreach($group in @($inside|Group-Object Zone)) {
  $times=[double[]]@($group.Group|ForEach-Object { [double]$_.DurationUs }|Sort-Object)
  $sum=($times|Measure-Object -Sum).Sum
  $rows += [pscustomobject]@{Phase=$phase.name;Zone=$group.Name;Calls=$times.Count;MeanUs=$sum/$times.Count;P99Us=$times[[math]::Max(0,[math]::Ceiling($times.Count*0.99)-1)];MaxUs=$times[-1];TotalUs=$sum}
 }
}
$rows|Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath (Join-Path $RunDir 'input-summary.csv')
$lines=@('TrueKeys input wall-time capture',('Dropped samples: '+$status.droppedSamples),('Writer completed normally: '+$status.complete),'')
if($status.droppedSamples -ne 0){$lines+='INCOMPLETE: samples were dropped. Do not use this capture to rule out spikes.'}
if(-not $rows.Count){$lines+='NO PHASE SAMPLES: native hooks may not have started, or gameplay ended before a complete phase.'}
$lines+=($rows|Format-Table Phase,Zone,Calls,MeanUs,P99Us,MaxUs -AutoSize|Out-String)
$lines+=@('Times are wall time and can include descheduling. Nested zones overlap: never add their totals.','CSV writing uses a bounded background queue. Compare TrueKeys control and timed runs for capture overhead.','Frame pacing is in SUMMARY.txt/frame-windows.csv. Input timing alone does not establish a frame-rate improvement.','A process ExitProcess can bypass the final writer drain; complete=false may leave the last buffered tail missing.')
$lines|Set-Content -LiteralPath (Join-Path $RunDir 'INPUT-SUMMARY.txt') -Encoding UTF8
$lines