Set-StrictMode -Version 2
function New-ProfileSummary {
    [CmdletBinding()]
    param([Parameter(Mandatory=$true)][string]$RunDir)
    $RunDir = (Resolve-Path -LiteralPath $RunDir).Path
    $manifest = Get-Content -LiteralPath (Join-Path $RunDir 'measurement.json') -Raw | ConvertFrom-Json
    $phases = @($manifest.phases | Where-Object { $_.endUtc })
    $intervals = New-Object 'System.Collections.Generic.List[object]'
    $timings = New-Object 'System.Collections.Generic.List[object]'
    $passes = New-Object 'System.Collections.Generic.List[object]'
    $culture = [Globalization.CultureInfo]::InvariantCulture
    function Number($text) { [double]::Parse($text, $culture) }
    function Phase($start, $end) {
        foreach ($p in $phases) {
            if ($start -ge ([DateTimeOffset]$p.startUtc) -and $end -le ([DateTimeOffset]$p.endUtc)) { return $p.name }
        }
        return $null
    }
    $lines = foreach ($file in @('stdout.log','stderr.log')) {
        $path = Join-Path $RunDir $file
        if (Test-Path -LiteralPath $path) {
            $stream = [IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
            $reader = New-Object IO.StreamReader($stream)
            try {
                while (!$reader.EndOfStream) {
                    $line = $reader.ReadLine() -replace '\x1B\[[0-?]*[ -/]*[@-~]', ''
                    if ($line -match '(?<utc>\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?Z)') {
                        [pscustomobject]@{Time=[DateTimeOffset]::Parse($Matches.utc);Text=$line}
                    }
                }
            } finally { $reader.Dispose() }
        }
    }
    # Resolve raw hashes offline as well: older captures may predate a label.
    $knownNames = @{}
    $namesPath = Join-Path $PSScriptRoot 'shader-names.tsv'
    if (Test-Path -LiteralPath $namesPath) {
        foreach ($label in [IO.File]::ReadLines($namesPath)) {
            $parts = $label -split "`t",2
            if ($parts.Count -eq 2) { $knownNames[$parts[0]]=$parts[1] }
        }
    }
    $last = $null
    foreach ($line in @($lines | Sort-Object Time)) {
        $text = $line.Text
        if ($text -match 'times between presents over (?<frames>\d+) frames: shortest (?<min>[\d.]+) ms, median (?<median>[\d.]+), 95th percentile (?<p95>[\d.]+), 99th (?<p99>[\d.]+), longest (?<max>[\d.]+);.*total interval (?<us>\d+) us') {
            $m = $Matches
            $last = [pscustomobject]@{Start=$line.Time.AddTicks(-10 * [long]$m.us);End=$line.Time;Frames=[long]$m.frames;Us=[long]$m.us}
            $phase = Phase $last.Start $last.End
            if ($phase) {
                $intervals.Add([pscustomobject]@{Phase=$phase;EndUtc=$line.Time.ToString('o');Frames=$last.Frames;TotalIntervalUs=$last.Us;MeanMs=$last.Us/1000.0/$last.Frames;MedianMs=(Number $m.median);P95Ms=(Number $m.p95);P99Ms=(Number $m.p99);MaxMs=(Number $m.max)})
            }
        }
        if ($text -match "the card's time by what ran .*per frame over (?<frames>\d+) frames: graphics queue (?<graphics>[\d.]+) ms in \d+ kinds, compute queue (?<compute>[\d.]+) ms in \d+ kinds, (?<full>[\d.]+) marks not taken.*?: (?<entries>.*?); the draws of all pipelines") {
            $m = $Matches
            if (!$last -or ($line.Time-$last.End).TotalSeconds -gt 1 -or $line.Time -lt $last.End) { continue }
            # Associate the queue report with its immediately preceding present window.
            # Reject a whole report if its time window crosses a phase boundary.
            $phase = Phase $last.Start $line.Time
            if (!$phase) { continue }
            $frames = [long]$m.frames
            $light = @{graphics=0.0;compute=0.0}
            foreach ($entry in [regex]::Matches($m.entries,'(?:^|; )(?<name>.*?) (?<ms>\d+(?:\.\d+)?) \((?<count>[\d.]+), (?<max>[\d.]+)\)(?=; |$)')) {
                $name = $entry.Groups['name'].Value
                $queue = if ($name.EndsWith(' (compute queue)')) { 'compute' } else { 'graphics' }
                $name = $name -replace ' \(compute queue\)$',''
                $rawName = $name
                if ($name -match '^compute (?<hash>[0-9a-f]{16})$' -and $knownNames.ContainsKey($Matches.hash)) {
                    $name = $knownNames[$Matches.hash]+' ['+$rawName+']'
                }
                $lighting = $name.Contains('Lighting.')
                $ms = Number $entry.Groups['ms'].Value
                if ($lighting) { $light[$queue] += $ms }
                $passes.Add([pscustomobject]@{Phase=$phase;EndUtc=$line.Time.ToString('o');Queue=$queue;Name=$name;RawName=$rawName;KnownLighting=$lighting;Frames=$frames;MsPerFrame=$ms;StretchesPerFrame=(Number $entry.Groups['count'].Value);LongestStretchMs=(Number $entry.Groups['max'].Value)})
            }
            $timings.Add([pscustomobject]@{Phase=$phase;EndUtc=$line.Time.ToString('o');Frames=$frames;GraphicsQueueMs=(Number $m.graphics);ComputeQueueMs=(Number $m.compute);KnownLightingGraphicsLowerBoundMs=$light.graphics;KnownLightingComputeLowerBoundMs=$light.compute;MissingMarksPerFrame=(Number $m.full)})
        }
    }
    $intervals.ToArray() | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath (Join-Path $RunDir 'frame-windows.csv')
    $timings.ToArray() | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath (Join-Path $RunDir 'gpu-windows.csv')
    $passes.ToArray() | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath (Join-Path $RunDir 'pass-windows.csv')
    $summary = New-Object 'System.Collections.Generic.List[string]'
    $summary.Add('VODKA 5120x2160 measurement: '+$manifest.timing)
    if ($manifest.PSObject.Properties.Name -contains 'inputBackend') { $summary.Add('Input backend: '+$manifest.inputBackend) }
    if ($manifest.PSObject.Properties.Name -contains 'status') { $summary.Add('Status: '+$manifest.status) }
    $summary.Add('')
    foreach ($phase in $phases) {
        $f = @($intervals | Where-Object Phase -eq $phase.name)
        $g = @($timings | Where-Object Phase -eq $phase.name)
        $summary.Add('Phase: '+$phase.name)
        if ($f.Count) {
            $frames = ($f | Measure-Object Frames -Sum).Sum
            $us = ($f | Measure-Object TotalIntervalUs -Sum).Sum
            $summary.Add(('  {0} complete present windows, {1} frames; {2:F2} FPS, {3:F2} ms mean present interval.' -f $f.Count,$frames,($frames*1000000.0/$us),($us/1000.0/$frames)))
            $summary.Add(('  Worst WINDOW p99: {0:F2} ms; longest recorded present interval: {1:F2} ms.' -f ($f|Measure-Object P99Ms -Maximum).Maximum,($f|Measure-Object MaxMs -Maximum).Maximum))
        } else { $summary.Add('  No complete present windows. Check logs and allow more time in this phase.') }
        if ($g.Count) {
            $weight = ($g | Measure-Object Frames -Sum).Sum
            foreach ($field in @('GraphicsQueueMs','ComputeQueueMs','KnownLightingGraphicsLowerBoundMs','KnownLightingComputeLowerBoundMs')) {
                $sum = 0.0
                foreach ($sample in $g) { $sum += $sample.$field * $sample.Frames }
                $summary.Add(('  {0}: {1:F3} ms/frame (frame weighted).' -f $field,($sum/$weight)))
            }
            $summary.Add(('  Missing timing marks/frame, worst window: {0}.' -f ($g|Measure-Object MissingMarksPerFrame -Maximum).Maximum))
        } elseif ($manifest.timing -eq 'Off') { $summary.Add('  Control run: GPU timestamps intentionally off.') }
        else { $summary.Add('  WARNING: No matched GPU timing reports. Missing data does not mean zero GPU cost.') }
        $summary.Add('')
    }
    $summary.Add('Interpretation:')
    $summary.Add('- Queue spans can overlap: never add graphics and compute times as total frame time.')
    $summary.Add('- Lighting values are lower bounds for recognized passes among the reported top 40; unlisted passes are unknown.')
    $summary.Add('- Timestamp zones include adjacent barriers/copies and queue competition; they are not isolated shader instruction time.')
    $summary.Add('- Stretches are timed zones, not dispatch invocation counts. No redundant work is identified by this report alone.')
    $summary.Add('- Window percentiles cannot be combined into a phase percentile; inspect frame-windows.csv for individual windows.')
    $summary.Add('- Warmup and windows crossing phase boundaries are excluded. Timestamp instrumentation has overhead: compare the control run.')
    $summary.Add('- Present intervals describe application presents, not measured monitor scan-out latency.')
    $out = Join-Path $RunDir 'SUMMARY.txt'
    [IO.File]::WriteAllLines($out,$summary,[Text.UTF8Encoding]::new($false))
    return $out
}
Export-ModuleMember -Function New-ProfileSummary