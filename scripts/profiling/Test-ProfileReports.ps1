$ErrorActionPreference='Stop'
$scriptDir=Split-Path -Parent $MyInvocation.MyCommand.Path
$repo=[IO.Path]::GetFullPath((Join-Path $scriptDir '..\..'))
$fixture=Join-Path $repo ('target\profile-tests\'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $fixture | Out-Null
Import-Module (Join-Path $scriptDir 'Profile-Report.psm1') -Force
function Assert($condition,$message) { if (!$condition) { throw $message } }
$state=@{timing='On';phases=@(@{name='stationary';startUtc='2026-12-12T00:00:00Z';endUtc='2026-12-12T00:00:30Z'},@{name='route-1';startUtc='2026-12-12T00:00:30Z';endUtc='2026-12-12T00:00:50Z'})}
$state|ConvertTo-Json -Depth 6|Set-Content (Join-Path $fixture 'measurement.json')
function Interval($utc,$frames,$p99,$max) {
 "$utc INFO times between presents over $frames frames: shortest 10.0 ms, median 20.0, 95th percentile 30.0, 99th $p99, longest $max; change from one to the next: median 0.1 ms, 95th percentile 0.3, largest 0.7; total interval 5000000 us"
}
function Gpu($utc,$frames,$graphics,$compute,$light,$extra) {
 "$utc INFO the card's time by what ran (LARP_CARD_TIMES), per frame over $frames frames: graphics queue $graphics ms in 2 kinds, compute queue $compute ms in 1 kinds, 0.0 marks not taken (list full); the heaviest as ms a frame (stretches a frame, the longest stretch in ms): Lighting.FinalGather [compute 2dc364df5d3278b8] $light (1.0, 3.000); OtherPass 1.000 (1.0, 0.500)$extra; the draws of all pipelines by their last stage's program (the pixel program where there is one), the heaviest thirty of 0 as ms a frame: "
}
$lines=@(
 (Interval '2026-12-12T00:00:02Z' 10 999.0 999.0),
 (Gpu '2026-12-12T00:00:02.001Z' 10 999.0 999.0 999.000 ''),
 (Interval '2026-12-12T00:00:10Z' 100 100.0 120.0),
 (Gpu '2026-12-12T00:00:10.001Z' 100 10.00 4.00 3.000 '; Lighting.TileReader [compute abc] (compute queue) 2.000 (2.0, 0.100)'),
 (Interval '2026-12-12T00:00:20Z' 200 40.0 70.0),
 (Gpu '2026-12-12T00:00:20.001Z' 200 20.00 8.00 6.000 '; compute be6ce5d849d51127 2.000 (1.0, 2.500)'),
 (Interval '2026-12-12T00:00:33Z' 100 999.0 999.0),
 (Interval '2026-12-12T00:00:40Z' 100 50.0 60.0)
)
$lines[2]=[char]27+'[32m'+$lines[2]+[char]27+'[0m'
[IO.File]::WriteAllLines((Join-Path $fixture 'stderr.log'),$lines)
# A running game keeps the log open for writing; the parser must allow sharing.
$writer=[IO.File]::Open((Join-Path $fixture 'stderr.log'),[IO.FileMode]::Open,[IO.FileAccess]::Write,[IO.FileShare]::ReadWrite)
try { $summary=New-ProfileSummary $fixture } finally { $writer.Dispose() }
$f=@(Import-Csv (Join-Path $fixture 'frame-windows.csv'))
$g=@(Import-Csv (Join-Path $fixture 'gpu-windows.csv'))
$p=@(Import-Csv (Join-Path $fixture 'pass-windows.csv'))
Assert ($f.Count -eq 3) 'Warmup or crossing-window exclusion failed.'
Assert ($g.Count -eq 2) 'Matched GPU window count failed.'
Assert (@($p|Where-Object Queue -eq 'compute').Count -eq 1) 'Compute queue parsing failed.'
$content=Get-Content $summary -Raw
Assert ($content.Contains('30.00 FPS')) 'Weighted present FPS failed.'
Assert ($content.Contains('100.00 ms')) 'Worst-window percentile must not become an aggregate percentile.'
Assert ($content.Contains('16.667 ms/frame')) 'Frame-weighted graphics timing failed.'
Assert ($content.Contains('6.333 ms/frame')) 'Known lighting weighting failed.'
Assert ($content.Contains('No matched GPU timing reports')) 'Missing timing must stay distinct from zero.'
Assert (@($p|Where-Object RawName -eq 'compute be6ce5d849d51127').Count -eq 1) 'Offline hash resolution must preserve raw names.'
# Control and empty captures must also yield an honest report.
$state.timing='Off';$state.phases=@()
$state|ConvertTo-Json -Depth 6|Set-Content (Join-Path $fixture 'measurement.json')
New-ProfileSummary $fixture | Out-Null
Write-Host 'PASS: parser weights, phase boundaries, ANSI logs, open-file sharing, overlapping queues, missing timings and empty/control captures.'
Write-Host "Fixtures: $fixture"