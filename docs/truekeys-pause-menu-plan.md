# TrueKeys pause-menu keyboard controls: feasibility and acceptance criteria

Target: the actual ESC > Settings > Control Scheme page shown by the user, rather than the host F10 panel or launcher. Work belongs in upstream-compatible TrueKeys code first; Vodka can import it afterward. Do not change the current installed build during screen research.

Observed mismatch: the screenshot shows a controller illustration with generic keycap substitutions (e.g. Run C and Shoot PageDown). The current native configuration instead binds LShift to SPRINT and Mouse1 to ATTACK. A picture replacement alone is insufficient: labels and edits must resolve semantic actions from the active TrueKeys configuration.

Proposed UI: a readable full keyboard including numpad and a mouse, with context tabs matching on-foot, aiming, melee, vehicles, aircraft and bicycle. Selecting an action highlights its key; selecting a key shows its actions in that context. Bind capture excludes the opening click, supports cancellation and mouse/wheel input, and checks conflicts in the applicable context. Apply, cancel, reset selected context and reset defaults must have explicit scope.

Configuration model: use truekeys.ini as the source of truth. Preserve comments, encoding, unknown sections, context inheritance, grouped functions and internal helper bindings such as Focus's F14 alias. Rebinding an action removes its old binding instead of silently duplicating it. Write atomically and retain a recoverable backup; detect an external edit before overwriting it. Do not alter unrelated game settings or saves.

Important safety finding: upstream CONTRIBUTING.md currently warns that editing [native] lines while playing can crash the game. Ordinary live reload must not be advertised as safe native remapping. Queue native changes for restart, or separately prove a safe native rebind lifecycle that handles held keys, pending remaps and UI focus transitions before offering live Apply.

Existing code: controls/src/menu.rs already recognizes the Settings controller/list and handles mouse arrows/sliders. controls/src/ui.rs draws an original meter through the game's own GFx scene/movie system. runtime/src/glyphs.rs resolves native action tokens to keycaps. These are building blocks, not proof that the Control Scheme diagram can already be replaced. Identify the exact page, widget ownership and callbacks before adding hooks.

Research input: press F11 while the requested screen is active; inspect truekeys-menu-tree-<n>.txt and truekeys-dump-<n>.txt from the runtime's private truekeys folder. Confirm page transitions and exact code bytes of any proposed new hook. No game files, extracted assets or decompiled code may be committed. Keyboard/mouse artwork must be original or suitably licensed.

Upstream overlap checked 2026-12-14: open PR #91 covers Esc back layers and cursors; #117 covers analog Hall-effect input. Neither title describes this editor, but #91 overlaps menu focus/capture behavior and must be reviewed before a PR. Keep the editor independent of Vodka-specific configuration and controller handling. Publish only after in-game verification of navigation, repeated tap/hold/rebind/cancel, persistence and supported resolutions. Native-only upstream feature; Vodka TV/controller sessions keep their existing backend.

No fork or PR has been published. No claim that the pause-menu keyboard editor is implemented yet.
## F11 evidence collected

The installed main runtime produced truekeys-dump-1..15.txt and truekeys-menu-tree-1..18.txt. Its run log explicitly reports the F11 dumps as written. The diagnostic has no on-screen panel or confirmation.

The collected Settings snapshots contain distinct layouts: a visible root value cluster (RVA 0x631ad00, seven direct child groups) in the first snapshots; later snapshots show that cluster hidden and a visible settings viewport (RVA 0x6311fe0) with dynamic lists of 12 or 17 rows. Both use the Settings controller (RVA 0x61b9f10). This gives candidate layout discrimination, but matching the cluster to the screenshot and identifying the diagram/action callbacks still need verification. The existing settings_inner path only recognizes the dynamic-list layout, so its arrow/slider handling is not itself a keyboard-page implementation. Keep the diagnostic files outside source; record only these original observations.