[CmdletBinding()]
param([Parameter(Mandatory)][string]$RuntimeDir,[Parameter(Mandatory)][ValidateSet('On','Off')][string]$Logging)
$ErrorActionPreference='Stop'
if (Get-Process -Name vodka -ErrorAction SilentlyContinue) { throw 'Exit Vodka before changing the startup logging setting.' }
$path=Join-Path $RuntimeDir 'truekeys\truekeys.ini'
$text=[IO.File]::ReadAllText($path)
# Change only the logging option, preserving every binding and comment.
$lines=[regex]::Split($text,'(?<=\n)')
$inOptions=$false
$firstOptions=-1
$found=$false
for($i=0;$i -lt $lines.Length;$i++){
 if($lines[$i] -match '^\s*\[([^\]]+)\]'){
  $inOptions=$Matches[1].Trim() -ieq 'options'
  if($inOptions -and $firstOptions -lt 0){$firstOptions=$i}
 } elseif($inOptions -and $lines[$i] -match '^\s*logging\s*='){
  $lines[$i]=[regex]::Replace($lines[$i],'^(\s*logging\s*=\s*)[^\r\n#;]*',('$1'+$Logging.ToLowerInvariant()+' '))
  $found=$true
 }
}
if(-not $found){
 $newline=if($text.Contains("`r`n")){"`r`n"}else{"`n"}
 if($firstOptions -ge 0){
  $lines[$firstOptions]=$lines[$firstOptions].TrimEnd("`r","`n")+$newline+'logging = '+$Logging.ToLowerInvariant()+$newline
 }else{
  $text='[options]'+$newline+'logging = '+$Logging.ToLowerInvariant()+$newline+$text
 }
}
if($found -or $firstOptions -ge 0){$text=$lines -join ''}
[IO.File]::WriteAllText($path,$text,[Text.UTF8Encoding]::new($false))
Write-Host "TrueKeys ordinary logging: $Logging (next launch)."
