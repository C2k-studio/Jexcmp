# คำสงวนของ Jex

สร้างโดย `tools/make_reserved.py` จากรายการที่คอมไพเลอร์พิมพ์เอง (`jexcmp -words`) ถ้าคอมไพเลอร์มีคำใหม่ที่ไม่อยู่ที่นี่ เทสต์จะล้ม **คำสงวน** ใช้เป็นชื่อตัวแปร ฟังก์ชัน หรือ struct ไม่ได้ มี 4 กลุ่ม: คำของภาษา (`kw`) ชนิด (`ty`) ชื่อที่มีในตัว (`fn` อย่าใช้เป็นชื่อของตัวเอง) และบรรทัดที่ขึ้นต้นด้วย `#` (`drt`) คำที่มีความหมายเฉพาะบางที่ (`reg` ก่อน `<`) บอกไว้แล้ว

## คำของภาษา (`kw`, 58)

| Word | ความหมาย |
|---|---|
| `pool` | `pool<T> name;` กองวัตถุขนาดคงที่ (struct `Pool<T>` ของไลบรารี) |
| `if` | เงื่อนไข |
| `else` | ทางอื่นของ `if` |
| `while` | วนซ้ำขณะที่เงื่อนไขเป็นจริง |
| `for` | วนนับ `for i in 0..n` |
| `in` | ส่วนของ `for x in ...` |
| `return` | ออกจากฟังก์ชันพร้อมค่า |
| `break` | ออกจากลูป |
| `continue` | ข้ามไปรอบถัดไปของลูป |
| `switch` | เลือกตามค่า |
| `case` | ทางเลือกหนึ่งของ `switch` |
| `default` | ทางที่เหลือของ `switch` |
| `struct` | ชนิดค่าที่มี field และเมธอด |
| `enum` | รายการค่าที่มีชื่อ |
| `class` | สงวนไว้ ยังไม่ใช้: มีแต่ `struct` |
| `itf` | interface (เมธอดที่ไม่มีตัวโปรแกรม) |
| `using` | นำชื่อหรือชั้นเข้ามาใช้ |
| `module` | สงวนไว้สำหรับ module |
| `import` | นำไฟล์อื่นเข้ามา (ปกติใช้ `#import`) |
| `defer` | สั่งให้ทำเมื่อบล็อกจบ |
| `try` | เริ่มจัดการข้อผิดพลาด |
| `catch` | จัดการข้อผิดพลาดของ `try` |
| `throw` | ส่งข้อผิดพลาด |
| `new` | สร้างวัตถุ |
| `delete` | คืนวัตถุ |
| `true` | ค่าจริง |
| `false` | ค่าเท็จ |
| `null` | ตัวชี้ที่ไม่ชี้อะไร |
| `sizeof` | ขนาดของชนิดเป็นไบต์ |
| `export` | ฟังก์ชันที่ไฟล์อื่นเรียกใช้ได้ |
| `operator` | เมธอดตัวดำเนินการ |
| `loop` | ลูปไม่รู้จบ |
| `local` | ชื่อที่ใช้ได้เฉพาะในไฟล์ของมันเอง |
| `fn` | ฟังก์ชันที่คืน `int` |
| `fnv` | ฟังก์ชันที่ไม่คืนค่า |
| `fnf` | ฟังก์ชันที่คืน `float` |
| `fnd` | ฟังก์ชันที่คืน `double` |
| `move` | ส่งต่อความเป็นเจ้าของค่า |
| `view` | การมองค่าแบบอ่านอย่างเดียว |
| `xor` | xor ระดับบิต |
| `shl` | เลื่อนบิตไปซ้าย |
| `shr` | เลื่อนบิตไปขวา |
| `self` | วัตถุของเมธอด |
| `test` | บล็อกทดสอบ |
| `naked` | ฟังก์ชันไม่มีส่วนเริ่ม/จบ (เขียนเองทั้งหมด) |
| `frame` | ที่เก็บ register ที่บันทึกไว้ |
| `interrupt` | ฟังก์ชันที่ CPU เรียกตอน interrupt |
| `align` | วางที่ตำแหน่งที่เป็นผลคูณของ N |
| `abi` | รูปแบบเรียก system call ของคุณเอง |
| `device` | register ของฮาร์ดแวร์เป็นข้อมูล |
| `register` | บล็อกที่ใช้ register เอง |
| `clobber` | register ที่บล็อก `asm` เปลี่ยน |
| `raw` | คำสั่งเครื่องที่เขียนตรงๆ |
| `asm` | บรรทัดแอสเซมบลี |
| `reg` | ชื่อ register เฉพาะก่อน `<` |
| `goto` | กระโดดไปยังป้าย |
| `fnos` | บล็อกของระบบปฏิบัติการ |
| `packed` | `packed struct` ไม่มีช่องว่างระหว่าง field |

## ชนิด (`ty`, 29)

| Word | ความหมาย |
|---|---|
| `int` | 32-bit whole number |
| `i64` | 64-bit whole number |
| `i32` | 32-bit whole number |
| `i16` | 16-bit whole number |
| `i8` | 8-bit whole number |
| `u8` | unsigned 8-bit |
| `u16` | unsigned 16-bit |
| `u32` | unsigned 32-bit |
| `u64` | unsigned 64-bit |
| `double` | 64-bit float |
| `float` | 32-bit float |
| `flt` | old name of `float` |
| `f32` | old name of `float` (deprecated) |
| `f64` | old name of `double` (deprecated) |
| `bool` | true or false |
| `char` | one byte of text |
| `void` | no value |
| `str` | text in a program that has no runtime |
| `String` | text that can grow |
| `f32x4` | 4 floats in one SIMD register |
| `f64x2` | 2 doubles in one SIMD register |
| `i32x4` | 4 ints in one SIMD register |
| `i64x2` | 2 i64 in one SIMD register |
| `i8x16` | 16 bytes in one SIMD register |
| `vec2` | 2 floats |
| `vec3` | 3 floats |
| `vec4` | 4 floats |
| `mat3` | 3x3 matrix |
| `mat4` | 4x4 matrix |

## ชื่อที่มีในตัว (`fn`, 20)

| Word | ความหมาย |
|---|---|
| `jout` | print |
| `jin` | read |
| `jerr` | print to the error output |
| `nl` | a new line |
| `stg` | a number as text |
| `arr` | make a growing array |
| `alloc` | get memory |
| `free` | give memory back |
| `Mem` | memory words (barriers, copy) |
| `Fs` | files |
| `Dir` | folders |
| `Env` | environment and arguments |
| `Sys` | system calls and the machine |
| `Reg` | registers |
| `Syscall` | a system call |
| `Bit` | bit words (count, scan, rotate) |
| `Cpu` | words of the CPU (wait, isb, counter, irq) |
| `Atomic` | atomic operations |
| `Cache` | cache words |
| `Pool` | a pool of objects |

## บรรทัดที่ขึ้นต้นด้วย `#` (`drt`, 10)

| Word | ความหมาย |
|---|---|
| `#import` | take a file or a library |
| `#if` | compile only when a condition is true |
| `#reserve` | keep registers for your own use |
| `#multitask` | run a loop as tasks |
| `#multithread` | run a loop on threads |
| `#target` | the block of a machine (the same as `fnos`) |
| `#start` | the function where the program starts |
| `#define` | a name for a value or a text |
| `#!library` | this file makes a library |
| `#!nostd` | no runtime in this file |

## คำใหม่ (กันชื่อเก่าชน)

`fnos` (1.2.49.2 บล็อกของระบบปฏิบัติการ) และ `packed` (1.2.49.4 `packed struct`) เพิ่มมาไม่นาน ตัวแปรชื่อ `packed` หรือ `fnos` ในโปรแกรมเก่าต้องเปลี่ยนชื่อ `class` และ `module` สงวนไว้แต่ยังไม่ใช้ ดู `docs/syntax-design.md` สำหรับเหตุผลของแต่ละคำ


## คอมไพเลอร์ทำอะไรอยู่ตอนนี้ (ตรวจกับ jexcmp 1.2.49.12 วันที่ 2026-12-23)

* **คำสงวนยังไม่ถูกปฏิเสธเมื่อใช้เป็นชื่อ** `int if = 1;` และ `int struct = 2;` คอมไพล์และรันได้ (106 จาก 107 คำ มีแค่ `sizeof` ที่ปฏิเสธ) รายการนี้แปลว่า "อย่าใช้เป็นชื่อ ภาษาอาจใช้คำนี้" ส่วนว่าคอมไพเลอร์ควรปฏิเสธหรือไม่ เป็นการตัดสินใจของเจ้าของภาษา (คำถามที่ยังเปิดอยู่)
* **คำที่สงวนไว้แต่ยังไม่ทำอะไรเป็นคำสั่ง:** `case`, `default`, `goto`, `new`, `delete`, `view`, `test`, `class`, `module` (คอมไพเลอร์ตอบ `unknown name`, `a constant was expected` หรือ `a type was expected`) เก็บไว้สำหรับอนาคต ใช้ `switch` แบบ `ชื่อ:` , `Mem::alloc` / `Mem::free`, และ `fn` / `struct` แทน
* **ชื่อในตัวที่ต้อง import:** `Dir` และ `alloc` ต้องมี `#import <stdlib>` (และ `using stdlib;` สำหรับ `alloc`)
* `local int x = 5;` ที่ระดับไฟล์ `main` ในไฟล์เดียวกันมองไม่เห็น (`local fn` ใช้ได้) ให้ใช้ฟังก์ชันหรือตัวแปรส่วนกลางแบบไม่มี `local`
* `#end` ปิด `#if` (ไม่มี `#endif`)
