[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('Vodka','TrueKeys','TrueKeysTimed')][string]$Case,[string]$RuntimeDir)
$ErrorActionPreference='Stop'
$scriptDir=Split-Path -Parent $MyInvocation.MyCommand.Path
if(-not $RuntimeDir){$RuntimeDir=Join-Path $scriptDir '..\..'}
$root=(Resolve-Path -LiteralPath $RuntimeDir).Path
$source=[IO.File]::ReadAllText((Join-Path $root 'measurement-source.txt')).Trim()
$argsForRun=@{SourceRuntimeDir=$source;RuntimeDir=$root;Timing='Off';FreshSaveCopy=$true;InputBackend=$(if($Case -eq 'Vodka'){'vodka'}else{'truekeys'})}
if($Case -eq 'TrueKeysTimed'){$argsForRun.InputProfiling=$true}
Write-Host "Case: $Case. Load the same save and repeat the same location/route."
Write-Host 'Keep resolution, graphics settings and the frame cap identical. This test keeps frame generation off.'
& (Join-Path $scriptDir 'Start-Measurement.ps1') @argsForRun
