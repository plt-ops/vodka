$ErrorActionPreference='Stop'
$scriptDir=Split-Path -Parent $MyInvocation.MyCommand.Path
$fixture=Join-Path ([IO.Path]::GetTempPath()) ('truekeys-logging-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path (Join-Path $fixture 'truekeys') -Force | Out-Null
$path=Join-Path $fixture 'truekeys\truekeys.ini'
function Get-Process { param($Name,$ErrorAction) return $null }
foreach($newline in @("`n","`r`n")){
 foreach($original in @(
  ('# header'+$newline+'[options]'+$newline+'log_reads = off'+$newline+'[foot]'+$newline+'W = JUMP'+$newline),
  ('[options]'+$newline+'logging = on # keep comment'+$newline+'[foot]'+$newline+'logging = JUMP'+$newline+'W = JUMP'+$newline),
  ('[foot]'+$newline+'W = JUMP'+$newline)
  )){
  [IO.File]::WriteAllText($path,$original)
  & (Join-Path $scriptDir 'Set-TrueKeys-Logging.ps1') -RuntimeDir $fixture -Logging Off
  $off=[IO.File]::ReadAllText($path)
  if($off -notmatch '(?m)^logging\s*=\s*off'){throw 'Logging not disabled.'}
  if($off.Substring($off.IndexOf('[foot]')) -cne $original.Substring($original.IndexOf('[foot]'))){throw 'Bindings changed.'}
  if($original.Contains('# keep comment') -and -not $off.Contains('# keep comment')){throw 'Comment changed.'}
  & (Join-Path $scriptDir 'Set-TrueKeys-Logging.ps1') -RuntimeDir $fixture -Logging On
  $on=[IO.File]::ReadAllText($path)
  if($on -notmatch '(?m)^logging\s*=\s*on'){throw 'Logging not enabled.'}
  if($on.Substring($on.IndexOf('[foot]')) -cne $original.Substring($original.IndexOf('[foot]'))){throw 'Bindings changed on enable.'}
 }
}
Write-Host 'PASS: logging changes preserve bindings, comments and LF/CRLF in existing/missing options sections.'
