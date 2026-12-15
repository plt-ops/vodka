$ErrorActionPreference='Stop'
$scriptDir=Split-Path -Parent $MyInvocation.MyCommand.Path
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('vodka-input-summary-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $fixture | Out-Null
try {
 @{phases=@(@{name='stationary';startUtc='1970-01-01T00:00:01Z';endUtc='1970-01-01T00:01:01Z'})}|ConvertTo-Json -Depth 5|Set-Content (Join-Path $fixture 'measurement.json')
 '{"writtenSamples":12,"droppedSamples":0,"complete":true}'|Set-Content (Join-Path $fixture 'input-timings.status.json')
 $lines=@('StartUnixUs,EndUnixUs,Zone,DurationUs')
 foreach($i in 1..9){$lines+='2000000,2000100,input_tick,100'}
 $lines+='2000000,2010000,input_tick,10000'
 $lines+='2000000,2012100,input_frame,12100'
 $lines+='900000,1100000,input_tick,200000'
 $lines|Set-Content (Join-Path $fixture 'input-timings.csv')
 & (Join-Path $scriptDir 'Summarize-Input.ps1') -RunDir $fixture | Out-Null
 $rows=@(Import-Csv (Join-Path $fixture 'input-summary.csv'))
 $tick=$rows|Where-Object Zone -eq input_tick
 if($tick.Calls -ne 10 -or [double]$tick.MeanUs -ne 1090 -or [double]$tick.P99Us -ne 10000){throw ('Wrong phase boundary/count/percentile: '+($rows|ConvertTo-Json -Compress))}
 if(@($rows|Where-Object Zone -eq input_frame).Count -ne 1){throw 'Nested frame zone was lost.'}
 '{"writtenSamples":12,"droppedSamples":3,"complete":false}'|Set-Content (Join-Path $fixture 'input-timings.status.json')
 & (Join-Path $scriptDir 'Summarize-Input.ps1') -RunDir $fixture | Out-Null
 if([IO.File]::ReadAllText((Join-Path $fixture 'INPUT-SUMMARY.txt')) -notmatch 'INCOMPLETE'){throw 'Dropped samples were hidden.'}
 Write-Host 'PASS: phase boundaries, exact per-zone p99, separate nested zones and dropped-sample reporting.'
} finally {
 $resolved=[IO.Path]::GetFullPath($fixture)
 if(-not $resolved.StartsWith([IO.Path]::GetTempPath(),[StringComparison]::OrdinalIgnoreCase)){throw 'Unexpected test cleanup path.'}
 Remove-Item -LiteralPath $resolved -Recurse -Force
}
