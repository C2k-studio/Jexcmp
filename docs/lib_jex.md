# Jex Library Ecosystem

## เป้าหมาย

สร้าง Library Ecosystem ที่ครอบคลุมการพัฒนาโปรแกรมตั้งแต่ CLI, Desktop, Web, Game, AI, Mobile ไปจนถึง System Programming และ Embedded

หลักการ:
- Native performance และ Zero-cost Abstraction เท่าที่ทำได้
- Safe by Default, Raw When Needed
- รองรับทั้ง High-level API และ Low-level Control
- แยก Core, Library และ Framework
- Cross-platform ผ่าน API กลางและ Native Backend
- ไม่สร้างซ้ำของเดิม และไม่ประกาศความสามารถที่ยังไม่ได้ทดสอบ

## 1. Core & Standard

- `string`, `stringview`, `stringbuilder`, `utf8`, `format`, `regex`
- `array`, `vector`, `list`, `deque`, `stack`, `queue`
- `hashmap`, `hashset`, `btree`, `heap`, `bitset`, `bitmap`
- `optional`, `result`, `variant`, `tuple`
- `arena`, `pool`, `ringbuffer`, `allocator`

เน้น Generic, Ownership, Move, ลด Allocation และรองรับการควบคุม Memory

## 2. System Programming

- `os`, `syscall`, `process`, `thread`, `mutex`, `atomic`, `sync`
- `memory`, `mmap`, `allocator`, `sharedmem`, `ipc`, `pipe`, `signal`
- `filesystem`, `watcher`, `terminal`, `console`, `env`
- `sysinfo`, `cpuinfo`, `cpuaffinity`, `power`, `service`, `daemon`

ความสามารถขั้นลึก: Virtual Memory, NUMA, Huge Pages, Memory Protection, MMIO, Dynamic Library Loading และ Device Interface

## 3. Networking

- `net`, `socket`, `tcp`, `udp`, `ip`, `dns`, `icmp`, `arp`, `dhcp`
- `http`, `https`, `httpserver`, `websocket`, `tls`, `ssh`, `quic`
- `proxy`, `router`, `firewall`, `packet`, `netmonitor`, `networkscan`
- `wifi`, `bluetooth`, `ble`, `ethernet`, `mqtt`, `mdns`

ควรรองรับ Async I/O, Connection Pool, HTTP/2, HTTP/3, Service Discovery และ Network Monitoring

## 4. Web Development

- `router`, `middleware`, `controller`, `session`, `cookie`
- `auth`, `oauth`, `jwt`, `cors`, `validator`, `ratelimit`
- `template`, `html`, `css`, `xml`, `dom`, `form`, `upload`
- `webhook`, `openapi`, `graphql`

Framework เป้าหมาย: `Jex.web` สำหรับ REST API, WebSocket, Middleware, Authentication และ Database Integration

## 5. Database & Storage

- `sqlite`, `postgres`, `mysql`, `mongodb`, `redis`
- `orm`, `querybuilder`, `migration`, `transaction`, `connectionpool`
- `kvstore`, `cache`, `diskcache`, `memorydb`, `timeseries`
- `vectorstore`, `searchindex`, `blobstore`, `objectstore`, `backup`

ควรรองรับ Prepared Statements, Transactions, Async Query, Migration และ Streaming

## 6. Data Format & Serialization

- `json`, `toml`, `csv`, `yaml`, `xml`, `ini`
- `protobuf`, `msgpack`, `cbor`, `bson`, `avro`
- `flatbuffers`, `capnproto`, `parquet`, `arrow`
- `binary`, `base64`, `hex`, `mime`, `urlencode`, `jsonschema`

ตรวจสอบและต่อยอดของเดิมใน `std/` ก่อนสร้าง Library ซ้ำ

## 7. Cryptography & Security

- `crypto`, `hash`, `sha2`, `sha3`, `blake3`, `hmac`
- `aes`, `chacha20`, `poly1305`, `ed25519`, `rsa`, `x25519`
- `argon2`, `bcrypt`, `scrypt`, `randomsecure`
- `certificate`, `x509`, `keyring`, `keystore`, `securememory`, `sandbox`

ต้องมี Known Test Vectors, Secure Defaults, Constant-time Operations และการตรวจสอบความถูกต้อง หลีกเลี่ยงการคิดค้นอัลกอริทึมเข้ารหัสเองโดยไม่มีผู้เชี่ยวชาญตรวจสอบ

## 8. Graphics & GUI

- `window`, `input`, `touch`, `display`, `clipboard`, `dragdrop`
- `canvas2d`, `canvas3d`, `draw2d`, `draw3d`
- `gpu`, `opengl3`, `vulkan`, `shader`, `texture`
- `font`, `textlayout`, `image`, `sprite`, `spritebatch`
- `ui`, `widget`, `layout`, `theme`, `animation`, `dialog`, `menu`, `accessibility`

Framework เป้าหมาย: `Jex.gui` รวม Native Window, Event, Input, Layout, Widget, Theme และ Rendering

## 9. Game Development

- `game`, `ecs`, `scene`, `entity`, `physics2d`, `physics3d`
- `collision`, `rigidbody`, `navmesh`, `astar`, `pathplanning`
- `tilemap`, `terrain`, `camera`, `animation`, `skeletal`, `particle`
- `audio`, `input`, `controller`, `netgame`, `replay`, `savegame`, `asset`

Framework เป้าหมาย: `Jex.game` เริ่มจาก 2D แล้วขยายไป 3D

## 10. Audio & Media

- `audio`, `audiodevice`, `audiostream`, `mixer`, `sound`, `microphone`
- `wav`, `mp3`, `flac`, `ogg`, `opus`, `vorbis`
- `video`, `h264`, `h265`, `av1`, `ffmpeg`
- `camera`, `image`, `png`, `jpeg`, `webp`, `gif`, `heif`, `exif`
- `thumbnail`, `mediainfo`, `streaming`

แยก Decoder, Encoder, Capture และ Playback ออกจากกัน และรองรับ Streaming

## 11. AI & Machine Learning

- `tensor`, `autograd`, `nn`, `optim`, `dataset`, `dataloader`
- `tokenizer`, `embedding`, `transformer`, `attention`, `quantization`
- `onnx`, `openvino`, `inference`, `llm`, `rag`, `vectorindex`
- `vision`, `ocr`, `speech`, `stt`, `tts`, `gpucompute`, `npurun`

ต่อยอดจากของเดิม เช่น `llama`, `gguf`, `mlp`, `xtorch`, `xtorchgpu`, `npu` และ `retrieve`

## 12. Mathematics & Scientific Computing

- `math`, `complex`, `matrix`, `vector`, `quaternion`, `geometry`
- `linear`, `linalg`, `fft`, `signal`, `statistics`, `probability`
- `random`, `optimization`, `interpolation`, `numerical`, `ode`
- `symbolic`, `autodiff`, `simd`, `blas`, `lapack`

## 13. Embedded & Hardware

- `gpio`, `i2c`, `spi`, `uart`, `serial`, `pwm`, `adc`, `dac`
- `can`, `usb`, `hid`, `i2s`, `sdio`, `pcie`, `smbus`
- `watchdog`, `rtc`, `sensor`, `motor`, `display`, `touchscreen`
- `flash`, `boot`, `hal`

ความสามารถขั้นลึก: Bare-metal, MMIO, Interrupt, DMA, Timer และ Driver Interface รองรับ ARM และ RISC-V ตามความพร้อม

## 14. Robotics & Automation

- `robot`, `kinematics`, `dynamics`, `motion`, `trajectory`
- `localization`, `mapping`, `slam`, `pathplanning`
- `control`, `pid`, `sensorfusion`, `imu`, `lidar`, `gps`
- `vision`, `ros2`, `actuator`, `servo`, `stepper`
- `automation`, `modbus`, `opcua`

## 15. Developer Tools

- `test`, `mock`, `benchmark`, `profiler`, `trace`, `logger`
- `assert`, `coverage`, `fuzz`, `debug`, `dwarf`, `symbol`
- `disasm`, `asm`, `elf`, `pe`, `lsp`, `formatter`, `lint`
- `docgen`, `build`, `watchbuild`, `dependency`

เครื่องมือสำคัญ: Jex Formatter, LSP, Debugger, Profiler, Static Analyzer, Documentation Generator และ Package Manager

## 16. File & Compression

- `file`, `filesystem`, `path`, `glob`, `archive`
- `zip`, `tar`, `gzip`, `zlib`, `deflate`, `zstd`, `lz4`, `lzma`, `brotli`, `xz`
- `checksum`, `digest`, `mmap`, `filewatch`, `tempfile`

ควรรองรับ Streaming และไฟล์ขนาดใหญ่โดยไม่โหลดทั้งหมดเข้า RAM

## 17. Mobile

- `mobile`, `android`, `ios`, `app`, `permission`
- `notification`, `camera`, `microphone`, `location`
- `bluetooth`, `wifi`, `vibration`, `sensor`, `battery`
- `orientation`, `share`, `storage`, `biometric`, `deeplink`, `mobileui`

เป้าหมายคือ Native Mobile Application โดยเริ่มจากแพลตฟอร์มที่มี Toolchain และ API พร้อมใช้งาน

## 18. Cloud & Distributed Systems

- `grpc`, `rpc`, `protobuf`, `cloud`, `s3`, `storagecloud`
- `queue`, `kafka`, `nats`, `amqp`, `consul`, `etcd`
- `cluster`, `distributed`, `worker`, `scheduler`
- `healthcheck`, `metrics`, `telemetry`, `tracing`

## 19. Application Utilities

- `args`, `cli`, `prompt`, `progress`, `table`, `ansi`, `color`
- `uuid`, `datetime`, `timezone`, `timer`, `rng`, `semver`
- `config`, `dotenv`, `i18n`, `locale`, `clipboard`, `notification`
- `email`, `smtp`, `markdown`, `pdf`, `document`, `qr`, `barcode`, `search`

## 20. Specialized Domains

- Engineering: `cad`, `mesh`, `stl`, `gcode`, `fea`, `fluid`, `thermo`, `circuit`, `spice`
- GIS: `geo`, `geodesy`, `geohash`, `geojson`, `shapefile`, `projection`, `raster`, `tile`
- Blockchain: `blockchain`, `wallet`, `keccak`, `merkle`, `transaction`, `web3`
- Finance: `decimal`, `money`, `currency`, `marketdata`, `exchange`, `portfolio`, `risk`, `accounting`
- Bioinformatics: `bio`, `fasta`, `fastq`, `genomics`, `sequence`, `protein`, `chemistry`, `molecule`
- IoT: `iot`, `matter`, `zigbee`, `zwave`, `coap`, `mqtt`, `homeauto`, `device`

## Frameworks

สร้าง Framework จาก Library ที่มีอยู่ ไม่คัดลอกโค้ดซ้ำ:

- `Jex.gui` — Desktop GUI
- `Jex.game` — Game Development
- `Jex.web` — Web Backend
- `Jex.mobile` — Mobile Application
- `Jex.ai` — AI Application
- `Jex.data` — Data Engineering
- `Jex.system` — System Programming
- `Jex.net` — Network Application
- `Jex.media` — Audio / Video / Image
- `Jex.robot` — Robotics
- `Jex.embedded` — Embedded Systems
- `Jex.cloud` — Cloud Services
- `Jex.science` — Scientific Computing

## โครงสร้าง Ecosystem

```text
Jex Ecosystem/
├── std/          # Core ที่จำเป็นและเสถียร
├── libs/         # Library แยกตามความสามารถ
└── frameworks/   # รวม Library เป็นระบบใช้งานระดับสูง
```

`std` ควรเล็กและเสถียร ส่วน Library อื่นติดตั้งตามต้องการผ่าน Package Manager เดิมของ Jex

## มาตรฐาน Library ที่ต้องบังคับใช้

ทุก Library ต้องกำหนดและมีเอกสารครบ:

1. API และ Naming Convention
2. Memory Ownership และ Error Handling
3. Sync / Async API ตามความเหมาะสม
4. Platform Support ที่ทดสอบจริง
5. Build และ Dependency
6. Unit, Integration และ Fuzz Tests ตามความเสี่ยง
7. Benchmark เมื่อเกี่ยวข้องกับประสิทธิภาพ
8. README, Quick Start, API Reference และ Examples
9. Version Compatibility และ Changelog
10. Security และ Permission เมื่อเกี่ยวข้อง

สถานะการรองรับต้องระบุชัดเจน: `Experimental`, `Beta` หรือ `Stable`

## ลำดับพัฒนา

**Phase 1 — พื้นฐาน**
- Core, System, File, Networking, Test และ Developer Tools
- กำหนดมาตรฐาน API, Memory, Error และเอกสาร

**Phase 2 — แอปพลิเคชัน**
- Database, Security, GUI, Audio และ Media

**Phase 3 — Ecosystem**
- Game, AI, Mobile และ Cloud

**Phase 4 — เฉพาะทาง**
- Embedded, Robotics, Scientific, GIS, Engineering และ IoT

## กฎการพัฒนา

- ตรวจสอบ Library และ API ที่มีอยู่ก่อนสร้างใหม่
- ห้ามเปลี่ยนชื่อหรือย้ายของเดิมจนทำให้โปรแกรมเก่าพังโดยไม่มีแผน Compatibility
- ห้ามสร้าง Library เปล่าหรือประกาศ API ที่ยังไม่มี implementation
- เริ่มจากขอบเขตเล็ก ทดสอบจริง แล้วค่อยเพิ่มความสามารถ
- ใช้ Native API เมื่อจำเป็น และแยก Backend ตามแพลตฟอร์ม
- ให้ความสำคัญกับ Correctness, Documentation และ Compatibility ก่อนจำนวน Library
- ไม่บังคับ Abstraction ที่ขัดขวาง Low-level Control

---

# Appendix: what Jex has TODAY for every name above (read from the sources, 2026-12-21)

A name is **have** when a library or a part of the standard library of the language does the job; **part** when something exists but not the whole (what is missing is said); **missing** when nothing exists. The count is made by a script from the names of the plan above. A name may be listed in two areas of the plan (`vision`, `camera`, `display`, ...): it is counted where it appears. The statuses are my reading of the source, not a test of each function; "to be checked" says where I am not sure.

| # | Area | names | have | part | missing |
|---|---|---|---|---|---|
| 1 | Core & Standard | 26 | 16 | 6 | 4 |
| 2 | System Programming | 25 | 11 | 7 | 7 |
| 3 | Networking | 28 | 5 | 8 | 15 |
| 4 | Web Development | 21 | 2 | 1 | 18 |
| 5 | Database & Storage | 20 | 1 | 1 | 18 |
| 6 | Data Format & Serialization | 21 | 5 | 3 | 13 |
| 7 | Cryptography & Security | 22 | 4 | 0 | 18 |
| 8 | Graphics & GUI | 28 | 12 | 7 | 9 |
| 9 | Game Development | 24 | 5 | 6 | 13 |
| 10 | Audio & Media | 28 | 3 | 3 | 22 |
| 11 | AI & Machine Learning | 24 | 2 | 13 | 9 |
| 12 | Mathematics & Scientific Computing | 22 | 7 | 5 | 10 |
| 13 | Embedded & Hardware | 24 | 0 | 2 | 22 |
| 14 | Robotics & Automation | 23 | 0 | 1 | 22 |
| 15 | Developer Tools | 23 | 4 | 14 | 5 |
| 16 | File & Compression | 20 | 6 | 7 | 7 |
| 17 | Mobile | 20 | 2 | 4 | 14 |
| 18 | Cloud & Distributed Systems | 20 | 0 | 0 | 20 |
| 19 | Application Utilities | 27 | 10 | 6 | 11 |
| 20 | Specialized Domains | 47 | 0 | 0 | 47 |
| | **All** | **493** | **95** | **94** | **304** |

## 1. Core & Standard

**Have:** `string` (language `String` / `str`); `utf8` (lib utf8); `format` (std Fmt); `regex` (std Regex); `array` (language `T[]`); `vector` (language `T[]`); `deque` (std Deque); `queue` (std Queue); `hashmap` (std Map); `hashset` (std Set); `heap` (std Heap<T> (the queue by priority)); `optional` (language Option); `result` (language Result); `arena` (std Arena); `pool` (std Pool<T>, lib pool); `ringbuffer` (lib ring)
**Part:** `stringview` (std Span<T>: not a view of text); `stringbuilder` (`String` append: no builder type); `list` (lib lists); `stack` (a `T[]` with push / pop: no type); `variant` (enums with data (language): no `variant`); `allocator` (`Mem::alloc`, Arena, Pool: no allocator interface)
**Missing:** `btree`, `bitset`, `bitmap`, `tuple`

## 2. System Programming

**Have:** `os` (lib os); `syscall` (std Sys::call); `process` (std Proc); `thread` (std Thread); `mutex` (std Mutex); `signal` (std Signal); `filesystem` (std Fs, Dir); `terminal` (std Term); `console` (lib console); `env` (std Env); `cpuinfo` (lib cpuinfo)
**Part:** `atomic` (the words of the language (LANGUAGE.md): no library); `sync` (Mutex only); `memory` (`Mem::alloc` / `free`); `mmap` (`Sys::mmap` only); `allocator` (`Mem::alloc`, Arena, Pool: no allocator interface); `pipe` (`Sys::pipe` only); `sysinfo` (lib cpuinfo, the tool task)
**Missing:** `sharedmem`, `ipc`, `watcher`, `cpuaffinity`, `power`, `service`, `daemon`

## 3. Networking

**Have:** `net` (std Net); `tcp` (std Tcp); `websocket` (lib websocket); `wifi` (lib socwifi 0.1.0 (parsing tested; no real radio)); `bluetooth` (lib socbt 0.1.0 (the same))
**Part:** `socket` (TCP only (no UDP / unix)); `ip` (`Net::parse_ip`; the tool airc ip); `dns` (type A only); `http` (client only (a full answer: `Net::request`, in WIP)); `https` (client only); `tls` (client only, inside the HTTP code); `netmonitor` (the tool airc (not a library)); `networkscan` (the tool airc scan (not a library))
**Missing:** `udp`, `icmp`, `arp`, `dhcp`, `httpserver`, `ssh`, `quic`, `proxy`, `router`, `firewall`, `packet`, `ble`, `ethernet`, `mqtt`, `mdns`

## 4. Web Development

**Have:** `template` (lib template); `html` (lib html)
**Part:** `dom` (lib html builds a tree)
**Missing:** `router`, `middleware`, `controller`, `session`, `cookie`, `auth`, `oauth`, `jwt`, `cors`, `validator`, `ratelimit`, `css`, `xml`, `form`, `upload`, `webhook`, `openapi`, `graphql`

## 5. Database & Storage

**Have:** `kvstore` (lib kvstore)
**Part:** `searchindex` (lib retrieve (BM25))
**Missing:** `sqlite`, `postgres`, `mysql`, `mongodb`, `redis`, `orm`, `querybuilder`, `migration`, `transaction`, `connectionpool`, `cache`, `diskcache`, `memorydb`, `timeseries`, `vectorstore`, `blobstore`, `objectstore`, `backup`

## 6. Data Format & Serialization

**Have:** `json` (std Json); `csv` (std Csv, lib csvx); `ini` (lib ini); `base64` (std Base64); `hex` (std Hex)
**Part:** `toml` (std Toml: reads keys (get), does not write); `binary` (`Fs::read_bytes`; no struct / pickle); `urlencode` (lib url)
**Missing:** `yaml`, `xml`, `protobuf`, `msgpack`, `cbor`, `bson`, `avro`, `flatbuffers`, `capnproto`, `parquet`, `arrow`, `mime`, `jsonschema`

## 7. Cryptography & Security

**Have:** `crypto` (std Crypto); `hash` (std Hash); `sha2` (std Sha256, Crypto::sha384 / sha512); `hmac` (std Crypto::hmac)
**Missing:** `sha3`, `blake3`, `aes`, `chacha20`, `poly1305`, `ed25519`, `rsa`, `x25519`, `argon2`, `bcrypt`, `scrypt`, `randomsecure`, `certificate`, `x509`, `keyring`, `keystore`, `securememory`, `sandbox`

## 8. Graphics & GUI

**Have:** `canvas2d` (lib canvas2d (+ softcanvas, glcanvas, popupcanvas)); `draw2d` (lib draw2d); `gpu` (lib gpu); `opengl3` (lib opengl3); `vulkan` (lib vulkan); `shader` (lib shaders); `font` (lib font); `sprite` (lib sprite); `spritebatch` (lib spritebatch); `ui` (lib ui); `dialog` (lib dialog); `menu` (lib menu)
**Part:** `input` (std Input (the keyboard of a terminal), lib keymap); `texture` (inside lib gpu); `textlayout` (lib font: no shaping, no right-to-left); `image` (libs png, jpeg: no common type); `widget` (lib ui (immediate mode)); `theme` (the look of lib ui); `animation` (lib anim (terminal), tween, ease)
**Missing:** `window`, `touch`, `display`, `clipboard`, `dragdrop`, `canvas3d`, `draw3d`, `layout`, `accessibility`

## 9. Game Development

**Have:** `game` (lib gamelib); `physics2d` (lib phys2d); `astar` (lib astar); `tilemap` (lib tilemap); `savegame` (lib savedata)
**Part:** `collision` (lib geom); `pathplanning` (lib astar); `camera` (a camera in lib phys2d (2D)); `animation` (lib anim (terminal), tween, ease); `audio` (libs animsfx, wav); `input` (std Input (the keyboard of a terminal), lib keymap)
**Missing:** `ecs`, `scene`, `entity`, `physics3d`, `rigidbody`, `navmesh`, `terrain`, `skeletal`, `particle`, `controller`, `netgame`, `replay`, `asset`

## 10. Audio & Media

**Have:** `wav` (lib wav); `png` (lib png); `jpeg` (lib jpeg)
**Part:** `audio` (libs animsfx, wav); `sound` (lib animsfx); `image` (libs png, jpeg: no common type)
**Missing:** `audiodevice`, `audiostream`, `mixer`, `microphone`, `mp3`, `flac`, `ogg`, `opus`, `vorbis`, `video`, `h264`, `h265`, `av1`, `ffmpeg`, `camera`, `webp`, `gif`, `heif`, `exif`, `thumbnail`, `mediainfo`, `streaming`

## 11. AI & Machine Learning

**Have:** `gpucompute` (lib compute); `npurun` (lib npu)
**Part:** `tensor` (lib xtorch (the name is different)); `autograd` (inside lib xtorch (to be checked)); `nn` (lib mlp, xtorch); `optim` (inside xtorch (to be checked)); `tokenizer` (inside lib llama); `transformer` (inside lib llama (run only)); `attention` (inside lib llama); `quantization` (lib gguf reads quantized weights); `inference` (lib llama); `llm` (lib llama, gguf); `rag` (lib retrieve); `vision` (lib detect (motion, colour, edges)); `ocr` (lib qr reads QR only)
**Missing:** `dataset`, `dataloader`, `embedding`, `onnx`, `openvino`, `vectorindex`, `speech`, `stt`, `tts`

## 12. Mathematics & Scientific Computing

**Have:** `math` (std Math); `complex` (lib complex); `vector` (language `T[]`); `quaternion` (lib quat); `geometry` (lib geom); `random` (std Random); `simd` (lib simd)
**Part:** `linear` (std mat3 / mat4, vec2..4); `statistics` (lib stats); `interpolation` (lerp (Math), lib ease, noise); `autodiff` (inside xtorch (to be checked)); `blas` (lib simd (vector kernels))
**Missing:** `matrix`, `linalg`, `fft`, `signal`, `probability`, `optimization`, `numerical`, `ode`, `symbolic`, `lapack`

## 13. Embedded & Hardware

**Part:** `boot` (lib os (the upper layer of a machine with no OS)); `hal` (lib os)
**Missing:** `gpio`, `i2c`, `spi`, `uart`, `serial`, `pwm`, `adc`, `dac`, `can`, `usb`, `hid`, `i2s`, `sdio`, `pcie`, `smbus`, `watchdog`, `rtc`, `sensor`, `motor`, `display`, `touchscreen`, `flash`

## 14. Robotics & Automation

**Part:** `pathplanning` (lib astar)
**Missing:** `robot`, `kinematics`, `dynamics`, `motion`, `trajectory`, `localization`, `mapping`, `slam`, `control`, `pid`, `sensorfusion`, `imu`, `lidar`, `gps`, `vision`, `ros2`, `actuator`, `servo`, `stepper`, `automation`, `modbus`, `opcua`

## 15. Developer Tools

**Have:** `test` (lib test); `logger` (std Log); `asm` (language `asm`); `pe` (lib pe)
**Part:** `benchmark` (the folder tools/bench (not a library)); `profiler` (lib profile (timers by name)); `trace` (the tool trace); `assert` (the language (assert)); `fuzz` (tests of the compiler (not a library)); `debug` (the build with -d); `symbol` (-xmap of the compiler); `disasm` (inside simucli (not a library)); `elf` (the loader inside simu-cpu); `formatter` (the tool format); `lint` (the tool lint); `docgen` (the tool gendocs of Jcmp-libs); `build` (the tool makej); `dependency` (the tool cnf)
**Missing:** `mock`, `coverage`, `dwarf`, `lsp`, `watchbuild`

## 16. File & Compression

**Have:** `file` (std File); `filesystem` (std Fs, Dir); `path` (std Path); `glob` (lib glob); `deflate` (lib deflate); `digest` (lib digest)
**Part:** `archive` (lib zipcore, the tools zipj / tarj); `zip` (lib zipcore); `tar` (the tool tarj (not a library)); `gzip` (lib deflate (the format of the header: to be checked)); `zlib` (lib deflate); `checksum` (std Hash (sha256)); `mmap` (`Sys::mmap` only)
**Missing:** `zstd`, `lz4`, `lzma`, `brotli`, `xz`, `filewatch`, `tempfile`

## 17. Mobile

**Have:** `bluetooth` (lib socbt 0.1.0 (the same)); `wifi` (lib socwifi 0.1.0 (parsing tested; no real radio))
**Part:** `mobile` (lib exapi (what the app cmf offers)); `app` (lib exapi); `notification` (lib exapi (to be checked)); `sensor` (lib exapi (the sensors of a phone: to be checked))
**Missing:** `android`, `ios`, `permission`, `camera`, `microphone`, `location`, `vibration`, `battery`, `orientation`, `share`, `storage`, `biometric`, `deeplink`, `mobileui`

## 18. Cloud & Distributed Systems

**Missing:** `grpc`, `rpc`, `protobuf`, `cloud`, `s3`, `storagecloud`, `queue`, `kafka`, `nats`, `amqp`, `consul`, `etcd`, `cluster`, `distributed`, `worker`, `scheduler`, `healthcheck`, `metrics`, `telemetry`, `tracing`

## 19. Application Utilities

**Have:** `args` (lib args); `cli` (lib cli); `table` (lib table); `ansi` (lib ansi); `uuid` (lib uuid); `datetime` (lib datetime, std Date); `timer` (lib timer); `rng` (lib rng); `semver` (lib semver); `qr` (lib qr (reads))
**Part:** `prompt` (std Input, lib ansi); `progress` (lib ansi (bar), busy); `color` (lib ansi (rgb)); `config` (libs ini, std Toml); `notification` (lib exapi (to be checked)); `search` (lib retrieve)
**Missing:** `timezone`, `dotenv`, `i18n`, `locale`, `clipboard`, `email`, `smtp`, `markdown`, `pdf`, `document`, `barcode`

## 20. Specialized Domains

**Missing:** `cad`, `mesh`, `stl`, `gcode`, `fea`, `fluid`, `thermo`, `circuit`, `spice`, `geo`, `geodesy`, `geohash`, `geojson`, `shapefile`, `projection`, `raster`, `tile`, `blockchain`, `wallet`, `keccak`, `merkle`, `transaction`, `web3`, `decimal`, `money`, `currency`, `marketdata`, `exchange`, `portfolio`, `risk`, `accounting`, `bio`, `fasta`, `fastq`, `genomics`, `sequence`, `protein`, `chemistry`, `molecule`, `iot`, `matter`, `zigbee`, `zwave`, `coap`, `mqtt`, `homeauto`, `device`
