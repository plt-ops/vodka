[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$SourceRuntimeDir,
    [string]$RuntimeDir,
    [ValidateSet('On','Off')][string]$Timing='On',
    [ValidateSet('vodka','truekeys')][string]$InputBackend='vodka',
    [switch]$InputProfiling,
    [switch]$FreshSaveCopy,
    [ValidateRange(1,3600)][int]$StationarySeconds=30,
    [ValidateRange(1,3600)][int]$RouteSeconds=60,
    [ValidateRange(0,60)][int]$CountdownSeconds=10,
    [switch]$Ready,
    [switch]$Quiet
)
$ErrorActionPreference='Stop'
if ($InputProfiling -and $InputBackend -ne 'truekeys') { throw 'InputProfiling requires the TrueKeys backend.' }
$scriptDir=Split-Path -Parent $MyInvocation.MyCommand.Path
if (!$RuntimeDir) { $RuntimeDir=Join-Path $scriptDir '..\..' }
$root=(Resolve-Path -LiteralPath $RuntimeDir).Path
$source=(Resolve-Path -LiteralPath $SourceRuntimeDir).Path
if ($root -eq $source) { throw 'Use a separate measurement folder.' }
if (Get-Process -Name vodka -ErrorAction SilentlyContinue) {
    throw 'Close the currently running Vodka game first. VS Code can stay open.'
}
$exe=Join-Path $root 'vodka.exe'
$config=Get-Content -LiteralPath (Join-Path $source 'launcher-config.json') -Raw | ConvertFrom-Json
$title=Join-Path $config.paths.gameDir 'game_scarlett_master.exe'
foreach ($required in @($exe,$title,(Join-Path $root 'D3D12\D3D12Core.dll'),(Join-Path $root 'dlss\nvngx_dlss.dll'),(Join-Path $root 'shader-replace'))) {
    if (!(Test-Path -LiteralPath $required)) { throw "Missing: $required" }
}
$id=(Get-Date -Format 'yyyyMMdd-HHmmss')+'-'+$InputBackend+'-'+$(if($InputProfiling){'timed'}else{'control'})+'-'+$Timing.ToLowerInvariant()+'-'+[guid]::NewGuid().ToString('N').Substring(0,6)
$run=Join-Path $root ('measurements\'+$id)
New-Item -ItemType Directory -Force -Path $run,(Join-Path $root 'cache') | Out-Null
# Copy saves once into the isolated profile. Never write into the source runtime.
$data=if($FreshSaveCopy){Join-Path $run 'data'}else{Join-Path $root 'data'}
if (!(Test-Path -LiteralPath $data)) {
    if (!(Test-Path -LiteralPath $config.paths.dataDir)) { throw 'Source data folder is missing.' }
    New-Item -ItemType Directory -Force -Path $data | Out-Null
    Get-ChildItem -LiteralPath $config.paths.dataDir -Force | Copy-Item -Destination $data -Recurse -Force
}
$ini=Join-Path $data '7952987A\settings.ini'
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $ini) | Out-Null
$text=if(Test-Path -LiteralPath $ini){[IO.File]::ReadAllText($ini)}else{'[picture]'}
foreach ($entry in @(@('upscaler','dlss'),@('upscaler_mode','native'),@('frame_generation','off'))) {
    $pattern='(?m)^'+$entry[0]+'\s*=.*$'
    $line=$entry[0]+' = '+$entry[1]
    if ([regex]::IsMatch($text,$pattern)) { $text=[regex]::Replace($text,$pattern,$line) } else { $text+="`r`n$line`r`n" }
}
[IO.File]::WriteAllText($ini,$text,[Text.UTF8Encoding]::new($false))
$sha=[Security.Cryptography.SHA256]::Create()
$hash=[BitConverter]::ToString($sha.ComputeHash([IO.File]::ReadAllBytes($exe))).Replace('-','').ToLowerInvariant()
$state=[ordered]@{schemaVersion=1;status='warming-up';timing=$Timing;createdUtc=[DateTimeOffset]::UtcNow.ToString('o');executableSha256=$hash;sourceRuntime=$source;inputBackend=$InputBackend;inputProfiling=[bool]$InputProfiling;dataDir=$data;resolution='5120x2160';upscaler='dlss';mode='native';frameGeneration='off';phases=(New-Object 'System.Collections.Generic.List[object]')}
function Save-State { [IO.File]::WriteAllText((Join-Path $run 'measurement.json'),($state|ConvertTo-Json -Depth 10),[Text.UTF8Encoding]::new($false)) }
function Signal([int]$frequency=900) { if ($Quiet) { return }; try { [Console]::Beep($frequency,250) } catch {} }
function Wait-Game([int]$seconds) {
    $until=[DateTimeOffset]::UtcNow.AddSeconds($seconds)
    while ([DateTimeOffset]::UtcNow -lt $until) {
        if ($game.HasExited) { throw 'Game exited before measurement completed. Partial results will be saved.' }
        Start-Sleep -Milliseconds 200
    }
}
Save-State
Copy-Item -LiteralPath $ini -Destination (Join-Path $run 'settings.ini')
if($InputBackend -eq 'truekeys'){
 Copy-Item -LiteralPath (Join-Path $root 'truekeys\truekeys.ini') -Destination (Join-Path $run 'truekeys.ini')
}
Copy-Item -LiteralPath (Join-Path $source 'launcher-config.json') -Destination (Join-Path $run 'source-launcher-config.json')
$prior=@{}
foreach ($item in @(Get-ChildItem Env:LARP_*)) { $prior[$item.Name]=$item.Value; Remove-Item -LiteralPath ('Env:'+$item.Name) }
$oldLog=$env:RUST_LOG
$env:LARP_INPUT_BACKEND=$InputBackend
$env:LARP_MNK_BINDINGS=Join-Path $root 'bindings.ini'
$env:LARP_GAME_DIR=$config.paths.gameDir
$env:LARP_DATA_DIR=$data
$env:LARP_CACHE_DIR=Join-Path $root 'cache'
$env:LARP_SHADER_REPLACE=Join-Path $root 'shader-replace'
$env:LARP_SHADER_NAMES=Join-Path $scriptDir 'shader-names.tsv'
$env:LARP_DLSS_PATH=Join-Path $root 'dlss'
$env:LARP_STREAMLINE_DIR=Join-Path $root 'streamline'
$env:LARP_FSR_PATH=Join-Path $root 'fsr'
$env:LARP_XESS_PATH=Join-Path $root 'xess'
$env:LARP_RESOLUTION='5120x2160'
$env:LARP_ULTRAWIDE='0'
$env:LARP_RT='hardware'
$env:LARP_SUBRENDER_WORKERS=[string]$config.launch.subrenderWorkers
if ($config.launch.allowTearing -eq $false) { $env:LARP_NO_TEARING='1' }
if ($config.launch.vsync) { $env:LARP_VSYNC='1' }
if ($config.launch.asyncCompute -eq $false) { $env:LARP_ASYNC_COMPUTE='0' }
if ($config.launch.weatherFix) { $env:LARP_WEATHER_FIX='1' }
if ($config.launch.mipBias -ne $null) { $env:LARP_MIP_BIAS=[string]$config.launch.mipBias }
if ($config.launch.dlssPreset -and $config.launch.dlssPreset -ne 'default') { $env:LARP_DLSS_PRESET=$config.launch.dlssPreset }
if ($config.launch.dlssInt8 -and $config.launch.dlssInt8 -ne 'off') {
    $env:LARP_DLSS_INT8=$config.launch.dlssInt8
    $env:LARP_DLSS_INT8_DIR=Join-Path $root 'dlss-int8'
}
if ($config.launch.disableNativeMods) { $env:LARP_NO_MODS='1' }
if ($config.paths.modsDir) { $env:LARP_MODS_DIR=$config.paths.modsDir }
if ($Timing -eq 'On') { $env:LARP_CARD_TIMES='1' }
# Do not enable LARP_GPU_TIMING: that diagnostic mode serializes command lists.
$env:RUST_LOG='info'
Push-Location -LiteralPath $root
try {
    $arguments=@('run',('"'+$title+'"'),'--execute','--console','series-x')
    if ($InputProfiling) { $arguments+=@('--input-profile',('"'+(Join-Path $run 'input-timings.csv')+'"')) }
    if ($config.launch.streamBudget) { $arguments+=@('--stream-budget',[string]$config.launch.streamBudget) }
    if ($config.launch.cardBudget) { $arguments+=@('--card-budget',[string]$config.launch.cardBudget) }
    $game=Start-Process -FilePath $exe -ArgumentList $arguments -NoNewWindow -PassThru -RedirectStandardOutput (Join-Path $run 'stdout.log') -RedirectStandardError (Join-Path $run 'stderr.log')
    $null=$game.Handle
} finally {
    Pop-Location
    foreach ($item in @(Get-ChildItem Env:LARP_*)) { Remove-Item -LiteralPath ('Env:'+$item.Name) }
    foreach ($key in $prior.Keys) { Set-Item -LiteralPath ('Env:'+$key) -Value $prior[$key] }
    $env:RUST_LOG=$oldLog
}
Write-Host "Measurement folder: $run"
Write-Host 'Wait for shader compilation to finish, load your chosen save, and stand at a repeatable location.'
Write-Host 'Use F9 to confirm output and internal size are 5120x2160. Keep frame generation off.'
if (!$Ready) { Read-Host 'Alt+Tab here and press ENTER when ready; then return to the game during the countdown' | Out-Null }
$current=$null
try {
    Write-Host "Return to the game now. Measurement begins in $CountdownSeconds seconds."
    Wait-Game $CountdownSeconds
    $state.status='measuring'; Save-State
    foreach ($phase in @(@('stationary',$StationarySeconds),@('route-1',$RouteSeconds),@('route-2',$RouteSeconds))) {
        $current=[pscustomobject]@{name=$phase[0];startUtc=[DateTimeOffset]::UtcNow.ToString('o');endUtc=$null}
        $state.phases.Add($current); Save-State
        Write-Host ("{0}: {1} seconds." -f $phase[0],$phase[1])
        if ($phase[0] -eq 'stationary') { Write-Host 'LOW tone: stand still.'; Signal 600 }
        elseif ($phase[0] -eq 'route-1') { Write-Host 'ONE high beep: start your route.'; Signal 900 }
        else { Write-Host 'TWO high beeps: repeat the same route.'; Signal 900; Signal 900 }
        Wait-Game $phase[1]
        $current.endUtc=[DateTimeOffset]::UtcNow.ToString('o'); Save-State
        $current=$null
    }
    $state.status='complete'; Save-State
    Signal 1200; Signal 1200; Signal 1200
    Write-Host 'Measurement complete. Exit the game normally when convenient; keep this window open until then.'
} catch {
    $state.status='interrupted'; Save-State
    throw
} finally {
    if ($current) { $current.endUtc=[DateTimeOffset]::UtcNow.ToString('o'); Save-State }
    Import-Module (Join-Path $scriptDir 'Profile-Report.psm1') -Force
    $report=New-ProfileSummary -RunDir $run
    Get-Content -LiteralPath $report
    Write-Host "Share SUMMARY.txt and the CSV/log files in: $run"
}
# Keep the console alive so closing it does not terminate an attached game.
while (!$game.HasExited) { Start-Sleep -Milliseconds 500 }
New-ProfileSummary -RunDir $run | Out-Null
if ($InputProfiling) { & (Join-Path $scriptDir 'Summarize-Input.ps1') -RunDir $run }
exit $game.ExitCode