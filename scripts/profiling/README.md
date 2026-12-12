# Native 5120x2160 measurements

Uses the corrected release executable and its existing asynchronous `LARP_CARD_TIMES=1` timestamp reports. No renderer changes, work skipping, diagnostics build, Tracy, or serialized `LARP_GPU_TIMING` mode are needed. The control mode uses the same executable with timestamps off.

## Run

Keep VS Code open, but stop builds during capture. Close any running Vodka game first. In the prepared profiling folder:

1. Double-click **Measure-GPU.cmd**.
2. Load a save, wait until shader compilation settles, and choose a repeatable location. F9 should show 5120x2160 output and internal resolution. The measurement copy uses Series X, DLSS Native/DLAA, and frame generation off.
3. Alt+Tab to the measurement console and press Enter. Return to the game during the 10-second countdown.

| Cue | Action |
| --- | --- |
| One low tone | Stand still for 30 seconds. |
| One high beep | Follow a short walking/driving loop for 60 seconds. |
| Two high beeps | Repeat that route for 60 seconds. |
| Three high beeps | Finished. Exit the game normally when convenient; leave the console open until it exits. |

For an overhead check, run **Measure-Control.cmd**, load the same save, and repeat the same camera/route/settings. Both runs share the profiling folder's cache. First startup may need shader compilation. Saves/settings are copied once on first measurement into the profiling folder; the original data is not modified. Avoid changing the test save between runs.

Results are in `measurements/<run>/`: `SUMMARY.txt`, frame/GPU/pass-window CSVs, phase metadata, settings/configuration snapshots and raw stdout/stderr logs. Share those files, not the separate data/saves folder. `Open-Results.cmd` opens the results directory. Re-run `scripts/profiling/Summarize-Measurement.ps1 -RunDir <run>` to regenerate a summary.

## Limits

- GPU graphics and compute queue spans overlap; their sum is not total frame time.
- Only the heaviest 40 named timing zones are logged. Known lighting sums are lower bounds; a missing pass is unknown, not free. Zones include nearby barriers/copies and queue competition.
- Counts describe timed stretches, not individual dispatch invocations.
- Mean FPS/present interval use frame-weighted totals. p99 is reported per window and as the worst window, never as an invented combined percentile.
- Warmup and windows crossing phase boundaries are excluded. Application present intervals do not measure monitor scan-out latency.
- Timestamp overhead exists. A frame cap can hide overhead in an FPS comparison. These results cannot prove lighting calculations are redundant.

## Source verification

Windows PowerShell 5.1: run `Test-ProfileReports.ps1` and `Test-MeasurementController.ps1`. The latter intercepts process creation; it does not launch the game. Normal source use: `Start-Measurement.ps1 -SourceRuntimeDir D:\Vodka -RuntimeDir D:\Vodka-Profile -Timing On` after copying the executable, its matching shader pack, and required runtimes into the separate profiling folder.