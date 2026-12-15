[CmdletBinding()]
param([Parameter(Mandatory)][string]$RuntimeDir, [Parameter(Mandatory)][string]$OutputDir, [string]$EnginePath)
$ErrorActionPreference='Stop'
$repo=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$runtime=[IO.Path]::GetFullPath($RuntimeDir).TrimEnd('\')
$output=[IO.Path]::GetFullPath($OutputDir).TrimEnd('\')
if(Test-Path -LiteralPath $output) { throw 'Choose a new output folder; existing test saves will not be overwritten.' }
if($output.StartsWith($runtime+'\',[StringComparison]::OrdinalIgnoreCase) -or $runtime.StartsWith($output+'\',[StringComparison]::OrdinalIgnoreCase) -or $output -eq $runtime) { throw 'Test and working runtime folders must be separate.' }
function Hash([string]$p) { (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash }
function Snapshot {
 $files=@(Join-Path $runtime 'launcher-config.json'; Join-Path $runtime 'bindings.ini'; Join-Path $runtime 'truekeys\truekeys.ini')
 foreach($dir in 'data','SteamTV\data','SteamTV\data-adian','SteamTV\profiles') {
  $root=Join-Path $runtime $dir
  if(Test-Path -LiteralPath $root) { $files+=@(Get-ChildItem -LiteralPath $root -Recurse -File | ForEach-Object FullName) }
 }
 $hashes=@{}; foreach($file in $files) { if(Test-Path -LiteralPath $file -PathType Leaf) { $hashes[$file]=Hash $file } }; return $hashes
}
$engine=if($EnginePath){[IO.Path]::GetFullPath($EnginePath)}else{Join-Path $repo 'target\release\vodka.exe'}
$launcher=Join-Path $repo 'target\launcher\release\larp-launcher.exe'
$icons=Join-Path $repo 'target\truekeys-assets\input_icons_truekeys.gfx'
foreach($file in $engine,$launcher,$icons) { if(-not(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Build input missing: $file" } }
$before=Snapshot
New-Item -ItemType Directory -Path $output | Out-Null
$baseline=Join-Path $output 'Baseline'
New-Item -ItemType Directory -Path $baseline | Out-Null
foreach($name in 'launcher-config.json','bindings.ini') { Copy-Item -LiteralPath (Join-Path $runtime $name) -Destination (Join-Path $baseline $name); Copy-Item -LiteralPath (Join-Path $runtime $name) -Destination (Join-Path $output $name) }
foreach($name in 'D3D12','dlss','dlss-int8','dlss-nr-compat','fsr','mfg','shader-replace','steam-bg','streamline','ultrawide','webview','xess') {
 $dir=Join-Path $runtime $name; if(Test-Path -LiteralPath $dir) { Copy-Item -LiteralPath $dir -Destination (Join-Path $output $name) -Recurse }
}
foreach($name in 'SDL3.dll','sdl3-license.txt','LICENSE') { $file=Join-Path $runtime $name; if(Test-Path -LiteralPath $file) { Copy-Item -LiteralPath $file -Destination (Join-Path $output $name) } }
$cfg=Get-Content -LiteralPath (Join-Path $runtime 'launcher-config.json') -Raw | ConvertFrom-Json
$originalDesktop=[string]$cfg.paths.dataDir
foreach($pair in @(@($originalDesktop,'data'),@((Join-Path $runtime 'SteamTV\data'),'SteamTV\data'),@((Join-Path $runtime 'SteamTV\data-adian'),'SteamTV\data-adian'))) {
 $src=$pair[0]; $relative=$pair[1]; $dest=Join-Path $output $relative; $saved=Join-Path $baseline $relative
 New-Item -ItemType Directory -Path (Split-Path $dest -Parent),(Split-Path $saved -Parent) -Force | Out-Null
 if(Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination $saved -Recurse; Copy-Item -LiteralPath $saved -Destination $dest -Recurse } else { New-Item -ItemType Directory -Path $dest | Out-Null }
}
$tv=Join-Path $output 'SteamTV'
foreach($name in 'profiles','SteamTV.cs') { $src=Join-Path $runtime ('SteamTV\'+$name); Copy-Item -LiteralPath $src -Destination (Join-Path $tv $name) -Recurse }
$cs=Join-Path $tv 'SteamTV.cs'; $text=[IO.File]::ReadAllText($cs)
$needle='start.EnvironmentVariables["LARP_GAME_DIR"]=Text(paths,"gameDir");'
if(-not $text.Contains($needle)) { throw 'Unexpected TV helper source; backend boundary not patched.' }
$text=$text.Replace($needle,'start.EnvironmentVariables["LARP_INPUT_BACKEND"]="vodka";'+[Environment]::NewLine+'            '+$needle)
[IO.File]::WriteAllText($cs,$text)
$csc=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
& $csc /nologo /target:winexe /reference:System.Drawing.dll /reference:System.Windows.Forms.dll /reference:System.Web.Extensions.dll ("/out:"+(Join-Path $tv 'Vodka-Steam-TV.exe')) $cs
if($LASTEXITCODE -ne 0) { throw 'TV helper compilation failed.' }
Copy-Item -LiteralPath $engine -Destination (Join-Path $output 'vodka.exe')
Copy-Item -LiteralPath $launcher -Destination (Join-Path $output 'vodka-launcher.exe')
$native=Join-Path $output 'truekeys'; New-Item -ItemType Directory -Path $native | Out-Null
Copy-Item -LiteralPath $icons -Destination (Join-Path $native 'input_icons_truekeys.gfx')
foreach($pair in @(@('config\truekeys.ini','truekeys.ini'),@('LICENSE','LICENSE'),@('THIRD-PARTY.md','THIRD-PARTY.md'),@('VODKA.md','VODKA.md'))) { Copy-Item -LiteralPath (Join-Path $repo ('vendor\truekeys\'+$pair[0])) -Destination (Join-Path $native $pair[1]) }
$currentNative=Join-Path $runtime 'truekeys\truekeys.ini'
if(Test-Path -LiteralPath $currentNative -PathType Leaf) { Copy-Item -LiteralPath $currentNative -Destination (Join-Path $native 'truekeys.ini') }
$cfg.paths.larpExe=Join-Path $output 'vodka.exe'
$cfg.paths.dataDir=Join-Path $output 'data'
$cfg.paths.bindings=Join-Path $output 'bindings.ini'
$cfg.paths.shaderReplace=Join-Path $output 'shader-replace'
$cfg.launch | Add-Member -NotePropertyName inputBackend -NotePropertyValue truekeys -Force
$cfg | ConvertTo-Json -Depth 25 | Set-Content -LiteralPath (Join-Path $output 'launcher-config.json') -Encoding UTF8
[IO.File]::WriteAllText((Join-Path $output 'Play-Desktop-TrueKeys.cmd'),"@echo off`r`ncd /d `"%~dp0`"`r`nstart `"`" `"%~dp0vodka-launcher.exe`"`r`n")
[IO.File]::WriteAllText((Join-Path $output 'Play-TV-Controllers.cmd'),"@echo off`r`ncd /d `"%~dp0`"`r`nstart `"`" `"%~dp0SteamTV\Vodka-Steam-TV.exe`"`r`n")
Copy-Item -LiteralPath (Join-Path $repo 'docs\truekeys-native.md') -Destination (Join-Path $output 'TESTING.md')
$after=Snapshot
if($before.Count -ne $after.Count) { throw 'Source profile changed during snapshot; do not use this test copy until it is checked.' }
foreach($file in $before.Keys) { if($before[$file] -ne $after[$file]) { throw "Source file changed during staging: $file" } }
$before | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath (Join-Path $baseline 'original-profile-hashes.json') -Encoding UTF8
foreach($name in 'vodka.exe','vodka-launcher.exe') { $src=if($name -eq 'vodka.exe'){$engine}else{$launcher}; if((Hash $src) -ne (Hash (Join-Path $output $name))) { throw "Staged executable mismatch: $name" } }
Write-Output "Test installation: $output"
Write-Output "Verified original save/profile files unchanged: $($before.Count)"