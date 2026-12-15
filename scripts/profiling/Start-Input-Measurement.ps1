[CmdletBinding()]
param([Parameter(Mandatory)][ValidateSet('Vodka','TrueKeys','TrueKeysTimed')][string]$Case,[string]$RuntimeDir,[ValidateSet('Current','On','Off')][string]$Logging='Current')
$ErrorActionPreference='Stop'
$scriptDir=Split-Path -Parent $MyInvocation.MyCommand.Path
if(-not $RuntimeDir){$RuntimeDir=Join-Path $scriptDir '..\..'}
$root=(Resolve-Path -LiteralPath $RuntimeDir).Path
if($Logging -ne 'Current'){
 if($Case -eq 'Vodka'){throw 'Logging comparison requires a TrueKeys case.'}
 & (Join-Path $scriptDir 'Set-TrueKeys-Logging.ps1') -RuntimeDir $root -Logging $Logging
}
$source=[IO.File]::ReadAllText((Join-Path $root 'measurement-source.txt')).Trim()
$argsForRun=@{SourceRuntimeDir=$source;RuntimeDir=$root;Timing='Off';FreshSaveCopy=$true;InputBackend=$(if($Case -eq 'Vodka'){'vodka'}else{'truekeys'})}
if($Case -eq 'TrueKeysTimed'){$argsForRun.InputProfiling=$true}
Write-Host "Case: $Case. Load the same save and repeat the same location/route."
Write-Host 'Keep resolution, graphics settings and the frame cap identical. This test keeps frame generation off.'
& (Join-Path $scriptDir 'Start-Measurement.ps1') @argsForRun
