# Native TrueKeys input

Source: FiveNine/truekeys v0.4.4, ac22e39841aaa91f35fc12a8f1fe5dbaf65bc153. Vendored under vendor/truekeys with its licenses and local integration notes. No stand-in DLL and no changes to the user's game files.

Select General > Keyboard and mouse backend before launching. Existing configurations default to Vodka. TrueKeys sessions skip Vodka's keyboard-as-pad fallback, mouse, vehicle input, native action rerouting and keyboard prompt hooks. Controller sessions never initialize TrueKeys. Switching backends requires exiting the game.

The permanent LARP_INPUT_BACKEND setting is written per child process by the launcher; it is not a global environment setting. Shader preparation does not select an input backend. TV helpers explicitly select vodka. Input choices never select save directories.

TrueKeys reads truekeys/truekeys.ini beside the runtime. This is a separate format; never point Vodka's bindings.ini setting at it. The launcher's Bindings page points to the active native configuration. F10's legacy keyboard binding editor is not a TrueKeys editor.

Build the engine and launcher normally. Generate assets with Python + Pillow 11.3.0:

    python vendor/truekeys/tools/build_icon_library.py --out target/truekeys-assets

Then stage the build:

    ./scripts/Stage-TrueKeys-Test.ps1 -RuntimeDir <working-runtime> -OutputDir <new-test-folder>

Staging refuses an existing output folder. It copies desktop/TV saves for testing, leaves the working runtime and Steam shortcut untouched, and records hashes of source save/profile files before and after copying. Test saves are independent and are never copied back automatically. Jeremy shares the test desktop copy; Mikayla and Adian keep their own test copies. GPU caches may be shared with the working runtime.

Use the test folder's Play-Desktop-TrueKeys.cmd or Play-TV-Controllers.cmd. The latter opens the existing profile chooser with an explicit Vodka backend. TrueKeys.ini uses TrueKeys defaults, not a translation of the old synthetic-controller bindings; review its keys before testing. Focus defaults to CapsLock.

Check keyboard movement, camera/raw mouse, map clicks at 5120x2160, menus, Focus (tap and hold), driving, flying and pause/focus changes. In controller mode check Switch face buttons, analog sticks, triggers, flight, HUD and profile save locations. A native preflight run without --execute checks startup icon hook installation but does not verify live controls. Report truekeys logs from the test folder and its preflight logs.

Automated checks include input-backend selection, unchanged host bindings, legacy input regressions, launcher child environment and native binding UI, and TrueKeys controls/runtime units. TrueKeys' Wayland display-probe unit needs its Linux host API; it fails on an uninitialized Windows test host and is excluded from the Windows run. Actual gameplay remains unverified until a person tests the build.

## Shareable release

Run scripts/build-release.ps1 -SkipInstaller from the source checkout. Python with Pillow 11.3.0 is required for the open icon assets; use -Python <python.exe> if needed. The script also accepts npx when pnpm is not installed. The resulting dist/vodka-win64.zip includes the engine, launcher, shader pack, TrueKeys icons, default configuration, credits, and sources/vodka-source.zip with corresponding tracked source. dist/SHA256SUMS.txt contains its checksum. It contains no personal saves, launcher configuration, TV profiles, or game files.

Friends extract the entire ZIP into a new runtime folder, select their own game folder in the launcher and choose the input backend before launching. TrueKeys defaults are supplied as truekeys/truekeys-defaults.ini; the runtime creates a missing truekeys.ini from its embedded defaults and never overwrites an existing controls file. Do not distribute the isolated test runtime: it contains copied saves.

## Source-build shader integrity

The full scripts/build-release.ps1 build pins the launcher to the compiled shader pack produced by the engine build, including metadata and the guarded NVIDIA variant. Packaging refuses a launcher whose embedded fingerprint does not match the pack, even with -SkipBuild. Missing or modified bundled shaders still fail the integrity check.

A standalone launcher build keeps the official release fingerprint by default. To rebuild only the launcher for an existing source-built pack, explicitly set the build-only VODKA_BUNDLED_SHADER_DIR to the absolute path of that pack before cargo build. Cargo tracks every expected member and refuses an incomplete pack; it does not learn a new fingerprint from installed files at runtime. Use the generated target/shader-replace directory, not a damaged installation, as the build input.