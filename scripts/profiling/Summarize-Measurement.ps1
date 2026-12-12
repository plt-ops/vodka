[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$RunDir)
$ErrorActionPreference='Stop'
Import-Module (Join-Path $PSScriptRoot 'Profile-Report.psm1') -Force
$path=New-ProfileSummary -RunDir $RunDir
Get-Content -LiteralPath $path
Write-Host "Results: $RunDir"