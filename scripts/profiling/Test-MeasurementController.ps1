$ErrorActionPreference='Stop'
$scriptDir=Split-Path -Parent $MyInvocation.MyCommand.Path
$repo=[IO.Path]::GetFullPath((Join-Path $scriptDir '..\..'))
$fixture=Join-Path $repo ('target\profile-controller-tests\'+[guid]::NewGuid().ToString('N'))
$source=Join-Path $fixture 'source'
$runtime=Join-Path $fixture 'profile'
$gameDir=Join-Path $fixture 'game with spaces'
New-Item -ItemType Directory -Force -Path "$source\data\7952987A","$runtime\D3D12","$runtime\dlss","$runtime\shader-replace",$gameDir | Out-Null
foreach($file in @("$runtime\vodka.exe","$runtime\D3D12\D3D12Core.dll","$runtime\dlss\nvngx_dlss.dll","$gameDir\game_scarlett_master.exe")){[IO.File]::WriteAllBytes($file,[byte[]]@())}
$original="[picture]`nupscaler = dlss`nupscaler_mode = quality`nframe_generation = 2x`n"
[IO.File]::WriteAllText("$source\data\7952987A\settings.ini",$original)
@{paths=@{gameDir=$gameDir;dataDir="$source\data"};launch=@{subrenderWorkers=8}}|ConvertTo-Json -Depth 5|Set-Content "$source\launcher-config.json"
foreach($mode in @('On','Off')) {
 & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $scriptDir 'Test-ControllerStub.ps1') -Controller (Join-Path $scriptDir 'Start-Measurement.ps1') -Source $source -Runtime $runtime -Timing $mode
 if($LASTEXITCODE -ne 0){throw "Controller smoke test failed: $mode"}
}
$runs=@(Get-ChildItem "$runtime\measurements" -Directory)
if($runs.Count -ne 2){throw 'Expected separate On/Off runs.'}
foreach($run in $runs){
 $state=Get-Content (Join-Path $run.FullName 'measurement.json') -Raw|ConvertFrom-Json
 if(@($state.phases).Count -ne 3){throw 'Missing measurement phases.'}
 if(!(Test-Path (Join-Path $run.FullName 'SUMMARY.txt'))){throw 'Missing report.'}
}
if([IO.File]::ReadAllText("$source\data\7952987A\settings.ini") -ne $original){throw 'Original settings were modified.'}
$copy=[IO.File]::ReadAllText("$runtime\data\7952987A\settings.ini")
if($copy -notmatch 'upscaler_mode = native' -or $copy -notmatch 'frame_generation = off'){throw 'Profiling settings incorrect.'}
Write-Host 'PASS: On/Off controller workflow, quoted game paths, safe timing flags, copied saves, three phases, and report generation; no game launched.'
New-Item -ItemType Directory -Force -Path (Join-Path $runtime 'truekeys') | Out-Null
[IO.File]::WriteAllText((Join-Path $runtime 'truekeys\truekeys.ini'),"[options]`nlogging = off`n")
foreach($timed in @($false,$true)) {
 $stubArgs=@('-NoProfile','-ExecutionPolicy','Bypass','-File',(Join-Path $scriptDir 'Test-ControllerStub.ps1'),'-Controller',(Join-Path $scriptDir 'Start-Measurement.ps1'),'-Source',$source,'-Runtime',$runtime,'-Timing','Off','-InputBackend','truekeys','-FreshSaveCopy')
 if($timed){$stubArgs+='-InputProfiling'}
 & powershell.exe @stubArgs
 if($LASTEXITCODE -ne 0){throw 'Input backend controller test failed.'}
}
Write-Host 'PASS: native control/timed modes and fresh copied saves; no game launched.'
