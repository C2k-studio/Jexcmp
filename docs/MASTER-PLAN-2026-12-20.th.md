# แผนหลักของ Jex / Jexcmp / Chemora OS (รวมโรดแมป 4 ฉบับ + แผน Chemora) — 2026-12-20

> รวมจาก: (1) `jexplan.md` (แนวทางและลำดับ P1–P4), (2) `jex-status-and-roadmap.md` (สถานะ ช่องว่าง Phase 0–6), (3) `performance-strategy.md` / `fast.md` (ความเร็ว Phase 0–6), (4) `Jex_Complete_Capabilities_Roadmap.md` (ขอบเขตความสามารถ) และ (5) แผน Chemora OS (M0–M10) บวกคำสั่งของเจ้าของวันนี้
> **ลำดับงานที่เจ้าของสั่ง (2026-12-20): 1 เสถียร → 2 เร็ว → 3 x86-64 จริง (Windows, Linux) แล้วจึง WASM, RISC-V, macOS/Thumb (Xtensa/ESP32 คลาสสิกทีหลัง)** ทุกขั้นต้องมี **เทสต์เล็ก 1 อันบน simucli และ 1 อันบนโทรศัพท์** และอัปเกรด simucli ทั้งความเร็วและความสามารถเสมอ
> สถานะ: ✅ เสร็จและทดสอบ · 🟡 ทำบางส่วน · ⬜ ยังไม่เริ่ม · ⏸ รอเจ้าของตัดสิน · "ไม่วัดวันนี้" = ตัวเลขเก่าที่ยังไม่ได้วัดซ้ำ

## 0. สรุปหน้าเดียว
| แกน | ถึงไหน | ขั้นถัดไป |
|---|---|---|
| A เสถียรภาพและเครื่องมือหา บั๊ก | ✅ ไลบรารีเรียบ ไม่ซ้ำ, CI รันบน GitHub, `jex test` · ⬜ debug info ระดับบรรทัด, ตัว `debug` | ตารางบรรทัด (design 53) เมื่อสั่ง |
| B ความเร็ว | ⬜ Phase 0 ยังไม่ทำ (benchmark ซ้ำได้ + C baseline) · ตัวเลขเก่า: mandel 1.57, vec3 1.39, matmul 1.39, fib 1.17 เท่าของ C (ไม่วัดวันนี้) | Phase 0 ติด clang ในเครื่องใช้ไม่ได้ (ขาด libffi) |
| C แพลตฟอร์ม | ARM64 ✅ · ARM32 🟡 (คอมไพล์ตัวเองได้ แต่ช้ากว่า C 4–20 เท่า) · x86-64 🟡 · Windows 🟡 · WASM ⬜ · RISC-V ⬜ · macOS ⬜ · Thumb ⬜ | x86-64/Windows ให้จบก่อน ใช้ simucli วัด |
| D ตัวภาษา | ตัดสินแล้วยังไม่สร้าง: `Mem::read/write`, `section/align`+`-layout`, `isr` · ⬜ async/macro (เจ้าของยังไม่ตัดสิน) | สร้างทีละอัน แต่ละอันมีเทสต์ simucli + โทรศัพท์ |
| E Toolchain / DX | ✅ `jex` (search install update list info new publish test), `cnf`, `makej`, trace, prof · ⬜ LSP, ตัว debug · ⏸ `<cnfcore>` | รอเจ้าของเลือกทาง |
| F ระบบนิเวศไลบรารี | มี: json toml csv ไฟล์ เวลา net TLS1.3 client crypto png qr deflate thread simd เกม AI · ⬜ Protobuf XML TLS-server Ed25519 Argon2 ECS เสียง rosbridge | ตามเกณฑ์ไลบรารี หลังแกน A–C |
| G Chemora OS | ✅ M0 (เคอร์เนล + ksh รันบน simucli) · M1–M10 ⬜ · ตัดสินแล้ว: `.cll` ไลบรารี, `kernel.cpm`, รูปแบบไฟล์ของเราเอง CBF ไม่ห่อ ELF | M1 ตัวจัดสรรหน้า |
| H เครื่องมือและแอป | simucli 0.6.13 · `simucli_wingui.exe` · authcli · cmf · afsic | ตามคำสั่ง |

## 1. แกน A — เสถียรภาพ (Phase 0–2 ของ status, P1 ของ jexplan)
| งาน | สถานะ | เกณฑ์สำเร็จ | หมายเหตุ |
|---|---|---|---|
| ตรวจฐาน (source, คำสั่ง, ซ้ำ, import path, เอกสารอ้าง path เก่า) | ✅ ตัวตรวจ `check_dups.py`, `check_consistency.py`, `docs_gate.sh` | ไม่มีชื่อ/ไฟล์ซ้ำ ตัวตรวจอยู่ใน CI | ฐาน `jex/cnf` ยังมีสำเนาที่ต่างกัน 26 ฟังก์ชัน (baseline) |
| ชุดทดสอบคอมไพเลอร์ | ✅ ราว 1,020 ข้อผ่านทั้งหมด (suite ล่าสุด 1020/1021 แล้วแก้ตัวสุดท้าย) | ผ่านทุกครั้งก่อนปล่อย | |
| CI บน GitHub | ✅ `test-tools.yml` รันสีเขียวแล้ว | ทุก push รันเทสต์ | ตารางผลต่อ target ยังไม่มี |
| ทดสอบข้าม target (phone + simucli ARM64 + x86-64 + Windows) | ✅ `tools/smoke3.sh`, `jex test` | ผลทุก target ตรงกับโทรศัพท์ | โปรแกรมใหญ่ยังไม่ผ่านบน simucli ทั้งหมด (ดูแกน C) |
| Debug info ระดับบรรทัด + ตัว `debug` | ⬜ (design 53 เขียนแล้ว) | หยุดที่ไฟล์:บรรทัด ดูตัวแปรได้ | รอคำสั่ง "ทำตารางบรรทัด" |
| Diagnostics / stack trace | 🟡 มีข้อความ error `file:line:col`; `trace` `prof` ทำแล้ว | trace มี source mapping | |
| LSP, formatter integration, build cache, lockfile | 🟡 `format` `lint` มี · ⬜ LSP, lockfile | Phase 2 ของ status | |
| บั๊กที่รู้ค้างอยู่ | **โปรแกรม win64 ที่มีอาร์เรย์ใหญ่ (≈4.8 KB) เป็นตัวแปรโลคัลใน `main` พังบน simucli** (อาร์เรย์เดียวกันแบบโกลบอลปกติ) — อาจเป็น stack probe ของคอมไพเลอร์ จึงอาจกระทบ Windows จริง | หาสาเหตุและเขียนเทสต์ | ยังไม่ได้สืบ |

## 2. แกน B — ความเร็ว (performance-strategy Phase 0–6, เป้า 1.0 เท่าของ C)
กฎ: ไม่อ้างความเร็วที่ไม่มีผลวัดซ้ำได้ ไม่อ้างว่า "เร็วกว่า C"
| Phase | เนื้อหา | สถานะ |
|---|---|---|
| 0 รากฐานการวัด | ชุด benchmark ซ้ำได้ (ระบุเครื่อง คอมไพเลอร์ flags), C baseline (gcc/clang), ทะเบียนช่องว่าง (Gap Registry), ตรวจความถูกต้อง | ⬜ **เริ่มไม่ได้ครบ:** clang ในเครื่องนี้ใช้ไม่ได้ (libffi) ต้องแก้ก่อนหรือใช้เครื่องอื่น |
| 1 คุณภาพคอมไพเลอร์แกนกลาง | IR/CFG, constant folding/propagation, DCE/CSE, inlining cost model, loop opts, optimization remarks | 🟡 มีหลายตัวแล้ว (ผ่านงานก่อนหน้า) แต่ไม่มีรายงานก่อน/หลังต่อ pass |
| 2 หน่วยความจำและรันไทม์ | allocation hotspots, escape analysis, copy elision, ลด startup | 🟡 startup เร็วขึ้นแล้ว (fast.md) ตัวเลขไม่วัดวันนี้ |
| 3 CPU backend + SIMD | instruction selection, regalloc, NEON, x86 SIMD, auto-vectorization | 🟡 NEON และ SIMD S1–S4 ทำแล้ว; vectoriser ยังพลาดอาร์เรย์บนฮีป |
| 4 whole-program | LTO, PGO, hot/cold layout, dead stripping | ⬜ |
| 5 concurrency | thread pool, work stealing, false-sharing diagnostics | ⬜ |
| 6 ต่อเนื่อง | benchmark ใน CI, ตรวจ regression อัตโนมัติ | ⬜ |
ตัวเลขช่องว่างล่าสุด (ARM64 มือถือ เทียบ clang ต้นธันวาคม ไม่วัดวันนี้): mandel 1.57, vec3 1.39, matmul 1.39, fib 1.17; ARM32 ช้ากว่า C 4–20 เท่า (แผนเขียนใหม่ stage 1–6 ในแผนล็อก round 1 ข้อ 7)
**simucli (เร็วเสมอ):** ปัจจุบัน ~14 ล้านคำสั่ง/วินาที; แผน decode cache + table dispatch (2–4 เท่า) ⬜

## 3. แกน C — แพลตฟอร์ม (status Phase 3, jexplan P3)
| เป้าหมาย | สถานะที่วัด | งานค้าง |
|---|---|---|
| Linux ARM64 | ✅ หลัก | |
| Linux ARM32 | 🟡 ตัวเองคอมไพล์ตัวเองได้ ช้ากว่า C 4–20 เท่า | เขียน back end ใหม่ (แผนล็อก) |
| Linux x86-64 | 🟡 โปรแกรมทดสอบ 321/353 รันบน simucli (ก่อนเพิ่ม thread/pipe ไม่วัดซ้ำ) | 32 โปรแกรมยังล้ม · SSE ที่ขาด · เทียบกับ qemu |
| Windows x86-64 | 🟡 311/353 บน simucli ผ่าน Windows layer (siwin) · ไม่เคยรันบน Windows จริง | `CreateProcessW`, socket · 41 โปรแกรม · วัดซ้ำหลังเพิ่ม thread · หา Windows จริงมาลอง |
| WASM | ⬜ design 52 | spike เล็ก |
| RISC-V (ESP32-C3/C6 คือ RV32) | ⬜ | หลัง x86-64/Windows |
| macOS, Thumb/Cortex-M | ⬜ | หลังฐานเสถียร |
| Xtensa (ESP32/S2/S3) | ⬜ ทีหลังสุด | |
ABI/calling convention ต่อ target, runtime/std ต่อ target, CI ข้าม target: ⬜ (ตารางผลต่อ target ในแกน A)

## 4. แกน D — ตัวภาษา
| รายการ | สถานะ |
|---|---|
| `Mem::read/write` (134.1) · `section/align`+`-layout` (134.2) · `isr` (134.3) | ตัดสินแล้ว (เจ้าของ 2026-12-20) · บทเรียน 23 เขียนแล้ว · **ยังไม่สร้าง** |
| ตารางบรรทัด (design 53) | ⬜ รอคำสั่ง |
| คำใหม่/ความสามารถที่เอกสารเดิมเขียนแต่ Jex ยังไม่มี: async/await, macro/compile-time eval, borrow checker/lifetime, inline asm แบบข้อความ | ⏸ ตัวเลือกอยู่ใน `Jex_Roadmap_Revised.md` ข้อ 2 รอเจ้าของตัดสิน (ผมไม่ล็อกเอง) |
| volatile / linker section / interrupt ชั้นระบบ (status Phase 5) | 🟡 `naked`, `asm {}`, `@ ที่อยู่` มี; ส่วนที่เหลือคือ 134.x ข้างบน |
| front end เขียนใหม่ (text path → AST) | ⬜ หลังเป้าความเร็ว |

## 5. แกน E/F — Toolchain และระบบนิเวศ
Toolchain: ✅ `jexcmp`, assembler, `jex`, `cnf`, `makej`, `format`, `lint`, `config`, `trace`, `prof`, `task`, `authcli`, simucli · ⬜ LSP · ⬜ ตัว debugger · ⏸ รวม `<cnfcore>` (core/pkg/manage ของ jex กับ cnf ผูกกับ fetchmany/status/scanup/build + cgate/busy/animsfx ต้องเลือก: เอาทั้งสายเข้าไลบรารี หรือแยกเฉพาะส่วนร่วม)
ไลบรารี (status หัวข้อ 5, capabilities หัวข้อ 5):
* เขียนเอง/มีแล้ว: json toml csv ไฟล์ เวลา net TLS 1.3 client crypto พื้นฐาน deflate png jpeg wav qr thread simd canvas/opengl3/vulkan sprite tilemap phys2d xtorch llama gguf
* แผน (หลังแกน A–C): Protobuf, XML, TLS server, Ed25519/ECDSA, KDF (Argon2/scrypt) — ใช้อัลกอริทึมมาตรฐาน ไม่ออกแบบเอง, ECS, เสียง, rosbridge client (ROS)
* ผ่าน FFI ไม่เขียนเอง: SQLite, PostgreSQL, MySQL, Redis, FFmpeg, zstd/LZ4, MQTT, QUIC, ONNX, OPC UA
* ไม่อยู่ในแผน: WebP/Opus/FLAC เขียนเอง, SQL engine เอง, PLC/CNC driver เอง · เครื่องจักรอุตสาหกรรม: ไม่ทำและไม่รับรองส่วน safety-critical (ทุกไลบรารีกลุ่มนี้ต้องมีหน้าข้อจำกัดด้านความปลอดภัย)

## 6. แกน G — Chemora OS (โรดแมปเต็มใน `examples/chemora/ROADMAP.th.md`)
ตัดสินแล้ว: `.cpm` โปรแกรม · `.cll` ไลบรารี · `.csc` ไดรเวอร์ · `.cpk` แพ็กเกจ · `.capi` ข้อมูลแพ็กเกจ · `.cm` สคริปต์ cmsh · เคอร์เนล = `kernel.cpm` ที่ `s:/kernel/` · **รูปแบบไฟล์ของเราเอง (CBF, magic `CHMR`) ไม่ห่อ ELF แบบ PE** (เจ้าของ 2026-12-20)
ผลของข้อสุดท้าย: **M4 (ตัวโหลดโปรแกรม) ต้องเปลี่ยน** — เดิมโหลด ELF ของ Linux ให้ cmsh รันโดยไม่แก้ ตอนนี้ต้องมี (ก) สเปกไบนารี CBF (ข) ตัวเขียน CBF ในคอมไพเลอร์ (`-format cbf`) ทุก target (ค) ตัวโหลดในเคอร์เนล ก่อน cmsh จะรันได้ บางส่วนใช้ ELF ชั่วคราวระหว่างเขียน
| ขั้น | งาน | สถานะ |
|---|---|---|
| M0 | เมล็ด: บูต + serial + ksh · เทสต์ 2 ทาง | ✅ |
| M0.5 (ใหม่) | **สเปก CBF เวอร์ชัน 1** (header, section table, type program/library/driver/kernel, arch, ABI, entry, relocation, symbol, dependency, signature ด้วยอัลกอริทึมมาตรฐาน) + ตัวอ่านเขียนต้นแบบ + เทสต์ | ⬜ รอเจ้าของตอบ 5 ข้อใน open-questions |
| M1 | ตัวจัดสรรหน้า + heap ที่นับได้ | ⬜ |
| M2 | ตัวตั้งเวลา, GIC, `isr` | ⬜ ต้องมี `isr`/`section` (ข้อ 134.x) |
| M3 | MMU, EL0, syscall ผ่าน `svc` | ⬜ ต้องตรวจว่า simucli จำลอง MMU/EL0 พอ |
| M4 | ตัวโหลดโปรแกรม (CBF) + syscall ขั้นต่ำ | ⬜ |
| M5 | โปรเซสจริง clone/execve/wait4 + scheduler | ⬜ |
| M6 | ระบบไฟล์ + ไดรฟ์ตาม design 44 | ⬜ |
| M7 | เทอร์มินัล line discipline, pipe, สัญญาณ | ⬜ |
| M8 | **`cmsh` เป็นเชลล์ของ Chemora** | ⬜ |
| M9 | `cnf` + `.cpk` + เครือข่าย | ⬜ |
| M10 | หน้าจอ (device `0x0B000000` ของ virt มีแล้วใน simucli ยังไม่เคยลองวาด; `fnos screen` ยังไม่สร้าง) + GUI framework (design 55) + SMP + บอร์ดจริง | ⬜ |
ไลบรารีเคอร์เนล `kuart/kirq/kmem/kproc` ที่ BARE.md พูดถึง **ไม่มีอยู่จริงในเครื่อง** (งานของเพื่อนที่หยุด 2026-12-13) ต้องเขียนเอง

## 7. แกน H — เครื่องมือและแอป (ตามคำสั่ง ไม่ทำเอง)
simucli 0.6.13: cache build, `/recent` `/fload` `/save` `distro NAME`, Ctrl-C หยุด, หน้าต่างโปรแกรม Windows ใน popup cmf (ข้อความ + รูป) · `simucli_wingui.exe` · ที่ค้าง: CreateProcessW, socket, decode cache (ความเร็ว), ตัวเลขชุดทดสอบ Windows/Linux วัดซ้ำ · `simu-wingui` รุ่นใหม่ (design 56) ⬜ · Jex GUI Framework (design 55) ⬜ · cmf/afsic รอเจ้าของลองบนมือถือ · authcli `--shared` รอเจ้าของรัน SQL ใน Supabase

## 8. สิ่งที่รอเจ้าของตัดสิน (รวม)
1. CBF: ตอบ 5 ข้อ (ผู้เขียนเป็น `jexcmp` หรือเครื่องมือแยก, section ใดในรุ่น 1, อัลกอริทึมลายเซ็น, Type แทนนามสกุลหรือไม่, ความสัมพันธ์กับ `.csc/.cll`)
2. `<cnfcore>`: ทั้งสาย หรือเฉพาะส่วนร่วม
3. ตัวเลือกภาษาที่เอกสารเดิมเขียน (async, macro, borrow, inline asm)
4. clang ในเครื่องนี้: ซ่อม libffi หรือใช้เครื่องอื่นวัด C baseline
5. ต้องการสั่ง "ทำตารางบรรทัด", WASM spike, simu-wingui รุ่นใหม่ เมื่อไหร่
6. ยังเหลือค้างเรื่องนามสกุล: `.zip` หรือ `.zpi`, `.chim` หมายถึงอะไร, `.thme`, `.cvul`/`.cgps` เลิกไหม (design 44 §4.1)

## 9. ลำดับทำงานที่ผมเสนอต่อจากนี้ (เรียงตามคำสั่ง ไม่ข้ามขั้น)
1. สืบบั๊ก stack frame ใหญ่ของ win64 (เสถียร, กระทบ Windows)
2. วัด Windows/Linux บน simucli ซ้ำหลังเพิ่ม thread/pipe แล้วไล่โปรแกรมที่ล้มทีละกลุ่ม (x86-64/Windows ให้จบ)
3. ความเร็ว Phase 0: เริ่มส่วนไม่ต้องใช้ clang ก่อน (ชุด benchmark ซ้ำได้ + ทะเบียนช่องว่าง + วิธีรัน) และ decode cache ของ simucli
4. ภาษา 134.x ทีละอัน (`Mem::` → `section` → `isr`) แต่ละอันเทสต์ simucli + โทรศัพท์
5. Chemora: สเปก CBF (รอคำตอบ) → M1
6. ตารางบรรทัด/debugger เมื่อสั่ง
กติกาทุกขั้น: ตรวจก่อนแก้ → เทสต์ simucli 1 + โทรศัพท์ 1 → เอกสารตรงซอร์ส → รายงานสั้น → ปล่อยเมื่อเจ้าของสั่ง
