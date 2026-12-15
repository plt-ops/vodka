[CmdletBinding()]
param([Parameter(Mandatory)][string]$SourceRuntimeDir,[Parameter(Mandatory)][string]$OutputDir,[Parameter(Mandatory)][string]$EnginePath)
$ErrorActionPreference='Stop'
$scriptDir=Split-Path -Parent $MyInvocation.MyCommand.Path
& (Join-Path $scriptDir 'Stage-TrueKeys-Test.ps1') -RuntimeDir $SourceRuntimeDir -OutputDir $OutputDir -EnginePath $EnginePath
$root=(Resolve-Path -LiteralPath $OutputDir).Path
New-Item -ItemType Directory -Path (Join-Path $root 'scripts') | Out-Null
Copy-Item -LiteralPath (Join-Path $scriptDir 'profiling') -Destination (Join-Path $root 'scripts\profiling') -Recurse
[IO.File]::WriteAllText((Join-Path $root 'measurement-source.txt'),[IO.Path]::GetFullPath($SourceRuntimeDir))
foreach($case in @(@('1-Vodka','Vodka'),@('2-TrueKeys','TrueKeys'),@('3-TrueKeys-Timed','TrueKeysTimed'))) {
 $cmd="@echo off`r`ncd /d `"%~dp0`"`r`npowershell.exe -NoProfile -ExecutionPolicy Bypass -File `"%~dp0scripts\profiling\Start-Input-Measurement.ps1`" -RuntimeDir `"%~dp0.`" -Case "+$case[1]+"`r`npause`r`n"
 [IO.File]::WriteAllText((Join-Path $root ($case[0]+'.cmd')),$cmd)
}
foreach($case in @(@('4-TrueKeys-No-Logging','TrueKeys','Off'),@('5-TrueKeys-Logging-On','TrueKeys','On'),@('6-TrueKeys-No-Logging-Timed','TrueKeysTimed','Off'))) {
 $cmd="@echo off`r`ncd /d `"%~dp0`"`r`npowershell.exe -NoProfile -ExecutionPolicy Bypass -File `"%~dp0scripts\profiling\Start-Input-Measurement.ps1`" -RuntimeDir `"%~dp0.`" -Case "+$case[1]+" -Logging "+$case[2]+"`r`npause`r`n"
 [IO.File]::WriteAllText((Join-Path $root ($case[0]+'.cmd')),$cmd)
}
$readme=@'
Run 4-TrueKeys-No-Logging.cmd, 5-TrueKeys-Logging-On.cmd, then repeat 4-TrueKeys-No-Logging.cmd.
Use 6-TrueKeys-No-Logging-Timed.cmd to verify disk flushes disappear from the input capture.
Each logging case changes only the logging option in this test runtime and snapshots its ini
into the measurement folder. The change applies at the next launch.

The original 1/2/3 cases remain available and keep the current logging setting.
Exit each game normally before starting the next case. VS Code can stay open.

Each case uses the same instrument-capable executable and shared test cache, with a fresh copy
of the source save data. The original runtime, saves, TrueKeys controls and TV profiles are not
the measurement targets. Do not play the main runtime during staging or these comparisons.

Load the same save, wait for shader compilation, select the same camera and location, and
follow the console prompts. Each run measures 30 seconds stationary and two 60-second repeats
of your chosen route. Keep frame cap/graphics/overlays identical. GPU timestamps and frame
generation are off. Use the stationary phase to avoid different control layouts changing the route.

The timed TrueKeys case adds timing overhead; compare it against the untimed TrueKeys runs.
Nested zones overlap and must not be added together. Times are wall time, not CPU instruction
time. Action-reader and other uninstrumented hooks are not individually measured.

Share the completed run folders under measurements, including SUMMARY.txt/frame-windows.csv,
and input-timings.csv/input-summary.csv/INPUT-SUMMARY.txt for the timed run.
The original TrueKeys log and configuration are under truekeys. Avoid F8/F11 during measurement.
This is a diagnostic build, not a demonstrated FPS improvement.
'@
[IO.File]::WriteAllText((Join-Path $root 'START-HERE.txt'),$readme)
Write-Output "Input comparison ready: $root"
