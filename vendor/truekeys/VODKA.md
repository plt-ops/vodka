# Embedded TrueKeys

Vendored from FiveNine/truekeys, commit ac22e39841aaa91f35fc12a8f1fe5dbaf65bc153 (v0.4.4). GPL-3.0-only; see LICENSE and THIRD-PARTY.md.

Local changes: build runtime as an rlib with the host allocator, omit freestanding CRT symbols, pass the original game import directory and a private config/log directory at startup, and recognize Vodka's selected backend without rewriting bindings.ini. Embedded startup also reports missing icon hooks as a launch error.

TrueKeys is active only in sessions explicitly selecting it. Controller sessions never start its runtime or replace action mappings. No controller behavior is added to TrueKeys.

Optional embedded-host timing observers record input/menu/log-flush wall times only when the host explicitly requests capture; control mappings and defaults are unchanged.
