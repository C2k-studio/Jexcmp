# Work order (owner, 2026-12-20): C -> A -> B -> E -> D -> rest of the roadmaps

Rule: one block at a time: build, test (simucli 1 + phone 1), document, release on "ปล่อย"; new orders in the middle go to docs/plan-parts.md first. Speed must not get worse.

## C. Language (first)
C1. 134.2 rest: `section("name")` for FUNCTIONS (assembler writes several parts), `after` and `align` in the layout file.
C2. Line table + debug (design 53): `-xlines`, `prof --lines`, the `debug` tool (break FILE:LINE, step, bt), then embedded section / DWARF.
C3. Language features waiting for the owner's decision (Jex_Roadmap_Revised, item 2): async/await (thread / library coroutine / language), macro and compile-time eval (`const` functions), inline asm as text, borrow/lifetime (keep ownership + checker or simple borrow). Options with pros/cons go to docs/open-questions.md; no syntax is locked without the owner.
C4. `volatile` pointer type and "device as data" (134.1 left open), vector table as data (134.3 option B).
C5. Language server (LSP), formatter/linter upkeep.

## A. x86-64 real, Windows, Linux
A1. `tools/x64_gap.sh`: measure the programs of test/ not in test/x64_list.txt (353 of 761 pass today) -> add the ones that work -> fix the NOBUILD groups, biggest first.
A2. Windows: the same measure on simucli (win layer); win_list has 7 entries; grow it; real Windows by the owner's test.
A3. Linux x86-64: native ELF checks, dynamic/FFI `#import <native>`.
A4. Then the platforms in order: WASM, RISC-V, macOS, Thumb-2 (Cortex-M); Xtensa later. ARM32 speed (4-20x slower, plan).
Acceptance: the same suite as ARM64 passes on simucli for x64 and win64.

## B. Speed
B1. Reproducible benchmark set (machine, compiler, flags written); the clang baseline is broken on the phone (libffi): fix it or take a baseline from another machine.
B2. Gaps: mandel 1.57, vec3 1.39, matmul 1.39, fib 1.17 -> 1.0x C; then ARM32; then x86-64.
B3. Binary size, start time, compile time (baseline, then reduce). Table before/after, win/tie/lose, no claim without a measurement.
B4. simucli: decode cache and speed (always upgrade simucli).

## E. Tools and apps
E1. simucli_wingui cannot be clicked: virtual display + mouse into the virtual USER32 (design 56 steps 2-6); needs the app the owner tried.
E2. cmsh bug (typing `l` goes to a new line; `ls` + Tab shows a warning): needs the text/screenshot; try 0.3.5.
E3. `<cnfcore>` option B: extract what cnf and the tools share.
E4. Later: ISO boot in simucli (a PC machine: BIOS/UEFI, disk, devices) -- owner said wait.
E5. Owner testing waits: cmf popup on a real phone, wingui on real Windows, authcli --shared SQL.

## D. Chemora OS (full kernel)
M2 timer + interrupt controller + uptime (needs `isr`, done; vector table needs C1) -> M3 MMU, EL0, syscall `svc` -> M4 ELF loader + CBF (4 owner answers open) -> M5 processes/scheduler -> M6 file system (ramfs, virtio-blk, drives h: s: r:) -> M7 terminal/pipes/signals -> M8 -> M9 cnf/.cpk + network -> M10 screen/SMP/real board. Files: kernel.cpm, library .cll.

## Rest of the roadmaps (Jex_Roadmap_Revised, Complete_Capabilities, fast.md, master plan)
R1. P1 stability: CI really run on GitHub (never run yet), cross-target test table per push.
R2. Libraries (P2): Protobuf, XML, TLS server, Ed25519/ECDSA, KDF (Argon2/scrypt), ECS, audio engine; via FFI not rewritten: SQLite, PostgreSQL, MySQL, Redis, FFmpeg, zstd/LZ4, MQTT, QUIC, ONNX, OPC UA.
R3. Robotics (P4): ROS via rosbridge (WebSocket + JSON) -> FFI rclc/micro-ROS -> own RTPS/CDR only if needed.
R4. Industrial (PLC/CNC/OPC UA/Modbus): communication layer only, each library page has "safety limits"; never safety-critical.
R5. Docs equal to source, no duplicate names std/libs, std stays ~40 files (json, csv, toml, hash, crypto stay in std).
R6. Release 1.5: speed = C (64/32/x86) + strong structure; GUI framework (designs 55/56); WebAssembly spike.
R7. ESP32 Jarvis, CaTar assistant, game tools: only when ordered.
