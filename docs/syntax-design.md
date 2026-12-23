# J2K Syntax Design (ฉบับร่างแรก)

> รวบรวมจาก Language Design Decisions (roadmap-j2k-3.md ข้อ 8.1-8.24) มาเรียงเป็น syntax เดียวกันทั้งไฟล์
> เรียงจากหัวไฟล์ (comment, import) ไปจนจบไฟล์ (main) — พิมพ์ผิด/ไม่ชัวร์ตรงไหน แก้ได้เลยระหว่างอ่าน

---

## ⚠️ คำสั่งสำหรับ AI/ผู้ช่วยตัวอื่นที่เข้ามาทำงานต่อกับไฟล์นี้ (อ่านก่อนทำงานอะไรทั้งหมด)

**ให้ทำตาม roadmap J2K (ไฟล์นี้ + roadmap-j2k) อย่างเคร่งครัด 100%**

กติกาบังคับ:
1. **ห้ามตัดสินใจหรือล็อค syntax เองเด็ดขาด** — ทำหน้าที่แค่ "เสนอทางเลือก" และ "อธิบายข้อดีข้อเสีย" เท่านั้น ผู้ใช้เป็นคนตัดสินใจสุดท้ายทุกครั้ง
2. **ห้ามปรับแต่ง/แก้ไข/เพิ่มเติมสิ่งที่ล็อคไว้แล้วในไฟล์นี้เองโดยไม่บอกก่อน** — ถ้าจำเป็นต้องแก้ (เช่น พบว่าขัดแย้งกัน) ต้องทักท้วงและถามยืนยันจากผู้ใช้ก่อนเสมอ ห้ามแก้ทับเงียบๆ
3. **มีคำถามอะไรให้ถามได้เสมอ** — ถ้าไม่แน่ใจว่าสิ่งที่ผู้ใช้ขอตรงกับ decision เดิมไหม หรือไม่ชัดเจนตรงไหน ให้ถามก่อนเดินหน้า ไม่ต้องเดาเอง
4. **ก่อนเสนอ syntax ใหม่ ให้อ่านทั้งไฟล์นี้ก่อนเสมอ** เพื่อให้สอดคล้องกับสิ่งที่ตัดสินใจไปแล้ว ไม่ขัดแย้งกันเอง
5. **ทุกครั้งที่มีการตัดสินใจใหม่ ต้องบันทึกลงไฟล์นี้เท่านั้น** ห้ามสร้างไฟล์อื่นแยก ห้ามเก็บไว้แค่ในคำตอบเฉยๆ โดยไม่บันทึก
6. **แนวทาง syntax หลักคือผสม C, C++, HolyC** (ชิด CPU/memory, เขียนสั้น กระชับ) ไม่ใช่แนว Python/JavaScript หรือ high-level มาก — ภาษาอื่น (Rust, Go, Odin, Zig) ใช้ได้แค่เป็นไอเดียเปรียบเทียบเท่านั้น ไม่ใช่ต้นแบบหลัก

---

## 1. หัวไฟล์ — Comment, Import, Using

```
// นี่คือ comment บรรทัดเดียว (ยืนยันแล้ว)
/* comment หลายบรรทัด
   แบบนี้ก็มี */

import std              // ดึง module std เข้ามา (built-in module ไม่มี quote)
import math
import cpu

using std                // global using — ใช้ได้ทั้งไฟล์ ทุกฟังก์ชันเรียกสั้นได้ (flatten เต็ม)
using math::Vector       // using แบบเจาะจง — เอาแค่ตัวนี้
```

**กติกา:**
- `import` ใช้ดึง module เข้ามา ไม่มี `include` แบบ C
- `using` เขียนนอกฟังก์ชัน = global (ทั้งไฟล์), เขียนในฟังก์ชัน = local (จำกัดแค่ในนั้น)
- `using ns` (ไม่ระบุ item) = flatten ทั้งก้อน เรียกสั้นได้ทันที
- `using ns::item` = เอาเฉพาะตัวที่ระบุ
- ชื่อชนกันข้าม `using` หลายตัว → compiler error บังคับ qualify เฉพาะตัวที่ชน

### 1.1 Import ไฟล์ตัวเอง (local/relative/absolute) (ยืนยันแล้ว)

```c
import "test"                     // relative: test.j (หรือ test.jk ถ้าไม่มี .j) ในโฟลเดอร์เดียวกัน
import "test.math"                // relative sub-path: test/math.j (หรือ .jk)
import "./home.test.mach"         // absolute จาก root: /home/test/mach.j (หรือ .jk)
```
```bash
Jcmp main.jk -o main -I ~/j2k-libs   // search path เสริมผ่าน compile flag
```

**กติกา:**
- `import "name"` (มี quote, ไม่มี `./` นำหน้า) = **local file** ของเราเอง แยกจาก `import std` (built-in module ไม่มี quote)
- ตัวคั่นระดับโฟลเดอร์ = `.` (dot notation) เช่น `test.math` = `test/math.jk`
- ไม่มี `./` นำหน้า = **relative path** จากไฟล์ที่ import
- มี `./` นำหน้า = **absolute path เริ่มจาก root** — `/` ตรงนี้ทำหน้าที่แค่ signal 2 ตัวแรกบอกประเภท path เท่านั้น ตัวคั่นที่เหลือหลังจากนั้นยังเป็น `.` เหมือนเดิม (`./home.test.mach` → `/home/test/mach.jk`)
- `-I` compile flag เพิ่ม search path เสริม (สอดคล้องกับ `-d`/`-st` ที่มีอยู่แล้ว) — compiler หา local ก่อนเสมอ ไม่เจอค่อยหาต่อใน search path list

---

## 2. Numeric Types

```
i8, i32, i64      // integer แยกขนาดชัดเจน
f32, f64          // float แยกขนาดชัดเจน (ไม่มี f8 — ตัดออก 2026-10-08)
```
ไม่มี `int`/`float` เดี่ยวๆ ที่ไม่ระบุขนาด (บังคับชัดเจนเสมอ ยกเว้น `raw x: i` ที่ inference เป็น `i64` — ดูข้อ 4)

### 2a. `bool` Type (ยืนยันแล้ว)

```c
bool done = false;
if done { ... }
```

**กติกา:**
- `bool` เป็น type แยกต่างหาก ขนาด **1 byte**
- **แยกขาดจาก integer สมบูรณ์** — ห้าม cast ไป/กลับกับ `i8`/`i32`/`i64` ฯลฯ เลย (ไม่มี `(i32)true` หรือ `(bool)0`)
- ต้องการค่า `bool` ต้องมาจาก comparison/logical operator เท่านั้น (`x == 0`, `x > 5 && y > 0` ฯลฯ) ไม่ใช่ cast จากตัวเลขตรงๆ — กันความคลุมเครือแบบ C ดั้งเดิม (`if x` ที่ `x` เป็นเลขทั่วไป จะไม่มีทางเขียนแบบนั้นได้อีกต่อไป ต้องเขียน `if x != 0` ชัดเจน)

---

## 3. ตัวแปร — C-style (ยืนยันแล้ว)

```
i x = 5;          // i เฉยๆ = i64 (auto — compiler จัดการ size ให้)
i32 y = 10;       // ระบุขนาดชัดเจน (manual control)
i8 z = 20;        // ขนาดเล็ก — ต้องการควบคุม memory เอง
i64 w = 30;       // ระบุ i64 ตรงๆ ก็ได้ เทียบเท่า i เฉยๆ

char s[] = "hello";       // string — compiler นับขนาดให้เอง (auto-size)
char r[] = r"C:\path";    // raw string ก็ได้
```

**กติกา:**
- ไม่มี `let`/`raw` keyword — ใช้ C-style: type นำหน้าชื่อตัวแปรตรงๆ
- `i` เฉยๆ = **auto** = `i64` — ใช้เมื่อไม่สนใจขนาด ให้ compiler จัดการ
- `i8`, `i32`, `i64` = **explicit** — ใช้เมื่อต้องการควบคุม memory / ขนาดข้อมูลเอง
- **Mutable by default** — แก้ค่าทีหลังได้เลย ไม่ต้องมี `mut`
- ปิดทุก statement ด้วย `;` เสมอ
- `char s[]` = string แบบ C — compiler นับจำนวน char ให้อัตโนมัติรวม `\0`

---

## 4. Pointer — `@` / `^`

```
i32 x = 42
i32^ p = @x        // ^ หลัง type = "pointer to", @ นำหน้าตัวแปร = address-of

print(p^)            // p^ = dereference (postfix)
p^ = 99              // เขียนค่าใหม่ผ่าน pointer
```
ใช้ได้กับตัวแปรทั่วไป (ทุกตัวแปรเป็น C-style จัดการเองได้อยู่แล้ว ไม่มีการแยก `let`/`raw` อีกต่อไป — ดูข้อ 25)

---

## 5. Array (ยืนยันแล้ว)

```c
// Fixed-size
i64 a[10];
a[0] = 5;
a[1] = 99;

cout << a[0];    // ปริ้น 1 ตัว = 5
cout << a[];     // ปริ้นทั้งหมด = 5 99 0 0 0 ... (เว้นวรรคคั่น)

// Multi-dimensional
i64 matrix[3][3];
matrix[0][0] = 1;

// Array of struct
Point arr[10];
arr[0] = {1, 2};
cout << arr[0].x;

// Dynamic
i64[] list = arr(10);
list.push(5);
list.pop();
list[0];
list.len;
list.free();

// ส่งเข้าฟังก์ชัน
void print_all(i64 a[10]) {
    cout << a[];
}
```

**กติกา:**
- ค่า default ของ element ที่ไม่กำหนด = **garbage แบบ C** (ไม่ zero อัตโนมัติ)
- `cout << a[]` = ปริ้นทุก element เว้นวรรคคั่น
- `cout << a[0]` = ปริ้น element เดียว
- compiler แนบความยาวตอนส่งเข้าฟังก์ชัน ไม่ decay เป็น pointer แบบ C
- bounds check เฉพาะ debug build (`-d` flag)
- Dynamic array ต้อง `.free()` เอง

### 5a. Dynamic Array — ขอบเขต bootstrap (ยืนยันแล้ว)

- **`.insert()` / `.sort()` — ยังไม่มีตอน bootstrap** เริ่มต้นมีแค่ `push`/`pop`/`len`/`free`/`[]` เท่านั้น อยาก insert กลาง array หรือ sort ต้อง manual เขียนเอง (shift/algorithm เอง) ไปก่อน — **ตั้งใจเพิ่มทีหลังหลัง bootstrap ขั้นแรกเสร็จแล้ว** ไม่ใช่ตัดทิ้งถาวร
- **Bounds check ของ dynamic array ใช้ mechanism เดียวกับ fixed array** — ผูกกับ `-d` flag (debug build เท่านั้น) ใช้ guard-bytes mechanism เดิม (ข้อ 5 เดิม/ข้อ 26) ไม่ต้องสร้างระบบใหม่แยกสำหรับ dynamic array

---

## 6. Function Declaration — C++-style

```
i32 add(i32 a, i32 b) {
    return a + b
}

void print_hello() {
    print("hi")
}
```
Return type นำหน้าแบบ C++ ไม่มี `fn`/`->` — parameter ระบุ type นำหน้าชื่อ (`i32 a` ไม่ใช่ `a: i32`)

---

## 7. If / Loop

```
if x > 5 {
    print("big")
}
```
ไม่บังคับวงเล็บครอบเงื่อนไข ครอบ body ด้วย `{}` เสมอ — brace style อิสระ (`{` ต่อท้ายบรรทัดเดียวกันหรือขึ้นบรรทัดใหม่ก็ได้)

**`else` / `else if` (ตัดสินใจ 2026-08-21 — ยืนยันแล้ว, จำเป็นต้องมี):** ตามแนว C ตรงๆ (ไม่มี `elif` แบบ Python) — `else` และ `else if` (สองคำแยกกัน ไม่ใช่ keyword เดี่ยว) ต่อ chain ได้ตามปกติ `{}` บังคับเสมอเหมือน `if`:
```
if x > 5 {
    print("big")
} else if x > 0 {
    print("small")
} else {
    print("non-positive")
}
```

**⚠️ ยังไม่ได้ออกแบบ:** ~~`while`/`for` loop syntax~~ — แก้ไข: ล็อคไว้แล้วจริงๆ ดูหัวข้อ 18 (ธงนี้ค้างมาจากก่อนล็อค ลบทิ้งเมื่อ 2026-08-21)

---

## 8. Switch (เดิมชื่อ Match — เปลี่ยนเป็น `switch`) (ยืนยันแล้ว)

```c
switch s {
    Status::OK: cout << "ok";
    using enum Status;                // จากบรรทัดนี้เป็นต้นไป ไม่ต้อง qualify Status:: อีก
    NotFound: cout << "not found";
    _: cout << "other";
}
```

**กติกา:**
- ใช้ keyword **`switch`** (คำเต็มแบบ C/C++ ไม่ใช่ `match` หรือคำย่อ `sw`)
- ปิดแต่ละ case ด้วย `;` ไม่มี fallthrough (compiler จัดการ break อัตโนมัติ)
- `_` = wildcard/default case ครอบกรณีที่เหลือทั้งหมดที่ไม่มี case ตรงๆ ระบุไว้ก่อนหน้า
- **Exhaustive check ผูกกับ `-st` (strict mode)**:
  - ไม่มี `-st` → ขาด case ไป **แค่ warning** เตือนว่า enum ตัวนี้ยังไม่ครบ ยัง compile ผ่านได้ (เหมาะตอน dev/prototype เร็วๆ)
  - มี `-st` → ขาด case ไป **error ทันที** ไม่ยอม compile (เหมาะตอน build จริง/publish) — ใส่ `_` ครอบไว้ถือว่า exhaustive แล้ว ไม่ error
  - ใช้ flag `-st` ที่มีอยู่แล้วในระบบ ไม่ต้องเพิ่ม flag ใหม่

### 8a. `using enum X;` — shorthand เข้าถึงสมาชิก enum โดยไม่ qualify (ยืนยันแล้ว)

```c
void f() {
    using enum Status;   // local ในฟังก์ชันนี้
    Status s = OK;         // ใช้ OK แทน Status::OK ได้เลย
}
```

**กติกา:**
- **ใช้ได้ทั่วไป ไม่จำกัดแค่ใน `switch`** — เดินตามกฎเดียวกับ `using` ปกติ (ข้อ 1): เขียนนอกฟังก์ชัน = global ทั้งไฟล์, เขียนในฟังก์ชัน/block = local เฉพาะที่นั้น เหตุผลที่ไม่แยกกฎพิเศษเฉพาะ `switch`: กฎเดียวใช้ได้ทุกที่ ง่ายกว่าต้องจำ 2 ระบบคู่ขนาน (ปกติ + เฉพาะ switch) ลดโอกาสสับสนตอนเขียนและตอน implement compiler
- **มีผลนับจากบรรทัดที่เขียนเป็นต้นไปเท่านั้น ไม่ย้อนขึ้นไปข้างบน** — case/statement ที่อยู่ก่อนบรรทัด `using enum` ต้อง qualify เต็ม (`Status::OK`) ส่วนหลังจากนั้นใช้แบบสั้นได้ (`OK`) เหตุผล: สอดคล้องกับพฤติกรรม `using` แบบ local ที่มีอยู่แล้ว (มีผลจากจุดที่ประกาศเป็นต้นไปในขอบเขตนั้น ไม่ใช่ hoist ขึ้นไปทั้ง block) ทำให้ compiler อ่านจากบนลงล่างตรงไปตรงมา ไม่ต้อง scan ทั้ง block ล่วงหน้าก่อนรู้ว่าบรรทัดไหนใช้ shorthand ได้

---

## 9. Struct (ยืนยันแล้ว)

```c
struct Point {
    i32 x;
    i32 y;

    void init(self) {      // init = constructor รันอัตโนมัติตอนสร้าง instance
        self.x = 0;
        self.y = 0;
    }
}

Point p;              // ประกาศเปล่า — init() รันอัตโนมัติ
Point p = {0, 0};     // init พร้อมกำหนดค่า — ต้องระบุทุก field ด้วย {}
```

**กติกา:**
- field ต้องระบุ type เสมอ แบบ C-style (`i32 x;`)
- `init(self)` = constructor — `self` keyword พิเศษไม่ต้องระบุ type
- `self.field` เข้าถึง field ใน method ได้เลย
- สร้าง instance ต้องใช้ `{}` เสมอถ้ากำหนดค่า — ไม่รองรับ assign ค่าเดียวตรงๆ (`Point p = 10` ใช้ไม่ได้)
- struct ซ้อน struct ได้ เข้าถึงด้วย `.` ต่อกัน (`p.position.x = 10`)

### 9a. Struct Method ทั่วไป (ยืนยันแล้ว)

```c
struct Point {
    i32 x;
    i32 y;

    void init(self) {
        self.x = 0;
        self.y = 0;
    }

    void move(self, i32 dx, i32 dy) {
        self.x = self.x + dx;
        self.y = self.y + dy;
    }

    i32 distance_from_origin(self) {
        return self.x * self.x + self.y * self.y;
    }

    void reset(self) {
        self.move(-self.x, -self.y);   // เรียก method อื่นผ่าน self ได้
    }
}

Point p;
p.move(5, 3);
i32 d = p.distance_from_origin();
```

**กติกา:**
- Method ทั่วไป (ไม่ใช่ `init`) ใช้ pattern เดียวกัน — `self` เป็น parameter แรกเสมอ, return type ระบุได้ตามปกติ (ไม่ต้อง `void` เท่านั้น)
- **ไม่อนุญาต method overloading** — ชื่อ method ซ้ำกันในโครงสร้างเดียว (parameter ต่างกัน) ไม่ได้ ทุกชื่อ method ต้องไม่ซ้ำกันภายใน struct เดียวกัน (ตรงปรัชญา C ล้วนๆ ไม่ต้องมี compiler logic เลือก overload ตาม argument type/count)
- **เรียก method อื่นผ่าน `self.other_method()` ได้** — เป็นธรรมชาติ ไม่มีข้อจำกัด

---

## 10. Error Handling — try/catch/throw

```
void read_file(string path) {
    if !exists(path) {
        throw "file not found"
    }
}

void main() {
    try {
        read_file("x.txt")
    } catch (e) {
        print(e)
    }
}
```
v0.1: throw string ธรรมดา ไม่มี error class/hierarchy แยกประเภทก่อน

---

## 11. Enum (ยืนยันแล้ว)

```c
enum class Status { OK = 0, NotFound = 404, ServerError = 500 };

Status s = Status::OK;
i32 code = (i32)s;              // cast กลับเป็นเลข = 0

if s == Status::NotFound {
    print("not found");
}
```

**กติกา:**
- Scoped แบบ C++11 (`enum class`) — เข้าถึงสมาชิกต้อง qualify ด้วย `EnumName::Member` เสมอ กันชื่อชนกันข้าม enum
- กำหนดค่าเองได้ (`= value`) เหมาะกับ error code/syscall ที่มีเลขตายตัว
- สมาชิกที่ไม่ระบุค่า = auto-increment จากตัวก่อนหน้า +1 (ถ้าตัวแรกไม่ระบุ = เริ่มจาก 0) แบบ C
- Cast กลับเป็นเลขได้ด้วย type casting ปกติ `(i32)s`
- สอดคล้องกับ `::` ที่ใช้กับ namespace อยู่แล้ว (เช่น `math::dot()`)

---

## 12. Concurrency (ยืนยันแล้ว)

```c
import cpu
using cpu::thread;

void download(void^ arg) {
    char^ u = (char^)arg;
    // ใช้ u^ อ่านค่า url
}

void main() {
    char url[] = "http://a.com";
    Thread t = create(download, @url);

    cout << "thread started\n";

    t.join();
    cout << "thread finished\n";
}
```

**กติกา:**
- `Thread` เป็น `struct` static-only เหมือน pattern `File` (ข้อ 27) — `create()`/`.join()` มาจาก `Thread::` แต่ย่อด้วย `using` ได้
- `import cpu` แยกเป็น module ของตัวเอง **ไม่รวมเข้า `std`** (ต่างจาก `File` ที่รวมใน `import std` — cpu/thread เป็นงานเฉพาะทาง แยกไว้เพื่อไม่ให้ `std` บวมและหายาก)
- **ไม่มี `async`/`await`** — ตัดทิ้ง ขัดปรัชญา "ชิด CPU" ของภาษา (เป็น abstraction ระดับสูงที่ซ่อนกลไก thread/scheduler ไว้ข้างใต้ ต้องมี state machine transform ในคอมไพเลอร์ซึ่งซับซ้อนเกินความจำเป็น)
- **`create()` รับ 1 argument เท่านั้น** (ไม่ใช่ variadic) — ฟังก์ชันที่จะ spawn ต้องมี signature ตายตัว `void f(void^ arg)` รับ generic pointer เดียว ถ้าต้องการส่งหลายค่า ห่อเป็น `struct` เองแล้วส่ง `@struct_instance` เข้าไป (แบบ C/pthread ดั้งเดิม)
- **ห้ามเรียก `.join()` จากภายในฟังก์ชันที่ thread ตัวเองกำลังรัน** (`t.join()` ข้างในฟังก์ชันของ `t` เอง) — จะเกิด deadlock (รอตัวเองจบ) ต้องเรียก `.join()` จาก thread อื่น (โดยทั่วไปคือ main) เท่านั้น
- Argument ส่งผ่าน pointer (`@url`) ไม่ copy ข้อมูล — ผู้เขียนต้องรับผิดชอบ lifetime เอง (ตัวแปรต้นทางต้องยังไม่หลุด scope ก่อน thread อ่านเสร็จ) ตรงกับปรัชญา manual memory control ของภาษา

### ⚠️ ยังไม่ได้ออกแบบ (ค้างต่อจากนี้)
- [ ] ThreadPool (งานหนักจำนวนมาก) — เลื่อนไว้ก่อน ไม่จำเป็นสำหรับ bootstrap

### 12c. `#multitask` — Directive สำหรับ parallel loop (ยืนยันแล้ว)

```c
#multitask
for i in 0..1000 {
    process(tasks[i]);
}
```

**กติกา:**
- ใช้ `#` นำหน้าตรงๆ แบบเดียวกับ `#define` (ข้อ 23) ไม่ใช้ `#pragma` ห่อ (สั้นกว่า พิมพ์น้อยกว่า)
- แปะไว้บรรทัดก่อน `for` loop — บอก compiler ว่าลูปนี้แต่ละรอบไม่ขึ้นต่อกัน แตกไปทำงานคู่ขนานหลาย thread ได้เลย
- ผู้เขียนรับผิดชอบเองว่าลูปนั้น "แตกคู่ขนานได้จริง" (ไม่มี dependency ระหว่างรอบ) — compiler ไม่ validate ความถูกต้องเชิง logic ให้ (ถ้าแปะผิดกับลูปที่ต้องรันตามลำดับ ผลลัพธ์จะผิดแบบเงียบๆ ไม่มี error เตือน)
- ใช้ได้กับ `for` loop เท่านั้น (ทั้งแบบ C-style และ range-style ข้อ 18) ไม่ใช้กับ `while`
- เบื้องหลัง compiler generate การแบ่งงานให้ thread หลายตัวเอง (จำนวน thread ที่ใช้ขึ้นกับ implementation ของ compiler ยังไม่ fix จำนวนตายตัว) — ผู้เขียนไม่ต้องยุ่งกับ `Thread::create()`/`.join()` เองสำหรับกรณีนี้

### 12b. `.detach()` (ยืนยันแล้ว)

```c
void main() {
    char url[] = "http://a.com";
    Thread t = create(save_log, @url);
    t.detach();
    // main จบตรงนี้ได้เลย ไม่ต้องรอ t
}
```

**กติกา:**
- `.detach()` = ปล่อยให้ thread ทำงานเบื้องหลัง ตัดขาดจากตัวแปรที่ถืออยู่ — ไม่ต้อง `.join()` อีกต่อไป
- **เรียก `.join()` หลัง `.detach()` (หรือซ้ำ `.detach()`)** → **runtime error**: `cannot join a detached thread` (ตรวจตอน compile time ไม่ได้ เพราะเป็น runtime state)
- **Thread ที่ detach แล้วยังเช็คสถานะได้** เช่น `.is_running()` — แค่ `.join()`/`.detach()` ซ้ำเรียกไม่ได้เท่านั้น (ไม่ได้ตัดขาดสมบูรณ์ทุก method)
- **Main จบ → detached thread ที่ยังไม่เสร็จตายตามทันที** (ตรงกับพฤติกรรม OS thread จริง process ตาย = thread ทั้งหมดตายไปด้วย) — ไม่มี grace period/timeout รอ ตรงปรัชญา "ชัดเจน ไม่มี magic ซ่อน" ของภาษา ผู้เขียนต้องเรียก `.join()` เองถ้าอยากรับประกันงานเสร็จก่อนโปรแกรมจบ

### 12a. Mutex (ยืนยันแล้ว)

```c
Mutex m;
i32 counter = 0;

void increment(void^ arg) {
    m.lock();
    counter = counter + 1;
    m.unlock();
}
```

**กติกา:**
- `Mutex` เป็น **struct instance ปกติ** (ต้องสร้าง `Mutex m;` จริง มีสถานะของตัวเอง) — ต่างจาก `File`/`Thread` ที่เป็น static-only struct (ข้อ 27, ข้อ 12) เพราะ mutex ต้องมี "สถานะล็อคอยู่หรือไม่" ผูกกับ instance
- `.lock()` / `.unlock()` เป็น **manual เท่านั้น** — ไม่มี scope guard/RAII (ไม่ต้องเพิ่ม destructor concept ใหม่ในภาษา)
- **ป้องกันการลืม `unlock()` ด้วย compile-time static analysis**: compiler เดินตรวจทุกเส้นทางที่ฟังก์ชันจบ (ทุก `return`, ทุก path ถึง `}` ปิดท้าย) — ถ้ามี `.lock()` ที่ไม่มี `.unlock()` คู่กันในเส้นทางออกใดเส้นทางหนึ่ง → **warning ตอน compile time**:
  ```c
  void increment(void^ arg) {
      m.lock();
      if some_error {
          return;   // ⚠️ warning: 'm' locked but not unlocked on this path
      }
      counter++;
      m.unlock();
  }
  ```
- เป็น warning ไม่ใช่ error (เหมือน pattern switch ไม่ครบ case ข้อ 8 ตอนไม่มี `-st`) — ปล่อยให้ compile ผ่านได้ แต่เตือนชัดเจน

---

## 13. Entry Point

```
void main() {
    // จุดเริ่มโปรแกรม
}
```

---

## 14. String (ยืนยันแล้ว)

```c
char s1[] = "hello\nworld";      // escape มาตรฐาน: \n \t \" \\
char s2[] = r"C:\Users\name";    // raw string ไม่ escape
```

**String interpolation ตัดทิ้ง — ไม่มี `"value: {x}"`** ใช้ `cout <<` ต่อค่าแทนทั้งหมด (ตามข้อ 15):
```c
cout << "value: " << x << "\n";
```

---

## 15. I/O พื้นฐาน (ยืนยันแล้ว)

```c
// --- Output ---
cout << "hello " << x << "\n";     // integer / string
coutf << "pi = " << pi << "\n";    // float — precision ดีกว่า รับทศนิยมได้เยอะกว่า

// --- Input ---
cin >> x;      // รับ integer — strict (กรอก string ไม่ได้ถ้า x เป็น i/i32/i8)
cinf >> x;     // รับ float — รองรับทศนิยม precision สูง คำนวณได้ดีกว่า
```

**กติกา:**
- `cout` / `cin` → ใช้กับ integer (`i`, `i32`, `i64`, `i8`) และ string (`char[]`)
- `coutf` / `cinf` → ใช้กับ float type (`f32`, `f64`) — precision สูงกว่า
- `cin` smart ตาม type — compiler รู้เองว่าตัวแปรเป็น type ไหน รับค่าให้ถูกต้องอัตโนมัติ
- chain ด้วย `<<` (output) และ `>>` (input) แบบ C++
- compiler รู้ type ของตัวแปรอยู่แล้ว ไม่ต้องมี format specifier (`%d`, `%f`)
- ทุก statement ปิด `;` เสมอ

**`cin` กับ `char[]` — Bounds:**
```c
char a[5] = "";
cin >> a;    // กรอก "hello world" → เกิน size
```
- **ตัดทิ้ง** — รับได้แค่ `n-1` ตัว (เหลือที่ให้ `\0`) แล้วหยุด
- **เตือน** พร้อมบอกจำนวนที่รับได้จริง — คำนวณอัตโนมัติจาก size ที่ประกาศ:
```
warning: input truncated — 'a' accepts max 4 characters (char[5] - 1 for \0)
```

---

## 16. Forward Declaration (ยืนยันแล้ว)

compiler scan ทั้งไฟล์ก่อน — เรียกฟังก์ชันที่อยู่ด้านล่างได้เลยโดยไม่ต้อง declare ก็ได้ แต่ declare ก็ได้ถ้าอยากชัดเจน ทั้งสองแบบ compiler รับได้

```c
// แบบไม่ declare — compiler รู้จักเองจากการ scan ทั้งไฟล์
i main() {
    greet();
    cout << add(1, 2);
    return 0;
}

i32 add(i32 a, i32 b) { return a + b; }
void greet() { cout << "hi"; }

// แบบ declare ก่อน — ถ้าอยากชัดเจน
i32 add(i32 a, i32 b);
void greet();

i main() {
    greet();
    cout << add(1, 2);
    return 0;
}
```

---

## 17. Return (ยืนยันแล้ว)

```c
i32 add(i32 a, i32 b) {
    return a + b;     // ส่งค่ากลับให้คนที่เรียก
}

void greet() {
    cout << "hi";
    return;           // จบฟังก์ชัน — ละไว้ได้ถ้าอยู่ท้ายสุด
}

i main() {
    return 0;         // บอก OS ว่าโปรแกรมจบปกติ (0 = success)
}
```

**กติกา:**
- `void` → ไม่ส่งค่ากลับ, `return;` เปล่าๆ หรือละไว้ท้ายฟังก์ชันได้
- type อื่น (`i`, `i32`, `f32` ฯลฯ) → ต้อง `return ค่า;` เสมอ
- `main` return `0` = โปรแกรมจบปกติ, return ค่าอื่น = error code

---

## 18. Loop — `while` / `for` (ยืนยันแล้ว)

```c
// while
while x < 10 {
    x++;
}

// for แบบ C
for i32 i = 0; i < 10; i++ {
    cout << i;
}

// for แบบ range — 0..10 = exclusive (i = 0,1,...,9 ไม่รวม 10)
for i in 0..10 {
    cout << i;
}
```

**กติกา:**
- `while` ไม่บังคับวงเล็บ เหมือน `if`
- `for` รองรับ 2 รูปแบบ — C-style และ range style
- `..` = exclusive (ไม่รวมตัวสุดท้าย)

---

## 19. Compound Assignment / Increment (ยืนยันแล้ว)

```c
x++;       // เพิ่ม 1
x--;       // ลด 1
x += 2;    // เพิ่ม 2
x -= 3;    // ลด 3
x *= 2;    // คูณ 2
x /= 4;    // หาร 4
```

---

## 20. Break / Continue (ยืนยันแล้ว)

```c
while x < 10 {
    if x == 5 { break; }      // หยุด loop ทันที
    if x == 3 { continue; }   // ข้ามไป iteration ถัดไป
    x++;
}
```

ใช้ได้กับทั้ง `while` และ `for` ทั้งสองรูปแบบ

---

## 21. Operators (ยืนยันแล้ว)

```c
// Logical
if x > 0 && y > 0 { }    // and
if x == 0 || y == 0 { }  // or
if !done { }               // not
if x != 5 { }             // not equal

// Modulo
i32 r = 10 % 3;           // = 1 (เหลือจากการหาร)
```

---

## 22. Type Casting — C-style (ยืนยันแล้ว)

```c
f32 pi = 3.14;
i32 x = (i32)pi;    // = 3 (ตัดทศนิยมทิ้ง)
```

---

## 23. `#define` — Preprocessor Directive (ยืนยันแล้ว)

**แก้ไข 2026-10-15 (เจ้าของสั่ง "แก้ define ให้ถูก", ทางเลือก B ที่ AI เสนอ):** ถ้าข้อความของ `#define` เป็นนิพจน์เลขคณิตที่มีหลายโทเค็น (`2+3`, `4 * 5 - 1`) ตัวแปลงครอบด้วยวงเล็บให้เอง จึงได้ `N * 2 == 10` ไม่ใช่ `8`; ข้อความที่ไม่ใช่นิพจน์ (ชนิด, รายการอาร์กิวเมนต์, คำสั่ง, การกำหนดค่า, สตริง) แทนตามที่เขียนเหมือนเดิม และขนาดอาร์เรย์เป็นนิพจน์คงที่ได้ (`int a[N * 2 + 1];`) — ออกแบบโดย AI ตามคำสั่ง ปรับได้

```c
#define MAX 100
#define PI 3.14
#define APP_NAME "J2K"

i main() {
    cout << MAX;
    cout << APP_NAME;
    return 0;
}
```

**กติกา:**
- `#` นำหน้า — เป็น directive พิเศษ ไม่ใช่ statement ธรรมดา
- **ไม่บังคับ `;`** ปิดท้าย (ยกเว้นให้เพราะไม่ใช่ statement)
- compiler แทนค่าก่อน compile (text substitution)
- ไม่มี type — (เดิมเขียนว่าถ้าต้องการ type ใช้ `const` แทน — **ผู้ใช้ตัดสินใจ 2026-10-07 ว่า `const` ไม่จำเป็น ไม่ทำ**)

---

## 24. Operator Precedence Table (ยืนยันแล้ว)

ตารางมาตรฐานแบบ C/C++ (จากสูงไปต่ำ, ตัวที่สูงกว่าคำนวณก่อน):

| ลำดับ | Operator | ความหมาย |
|---|---|---|
| 1 (สูงสุด) | `()` `[]` `.` `::` | เรียกฟังก์ชัน, index, member access, namespace |
| 2 | `!` `-` (unary) `(type)` `@` `^` (deref) | not, unary minus, cast, address-of, dereference |
| 3 | `*` `/` `%` | คูณ หาร มอด |
| 4 | `+` `-` | บวก ลบ |
| 5 | `<` `>` `<=` `>=` | เปรียบเทียบ |
| 6 | `==` `!=` | เท่ากับ ไม่เท่ากับ |
| 7 | `&&` | and |
| 8 (ต่ำสุด) | `\|\|` | or |
| — | `=` `+=` `-=` `*=` `/=` | assignment (ทำหลังสุดเสมอ, right-to-left) |

ตัวอย่าง: `a + b * c == d && e > f` เท่ากับ `((a + (b * c)) == d) && (e > f)`

ตรงกับลำดับมาตรฐานของ C/C++/Rust — ใช้ตรงๆ ไม่ปรับเปลี่ยน เพราะโปรแกรมเมอร์ทุกคนคุ้นเคยลำดับนี้อยู่แล้ว

---

## 25. Reserved Keywords & Symbols (สรุปรวม — อ้างอิงจากทุกหัวข้อที่ตัดสินใจแล้ว)

> หัวข้อนี้เป็นการ**รวบรวม** สิ่งที่ตัดสินใจไปแล้วกระจายอยู่ทั้งไฟล์มาไว้ที่เดียว ไม่ใช่การตัดสินใจใหม่ — มี 2 จุดค้างต้องยืนยันก่อนปิดเป็นทางการ (ดูท้ายหัวข้อ)

### Keywords (คำสงวน)

| หมวด | Keyword |
|---|---|
| Type | `i8` `i32` `i64` `f32` `f64` `char` `void` |
| Control flow | `if` `else` `while` `for` `switch` `using` `enum` |
| Struct/OOP | `struct` `self` `init` |
| Function | `return` |
| Error handling | `try` `catch` `throw` |
| Import | `import` |
| Literal | `true` `false` `null` |
| Preprocessor | `#define` |
| Wildcard | `_` (ใช้ใน `switch` เท่านั้น) |

### Operators/Symbols (สัญลักษณ์สงวน)

| หมวด | สัญลักษณ์ |
|---|---|
| Arithmetic | `+` `-` `*` `/` `%` |
| Comparison | `==` `!=` `<` `>` `<=` `>=` |
| Logical | `&&` `\|\|` `!` |
| Assignment | `=` `+=` `-=` `*=` `/=` |
| Increment/Decrement | `++` `--` |
| Pointer | `@` (address-of) `^` (pointer type / dereference) |
| Access | `.` (member access / import sub-path) `::` (namespace / enum scope) |
| Grouping | `()` `{}` `[]` |
| Statement/separator | `;` `,` |
| Preprocessor/comment | `#` `//` `/* */` |
| String | `"..."` `r"..."` |

**สัญลักษณ์ที่ทำงาน 2 หน้าที่ต่างบริบทกัน (ต้องแยกด้วยตำแหน่ง/บริบทตอนเขียน parser):**
- `^` — "pointer type" ถ้าอยู่หลัง type (`i32^`), "dereference" ถ้าอยู่หลัง identifier (`p^`)
- `.` — "member access" ถ้าอยู่นอก `import`, "sub-path" ถ้าอยู่ใน `import "..."`
- `::` — namespace กับ enum scope ทำหน้าที่เดียวกันจริง (scope resolution) ไม่ถือว่าชนกัน

### ✅ ยืนยันปิดแล้ว
1. **`raw`** — ตัดทิ้งแล้ว ไม่มี concept แยก `let`(auto)/`raw`(manual) อีกต่อไป เพราะทุกตัวแปรเป็น C-style ล้วน มี memory model เดียว (mutable by default, จัดการเองได้อยู่แล้วตามข้อ 8.24) — ไม่ใช่ keyword ของภาษา
2. **`match`** — ถูกแทนที่ด้วย `switch` แล้ว (ข้อ 8) ไม่ใช่ keyword ของภาษา คงชื่อไว้แค่ในประวัติการเปลี่ยนแปลง

---

## 26. `#define` + Array Size (ยืนยันแล้ว)

```c
#define SIZE 10
i64 a[SIZE];       // ใช้ #define แทน array size ได้ — ผลตามธรรมชาติของ text substitution (ข้อ 23)
```

**กติกา — 3 ระดับป้องกัน (ใช้ร่วมกันทั้งหมด):**

1. **Compile-time validation** — ค่าที่ `#define` แทนเข้ามาในตำแหน่ง array size ต้องเป็นจำนวนเต็มบวกจริง ไม่งั้น error ทันที
   ```c
   #define SIZE -1
   i64 a[SIZE];    // error: array size must be a positive integer, got '-1'
   ```
2. **ต้องประกาศก่อนใช้เสมอ** — `#define` เป็น text substitution ล้วนๆ ไม่ scan ทั้งไฟล์แบบฟังก์ชัน (ต่างจาก forward declaration ข้อ 16) ใช้ก่อนประกาศ = error
   ```c
   i64 a[SIZE];       // error: 'SIZE' is not defined
   #define SIZE 10
   ```
3. **Bounds checking เชื่อมกับ debug build (`-d`) ที่มีอยู่แล้ว** — ค่าจาก `#define` กลายเป็น literal number ธรรมดาตอน compile ใช้ guard-bytes mechanism เดิม (ข้อ 8.19) ได้ทันที ไม่ต้องสร้างระบบใหม่
   ```bash
   Jcmp main.jk -o main -d
   ```
   ```c
   #define SIZE 10
   i64 a[SIZE];
   a[15] = 1;    // runtime error (debug build เท่านั้น): index out of bounds — array size is 10
   ```

---

## จุดที่ยังต้องออกแบบต่อ (ยังไม่ล็อค)

### ✅ ปรับแล้ว
- [x] ตัวแปร C-style (ตัด let/raw)
- [x] Pointer `i32 p^ = @x`
- [x] Array fixed/dynamic/multi-dim
- [x] Loop while/for + break/continue
- [x] Compound assignment `++` `--` `+=` `-=`
- [x] Operators `&&` `||` `!` `!=` `%`
- [x] Type casting `(i32)x`
- [x] `#define` preprocessor
- [x] I/O cout/cin/coutf/cinf
- [x] Forward declaration
- [x] Return
- [x] Struct field type + init(self)
- [x] Enum syntax (`enum class` + explicit value + auto-increment)
- [x] Switch (เดิม match) — keyword `switch`, exhaustive ผูก `-st`, `using enum X`
- [x] Operator precedence table
- [x] String interpolation — ตัดทิ้ง ใช้ `cout <<` แทนทั้งหมด
- [x] Module import — local/relative/absolute/search path (`.` cascade, `./` = absolute root, `-I` flag)
- [x] `#define` + array size — ได้ พร้อม 3 ระดับป้องกัน

### ✅ ปรับแล้ว (ต่อ)
- [x] File I/O — ปิดหัวข้อครบ (ดูข้อ 27 ท้ายไฟล์)

---

## 27. File I/O (ยืนยันแล้ว — โครงหลัก)

```c
import std::file
using File

void main() {
    i32 f = File::open("data.txt", FileMode::Read);
    char buf[256];
    read(f, buf);      // = File::read(f, buf) เพราะ using File แล้ว
    close(f);
}
```

**กติกา:**
- `File` เป็น **`struct`** ที่รวม **`static` method** ทั้งหมด (ไม่มี field, ไม่มี `self`) — ทำหน้าที่เหมือน namespace ของฟังก์ชัน ไม่ใช่ instance/object
- `static` method เรียกผ่านชื่อ struct ตรงๆ ด้วย `::` (`File::open(...)`) ไม่ต้องสร้าง instance ก่อน
- ตัว handle ที่ได้จาก `File::open` เป็น `i32` (file descriptor แบบใกล้ POSIX/syscall) ไม่ใช่ struct/pointer
- ใช้ `using File;` (ตามกฎ `using` ข้อ 1 ปกติ ไม่มี syntax พิเศษแยก) เพื่อเรียกฟังก์ชันสั้นได้โดยไม่ต้อง `File::` ซ้ำ — ต้อง `import` module ที่มี `File` เข้ามาก่อนเสมอ (`import std::file`) ถึงจะ `using` ได้
- ฟังก์ชันที่มีอยู่ตอนนี้ (โครงร่าง ยังไม่ปิด signature เต็ม): `File::open(path, mode)`, `read(fd, buf)`, `write(fd, buf)`, `close(fd)`
- `read(f, buf)` ไม่ต้องส่ง size แยก — ใช้กฎเดิมของ array (ข้อ 5): `char buf[256]` เป็น fixed-size แนบความยาวให้ compiler อัตโนมัติตอนส่งเข้าฟังก์ชันอยู่แล้ว

### ✅ ยืนยันครบแล้ว — File I/O ปิดหัวข้อ

1. **`static` keyword** — เพิ่มเข้า Keyword table (ข้อ 25) แล้ว
2. **Struct ไม่มี field เลย (เช่น `File`) แล้วสร้าง instance** (`File f;`) → **warning** (ไม่ error): `warning: 'File' is a static-only struct, instantiating it has no effect`
3. **Struct ผสม static + instance method ปนกันได้** — แต่เรียกผิดแบบ (เช่น `p.origin()` เรียก static ผ่าน `.`, หรือ `Point::init()` เรียก instance method ผ่าน `::` โดยไม่มี instance) → **compile-time error** ทันที (เหมือน pattern จับ `=`/`==` ผิดในเงื่อนไข ข้อ 21)
4. **`FileMode` enum** — ยืนยันสมาชิก:
   ```c
   enum class FileMode { Read, Write, Append, ReadWrite };
   ```
   auto-increment ปกติ (`Read=0, Write=1, Append=2, ReadWrite=3`) ไม่ผูกกับ syscall number
5. **Module** — ใช้ `import std` ก้อนเดียว (ไม่มี submodule แยกไฟล์) ข้างในแบ่งเป็นส่วนย่อย เช่น `fs`, `math`, `cpu` แล้วใช้กฎ `using ns::item` เดิม (ข้อ 1) ดึงมาเฉพาะส่วนที่ต้องการ: `using std::fs`
6. **Error handling ตอนเปิดไฟล์ไม่สำเร็จ** — **return ค่าติดลบแบบ POSIX** (ไม่ใช้ `throw`) ผู้เขียนต้องเช็คเอง:
   ```c
   i32 f = File::open("missing.txt", FileMode::Read);
   if f < 0 {
       return;
   }
   ```
7. **`read_line`** — มี เป็นฟังก์ชันแยกชื่อจาก `read` (ไม่ overload):
   ```c
   char line[256];
   read_line(f, line);   // อ่านจนเจอ \n หรือ buffer เต็ม หยุดอัตโนมัติ
   ```

### สรุปโค้ดตัวอย่างสุดท้าย (ครบทุก decision)
```c
import std
using std::fs;

void main() {
    i32 f = File::open("data.txt", FileMode::Read);
    if f < 0 {
        return;
    }

    char buf[256];
    read(f, buf);

    char line[256];
    read_line(f, line);

    close(f);
}
```

---

## 28. Global Variable (ยืนยันแล้ว)

```c
i32 counter = 0;      // global — ประกาศนอกฟังก์ชันใดๆ

void increment() {
    counter = counter + 1;    // เข้าถึง global ได้ตรงๆ ไม่ต้องมี keyword พิเศษ
}

void main() {
    increment();
    cout << counter;   // = 1
}
```

**กติกา:**
- ไม่มี syntax พิเศษแยกสำหรับ global — ใช้กฎตัวแปรปกติ (ข้อ 3) แค่ตำแหน่งที่เขียน (นอกฟังก์ชัน) กำหนดว่าเป็น global เหมือน pattern `using` (ข้อ 1) ที่ตำแหน่งกำหนด scope เช่นกัน
- **ห้ามตั้งชื่อตัวแปร local ในฟังก์ชันซ้ำกับชื่อ global** — compile error ทันทีถ้าชนกัน (ไม่อนุญาตให้ shadow) กันความสับสนว่ากำลังอ่าน/เขียนตัวแปรไหนอยู่

### ⚠️ ค้างไว้คิดต่อภายหน้า
- **Multi-file global initialization order** — ถ้ามีหลายไฟล์และ global ของไฟล์หนึ่งอ้างอิงค่าจาก global อีกไฟล์ ลำดับการสร้างยังไม่ได้ออกแบบ (ปัญหาคลาสสิกแบบ C++ static initialization order fiasco) — เลื่อนไปคิดตอนออกแบบระบบ multi-file compilation จริงจัง

---

## 29. Pass by Value/Reference — Struct เข้าฟังก์ชัน (ยืนยันแล้ว)

```c
struct Point {          // เล็ก (8 bytes) — pass by value ปกติ ไม่มีปัญหา
    i32 x;
    i32 y;
}

struct BigData {         // ใหญ่ (สมมติ 8000 bytes)
    i64 buffer[1000];
}

void modify(Point p) {
    p.x = 999;   // แก้ในนี้ไม่กระทบต้นฉบับ (pass by value)
}

void process(BigData d) {   // ⚠️ warning: passing 'BigData' (8000 bytes) by value —
    // ...                   //    consider using 'BigData^' to avoid copying
}

void main() {
    Point a = {1, 2};
    modify(a);
    cout << a.x;   // = 1 (ไม่เปลี่ยน — pass by value เสมอ)

    // อยากแก้ต้นฉบับ ต้องส่ง pointer เอง ชัดเจน
    void modify_ref(Point^ p) { p^.x = 999; }
    modify_ref(@a);
    cout << a.x;   // = 999
}
```

**กติกา:**
- **Struct ส่งเข้าฟังก์ชันเป็น pass by value เสมอ** (copy ทั้งก้อน) — ตรงกับปรัชญา explicit ของภาษา (ตรงกับ array ข้อ 5 ที่แนบไปทั้งก้อนแต่ไม่ decay, และตรงกับการปฏิเสธ implicit reference/capture ในข้อ 12)
- อยากแก้ต้นฉบับ (pass by reference) ต้องส่ง pointer เอง (`@` / `^`) ชัดเจนเสมอ — ไม่มี auto-reference แบบ C++ `&`
- **Compile-time warning เมื่อ struct ที่ส่งเข้าฟังก์ชันมีขนาดเกิน 64 bytes** (ผูกกับ cache line size ของ CPU ทั่วไป เป็น threshold ปฏิบัติ ปรับได้ทีหลัง) — เตือนแนะนำให้ใช้ pointer แทนเพื่อลด overhead การ copy แต่ไม่บังคับ (compile ผ่านได้ปกติ)
- ใช้ pattern warning เดียวกับที่มีอยู่แล้วทั่วไฟล์ (switch ไม่ครบ case ข้อ 8, static-only struct ข้อ 27, mutex ไม่ unlock ข้อ 12a) ไม่ต้องเพิ่มระบบใหม่

---

## 30. Multiple Return Values (ยืนยันแล้ว)

```c
struct DivResult {
    i32 quotient;
    i32 remainder;
}

DivResult divide(i32 a, i32 b) {
    DivResult r;
    r.quotient = a / b;
    r.remainder = a % b;
    return r;
}

void main() {
    DivResult res = divide(10, 3);
    cout << res.quotient << " " << res.remainder;   // 3 1
}
```

**กติกา:**
- **ไม่มี true multiple return / tuple syntax** — ไม่เพิ่ม syntax ใหม่ในภาษาเลย
- ต้องการ return หลายค่า → ห่อเป็น `struct` แล้ว `return` struct นั้นก้อนเดียว (ใช้ pattern `struct` ข้อ 9/9a และ `return` ข้อ 17 ที่มีอยู่แล้วตรงๆ)
- อ่าน signature ชัดเจนกว่าใช้ out-parameter pointer เพราะเห็นชื่อ field มีความหมาย (`res.quotient` เข้าใจง่ายกว่า `i32^ result` ลอยๆ)

---

## 31. Docstring (ยืนยันแล้ว — ไม่มี syntax พิเศษ)

```c
// คำนวณระยะทางระหว่างจุดสองจุด
// a, b = จุดสองจุดที่จะวัดระยะ
// return: ระยะทาง (float)
f32 distance(Point a, Point b) { ... }
```

**กติกา:**
- **ไม่มี `///` แยกจาก `//`** — ใช้ comment ธรรมดา (ข้อ 1) เขียนไว้เหนือฟังก์ชันเป็น docstring ไม่เพิ่ม syntax/symbol ใหม่เข้าภาษา
- เหตุผล: เก็บไว้เป็นของที่เพิ่มทีหลังได้ถ้าต้องการ integrate กับ IDE/doc generator จริงจัง ไม่จำเป็นสำหรับ bootstrap ตอนนี้

## 32. Type Keyword ของ Jcmp ปัจจุบัน — เปลี่ยนจาก `i` เดี่ยวๆ เป็น `i64` (ยืนยันแล้ว, 2026-08-29)
- **เปลี่ยน type keyword ที่ Jcmp (compiler) รองรับจาก `i` (ตัวอักษรเดียว) เป็น `i64`** — Jao ยกขึ้นมาเองว่าตัวแปรชื่อ `i` (ตัวนับ loop ที่พบบ่อยที่สุด) กับ type keyword `i` ชนกันจนอ่านสับสน (`i i = 10;`)
- ตรงกับข้อ 8.24 ที่ล็อคไว้แล้วสำหรับภาษาเต็มในอนาคต ("`i` เฉยๆ = `i64` โดย default") — การเปลี่ยนนี้แค่ทำให้ Jcmp (subset ปัจจุบัน) เขียน `i64` แบบเต็มไปเลย ไม่มี short-form `i` เฉยๆ ให้ใช้ตอนนี้ (short-form เก็บไว้เป็นน้ำตาล syntax ของภาษาเต็มทีหลัง)
- ผลคือ `i` กลายเป็นแค่ชื่อตัวแปรธรรมดา ไม่ใช่ keyword อีกต่อไป — แก้ปัญหาการชนกันที่ dispatch level ไปในตัวโดยไม่ต้องมี logic พิเศษแยกเช็ค boundary แบบเดิม (เดิมต้องเช็คว่าตามด้วยเว้นวรรคหรือไม่ถึงจะรู้ว่าเป็น type keyword หรือชื่อตัวแปร)
- Breaking change กับ Jcmp v0-v1.2: โค้ด `.jk` เดิมทั้งหมดที่เขียนด้วย `i x = 5;` ต้องเปลี่ยนเป็น `i64 x = 5;` — อัปเดตชุดเทส t01-t16 ให้ตรงแล้ว
- ยืนยันพร้อมกันในรอบเดียวกับการเริ่ม v1.3 (function): function ใหม่ใช้ `i64` เป็น type เดียวทั้ง return type และทุก parameter (ยังไม่มี `void`, ยังไม่มี type อื่น — เก็บไว้ sub-step ถัดไป)

## 33. Function — Register Allocation (ยืนยันแล้ว, แก้ไข 2026-08-29 รอบ 2 — เปลี่ยนจาก x0-x7 เป็น x19-x26)
- **param + local variable เก็บ register slot ร่วมกัน (shared pool) สูงสุด 8 ตัวต่อฟังก์ชัน — ใช้ `x19-x26` (callee-saved ตาม AAPCS64) แทน `x0-x7` เดิม**
- เหตุผลที่เปลี่ยน: ตอนแรกเลือก x0-x7 เพราะคิดว่าเร็วสุด (ไม่มี stack-spill) แต่พลาดจุดสำคัญ — x0-x7 เป็น **caller-saved (volatile)** ตาม ARM64 ABI จริง แปลว่าทุกครั้งที่มีการเรียกฟังก์ชัน (`bl`) ต้อง save/restore ตัวแปรทั้งหมดของฝั่งเรียกลง stack **ทุกจุดที่เรียก** (ทั้งใน caller ก่อนเรียก และใน callee ตอน prologue/epilogue) — ช้ากว่าที่ควรจะเป็นมาก
- **x19-x26 เป็น callee-saved** — ABI รับประกันว่าไม่มีฟังก์ชันไหนแตะโดยไม่เซฟคืนให้ ผลคือ:
  - จุดที่ "เรียก" ฟังก์ชัน (call site) **ไม่ต้อง save/restore ตัวแปรของ caller เลย** (ต่างจากดีไซน์เดิมที่ต้องทำทุกจุดที่เรียก)
  - แต่ละฟังก์ชัน save/restore **เฉพาะตัวเอง** ตอน prologue/epilogue ครั้งเดียว (เซฟค่าเดิมของ x19-x26 ที่ยืมมาจาก caller ไว้ก่อนใช้ แล้วคืนก่อน return) — ไม่ผูกกับจำนวนจุดที่ฟังก์ชันนี้ไปเรียกคนอื่นต่อ
- **x0-x7 กลับไปใช้ตามหน้าที่ ABI จริง**: ส่ง argument เข้า (ตอนเตรียมเรียก) / รับผลลัพธ์กลับ (ตอน return) เท่านั้น — ไม่ใช่ที่เก็บถาวรของตัวแปรอีกต่อไป ค่าที่อยู่ในนั้นถือว่าใช้ได้แค่ชั่วคราวรอบๆ จุดเรียก/return
- **x9-x17 = scratch ของ compiler เอง** ระหว่างคำนวณ expression (ตามที่ codegen เดิมใช้อยู่แล้วในหลายจุด เช่น x12/x13/x14/x9/x10 ใน if-chain/while/return)
- **x18 ห้ามใช้** (platform register ตาม ABI, ระบบจองไว้)
- **x29/x30** = frame pointer / link register ตามปกติ
- ลำดับ allocate: parameter ตามลำดับประกาศได้ x19,x20,x21,... ก่อน ตัวแปรที่ประกาศเพิ่มใน body ได้ slot ถัดไปต่อเนื่องกัน (x19+n)
- ถ้า param+local รวมกันเกิน 8 ตัว -> parse_error (ยังไม่รองรับ spill ไป stack สำหรับตัวแปรเกิน — เก็บไว้เป็นงานอนาคตถ้าต้องการ)
- Prologue ของทุกฟังก์ชัน (ยกเว้น `main`): เซฟ x19-x26 เดิม (ของ caller) + x29/x30 ลง stack ก่อนใช้งาน แล้ว copy argument จาก x0-x7 (ตาม ABI ตอนเข้ามา) เข้า x19-x26 (parameter slot ของฟังก์ชันนี้) — ต้องใช้ `str`/`ldr` ทีละตัว **ไม่ใช้ `stp`/`ldp`** (j2k_asm ไม่รองรับ, เป็น limitation เดิม)
- Epilogue: mov ผลลัพธ์ (อยู่ใน register slot ใดก็ตามที่ `return` คำนวณไว้) เข้า x0 (ตาม ABI ผลลัพธ์กลับทาง x0) ก่อน restore x19-x26/x29/x30 กลับจาก stack แล้ว `ret`
- **`main` เป็นกรณีพิเศษ**: ไม่ต้อง save/restore อะไร (ไม่มี caller ให้ห่วง) `return` ใน `main` ยังคง emit exit syscall ตรงๆ เหมือนเดิม (ไม่ใช่ `ret`) ส่วนฟังก์ชันอื่นทั้งหมด `return` ต้อง mov ผลลัพธ์เข้า x0 แล้ว jump ไป epilogue ของฟังก์ชันนั้น (ไม่ exit ตรงๆ)

---

## 34. Bitwise XOR — `xor` / `xor=` (ยืนยันแล้ว, 2026-10-07)

```c
i32 a = 6 xor 3;      // = 5
a xor= 1;              // compound assignment, เหมือน +=
```

**กติกา:**
- XOR ระดับบิตใช้คำ **`xor`** (ไม่ใช้ `^` เพราะ `^` เป็น pointer ตามข้อ 4) และ compound assignment ใช้ **`xor=`**
- `xor` เป็นคำสงวน (keyword) — ห้ามใช้เป็นชื่อตัวแปร/ฟังก์ชัน
- ตัวเลือกที่ไม่เลือก: `^=` (ชนกับ `p^ = ...` ของ pointer), `xor_`, `~^`, `^^`, ฟังก์ชัน `xor(a, b)`

### ตัวดำเนินการบิตอื่น (ยืนยันแล้ว, 2026-10-07)

```c
i32 a = 6 & 3;        // and  = 2
i32 b = 6 | 3;        // or   = 7
i32 c = 6 xor 3;      // xor  = 5
i32 d = 6 << 2;       // เลื่อนซ้าย = 24
i32 e = 24 >> 2;      // เลื่อนขวา = 6
a &= 1;  b |= 4;  c xor= 2;  d <<= 1;  e >>= 1;
if a & 1 == 0 { }     // = (a & 1) == 0
```

**กติกา:**
- ตัวดำเนินการ: `&` `|` `xor` `<<` `>>` และ compound `&=` `|=` `xor=` `<<=` `>>=`
- Lexer อ่านตัวยาวที่สุดก่อน (`&&` ก่อน `&`, `||` ก่อน `|`, `<<=` ก่อน `<<`)
- `>>` ของค่ามีเครื่องหมาย (`i8` `i32` `i64`) = เลื่อนแบบรักษาเครื่องหมาย; ของ `char` (unsigned) = เติม 0
- **`shl` `shr` `shl=` `shr=` = คำพ้องความหมาย (ยืนยันแล้ว, 2026-10-07)** ของ `<<` `>>` `<<=` `>>=` — ใช้แทนกันได้ทุกที่ precedence เท่ากัน; คนที่ไม่อยากปรับตัวใช้ `<<` `>>` แบบ C ได้ตามปกติ (ไม่บังคับให้ใช้คำ); `shl`/`shr` เป็นคำสงวน ห้ามใช้เป็นชื่อตัวแปร/ฟังก์ชัน; ข้อดีคือใน `cout` เขียน `cout << a shl 2;` ได้โดยไม่ต้องใส่วงเล็บ
- **ชนกับ `cout <<` / `cin >>`:** ใน statement ของ `cout`/`cin` ตัว `<<` `>>` ระดับนอกสุดคือ stream ถ้าต้องการเลื่อนบิตต้องใส่วงเล็บ `cout << (a << 2);` (แบบ C++)
- **Precedence (ตัวเลือก A — ตัวดำเนินการบิตสูงกว่าการเปรียบเทียบ ไม่ใช่แบบ C):** ตัวดำเนินการบิตอยู่ระหว่าง `+ -` กับ `< > <= >=` เรียงจากสูงไปต่ำ: `* / %` > `+ -` > `<< >>` > `&` > `xor` > `|` > `< > <= >=` > `== !=` > `&&` > `||` — เหตุผล: `a & 1 == 0` ต้องอ่านเป็น `(a & 1) == 0` ไม่ใช่บั๊กแบบ C
- ข้อ 24 (ตาราง precedence) กับข้อ 25 (Keywords) ยังไม่ได้แก้ — รอผู้ใช้อนุญาตก่อนแก้หัวข้อเดิม ให้ถือหัวข้อ 34 นี้เป็นตัวที่ใช้งานจริงถ้าขัดกัน

### `~` bitwise not (ยืนยันแล้ว, 2026-10-07)
- `~x` กลับทุกบิต เป็น unary operator ระดับเดียวกับ `!` และ `-` (unary) — เช่น `~5` = -6; ค่าถูกตัดตามความกว้างของ context (`char c = ~c` ได้ค่า 0..255)

### cout ต่อ stream (ยืนยันแล้ว, 2026-10-07 — ตามข้อ 15)
- `cout << "x = " << x << "\n";` พิมพ์ต่อกันตามลำดับ ทุกชนิด operand ปนกันได้ (ข้อความ, ตัวเลข/expression, char, char array)
- **กติกา newline ของตัวเลข (ผมเลือกเองเพื่อให้โค้ดเดิมไม่พัง — ขอให้ผู้ใช้ทบทวน):** `cout << x;` ที่มี operand ตัวเดียวและเป็นตัวเลข ยังขึ้นบรรทัดใหม่ให้เหมือนเดิม; ถ้าต่อ stream (2 operand ขึ้นไป) ตัวเลขจะ **ไม่** ขึ้นบรรทัดใหม่ — ต้องเขียน `"\n"` เองตามตัวอย่างใน spec
- เลขฐาน 16 / 2 (`0xFF`, `0b1010`) — **ทำไว้ในคอมไพเลอร์แล้ว (แบบ C)** แต่ยังไม่ได้ยืนยันเป็นทางการ (spec ยังไม่พูดถึง) — ถ้าไม่เอา บอกได้ ถอดออกได้ง่าย


---

## 35. Pointer — การเข้าถึง element ผ่าน pointer (ยืนยันแล้ว, 2026-10-07 — ต่อจากข้อ 4)

```c
int a[4];
int^ p = @a;          // @ ของ array = ที่อยู่ของ element แรก
p[2] = 5;             // เหมือน array: ตัวเลขใน [] นับเป็นจำนวน element (compiler คูณขนาดชนิดให้)
i32 x = p[1] + p[2];
```

**กติกา:**
- `p[i]` ใช้กับตัวแปรชนิด pointer (`T^`) ได้เหมือน array (อ่าน เขียน และ compound) — ตัวเลข `i` นับเป็น element ไม่ใช่ byte
- **ไม่มีการบวก/ลบ pointer** (`p + 1` ไม่ใช่การขยับ pointer) — ใช้ `p[i]` แทนทั้งหมด
- ผู้ใช้เลือกตัวเลือกนี้เพราะเรียบง่าย ไม่กำกวม ไม่มีบั๊กแบบ `p+1` ของ C

---

## 36. System call และ argument บรรทัดคำสั่ง — กลไกภายใน/ชั่วคราว (ผู้ใช้เลือกข้อ ข เมื่อ 2026-10-07)

> **สถานะ:** ไม่ใช่ syntax ทางการของภาษา — เป็นกลไกภายในที่ AI ใส่ไว้ชั่วคราวเพื่อให้มีทางอ่าน/เขียนไฟล์ระหว่างรอ `File::open`/`read`/`write`/`close`/`read_line` ตามข้อ 27 (ซึ่งเป็น API จริงที่ผู้ใช้ตัดสินใจไว้แล้ว) ข้อ 27 ต้องมี `struct` static method, `enum class FileMode`, `::`, `using`, `import std` ก่อนจึงจะทำได้ เมื่อข้อ 27 ใช้ได้ `syscall` จะถูกซ่อนไว้ข้างใต้ `File::` ไม่ให้ผู้ใช้เรียกตรง
> **`argc()` / `arg(i)`:** spec ไม่มีเรื่อง argument บรรทัดคำสั่ง (ใช้ `void main()`) — เป็นของชั่วคราวเช่นกัน **รอผู้ใช้ตัดสินใจ**

```c
// เขียนข้อความลงจอ: write(fd=1, buf, 4)
char msg[] = "sys\n";
syscall(64, 1, @msg, 4);

// อ่านไฟล์: openat(AT_FDCWD, path, O_RDONLY) -> read -> close
char path[] = "data.txt";
int fd = syscall(56, -100, @path, 0, 0);
if fd < 0 { /* ผิดพลาด: ค่าติดลบ = -errno แบบ POSIX */ }
char buf[256];
int n = syscall(63, fd, @buf, 255);
syscall(57, fd);

// อาร์กิวเมนต์บรรทัดคำสั่ง:  ./prog in.jk out.jasm
int count = argc();          // 3 (ชื่อโปรแกรมนับเป็นตัวที่ 0)
char^ input = arg(1);        // "in.jk"  (ข้อความ 0-terminated)
syscall(93, 0);              // exit(0)
```

**กติกา:**
- `syscall(เลข, a1, ..., a6)` เป็นฟังก์ชันในตัว (built-in) ไม่ต้อง import: รับเลข syscall ของ Linux ARM64 ตัวแรก ตามด้วย argument 0–6 ตัว (ทุกตัวเป็นจำนวนเต็ม; pointer ส่งเป็น `@x`/`@arr`/`char^`) คืนค่า `int` (64 บิต) = ผลของ kernel; ถ้าล้มเหลวได้ค่าติดลบ (-errno) ตามที่ข้อ 27 กำหนดไว้ว่าไม่ใช้ `throw`
- เลข syscall ที่ใช้บ่อย (Linux ARM64): 56 openat, 57 close, 63 read, 64 write, 93 exit; ค่า `AT_FDCWD` = -100
- เหตุผลที่มีไว้ชั่วคราว: เล็กและครอบคลุมทุกอย่าง จึงใช้เป็นฐานเขียน `File::open`/`read`/`write` ของข้อ 27 ทีหลังได้โดยไม่ต้องแก้ภาษา
- `argc()` = จำนวน argument รวมชื่อโปรแกรม; `arg(i)` = `char^` ชี้ไปที่ข้อความของ argument ที่ i (นับจาก 0); `main` ยังเป็น `void main()` เหมือนเดิม ไม่ต้องมีพารามิเตอร์ (ไม่ใช้ `main(int argc, char^^ argv)` เพราะยังไม่มี pointer ซ้อน pointer)
- `syscall`, `argc`, `arg` เป็นชื่อสงวนของ built-in (อย่านิยามฟังก์ชันชื่อซ้ำ)

---

## 37. `import std`, `using`, ไฟล์ (File) และ array ที่แนบความยาว — รายละเอียดที่ spec ยังไม่ระบุ (AI เสนอ ตามที่ผู้ใช้สั่งให้เริ่มทำข้อ 27 — รอผู้ใช้ยืนยัน/แก้, 2026-10-07)

> ที่ spec ระบุไว้แล้ว (ข้อ 1, 27) ใช้ตามนั้นทุกอย่าง: `import std`, `using std::fs`, `File::open(path, FileMode::Read)`, `read(f, buf)`, `write(f, buf)`, `close(f)`, `read_line(f, line)`, handle เป็น `i32`, ผิดพลาดคืนค่าติดลบ, `FileMode { Read, Write, Append, ReadWrite }`. หัวข้อนี้บันทึกเฉพาะ **ส่วนที่ผมต้องเลือกเองเพื่อให้ทำงานได้** — ผู้ใช้แก้ได้ทั้งหมด

**1. รูปแบบบรรทัด (ตาม spec): `import` และ `using` ไม่ต้องมี `;`** (`using enum X;` ที่ spec เขียนมี `;` ก็ใช้ได้) ทั้งสองแบบจบด้วย `;` หรือขึ้นบรรทัดใหม่ก็ได้

**2. `import std`:** ตัว `std` เขียนด้วย J2K เอง (ฝังในคอมไพเลอร์) และถูกแทรกไว้หน้าไฟล์ของผู้ใช้เมื่อมีบรรทัด `import std` (เลขบรรทัดใน error message ยังนับจากไฟล์ผู้ใช้) ตอนนี้ `std` มีเฉพาะ `File` กับ `FileMode` (`math`, `cpu` ยังไม่มี)

**3. `using`:** `using Struct;` หรือ `using std;` / `using std::fs;` ทำให้เรียก static method ของ struct นั้นได้โดยไม่ต้องมี `Struct::` (สำหรับ `std` = `File`) ฟังก์ชันของผู้ใช้ที่ชื่อซ้ำมีลำดับก่อน

**4. พฤติกรรมของฟังก์ชันไฟล์ (spec ไม่ได้ระบุ ผมเลือกแบบนี้):**
- `File::open(path, mode)`: `Read` = อ่านอย่างเดียว, `Write` = สร้างใหม่/ตัดไฟล์เดิมทิ้ง, `Append` = ต่อท้าย, `ReadWrite` = อ่านและเขียน; คืน `i32` (≥ 0 = handle, < 0 = -errno)
- `read(f, buf)`: อ่านได้มากสุด `ความยาว buf - 1` ไบต์ แล้วใส่ `0` ท้ายข้อความ; คืนจำนวนไบต์ที่อ่าน (0 = จบไฟล์, < 0 = -errno)
- `write(f, buf)`: เขียนข้อความใน `buf` จนถึง `0` (หรือจนสุดความยาว); คืนจำนวนไบต์ที่เขียน
- `read_line(f, line)`: อ่านจนเจอ `\n` หรือเต็ม (`ความยาว - 1`), ไม่เก็บ `\n`, ใส่ `0` ท้าย; คืนความยาว (-1 = จบไฟล์และไม่ได้อ่านอะไร)
- `close(f)`: คืน 0 หรือ -errno

**5. array ที่แนบความยาว (ข้อ 5 / 27: "compiler แนบความยาวตอนส่งเข้าฟังก์ชัน"):** spec ไม่ได้บอกว่าฝั่งรับเขียนยังไง ผมเสนอ: พารามิเตอร์ตัวสุดท้ายประกาศเป็น `T name[]` — ผู้เรียกส่ง array (ชื่อ array 1 มิติ หรือ string literal) แล้ว compiler ส่ง "ที่อยู่" และ "จำนวน element" ไปให้เอง; ในฟังก์ชัน `name` ใช้เหมือน `T^` (`name[i]`) และความยาวอ่านได้จากตัวแปรที่ compiler สร้างให้ชื่อ `name__len` (เช่น `buf__len`) — ชื่อ `name__len` เป็นของชั่วคราว ถ้ามี syntax ที่ดีกว่า (เช่น `buf.len`) ให้ผู้ใช้เลือก; ข้อจำกัด: ต้องเป็นพารามิเตอร์ตัวสุดท้ายเท่านั้น

---

## 38. ข้อตัดสินใจจากผู้ใช้ (2026-10-07 ตอนเช้า — ตอบรายการคำถามใน open-questions.md ข้อ A)

- **`@a[i]` และ `@s.field` ใช้ได้** (address-of ของ element/field) — ผู้ใช้ตอบ "ถือว่าไม่เป็นไร" = คงไว้
- **ความยาว array ฝั่งรับ = `name.len`** (แทนตัวแปรลับชั่วคราว `name__len` ในข้อ 37 ข้อ 5) — *ทำใน jcmp แล้ว: `a.len` ใช้ได้กับ array (ทุกมิติ = มิติแรก), array ใน struct, และพารามิเตอร์ `T name[]`; ชื่อเดิม `name__len` ยังใช้ได้ชั่วคราว*
- **`syscall` / `argc()` / `arg(i)` ซ่อนไว้ใต้ std** ไม่เปิดเป็นทางการ (ต่อจากข้อ 36)
- **`true` / `false` เป็นชนิด `bool` จริง ใช้กับ `int` ไม่ได้** (`int a = true;` = error) ตามข้อ 2a — ทำใน jcmp แล้ว (asm compiler รุ่น seed ยังหลวม)
- **`int` เป็น keyword ของจำนวนเต็ม 64 บิต** (ไม่ใช้ `i64` / `i`) — ยืนยันซ้ำ; ตัวอย่างใน spec เก่าที่เขียน `i64`/`i` ให้อ่านเป็น `int`
- **local ห้ามชื่อซ้ำ global** (ข้อ 28) — ทำใน jcmp แล้ว (error: `a local variable hides a global of the same name`)
- **ระบบ warning** (switch ไม่ครบ, struct > 64 ไบต์, Mutex lock/unlock) — ให้ *วางแผน* ก่อน (ดู open-questions.md)
- **`std` — ทำฐานก่อน** (ขอบเขตยังไม่ล็อก — ดูแผนใน open-questions.md)
- **เลขฐาน 16/2 (`0xFF`, `0b1010`) คงไว้** และ **กฎ `cout << ตัวเลข;` ตัวเดียวขึ้นบรรทัดใหม่เอง คงไว้** (ผู้ใช้ตอบข้อ 4: "กำหนดกฎไว้ก็ดี") — ตีความโดยผม: ถ้าตั้งใจให้ต่างจากนี้บอกได้
- **struct layout แบบชิดตามขนาด (natural alignment) คงไว้** (ผู้ใช้: "7 ก็ด้วย" ตามหลัก "ชิด CPU")
- **`for i in a..b` ขอบบนคำนวณครั้งเดียว คงไว้** — ถ้าต้องการตรวจใหม่ทุกรอบใช้ `while` หรือ `for` แบบ C
- **ชื่อยาวเกิน 63 ตัวอักษร = error** (ไม่ตัดเงียบ) — ทำใน jcmp แล้ว
- **ชื่อโมดูลใน std: `Sys`, `Mem`** (ผู้ใช้ถามว่าใช้ได้ไหม — ผมเห็นว่าใช้ได้; ชื่ออื่นที่เสนอ: `Str`, `Math`, `File`) · **ข้อความ warning/error เป็นภาษาอังกฤษ** (เพื่อความเป็นทางการ)
- **เลขคณิตทำที่ความกว้างเต็ม (แบบ C):** `i8 + i8` ให้ `int` ตัดค่าเมื่อเก็บลงตัวแปรหรือ cast เท่านั้น (ผู้ใช้ตกลง 2026-10-08 ตามหลักเร็ว/ชิด CPU) — แทนที่ข้อความ "ตัดตามความกว้างของ context" ใน roadmap v1.5
- **float:** `f32`/`f64` เข้มไม่คละกับ int/อีกขนาด (ต้อง cast), `coutf` สำหรับ float, พิมพ์ทศนิยม 6 หลัก (ผู้ใช้ตกลง 2026-10-08); `f8` ยังไม่ทำ (รอคำตอบว่าหมายถึงอะไร)
- **std ที่ทำแล้ว:** `Sys`, `Mem`, `Str`, `File` (และ `void^`) — ดู PROJECT_SUMMARY.md
- **`f8` ไม่ทำ / ตัดออกจากรายการชนิด** (ผู้ใช้สั่งเอาออก 2026-10-08; ลบ `f8` จากข้อ 2 และข้อ 25 แล้ว) · ชนิด float มี `f32`, `f64` เท่านั้น
- **ธงบรรทัดคำสั่ง (ตาม spec ข้อ 1.1 / 8 / 26) ทำใน jcmp แล้ว:** `-o`, `-d` (ยังไม่มีผล), `-st` (warning → error), `-I`; รูปแบบข้อความ `file:line:col: error|warning: ... [-Wname]` + บรรทัดซอร์ส + `^` (ภาษาอังกฤษ)
- **ชื่อฟังก์ชันใน `Math` (ผมเสนอเอง รอยืนยัน):** `abs min max sqrt floor ceil trunc pow` (f64) และ `iabs imin imax ipow` (int) — ไม่มี overload ตามข้อ 9a จึงต้องแยกชื่อ
- **นามสกุลไฟล์ (ผู้ใช้ตัดสิน 2026-10-08, แก้ข้อ 1.1):** `.jk` = โปรแกรมที่มี `main` · **`.j` = ไฟล์ส่วนประกอบ** ที่ถูก `import` (มีฟังก์ชัน/struct/enum/`#define` เต็มได้ แต่ **ห้ามมี `main`** — มี = error) · `import "name"` หา `name.j` ก่อน ถ้าไม่เจอลอง `name.jk` (ช่วงเปลี่ยนผ่าน) · ไฟล์ std ใน `std/` เป็น `.j` · ไฟล์ประกาศอย่างเดียวแบบ `stdlib.h` (แยกคอมไพล์) เก็บไว้ทำเมื่อมีไฟล์ object/linker · ซอร์สของ jcmp เองยังเป็น `.jk` เพราะ seed (Jcmp-v1.s) รู้จักแต่ `.jk` — จะเปลี่ยนเป็น `.j` หลังเก็บไบนารี jcmp เป็นจุดเริ่มต้นแทน seed

## 39. ข้อตัดสินใจของผู้ใช้ (2026-10-09) — ตอบคำถามค้างตามที่ผมแนะนำทั้งหมด

> บันทึกก่อนลงมือทำ: ยังไม่มีข้อไหนในหัวข้อนี้ถูกทำใน compiler (ทำเป็นพาร์ทต่อไป ดู plan-parts.md)

1. **dynamic array:** ประกาศ `T[] x = arr(n);` — `arr(n)` = **ความจุ n, ความยาว 0**; มี `x.resize(n)` ทำให้มี n ตัว; ตัวแปรชนิด `T[]` เป็น **อ้างอิง** ไปยังก้อน {len, cap, data} บน heap (`b = a` แชร์ก้อนเดียว; ส่งเข้าฟังก์ชันไม่ copy; `free()` ครั้งเดียวทำให้ทุกตัวที่ชี้ใช้ไม่ได้); เมธอด `push pop len free resize` และ `x[i]` (ตรวจขอบเขตด้วย `-d`); `insert`/`sort` ตามข้อ 5a ยังไม่ทำ
2. **`sizeof(T)` / `sizeof(x)`:** ค่าคงที่ตอนคอมไพล์ ชนิด `int` (ขนาด struct รวม padding ตาม layout ของคอมไพเลอร์)
3. **ชนิดไม่มีเครื่องหมาย `u8 u32 u64`:** แยกจาก `char` (`cout` พิมพ์ `u8` เป็นตัวเลข); `int` ยังเป็น 64 บิตมีเครื่องหมาย; **ผสมกับ signed ต้อง cast** (ตัวเลขลอยๆ ปรับตามชนิดเอง); โหลดแบบ zero-extend, เปรียบเทียบ/หาร/เลื่อนขวาแบบไม่มีเครื่องหมาย, พิมพ์ `u64` ไม่ติดลบ
4. **`cin` / `cinf` เมื่อกรอกผิดหรือจบไฟล์:** `throw "invalid input"` / `throw "end of input"` (จับด้วย `try/catch` ได้; ไม่มีใครจับ = โปรแกรมหยุดพร้อมข้อความ)
5. **function pointer:** ชนิดเขียน `RET(PARAMS)^` เช่น `int(int, int)^ op = add;` ใช้ชื่อฟังก์ชันตรงๆ เป็นค่า เรียกด้วย `op(3, 4)` เปรียบเทียบกับ `null` ได้; ตามด้วย `Thread`/`Mutex` (ข้อ 12) — ต้องย้ายพื้นที่ที่ใช้ร่วมกัน (argument ตัวที่ 9+, stack ของ try/catch) ไปเก็บต่อ thread ก่อน
6. **ปล่อยหน่วยความจำอัตโนมัติ (ผู้ใช้ตกลง 2026-10-09, ตามข้อ 8.1 ใน roadmap):**
   - ตัวแปร local ที่ประกาศจาก `alloc(...)` / `arr(...)` ตรงๆ เป็น **เจ้าของ** ก้อนนั้น; คอมไพเลอร์ใส่ `free` ให้ทุกทางออกจากบล็อก (จบบล็อก, `return`, `break`, `continue`, `throw` ที่ข้ามบล็อก)
   - **ยืม** (ค่าเริ่มต้น): ส่งเข้าฟังก์ชันตรงๆ ไม่ย้ายสิทธิ์ · **ย้าย**: `return p;`, ยัดเข้า field/global/element/ตัวแปรอื่น หรือเขียน `move(p)` เมื่อส่งเข้าฟังก์ชันที่จะเก็บไว้ — ย้ายแล้วตัวแปรเดิมเป็น `null` (จึง `free` ซ้ำไม่เป็นอะไร)
   - คอมไพเลอร์ **เตือน** (warning) เมื่อ: ใช้ตัวแปรหลังย้ายแล้ว, ผลของ `alloc` ถูกทิ้ง/ไม่มีเจ้าของ (รั่ว) · เป็นค่าเริ่มต้น (ไม่ต้องเปิดธง) · build `-d` รายงานก้อนที่ยังไม่ปล่อยตอนจบโปรแกรม
   - ใช้กับหน่วยความจำเท่านั้น — ไม่มี destructor/RAII ทั่วไป และ `Mutex` ยัง lock/unlock เอง (ข้อ 12a)
7. **ลำดับงานพาร์ทถัดไป:** `sizeof` → unsigned → function pointer → dynamic array + ปล่อยอัตโนมัติ → `cin`/`cinf` → `Thread`/`Mutex`

## 40. ข้อเสนอ (ยังไม่ล็อก — รอผู้ใช้เลือก): generics, `String`, คอลเลกชัน, lambda

> สถานะ: **ร่างทางเลือกเท่านั้น** ผู้ใช้ตอบแล้ว (2026-10-09) ว่า generics "ต้องมี", `String` + คอลเลกชัน "ควรมี", lambda "ถ้ามีก็มี" — แต่ **ยังไม่ได้เลือก syntax** ห้ามทำใน jcmp จนกว่าจะเลือก · ลำดับที่แนะนำ: ก (generics) → ข (String) → ค (List/Map) → ง (lambda)

### ก. Generics (ฟังก์ชันและ struct ที่รับชนิดเป็นพารามิเตอร์)

กลไกที่แนะนำ (ไม่ขึ้นกับ syntax): **monomorphization** — คอมไพเลอร์สร้างสำเนาของฟังก์ชัน/struct ให้ทุกชนิดที่ถูกใช้จริง (เหมือน template ของ C++/generics ของ Rust) ผลคือเร็วเท่าเขียนมือ ไม่มี boxing และเข้ากับหลัก "ชิด CPU"/prune ของฟังก์ชันที่ไม่ได้ใช้; ข้อเสีย: ไบนารีโตตามจำนวนชนิดที่ใช้

Syntax ที่เลือกได้ (วงเล็บมุม `<>` ชนกับ `<` `>` เปรียบเทียบ และ `<<` ของ `cout` จึงต้องระวัง):

| ตัวเลือก | ตัวอย่าง | ข้อดี | ข้อเสีย |
|---|---|---|---|
| ก1 `<T>` (แบบ C++/Rust/Java) | `T max<T>(T a, T b)` · `List<int> xs;` | คนรู้จักมากที่สุด | `List<List<int>>` ชน `>>`; parser ต้องแยก `a < b` กับ `f<T>(…)` |
| ก2 `[T]` | `T max[T](T a, T b)` · `List[int] xs;` | ไม่ชน `<` `>`; ไม่ชน `<<` | ชนกับ array `a[i]` ในนิพจน์ (`xs[3]` ชนิดหรือ index?) |
| ก3 `of` / keyword | `T max of T (T a, T b)` · `List of int xs;` | อ่านง่าย ไม่กำกวม | ยาว; ซ้อนหลายชั้นอ่านยาก |
| ก4 `$T` ที่ใช้ แล้วอนุมาน | `T max($T a, T b)` | สั้น | ไม่ชัดว่ามี generic ที่ไหน |

ข้อจำกัดชนิดที่ใช้ได้ (เช่น `T` ต้องเปรียบเทียบ `<` ได้): แนะนำ **ไม่มี constraint** ในรุ่นแรก — ตรวจตอน monomorphize แล้ว error ปกติ ("`<` ไม่รองรับชนิด Point") ง่ายกว่ามากและพอสำหรับ List/Map

คำถามที่ต้องตอบ: (1) เลือก ก1–ก4 หรืออื่น (2) ให้ **อนุมานชนิด** ตอนเรียก `max(1, 2)` ได้ หรือต้องเขียน `max<int>(1, 2)` เสมอ (แนะนำอนุมานได้) (3) ผูกกับข้อ 9a (ไม่มี overload): generics ไม่ทำให้มี overload — ชื่อเดียวคือฟังก์ชัน generic เดียว

### ข. `String` (ชนิดสตริงจริง)

ตอนนี้มี `char s[]` + literal + `Str` ใน std เท่านั้น ข้อเสนอ: `String` เป็น struct ใน std เก็บ {data, len, cap} บน heap เหมือน `T[]` (ข้อ 39.1 — อ้างอิง; ผูกกับกฎ "เจ้าของ/ยืม/ย้าย" ข้อ 39.6 ให้ปล่อยเองท้ายบล็อก)

- ข1: `String s = "hello";` (literal แปลงให้) · `s.len` `s.push('x')` `s + t` (ต่อ → ได้ String ใหม่) `s == t` `s[i]` `s.slice(a, b)` `s.find(t)` `s.c()` (ส่ง `char^` ให้ syscall/File)
- ข2: ไม่มี operator ใหม่ — ใช้เมธอดล้วน (`s.append(t)`, `s.equals(t)`) ปลอดภัยตรงไปตรงมา แต่เขียนยาว
- ข: **ไบต์ vs ตัวอักษร:** แนะนำรุ่นแรกเป็น **ไบต์ UTF-8** (`len` = ไบต์) เก็บ/พิมพ์ภาษาไทยได้ถูกต้อง; ฟังก์ชันระดับ code point (`s.chars()`) ทำทีหลัง
- ต้องถาม: ข1 หรือ ข2 · `+` ต่อสตริงสร้างก้อนใหม่ซ่อนอยู่ ("ไม่มี magic ซ่อน") ยอมไหม

### ค. คอลเลกชัน (สร้างบน generics ข้อ ก)

- `List<T>` — จริงๆ คือ `T[]` เดิม (ข้อ 39.1) อยู่แล้ว; เสนอเติม `insert remove sort index_of contains` ใน std (ต้องใช้ generics + function pointer/lambda เป็นตัวเปรียบเทียบ)
- `Map<K, V>` (hash table, open addressing) — `m.put(k, v)` `m.get(k)` (คืนค่าอย่างไรเมื่อไม่มี: **throw**, หรือคืนชนิด optional, หรือ `m.has(k)` แยก — ต้องเลือก) `m.remove(k)` `m.len` และการวนด้วย `for k, v in m`
- `Set<T>` — สร้างบน Map ได้
- hash/equals ของ K: แนะนำชนิดพื้นฐาน + `String` มีให้, struct ต้องเขียน `hash`/`equals` เอง (ผูกกับ method ของ struct)

### ง. Lambda / closure

- ง1 **ไม่มี closure** — มีแต่ฟังก์ชันไม่มีชื่อที่ไม่จับตัวแปร: `int(int, int)^ f = (int a, int b) -> int { return a + b; };` (คอมไพล์เป็นฟังก์ชันธรรมดา เร็ว ไม่ต้อง heap)
- ง2 จับตัวแปรได้ (`[x]` จับค่า / `[^x]` จับอ้างอิง): ต้องมี environment บน stack/heap และชนิดของ function pointer ต้องพกตัวแปรที่จับ — ซับซ้อนมาก ผูกกับเจ้าของ/ยืม (lambda ที่ออกจากบล็อกที่ยืมตัวแปรอยู่ = dangling)
- ง3 ยังไม่ทำเลย (ใช้ function pointer + `void^` context แบบ C)

แนะนำ **ง1 ก่อน** (ฟรีเกือบหมด ใช้ได้กับ `sort`/`Thread::create`) แล้วค่อยดู ง2 เมื่อมีโปรแกรมจริงที่ต้องการ

### สรุปคำถามที่รอตอบ

1. generics: ก1/ก2/ก3/ก4 และอนุมานชนิดตอนเรียก (ก ข้อ 2)
2. String: ข1 หรือ ข2 และ `+` ต่อสตริง
3. Map: ค่าเมื่อหาไม่เจอ (throw / `has` แยก / optional)
4. lambda: ง1 / ง2 / ง3

## 41. ข้อตัดสินใจของผู้ใช้ (2026-10-09) — ตอบข้อ 40

- **generics ใช้ syntax ก1 `<T>`:** `T max<T>(T a, T b)`, `List<int> xs;` · กลไก monomorphization (สร้างสำเนาต่อชนิดที่ใช้จริง) ตามที่เสนอ
- **String ใช้ ข1:** `String s = "hello";`, `s + t`, `s == t`, `s[i]`, `s.len`, `s.push(c)`, `s.slice(a, b)`, `s.find(t)`, `s.c()` · UTF-8 นับเป็นไบต์
- **Map:** ผู้ใช้ตอบ "โอเค" ตามที่แนะนำ = `m.get(k)` **throw** เมื่อหาไม่เจอ และมี `m.has(k)` ให้ตรวจก่อน
- **lambda:** ผู้ใช้ตอบ "1" = ง1 (ฟังก์ชันไม่มีชื่อที่ไม่จับตัวแปร) — *ตีความจากข้อความสั้น ถ้าไม่ตรงบอกได้* · ยังไม่ทำจนกว่า generics/String เสร็จ
- **ยังไม่ได้ตอบ (ห้ามล็อกเอง):** การอนุมานชนิดตอนเรียก `max(1, 2)` (ผมจะทำแบบเขียน `max<int>(1, 2)` ก่อน แล้วถามอีกครั้ง)

- **สถานะ (2026-10-09): generics ทำใน jcmp แล้ว** — `jcmp/jc_gen.j`: ฟังก์ชัน/struct generic (`T max<T>(T a, T b)`, `struct Box<T>`), หลายพารามิเตอร์ (`Pair<A, B>`), ซ้อนกัน (`Box<Pair<int,int>>`), ชนิดพอยน์เตอร์เป็นอาร์กิวเมนต์ (`swap<int>(@x, @y)`); **ต้องเขียน `<ชนิด>` เสมอ (ยังไม่อนุมาน)** · ข้อจำกัด: generic ต้องเขียนก่อนจุดที่ใช้ครั้งแรก · ชื่อ instance คือ `Name__args` (เช่น `max__int`) · ข้อความ error ของ instance ชี้ไปที่บรรทัดใน template

## 42. ข้อเสนอ (ยังไม่ล็อก — รอผู้ใช้เลือก): ความหมายของ `String` (ต่อจากข้อ 41)

ข้อ 41 เลือกหน้าตา (`String s = "hello"; s + t; s == t; s[i]; s.len; s.push(c); s.slice(a,b); s.find(t); s.c()`) แล้ว แต่ **ความหมายตอนคัดลอก/ชั่วคราว** ยังไม่ได้ตัดสิน และมีผลต่อความปลอดภัยของหน่วยความจำ จึงถามก่อนลงมือ:

1. **`String b = a;` ทำอะไร?**
   - **ก (แนะนำ) คัดลอกข้อมูลใหม่** (value semantics เหมือน `std::string`/Python): `b` เป็นเจ้าของก้อนของตัวเอง, ท้ายบล็อกปล่อยทั้งสอง ปลอดภัยที่สุด; ราคา: copy ทุกครั้ง (หลีกเลี่ยงได้ด้วยการส่งเข้าฟังก์ชันแบบ "ยืม" ซึ่งไม่ copy ตามข้อ 39.6)
   - ข แชร์ก้อนเดียวเหมือน `T[]` (ข้อ 39.1): เร็ว แต่ `b.push('x')` เปลี่ยน `a` ด้วย และ `free` ซ้ำได้
2. **ผลของ `a + b` (ก้อนชั่วคราว) ใครปล่อย?**
   - **ก (แนะนำ) คอมไพเลอร์ปล่อยให้ท้ายคำสั่ง** (statement) ที่สร้างมัน ยกเว้นถูกย้ายเข้าตัวแปร (`String c = a + b;` → `c` เป็นเจ้าของ) · ต้องเพิ่มกลไก "ก้อนชั่วคราว" ในคอมไพเลอร์
   - ข ห้ามใช้ `a + b` เป็นนิพจน์ซ้อน ต้องเขียน `String c = a + b;` เท่านั้น (ง่าย แต่ `cout << a + b` ไม่ได้)
3. **`String s = "hello";`** literal แปลงเป็น String (copy ไป heap) ได้เลย — และ `cout << s` พิมพ์เนื้อหา; `s == "abc"` เทียบกับ literal ได้ตรงๆ — ยืนยันตามนี้?
4. **`s[i]`** ตรวจขอบเขตด้วย `-d` เหมือน `T[]` (ไม่ตรวจใน build ปกติ) — ยืนยัน?

คำแนะนำ: 1ก + 2ก + 3 ตามนี้ + 4 ตามนี้ · ถ้าตอบ "ตามที่แนะนำ" ผมจะบันทึกเป็นข้อตัดสินใจและเริ่มทำ

## 43. ข้อตัดสินใจของผู้ใช้ (2026-10-09) — ตอบข้อ 42

- **2:** ผลชั่วคราวของ `a + b` คอมไพเลอร์ปล่อยให้ท้ายคำสั่ง (ถ้าไม่ถูกย้ายเข้าตัวแปร) · **3:** literal แปลงเป็น `String` เองได้, `cout << s` พิมพ์เนื้อหา, `s == "abc"` ได้ · **4:** `s[i]` ตรวจขอบเขตเฉพาะ `-d`
- **1 (`String b = a;` คัดลอกหรือแชร์): ยังไม่ตัดสิน** — ผู้ใช้ถามข้อเสียของ "คัดลอก" (คำตอบอยู่ในแชท: ช้าลงเมื่อส่ง/กำหนดค่าบ่อย ต้องอาศัยการ "ยืม" เพื่อเลี่ยง)

## 44. ข้อตัดสินใจของผู้ใช้ (2026-10-09) — ต่อจากข้อ 42–43

- **`String b = a;` = คัดลอกข้อมูลใหม่** (value semantics) — ตอบข้อ 42.1 ครบแล้ว
- **อนุมานชนิดตอนเรียก generic:** ยังไม่ทำ — "วางแผนไว้ค่อยทำ" (ยังเขียน `max<int>(...)` เสมอ) · แผนอยู่ใน open-questions.md ข้อ D.5
- **ตั้งแต่ 0.3.1: การแก้บั๊กออกเป็นเลข patch ต่อเนื่อง (0.3.1, 0.3.2, …) ไม่ข้ามเลข**

- **สถานะ (2026-10-09): `String` ทำใน jcmp แล้ว (ข้อ 41–44):** `String s = "x"; a + b; a == b; s += x; s.len; s[i]; push pop append clear find slice c; cin >> s;` · คัดลอกเมื่อกำหนดค่า · ปล่อยท้ายบล็อก (ตัวแปร) / ท้ายคำสั่ง (ผลชั่วคราว) · ผลชั่วคราวทางขวาของ `&&`/`||` ไม่ได้ · พารามิเตอร์ String เป็นการยืม (กำหนดค่าให้ไม่ได้) · **`+=` กับ String ผมใส่เพิ่มเอง** (ตามกฎ compound assignment ข้อ 19) — ถ้าไม่เอาบอกได้ · field/global ชนิด String ไม่ปล่อยเอง ต้อง `free()` · ยังไม่มี: `String` เป็นอาร์กิวเมนต์ที่เป็น literal ให้ *ฟังก์ชันที่ไม่ใช่พารามิเตอร์ String*, เปรียบเทียบ `<` `>`, อ่านทั้งบรรทัด

## 45. ข้อตัดสินใจของผู้ใช้ (2026-10-09) — ต่อจากข้อ 44

- **`cout` / `coutf` / `cin` / `cinf` ต้อง `import std` + `using std`** (ตาม roadmap 8.6) · ช่วงเปลี่ยนผ่าน (0.5.0) เป็น warning `[-Wstd]` ต่อโปรแกรมครั้งเดียว เวอร์ชันหน้าเปลี่ยนเป็น error · `using std` (ทั้งโมดูล) flatten เฉพาะ `Sys Mem Str Math File` · ชื่อซ้ำข้ามโมดูลที่ใช้อยู่ (`write` ใน Sys กับ File) = error "ambiguous" ต้องเขียน `Module::name`
- **ชื่อชนิดทศนิยม: `float` = 32 บิต, `double` = 64 บิต (แบบ C)** แทน `f32` / `f64` · ชื่อเก่ายังใช้ได้พร้อม warning `[-Wdeprecated]` หนึ่งครั้งต่อโปรแกรม · (`f8` ยังตัดออก) · spec ข้อเก่าที่เขียน `f32`/`f64` ให้อ่านเป็น `float`/`double`
- **ลำดับงาน:** ฐานภาษาก่อน (List/Map ด้วย generics, lambda ง1, อนุมานชนิด generic) แล้วค่อย Phase 5.5 ประสิทธิภาพ (ผู้ใช้: "ประสิทธิภาพรอฐานเสร็จก่อน จะได้แก้ ไม่ใช่มารอก่อนฐาน")

## 46. ข้อตัดสินใจของผู้ใช้ (2026-10-09) — คอลเลกชัน (ตอบข้อ 40/45)

- **struct ที่มี method `free(self)`:** คอมไพเลอร์เรียกให้เองตอนจบบล็อกของตัวแปร local (ทุกทางออก: จบบล็อก, `return`, `break`, `continue`) — เป็นข้อยกเว้นของข้อ 39.6 ที่เคยว่า "ไม่มี RAII ทั่วไป" ผู้ใช้อนุมัติแล้ว · เพื่อไม่ให้ปล่อยซ้ำ: struct แบบนี้ **คัดลอกไม่ได้** (กำหนดจากตัวแปรอื่น/ส่งเข้าฟังก์ชันแบบค่า/คืนแบบค่า = error) ใช้พอยน์เตอร์แทน
- **List = `T[]` / `String[]` เดิม** + เมธอด `insert remove sort contains index_of` · **`Map<K,V>`:** `put get has remove len free` (`get` ไม่เจอ = throw) · **`Set<T>`:** `add has remove len free` · key เป็น int/char/String/พอยน์เตอร์ได้
- **วนอ่าน:** มี **ทั้งสองแบบ** — `for i in a..b` (ตัวเลข) และ `for x in list { }` (x เป็นสำเนาของแต่ละสมาชิก; `Map` ใช้ `for k in m.keys()`)

## 47. ข้อเสนอ (ยังไม่ล็อก — รอผู้ใช้เลือก): รูปแบบ `import` และที่ค้นหาไฟล์

ตอนนี้: `import std` / `import cpu` (โมดูลในตัว), `import "name"` (หา `name.j` แล้ว `name.jk` ข้างไฟล์ที่ import แล้วตามด้วยโฟลเดอร์ `-I dir`)

ข้อเสนอ (เหมือนแนวคิด `#include` ของ C):
- **`import "file"`** — ไฟล์ของโปรเจกต์: หาจากโฟลเดอร์ของไฟล์ที่เขียน import ก่อน แล้วตามด้วยโฟลเดอร์ที่ให้ด้วย `-I`
- **`import <name>`** — ไลบรารี: ไม่หาในโฟลเดอร์โปรเจกต์ ค้นตามลำดับ (1) โมดูลในตัว (`std`, `cpu`) (2) โฟลเดอร์ `-I` (3) ตัวแปรสภาพแวดล้อม `J2K_PATH` (คั่นด้วย `:`) (4) `~/.j2k/lib` (5) โฟลเดอร์ `lib/` ข้างตัว `jcmp` ที่ติดตั้ง
- `import std` แบบไม่มีเครื่องหมาย: ยังใช้ได้ช่วงเปลี่ยนผ่าน (เตือน) แล้วค่อยบังคับเป็น `import <std>`

ทางเลือกสำหรับ "หานอกโฟลเดอร์": (ก) `-I dir` อย่างเดียว (ง่ายสุด) (ข) `-I` + `J2K_PATH` + `~/.j2k/lib` (แนะนำ: ตั้งค่าครั้งเดียวใช้ได้ทุกโปรเจกต์) (ค) ไฟล์ตั้งค่าโปรเจกต์ (เช่น `j2k.toml`) — ทำเมื่อมี package manager

## 48. ข้อตัดสินใจของผู้ใช้ (2026-10-09) — ตอบข้อ 47 + แผน package manager

- **`import <name>` = ไลบรารี, `import "file"` = ไฟล์ของโปรเจกต์** ตามข้อเสนอข้อ 47 (ผู้ใช้ตอบ "ได้") · ลำดับค้นหาของ `<name>`: `-I` → `J2K_PATH` → `~/.j2k/lib` → `lib/` ข้างตัว `jcmp` · ทำใน jcmp แล้ว (0.7.0)
- **เปลี่ยนชื่อ `std` เป็น `stdlib`:** `import <stdlib>`, `using stdlib`, `using stdlib::math` · ชื่อเก่ายังใช้ได้พร้อม warning · `cpu` คงชื่อเดิม (`import <cpu>`)
- **แผนเพิ่ม (ยังไม่ทำ): ตัวจัดการแพ็กเกจ `jget`** คล้าย pip — ดูรายละเอียดและข้อเสนอใน docs/roadmap.md หัวข้อ "Phase 7"

## 49. ข้อตัดสินใจของผู้ใช้ (2026-10-09) — ต่อจากข้อ 48

- **`#import` บังคับมี `#`:** `#import <stdlib>`, `#import "file"` (เหมือน `#define`) · ช่วงเปลี่ยนผ่าน (0.8.0) `import` แบบไม่มี # ใช้ได้พร้อม warning `[-Wimport]` เวอร์ชันหน้าเป็น error
- **`cout` / `cin` รับทุกชนิดรวมทศนิยม — เลิก `coutf` / `cinf`** (ชื่อเก่ายังใช้ได้พร้อม warning) · ข้อ 15 เดิมที่ให้แยก `coutf` ถือว่าถูกแทนที่ · การพิมพ์ทศนิยม 6 หลักคงเดิม
- **`jget`:** คำสั่งติดตั้งคือ `jget install <ชื่อ>` (เช่น `jget install cv2`) · ข้ออื่นของ roadmap Phase 7 (`owner/name`, ดัชนีบน GitHub, ลายเซ็น) **ผู้ใช้ให้รอก่อน**
- **forward use (เรียกฟังก์ชันก่อนประกาศ):** เป็นไปตามข้อ 16 (คอมไพเลอร์สแกนทั้งไฟล์) จึงไม่ต้อง declare และไม่เตือน — ต่างจาก C ที่ต้องประกาศก่อนใช้

## 50. ข้อตัดสินใจของผู้ใช้ (2026-10-09) — lambda ง1

- **lambda แบบไม่จับตัวแปร, เขียนชนิดครบ:** `(int a, int b) -> int { return a + b; }`, `() -> void { ... }` (ผู้ใช้เลือกแบบนี้จากตัวเลือก `(a, b) => a + b` / `fn(a, b) a + b` / `|a, b| a + b`) · ผลเป็น function pointer · ใช้ตัวแปรข้างนอกไม่ได้ (เป็น error "unknown name … a lambda cannot use the variables around it") · ทำใน jcmp แล้ว (0.9.0)
- **เลขเวอร์ชัน:** ห้ามถึง 1.0 จนกว่าจะเต็มประสิทธิภาพ (ดู PLAN.md)

- **แก้ข้อ 50 (2026-10-09):** ผู้ใช้ชี้ว่า roadmap ข้อ 8.23 ตัดสินไว้แล้วว่าการประกาศฟังก์ชันเป็นแบบ C++ **ไม่มี `->`** (ชนิดผลลัพธ์นำหน้า) — lambda จึงเขียนเหมือนฟังก์ชันที่ไม่มีชื่อ: `int(int a, int b) { return a + b; }`, `void() { ... }` · แบบ `(int a, int b) -> int { ... }` ของ 0.9.0 ยังใช้ได้พร้อม warning `[-Wdeprecated]` · (ผมไม่ได้อ่านข้อ 8.23 ก่อนเสนอตัวเลือก — ต่อไปจะเช็ค roadmap/syntax-design ก่อนเสนอ syntax)

## 51. ข้อตัดสินใจของผู้ใช้ (2026-10-09) — อนุมานชนิดตอนเรียก generic (ต่อจากข้อ 41)

- เรียก `largest(3, 9)` โดยไม่เขียน `<T>` ได้ — คอมไพเลอร์ดูชนิดของอาร์กิวเมนต์แล้วหา T · `largest<int>(3, 9)` ยังใช้ได้
- **ตัวเลขลอยๆ:** ไม่มีจุด = `int`, มีจุด = `double`; ตัวเลขลอยๆ ปรับตามตัวแปรข้างๆ (`largest(3, n)` โดย n เป็น `i32` ได้ T = `i32`)
- **ชนิดไม่ตรงกัน** (`largest(1, 2.5)`) = error (ไม่ยกชนิดให้เอง) ตามกฎเข้ม
- **struct generic ไม่อนุมาน:** ใช้ `Box<int> b = {5};` เสมอ (ภาษาไม่มี constructor แบบเรียกชื่อ — ข้อ 9)
- **`T[]` / `T name[]`:** อนุมานจากชนิดสมาชิกของอาร์เรย์ที่ส่งเข้ามา
- **`T^`:** อนุมานจาก `@ตัวแปร`, ตัวแปรที่เป็นพอยน์เตอร์ และสตริง literal (`char`); นิพจน์อื่น = error ให้เขียน `<T>` เอง
- **T ที่ไม่อยู่ในพารามิเตอร์** (`T make<T>()`): เขียน `make<int>()` เสมอ — ถ้าลืมจะ error "cannot work out T"
- ถ้ามีฟังก์ชันธรรมดาชื่อเดียวกัน ฟังก์ชันธรรมดาชนะ

## 52. ข้อตัดสินใจของผู้ใช้ (2026-10-09) — แบบจำลองข้อผิดพลาด (ดู docs/design/01-errors.md)

- **ทางเลือก B:** `Option<T>` / `Result<T,E>` / `?` ใช้ร่วมกับ `try/catch` (ยกเลิกข้อ "ไม่มี Result" ของ roadmap 8.3 เพราะตอนนี้มี generics แล้ว)
- **enum ที่มีข้อมูล แบบ (i):** `enum class Shape { Circle(double r), Rect(double w, double h), Empty };` · สร้างค่า `Shape::Rect(2.0, 3.0)`
- **`switch` แกะค่าแบบ ก:** `Shape::Rect(w, h):` ตั้งชื่อตัวแปรตามลำดับ (เป็นสำเนา), `_` = ไม่สน
- **ตัวต่อ error:** `expr?` ต่อท้ายนิพจน์ (Result → คืน Err ออกจากฟังก์ชันทันที; Option → คืน None)
- **ชนิด error มาตรฐานของ stdlib:** struct `Error { kind, message }` (ตีความจากคำตอบ "ตามเลย")
- **`defer`:** ความหมายแบบ Zig (รันตอนออกบล็อกด้วยค่าตัวแปรขณะนั้น, เรียงย้อนกลับ, ทุกเส้นทางรวม `return`/`break`/`continue`/`throw`) · เขียนได้ทั้ง `defer stmt;` และ `defer { ... }`
- **บั๊กของระบบ** (หารศูนย์, index เกินขอบ, null, ฟังก์ชันจบโดยไม่ return) = **panic ที่จับด้วย `try/catch` ไม่ได้** ตายพร้อมข้อความ (stack trace ตามมาทีหลัง) · ช่วงเปลี่ยนผ่านเตือนก่อน

## 53. ข้อตัดสินใจของผู้ใช้ (2026-10-08) — UTF-8 ของ String

- **เมธอดแยกชื่อ** (ผู้ใช้เลือกจากตัวเลือก; `s.len` / `s[i]` ยังเป็นไบต์ตามเดิม): `s.count()` = จำนวนตัวอักษร (code point) · `s.chars()` = `String[]` ตัวอักษรละหนึ่ง (ใช้กับ `for c in s.chars()`) · `s.char_at(i)` = ตัวอักษรที่ i เป็น `String` (นอกช่วง = panic)
- `s.upper()` / `s.lower()` รู้จัก Latin-1, Latin Extended-A, Greek, Cyrillic (ภาษาไทยไม่มีตัวพิมพ์เล็ก/ใหญ่ จึงไม่เปลี่ยน)

## 54. หลักการออกแบบ "กฎ 3 ตัวตาย" (ผู้ใช้ 2026-10-08)

ทุกตัวเลือกด้านไวยากรณ์/ไลบรารีต้องถูกประเมินด้วยสามข้อ (เพื่อทั้งคนทำภาษาและคนใช้): (1) **แกะแนวทาง** — ดูว่าภาษาอื่นทำอย่างไรและยืมแนวที่พิสูจน์แล้ว (2) **คนเข้าใจง่าย ลดเวลา** (3) **เครื่องเข้าใจดี** — แยกวิเคราะห์ง่าย ไม่กำกวม ไม่มีต้นทุนซ่อน · ผู้ใช้เป็นคนตัดสินใจเลือก

## 55. เวกเตอร์ (ผู้ใช้ 2026-10-08) — เป้าหมายการเขียน

- **ค่าเริ่มต้นใช้วงเล็บปีกกา** ตามการเริ่มต้น struct ที่มีอยู่: `vec pos = {1.0, 2.0, 3.0};` (ผู้ใช้เลือกจาก 3 แบบ; ไม่ใช้ `vec pos = 1.0, 2.0, 3.0;` เพราะชนกับการประกาศหลายตัวแบบ C ในอนาคต)
- **เป้าหมายที่ผู้ใช้เสนอ:** `using vector;` แล้วเขียน `pos += vel * dt;` (เขียนง่ายเพราะคนทำเกมเขียนสูตรเวกเตอร์ทั้งวัน)
- **การนำเข้า (ผู้ใช้สั่ง 2026-10-08):** `#import <math>` ครั้งเดียว แล้วเลือกส่วนที่ใช้ด้วย `using math::vector;` / `using math::matrix;` / `using math;` (ทั้งหมด) — ไม่แยก import ต่อส่วน (ลดจำนวน import) · โหลดเฉพาะส่วนที่ using (ไม่ using = ไม่คอมไพล์เข้า) · `using math::...` เขียนนอกฟังก์ชันเท่านั้น
- **ขั้นตอน (ตามกฎ 3 ตัวตาย, ข้อ 54):** ระดับ 1 = ไลบรารี `Vec2/Vec3/Vec4`, `Mat3/Mat4` เป็นเมธอดธรรมดา (ทำแล้วใน `std/vector.j`, `std/matrix.j`; ตัวอย่าง `Vec3` ยังเป็นชื่อตัวใหญ่ รอผู้ใช้ตัดสิน) · ระดับ 2 = operator `+ - * /` และ `+=` กับเวกเตอร์ · ระดับ 3 = swizzle (`v.xy`)
- **ยังรอผู้ใช้ตัดสิน:** วิธีประกาศ operator (ตัวเลือก A–E ใน chat), ชื่อชนิด (`vec`/`vec3` หรือ `Vec3`) และขนาดของ `vec`, ชนิดสมาชิก (`double`/`float`), swizzle (`xyzw`/`rgba`)

### 55.1 คำตอบของผู้ใช้ (2026-10-08)
- **ชื่อชนิดใช้ `vec` และให้คอมไพเลอร์นับจำนวนค่าใน `{ }`:** `vec pos = {1.0, 2.0, 3.0};` เป็นเวกเตอร์ 3 ช่อง (ชื่อ `Vec2/Vec3/Vec4` ตัวใหญ่ใน 0.9.18–0.9.19 เป็นของชั่วคราว)
- **swizzle ต้องมี และรองรับทั้ง `xyzw` และ `rgba`** (เช่น `pos.xy`, `col.rgb`)
- ผู้ใช้มีโปรเจกต์จริงที่จะทำเมื่อภาษานิ่งแล้ว และอาจให้ดูคร่าวๆ (ใช้เป็นเป้าหมายการออกแบบ — ดู [[long-term-direction]])
- **ยังไม่ได้ตัดสิน:** การเขียนขนาดชัดเจนเมื่อไม่มีค่าให้นับ (พารามิเตอร์/ฟิลด์) · วิธีประกาศ operator (A–E)

### 55.2 ข้อตัดสินใจของผู้ใช้ (2026-10-08, จากตัวเลือกใน chat)
- **ขนาดที่เขียนชัดเจน:** `vec2` `vec3` `vec4` (ต่อเลขท้ายชื่อ แบบ GLSL) ใช้กับพารามิเตอร์/ฟิลด์/ค่าที่คืน · `vec` ไม่มีเลขใช้ได้เมื่อมีค่าให้นับ (`vec pos = {1.0, 2.0, 3.0};`)
- **operator แบบ C (Kotlin):** เมธอดที่มีคำ `operator` นำหน้า เช่น `operator vec3 add(self, vec3 o) {...}` · `a + b` = `a.add(b)`, `-` = `sub`, `*` = `mul`, `/` = `div`, `==` = `eq`, `!=` = ไม่ `eq`, `a += b` = `a = a.add(b)` · เฉพาะ struct · ขอบเขตแบบจำกัด (ไม่สร้างเครื่องหมายใหม่ ไม่ดัดแปลงชนิดในตัว) · `2.0 * v` (สเกลาร์ทางซ้าย) ยังไม่รองรับในรอบแรก

### 55.3 สถานะการทำ
- ✅ 0.9.20: ชื่อ `vec2/3/4`, `mat3/4` ตัวเล็ก · `operator` + `add sub mul div eq` + `+= -= *= /=`
- ✅ 0.9.22: `vec pos = {1.0, 2.0, 3.0};` (นับจำนวนค่า) · swizzle `xyzw`/`rgba` (หลายตัวอักษร = อ่านอย่างเดียว; ตัวเดียวกำหนดค่าได้)
- ⏳ `-v` (unary) · `m * v` (ต้องมีการเลือกเมธอดตามชนิดอาร์กิวเมนต์) · `2.0 * v`

## 56. ลิสต์ค่าของ array และเงื่อนไขไม่มีวงเล็บ (2026-10-08)
- **`T a[N] = {v0, v1, ...};`** (ในฟังก์ชัน: ค่าเป็นนิพจน์ได้; ตัวแปร global: ค่าคงที่เท่านั้น) · `T a[] = {...}` ขนาดนับจากจำนวนค่า · ค่าที่ไม่ใส่เป็น 0 (ภายใน 64 ตัว) · 1 มิติ, ไม่ใช่ struct · สอดคล้องกับ `Point p = {1, 2};` · ข้อเสนอจากคำถามของผู้ใช้ (ความเห็นจาก AI อื่น: ควรสม่ำเสมอกับ struct) — **ผู้ใช้ยืนยันแล้ว (2026-10-08, "1 ยืนยัน")**
- **เงื่อนไขไม่มีวงเล็บ** (`if x { }`): `{` ปิดเงื่อนไขได้เสมอ เพราะนิพจน์ไม่มีรูปแบบที่ต่อด้วย `{` (ลิสต์ค่า `{...}` ใช้ได้เฉพาะหลัง `=` ของการประกาศ) · เขียนไว้ใน LANGUAGE.md

### 55.4 Ampliacion (2026-10-08, ทำเอง ไม่เปลี่ยนรูปแบบที่ผู้ใช้เลือก)
- `-v` เรียกเมธอด `operator ... neg(self)` · `2.0 * v` = `v.mul(2.0)` (คูณสเกลาร์สลับที่ได้; เฉพาะ `*`) · `(a + b).f()` เรียกเมธอดต่อจากนิพจน์ในวงเล็บได้ · ยังไม่ทำ: `m * v` (ต้องเลือกเมธอดตามชนิดอาร์กิวเมนต์)

## 57. ข้อเสนอ (ยังไม่ล็อก — รอผู้ใช้เลือก): เขียน `alloc` ให้สั้น อ่านง่าย และเร็ว (2026-10-09)

ที่มา: ผู้ใช้เสนอ `arr[]` (ใช้บอกว่าเปิดใช้ก้อนนี้) หรือ `alloc[p=32]` และให้ **อ่านง่าย สั้น CPU ทำงานเร็ว** · ยังไม่ชัดว่า `p=32` หมายถึงอะไร (ชื่อตัวแปร + ขนาด? ขนาดเป็นไบต์หรือจำนวนตัว?) — ดูคำถามท้ายข้อ

**ตอนนี้ (ผ่านการตกลงแล้ว §39.1/39.6):** `int^ p = (int^)alloc(32);` — ขนาดเป็นไบต์, ต้อง cast จาก `void^`, ต้องคูณ `sizeof` เอง; `int[] x = arr(n);` — ความจุ n ตัว, มี `len/cap`, ปล่อยอัตโนมัติ

| | ตัวอย่าง | ยืมจาก | อ่านง่าย | เครื่องทำเร็ว |
|---|---|---|---|---|
| ก. คงเดิม | `int^ p = (int^)alloc(n * 8);` | C `malloc` | ยาว มี cast และเลข 8 | ขนาดเป็นตัวแปร: ต้องเรียกฟังก์ชันเสมอ |
| ข. ชนิดนำ + นับเป็นตัว | `int^ p = alloc<int>(n);` | Zig `alloc(T, n)`, C++ `new T[n]`, รูปแบบ `Name<args>` ของ generics (§41/51) | ไม่มี cast ไม่มีเลขไบต์ สั้นกว่า | รู้ขนาดและ alignment ตอนคอมไพล์ → ถ้า n เป็นเลขคงที่ คอมไพเลอร์เลือก size class เองและฝังเส้นทางเร็ว (ดึงจาก free list ไม่กี่คำสั่ง ไม่ต้องเรียกฟังก์ชัน) |
| ค. ชนิดมาจากตัวแปรที่ประกาศ | `int^ p = alloc(n);` (n = จำนวนตัว) | Go `make`, Rust `Vec::with_capacity` ที่อนุมานชนิด | สั้นสุด | เหมือนข แต่ **ชนกับของเดิม** (`alloc(n)` เดิมคือไบต์) ต้องเปลี่ยนความหมาย = breaking |
| ง. รูปแบบวงเล็บเหลี่ยมที่ผู้ใช้เสนอ | `alloc[32] p;` หรือ `int^ p = alloc[32];` | การประกาศ array `T a[10]` (§5) | ดูเป็นพวกเดียวกับ array: `[ ]` = ขนาด | เหมือนข ถ้าขนาดเป็นค่าคงที่ |
| จ. เติมศูนย์ | `alloc0<int>(n)` / `zalloc` | Go `make` (ศูนย์เสมอ), `calloc` | ปลอดภัยกว่า (ไม่มี garbage) | ราคา: เติมศูนย์ทุกไบต์ (ทางเลือก: ก้อนใหม่จาก `mmap` เป็นศูนย์อยู่แล้ว) |

หมายเหตุ: ข, ค, ง, จ ไม่เปลี่ยนกฎเจ้าของ/ยืม/ย้าย (§39.6): ตัวแปร local ที่ประกาศจากมันยังเป็นเจ้าของและถูก `free` ให้ · `T[] x = arr(n)` ยังเป็นรูปแบบของ dynamic array (มี `len/cap`) ส่วน `alloc…` เป็นก้อนดิบ

**ข้อเสนอของผม (ไม่ล็อก):** ข `alloc<T>(n)` (+ จ `alloc0<T>(n)`) เพราะไม่ชนของเดิม ใช้รูปแบบ `<T>` ที่ตกลงไว้แล้ว เขียนสั้น ไม่มี cast และให้คอมไพเลอร์ทำเส้นทางเร็วได้ · `alloc(bytes)` เดิมคงไว้เป็นรูปแบบระดับต่ำ

**คำถามให้ผู้ใช้:** (1) `alloc[p=32]` หมายถึงประกาศชื่อ `p` พร้อมขนาด 32 ใช่ไหม และ 32 คือไบต์หรือจำนวนตัว? (2) `arr[]` ที่ "บอกว่าเปิดใช้" ต้องการให้แทน `arr(n)` เดิม หรือเป็นเครื่องหมายเพิ่ม? (3) เอา ข, ง หรือแบบอื่น? (4) ก้อนที่ได้ควรเป็นศูนย์เสมอ (ปลอดภัย แพงกว่าเล็กน้อย) หรือ garbage แบบ C (§5)?

### 57.1 คำตอบของผู้ใช้ (2026-10-09) และที่ผมตีความ — ยังไม่ล็อก

- ผู้ใช้: `alloc[p=32]` = ประกาศ `p` พร้อมขนาด **ใช่** · `arr[n]` (แทน `arr(n)` ในรูป `[ ]`) · ปิดด้วย `free[p]` (คืนทั้งก้อน) **หรือ** `free[p=16]`
- ที่ยังไม่ชัด (ถามผู้ใช้): (ก) **ชนิดของ `p`** อยู่ที่ไหน (`alloc[p=32]` ไม่มีชนิด) (ข) 32 คือไบต์หรือจำนวนตัว (ค) `free[p=16]` หมายถึงอะไร: **ค1** ปล่อยก้อน `p` โดยบอกขนาด 16 (เหมือน sized delete ของ C++ / `free` ของ Zig ที่รู้ความยาว: ใช้ตรวจใน `-d` ว่าขนาดตรงกับตอนจอง และเครื่องไม่ต้องอ่านหัวก้อน = เร็วกว่า) · **ค2** หดก้อนให้เหลือ 16 (คืนส่วนที่เกิน; ตัวแปรยังใช้ต่อ) · **ค3** ปล่อยท้ายก้อน 16 ไบต์
- ข้อเสนอของผม (ไม่ล็อก): ชนิดอยู่ซ้ายเหมือนตัวแปรทั่วไป (§3 แบบ C): `int^ p = alloc[4];` และ `int[] x = arr[n];` — ไม่ต้องมีไวยากรณ์การประกาศแบบใหม่ · `free[p]` = ปล่อยทั้งก้อน แล้ว `p` เป็น `null` (เหมือน `free(p)` ตอนนี้) · `free[p=16]` ใช้ความหมาย **ค1** · รูปแบบ `( )` เดิมใช้ได้ต่อ (`alloc(n)`, `free(p)`, `arr(n)`) เพื่อไม่ทำให้โปรแกรมเก่าพัง
- ข้อควรระวังเรื่องการแยกวิเคราะห์: `alloc[` / `free[` / `arr[` ต้องเป็นคำสงวนในตำแหน่งนั้น (ตอนนี้ `alloc` เป็นชื่อฟังก์ชันทั่วไป และ `x[i]` คือการเข้าถึง array) — ทำได้ถ้า `alloc`, `free`, `arr` ที่ตามด้วย `[` ถูกตีเป็นรูปแบบนี้เสมอ (ห้ามมีตัวแปรชื่อ `alloc`/`free`/`arr` ที่เป็น array)

### 57.2 ผู้ใช้ถามต่อ (2026-10-09) — ข้อเสนอของผม ยังไม่ล็อก

1. **ที่วางชนิดของตัวแปร (อีกทางนอกจากชนิดอยู่ซ้าย):** (ก) ซ้าย `int^ p = alloc[4];` (แนะนำ: ตรงกับ §3 แบบ C) · (ข) ในวงเล็บ `alloc[int^ p = 4];` · (ค) ชนิดตามหลัง `alloc[p: int = 4];` (แบบ Rust/Zig — ขัดกับ §3) · (ง) แบบ generics `alloc<int>[p = 4]`
2. **ก้อนใหญ่ที่แบ่งให้หลายที่ใช้ แล้วแต่ละที่คืนส่วนของตัวเองได้ ส่วนที่เหลือยังใช้ต่อ:** มี 3 ความหมายที่ต่างกัน — **P1 สระ/Arena** (จองก้อนใหญ่ครั้งเดียวที่ global; แต่ละที่ขอชิ้นเล็กจากสระ `pool.alloc[4]`, คืนชิ้นของตัวเองด้วย `free[a]` ชิ้นอื่นไม่กระทบ, ปล่อยสระทั้งก้อนทีเดียวตอนจบ) · **P2 แบ่งก้อน (split)** (`p` ถูกแบ่งเป็นสองเจ้าของ; ต้องเขียนหัวก้อนในตำแหน่งกลาง = เสีย 16 ไบต์ต่อชิ้น) · **P3 หดก้อน** (`free[p=16]` คืนส่วนท้าย, `p` เหลือส่วนต้น)
3. **ศูนย์หรือ garbage:** ศูนย์เสมอ = ปลอดภัย แต่เติมศูนย์ทุกไบต์; garbage = เร็วสุด แบบ C (§5 ตกลงไว้แล้วสำหรับ array) — ข้อเสนอ: `alloc[..]` garbage, `arr[..]` ศูนย์ (มี `len`), และรูปศูนย์แยก `alloc0[..]`
4. **dynamic:** `alloc[n]` ที่ n เป็นตัวแปรใช้ได้อยู่แล้ว (ขนาดตอนรัน) · โตอัตโนมัติ = `arr` (`push` เพิ่มความจุเป็นสองเท่า) · ก้อนดิบโตเอง: เสนอ `grow[p=64]` (ขนาดใหม่; ย้ายและคัดลอกถ้าจำเป็น; ก้อนเก่าถูกปล่อย; `p` ชี้ก้อนใหม่)

### 57.3 ข้อตัดสินใจของผู้ใช้ (2026-10-09) — ตอบข้อ 57.2

1. **ชนิดอยู่ในวงเล็บเหลี่ยม (ตัวเลือก ข):** `alloc[int^ p = 32];` ประกาศ `p` พร้อมขนาดในคราวเดียว (ปิดด้วย `free[p];`)
2. **กรณีสระที่ใช้ร่วมกัน (ผู้ใช้บรรยาย):** ก้อนใหญ่ถูกเปิดให้ใช้ (เช่น 32) จาก `import mem` ด้วย `alloc[int^ a = 32];` แล้วแต่ละที่ **เอาชิ้นจาก `a`** (ตัวอย่างที่ผู้ใช้เขียน: `int^ p = a[12];` = เอา 12 ตัวจาก `a` ไปไว้ที่ `p`) ตอนคืนใช้ `free[...]` — **ความหมายเป็นแบบสระ (P1)** · ยังไม่ชัด: ดู 57.4
3. **`alloc[..]` = garbage, `arr[..]` = ศูนย์, `alloc0[..]` = ศูนย์:** ผู้ใช้ตอบ "ได้"
4. **`grow[p=64]`** (ขนาดใหม่ของก้อนดิบ): ผู้ใช้ตอบ "ได้"

### 57.4 ยังไม่ล็อก — รอผู้ใช้ยืนยัน (ผมเสนอ)

`a[12]` มีความหมายอยู่แล้วว่า **สมาชิกตัวที่ 12 ของ `a`** (§5/§35) ถ้า `a[12]` แปลว่า "เอาชิ้นขนาด 12" ด้วย ทั้งผู้อ่านและคอมไพเลอร์จะแยกไม่ออก (ต้องรู้ว่า `a` เป็นสระ) · ทางเลือกสำหรับ "เอาชิ้นจากสระ":
- ก. `int^ p = a.take[12];` (เมธอดของสระ ชัดเจน อ่านออกทันที)
- ข. `alloc[int^ p = a[12]];` (ใช้รูป `alloc[...]` เดียวกัน โดยแหล่งคือสระ `a` — `alloc` ที่มีแหล่งในวงเล็บ ไม่ชนกับการ index)
- ค. `int^ p = a[0..12];` (ช่วง/slice แบบ Go/Python: ไม่ชนกับ index แต่หมายถึงมุมมอง ไม่ใช่การโอนสิทธิ์)
- คืนชิ้น: `free[p];` (คืนให้สระที่ให้มา) · คืนทั้งสระ: `free[a];`

### 57.5 ผู้ใช้เลือก ข (ใช้รูป `alloc[...]`) และเสนอเครื่องหมายโอน `>>` (2026-10-09) — ยังไม่ล็อก

- ผู้ใช้เขียน: `alloc[int^ a >> a[12]]` ("ย้ายจาก a มาไว้แบบนี้") — ชื่อ `a` ซ้ำสองที่ ผมอ่านว่า `alloc[int^ p >> a[12]]` (ประกาศ `p` แล้วโอน 12 ตัวจากสระ `a`) แต่ **ทิศทางของ `>>` ยังไม่ชัด** (ดู 57.6)
- ข้อสังเกตของผม: เครื่องหมายโอนที่ชัดเจนช่วยได้จริง เพราะ `alloc[int^ a = 32]` สร้าง `int^` ธรรมดา — คอมไพเลอร์แยกไม่ออกว่า `a` เป็น "สระ" ถ้าเขียน `alloc[int^ p = a[12]]` (กำกวมกับ index); ถ้ามีเครื่องหมายโอน (`>>`, `<<`, หรือคำ `from`) แหล่งจึงชัดทั้งคนและเครื่อง และตรงกับเรื่อง "ย้ายสิทธิ์" ของ §39.6

### 57.6 ทางเลือกทิศทาง (ผมเสนอ)
| แบบ | ตัวอย่าง | อ่านว่า | ยืมจาก |
|---|---|---|---|
| 1 | `alloc[int^ p << a[12]];` | p รับมาจาก a (ลูกศรชี้เข้าหา p) | `cout << x` ของ C++ ที่ลูกศรชี้ไปปลายทาง |
| 2 | `alloc[a[12] >> int^ p];` | เอา 12 จาก a ไปไว้ที่ p (ลูกศรชี้ไปปลายทาง) | `cin >> x`, shell `>` |
| 3 | `alloc[int^ p >> a[12]];` (ตามที่ผู้ใช้เขียน) | ลูกศรชี้ออกจาก p ทั้งที่ข้อมูลไหลเข้า p — **ทิศสวนกับที่ข้อมูลไหล** | — |
| 4 | `alloc[int^ p from a[12]];` | ภาษาอังกฤษ | SQL `FROM` |
- ข้อควรระวัง: `<<`/`>>` เป็นตัวดำเนินการเลื่อนบิตและสตรีม `cout <<` อยู่แล้ว — ในวงเล็บ `alloc[...]` ไม่ชนกัน แต่ผู้อ่านต้องรู้บริบท

### 57.7 ข้อตัดสินใจของผู้ใช้ (2026-10-09) — ทิศของเครื่องหมายโอน

ผู้ใช้เลือก **แบบ 2:** `alloc[a[12] >> int^ p];` อ่านว่า "เอา 12 ตัวจากสระ `a` ไปไว้ที่ `p`" (ลูกศรชี้ไปปลายทาง) · ผลของข้อ 57.3 – 57.7 รวมกัน:
```
alloc[int^ a = 32];          // จอง 32 ตัว (garbage)           free[a];  // คืนทั้งก้อน
alloc0[int^ z = 32];         // จอง 32 ตัว เป็นศูนย์
int[] x = arr[n];            // dynamic array ความจุ n เป็นศูนย์ มี len
grow[a = 64];                // ก้อนดิบโตเป็น 64 ตัว (ย้าย/คัดลอกถ้าจำเป็น)
alloc[a[12] >> int^ p];      // เอา 12 ตัวจากสระ a ไปไว้ที่ p
```
รูป `( )` เดิม (`alloc(n)`, `free(p)`, `arr(n)`) ใช้ได้ต่อ

### 57.8 ทำใน jcmp แล้ว (0.9.63) — ตามข้อ 57.3 – 57.7 (สิ่งที่ผมเลือกเองตอนทำ ผู้ใช้แก้ได้)

- รูปที่ใช้ได้: `alloc[int^ p = n]` · `alloc0[int^ p = n]` · `alloc[a[n] >> int^ p]` · `free[p]` · `free[p = n]` · `grow[p = n]` · `arr[n]` — n คือ **จำนวนตัว** (คอมไพเลอร์คูณขนาดชนิดเอง) · ตัวแปรที่ประกาศด้วย `alloc[..]` เป็นเจ้าของ (ปล่อยอัตโนมัติ) เหมือน `alloc(...)` เดิม · รูป `( )` เดิมใช้ได้ต่อ
- ถ้ามีตัวแปรชื่อ `alloc`/`alloc0`/`free`/`grow`/`arr` อยู่ `[` หลังมันเป็น index ตามปกติ
- **สระ:** ก้อนที่ได้จาก `alloc[..]` เป็นสระได้ ชิ้นที่เอา (`alloc[a[n] >> int^ p]`) มีหัวชิ้น 16 ไบต์ของตัวเอง · `free[p]` ของชิ้นคืนเฉพาะชิ้นนั้น (ชิ้นที่เอาล่าสุดคืนที่ให้สระจริง ชิ้นกลางเป็นที่ว่างจนกว่าจะคืนสระ) · `free[a]` ปล่อยทั้งสระ · ถ้าสระไม่พอ ผลเป็น `null`
- `free[p = n]`: ตรวจเฉพาะ build `-d` ว่าก้อนจุ n ตัวได้ · `grow[p = n]`: ก้อนใหม่ + คัดลอก + ปล่อยก้อนเก่า (ถ้าไม่มีหน่วยความจำ `p` คงเดิม)

## 58. ข้อเสนอ (ยังไม่ล็อก — รอผู้ใช้เลือก): ให้ภาษารู้จัก register (2026-10-09)

ที่มา: ผู้ใช้ "อยากให้ภาษารู้จัก register ด้วย" — ยังไม่ชัดว่าหมายถึงแบบไหน จึงเสนอทางเลือกที่ต่างกัน (เลือกได้หลายข้อ)

| | ตัวอย่าง (เป็นแค่ตัวอย่าง ไม่ใช่ syntax ที่เลือก) | ใช้ทำอะไร | ยืมจาก | ข้อดี | ข้อเสีย |
|---|---|---|---|---|---|
| ก. คำใบ้ `register` | `register int i = 0;` | บอกคอมไพเลอร์ว่าตัวนี้ร้อน ให้อยู่ใน register เสมอ | C | สั้น คนรู้จัก | คอมไพเลอร์สมัยใหม่จัดเองดีกว่าคน; ถ้าทำเป็น "บังคับ" ต้องมี error เมื่อทำไม่ได้ และห้ามเอาที่อยู่ (`@i`) |
| ข. ผูกกับ register ตัวเจาะจง | `int x @ x19;` | เขียน driver/OS ที่ต้องรู้ว่าค่าอยู่ที่ไหน | GCC `asm("x19")`, Zig | คุมได้ละเอียด | ผูกกับ ARM64 (ไม่พกพา) |
| ค. assembly แทรก | `asm { add x0, x0, #1 }` + บอกว่าอ่าน/เขียน register ไหน | kernel/bootloader/คำสั่งพิเศษ | C, Rust `asm!`, Zig | จำเป็นสำหรับ OS | ผูกกับเครื่อง; ต้องมีกฎกันชนกับ register ที่คอมไพเลอร์ใช้ |
| ง. register ของระบบ | `Sys::read(TTBR0)` / `write(...)` | การเขียน OS (ตารางหน้า, interrupt) | Rust cortex-m | ปลอดภัยกว่า asm ดิบ | ต้องมีรายการ register ต่อเครื่อง |
| จ. ชนิดที่อยู่ใน SIMD register | `vec3`/`vec4`/`f32x4` ให้อยู่ใน q-register และใช้ NEON | เกม/กราฟิก/คณิตศาสตร์ (ต่อจาก §55) | GLSL, Rust `std::simd`, Zig `@Vector` | เร็วจริงกับ `vec` ที่คุณออกแบบไว้ | ต้องมี IR และ SSA ก่อนจึงจะทำดี |
| ฉ. รายงาน/คำใบ้ผลลัพธ์ | `jcmp -regs` บอกว่าตัวแปรไหนอยู่ register ไหน, ตัวไหนล้นลง stack | ปรับความเร็ว | — | ไม่เปลี่ยนภาษา | ไม่ใช่ฟีเจอร์ภาษา |

### 58.1 ผู้ใช้ตอบ (2026-10-09): "เช่น asm จะมี x0–x31 เราอยากให้ j2k เข้าถึงได้" — ข้อเสนอ ยังไม่ล็อก

ความหมายที่ผมเข้าใจ: โค้ด J2K อ่าน/เขียน register ของเครื่อง `x0`–`x31` ได้เหมือนภาษา assembly · ปัญหาที่ต้องตอบก่อน: คอมไพเลอร์ใช้ register เหล่านี้เองอยู่แล้ว (`x0`–`x17` ชั่วคราว, `x19`–`x25`/`d8`–`d15` เก็บตัวแปร, `x27` บล็อกเธรด, `x28` ที่อยู่ global, `x29` frame, `x30` ตัวกลับ, `sp`) ถ้าให้อ่านเขียนได้ตรง ๆ ทุกที่ ค่าจะถูกคอมไพเลอร์ทำลายระหว่างบรรทัด

| | ตัวอย่าง (ไม่ใช่ syntax ที่เลือก) | หลักการ | ข้อดี | ข้อเสีย |
|---|---|---|---|---|
| 1. ชื่อ register เป็นตัวแปรพิเศษ | `x0 = 5; int a = x1;` | อ่าน/เขียนได้ทุกที่ | สั้นสุด | ไม่ปลอดภัย: ค่าถูกคอมไพเลอร์ทับระหว่างบรรทัด; ใช้ได้จริงเฉพาะในฟังก์ชัน "เปลือย" (naked) |
| 2. บล็อก asm ที่บอกเข้า/ออก/ที่ถูกทำลาย | `asm { mov x0, #5; svc 0 } in(x8 = n) out(r = x0) clobber(x1)` | ใน `{ }` เขียน assembly; นอกบล็อกบอกว่าอ่านค่าไหน เขียนค่าไหน register ไหนถูกทำลาย | ปลอดภัย: คอมไพเลอร์รู้ว่าอะไรเสี่ยงแล้วเก็บ/คืนให้ | ต้องเรียนไวยากรณ์เพิ่ม; ใช้ได้เฉพาะ ARM64 (ต้องมีชื่อ target เมื่อมีหลายเครื่อง) |
| 3. ฟังก์ชันเปลือย | `naked void start() { asm { ... } }` | ฟังก์ชันที่คอมไพเลอร์ไม่เพิ่มอะไรเลย (ไม่มี prologue/epilogue) | จำเป็นสำหรับ bootloader/ตัวจัดการ interrupt | ผู้เขียนรับผิดชอบทุกอย่าง |
| 4. ผูกตัวแปรกับ register | `int r @ x19;` | ตัวแปรหนึ่งตัวอยู่ใน register นี้ตลอด | คุมได้ละเอียด ใช้กับ 2 ได้ | ชนกับตัวจัดสรร register ต้องกันตัวนั้นออกจากการจัดสรร |
| 5. ฟังก์ชันอ่าน/เขียนในตัว | `Reg::get(0)`, `Reg::set(0, v)` | เป็นฟังก์ชันของ library | ไม่เพิ่มคำสงวน | ปัญหาเดียวกับ 1 ถ้าใช้นอก naked |

ผมเสนอ **2 + 3** (และ 4 เป็นส่วนเสริม): การเข้าถึง register จริงเกิดเฉพาะใน `asm { }` ที่บอก in/out/clobber ชัด และใน `naked` · ฟังก์ชันที่มี asm จะไม่ถูกจัดสรร register อัตโนมัติ (ปลอดภัยกว่า) · ชื่อ register ภายใน: `x0`–`x30`, `sp`, `xzr` (ตรงกับ assembler ในตัวคอมไพเลอร์) และ `mrs/msr` สำหรับ register ของระบบ (เมื่อ assembler รองรับ) · เมื่อมี ARM32/x86_64 ใช้ `asm[arm64] { }` / `asm[x86_64] { }` เลือกตามเครื่อง

### 58.2 ตัวอย่างให้เลือก (2026-10-09) — เขียนเป็น mock-up ยังไม่มีใน compiler และยังไม่ล็อก

สามแบบ: **A** แบบ C/GCC (ข้อความ assembly ในสตริง + `:` สามช่อง) · **B** แบบ Rust (ตั้งชื่อตัวถูกดำเนินการในข้อความ) · **C** แบบที่ผมเสนอ (บล็อก `asm { }` + `in/out/clobber` ตั้งชื่อตัวแปร)

**ตัวอย่าง 1 — ออกจากโปรแกรมด้วย system call** (ใช้: เรียกระบบปฏิบัติการตรง ๆ โดยไม่ผ่าน library)
```
A:  asm volatile("mov x8, 93\n svc 0" : : "r"(code) : "x0", "x8");        // ต้องใส่ code ใน x0 เอง (ผิดง่าย)
B:  asm!("mov x8, 93", "svc 0", in("x0") code);
C:  asm { mov x8, #93;  svc #0 }  in(x0 = code)  clobber(x8)
```
**ตัวอย่าง 2 — นับศูนย์นำหน้า (`clz`)** (ใช้: คำสั่งที่เร็วมากแต่ภาษายังไม่มีตัวดำเนินการนี้ ใช้ในการบีบอัด, ตารางแฮช, หาบิตแรกที่เป็น 1)
```
A:  asm("clz %0, %1" : "=r"(n) : "r"(x));
B:  asm!("clz {0}, {1}", out(reg) n, in(reg) x);
C:  int n;   asm { clz n, x }  in(x)  out(n)          // ใช้ชื่อตัวแปรตรง ๆ คอมไพเลอร์เลือก register ให้
```
**ตัวอย่าง 3 — อ่านตัวนับเวลาของ CPU** (ใช้: วัดความเร็วละเอียดมาก, OS ตั้งเวลา; register ของระบบ `cntvct_el0`)
```
A:  asm volatile("mrs %0, cntvct_el0" : "=r"(t));
B:  asm!("mrs {0}, cntvct_el0", out(reg) t);
C:  int t;   asm { mrs t, cntvct_el0 }  out(t)
```
**ตัวอย่าง 4 — กั้นลำดับหน่วยความจำ** (ใช้: เธรดและ OS ให้การเขียนของ CPU หนึ่งเห็นพร้อมกันกับอีกตัว; ไม่มีค่าเข้า/ออก)
```
A:  asm volatile("dmb ish" ::: "memory");
B:  asm!("dmb ish", options(nostack));
C:  asm { dmb ish }  memory                                // คำว่า memory = คอมไพเลอร์ห้ามสลับลำดับอ่าน/เขียนข้ามจุดนี้
```
**ตัวอย่าง 5 — หมุนบิต (`ror`)** (ใช้: แฮชอย่าง SHA-256, เข้ารหัส — เร็วกว่าใช้ shift สองครั้งแล้ว or)
```
A:  asm("ror %0, %1, #7" : "=r"(y) : "r"(x));
B:  asm!("ror {0}, {1}, #7", out(reg) y, in(reg) x);
C:  asm { ror y, x, #7 }  in(x)  out(y)
```
**ตัวอย่าง 6 — จุดเริ่มของโปรแกรมที่ไม่มีอะไรเตรียมให้ (bootloader / kernel)** (ใช้: ตั้ง stack เอง แล้วเรียก `main`; ฟังก์ชันนี้ไม่มี prologue/epilogue)
```
A:  __attribute__((naked)) void start() { asm volatile("ldr x0, =stack_top\n mov sp, x0\n bl main\n 1: wfe\n b 1b"); }
B:  #[naked] unsafe extern "C" fn start() { naked_asm!("ldr x0, =stack_top", "mov sp, x0", "bl main", "1: wfe", "b 1b"); }
C:  naked void start() { asm { ldr x0, =stack_top;  mov sp, x0;  bl main;  loop: wfe;  b loop } }
```

### 58.3 แกะภาษาอื่นตามกฎ 3 ตัวตาย (ผู้ใช้ 2026-10-09: "ต้องแกะ — อ่านง่าย เข้าใจง่าย สะดวก") — ข้อเสนอ ยังไม่ล็อก

ภาษาที่ดูแล้ว (เขียนงานเดียวกัน: `n = clz(x)`):
| ภาษา | รูปแบบ | อ่านง่าย | สะดวก | หมายเหตุ |
|---|---|---|---|---|
| C/C++ (GCC) | `asm("clz %0, %1" : "=r"(n) : "r"(x));` | ต่ำ (สตริง, `%0`) | ต่ำ (ต้องบอกเข้า/ออกเอง) | ตรวจ syntax ตอนคอมไพล์ไม่ได้ |
| Rust | `asm!("clz {0}, {1}", out(reg) n, in(reg) x);` | กลาง | กลาง | ตั้งชื่อดีกว่า C แต่ยังเป็นสตริง |
| Zig | เหมือน GCC แต่ตั้งชื่อตัวถูกดำเนินการได้ | กลาง | กลาง | — |
| MSVC (x86) | `__asm { clz n, x }` ใช้ชื่อตัวแปรตรง ๆ | สูง | สูง | แต่ไม่รองรับ ARM64/x64 แล้ว |
| **D** | `asm { clz n, x; }` ใช้ชื่อตัวแปรตรง ๆ **คอมไพเลอร์เข้าใจ asm เอง** | สูง | สูง | ไม่ต้องบอก in/out: คอมไพเลอร์ดูคำสั่งว่าตัวไหนเขียน ตัวไหนอ่าน |
| Jai | `#asm { clz n, x; }` ใช้ชื่อตัวแปรตรง ๆ | สูง | สูง | แนวเดียวกับ D |
| Delphi/Pascal | `asm ... end` ใช้ชื่อตัวแปรตรง ๆ | สูง | สูง | — |
| Go | ไฟล์ `.s` แยก (Plan 9 asm) | ต่ำ | ต่ำ | ต้องเขียนแยกไฟล์ |

ข้อสรุป: แบบที่ **อ่านง่ายและสะดวกที่สุด** คือแบบ D/Jai — เขียน assembly ในบล็อก `asm { }` ใช้ **ชื่อตัวแปรของโปรแกรมตรง ๆ** และให้คอมไพเลอร์ **อนุมานเอง** ว่า อ่านอะไร เขียนอะไร register ไหนถูกทำลาย (เพราะ assembler ของเราเองมีตารางว่าแต่ละคำสั่งเขียน/อ่านตัวถูกดำเนินการไหน) — จึงไม่ต้องเขียนรายการ `in/out/clobber` เหมือนข้อเสนอเดิมใน 58.1 (เก็บไว้เป็นทางเลือกเสริมเมื่ออนุมานไม่ได้)

ข้อเสนอ (ยังไม่ล็อก):
```
int n;   asm { clz n, x }                       // n ถูกเขียน (ออก), x ถูกอ่าน (เข้า): อนุมานเอง
asm { mov x8, #93;  svc #0 }                    // เขียน x0 และ x8 → คอมไพเลอร์เก็บค่าของมันเองไว้ก่อน (clobber อนุมานเอง)
asm { dmb ish }                                 // คำสั่งหน่วยความจำ → เป็น "ตัวกั้น" โดยอัตโนมัติ
naked void start() { asm { ldr x0, =stack_top;  mov sp, x0;  bl main;  loop: wfe;  b loop } }
```
- คำสั่งที่เป็นแค่คำนวณใน register (`clz`, `ror`, `add`…) คอมไพเลอร์ถือว่า "บริสุทธิ์" → ย้าย/ลบ/inline ได้; คำสั่งที่แตะหน่วยความจำ/ระบบ/กระโดด (`ldr`, `str`, `svc`, `dmb`, `mrs`, `b`) → ถือเป็นตัวกั้น
- คำสั่งที่ assembler ไม่รู้จัก = ข้อผิดพลาดตอนคอมไพล์ (ตรวจได้ ไม่ใช่สตริง)
- ชื่อตัวแปรที่ซ้ำกับชื่อ register (`x0`…`x30`, `sp`, `d0`…) ใน asm: เป็น error (ให้เปลี่ยนชื่อ)
- สถานะ: assembler ปัจจุบันยังไม่รู้ `clz ror mrs dmb wfe eret isb` ฯลฯ — เพิ่มพร้อมกับฟีเจอร์นี้

### 58.4 ผู้ใช้ (2026-10-09): "ภาษาเราควรมี (คำสั่งอย่าง clz) · ไม่ค่อยอยากให้เรียก assembly · อยากแทนที่ด้วย J2K คุยกับเครื่องตรง ๆ ไม่ผ่านตัวกลาง" — ข้อเสนอ ยังไม่ล็อก

ความหมายที่ผมเข้าใจ: แทนที่จะให้เขียน assembly ในโปรแกรม ให้ **ภาษามีชื่อของตัวเองสำหรับทุกอย่างที่เครื่องทำได้** (คำสั่ง CPU, register ของระบบ, I/O ที่ผูกกับที่อยู่หน่วยความจำ) คอมไพเลอร์รู้ความหมายและแปลงเป็นคำสั่งเครื่องให้เอง (แนวเดียวกับ intrinsics ของ Zig/Rust/LLVM)

ชั้นที่เสนอ:
1. **ฟังก์ชันในตัวสำหรับคำสั่ง CPU** — ชื่อเดียวกันทุกเครื่อง (ARM64/ARM32/x86_64 แปลงเป็นคำสั่งของตัวเอง): เช่น `Cpu::clz(x)`, `Cpu::popcount(x)`, `Cpu::rotl(x, k)`, `Cpu::bswap(x)`, `Cpu::wait()`, `Cpu::barrier()`; คอมไพเลอร์รู้ว่าเป็นการคำนวณบริสุทธิ์จึงพับค่าคงที่/ย้าย/vectorize ได้ (เข้ากับ IR: เพิ่มเป็นคำสั่งของ IR)
2. **register ของระบบเป็นวัตถุที่มีชนิด** — เฉพาะเครื่อง (ชื่อต่างกันตามเครื่อง): เช่น `Sys::cntvct` (อ่าน) · `Sys::ttbr0 = v;` (เขียน) · มีรายการต่อเครื่อง
3. **I/O ที่ผูกกับที่อยู่** — ชนิดตัวชี้แบบ volatile (ห้ามคอมไพเลอร์ตัด/สลับการอ่านเขียน) สำหรับ driver
4. **ฟังก์ชันเปลือย `naked`** + ฟังก์ชันระดับต่ำที่เขียนอะไรที่ไม่ใช่ฟังก์ชันบริสุทธิ์ไม่ได้ เช่น `Cpu::set_sp(v)`, `Cpu::jump(addr)` สำหรับ bootloader
5. **ทางหนีทีไล่ (ซ่อน ไม่โฆษณา):** `asm { }` แบบข้อ 58.3 เก็บไว้ใช้เฉพาะคำสั่งใหม่ที่ภาษายังไม่มีชื่อ และตอนเริ่มต้น OS ที่ต้องการจริง ๆ

ข้อดี: อ่านง่ายที่สุด (ไม่มี assembly), พกพาข้ามเครื่อง, คอมไพเลอร์ปรับแต่งได้เต็มที่, ปลอดภัยกว่า · ข้อเสีย: ต้องตั้งชื่อและทำให้ครบทีละคำสั่ง (งานเยอะ ค่อย ๆ เพิ่มได้), บางอย่างของเครื่องเฉพาะจริง ๆ (เปลี่ยนระดับสิทธิ์, ตารางหน้า) ยังต้องมีทางหนี

### 58.5 ผู้ใช้ตัดสิน (2026-10-09): **ไม่เอา asm ให้ผู้ใช้เขียน — แทนด้วย J2K เอง ให้เร็วกว่าและดีกว่า** (บันทึกตามที่ผู้ใช้สั่ง; รายละเอียดยังไม่ล็อก)

ภาษาอื่นแทน asm อย่างไร (ผมไล่ดูให้):
| ภาษา | วิธี | ตัวอย่างชื่อ (นับศูนย์นำหน้า / นับบิต 1 / หมุนบิต) |
|---|---|---|
| Go | **ไม่มี** inline asm ในภาษา; ใช้ฟังก์ชันของ `math/bits` ที่คอมไพเลอร์แปลงเป็นคำสั่งเดียว (asm มีแต่ในไฟล์ `.s` ของ runtime) | `bits.LeadingZeros64`, `bits.OnesCount64`, `bits.RotateLeft64` |
| C++20 | ไลบรารีมาตรฐาน `<bit>` | `std::countl_zero`, `std::popcount`, `std::rotl` |
| C23 | `<stdbit.h>` | `stdc_leading_zeros`, `stdc_count_ones` |
| Rust | เมธอดของชนิด + `core::arch` | `x.leading_zeros()`, `x.count_ones()`, `x.rotate_left(k)` |
| Zig | ฟังก์ชัน builtin ของภาษา | `@clz`, `@popCount`, `@byteSwap`, `@Vector` |
| Java | JIT รู้จักเมธอดเหล่านี้ | `Long.numberOfLeadingZeros`, `Long.bitCount`, `Long.rotateLeft` |
| Swift | คุณสมบัติของชนิด | `x.leadingZeroBitCount`, `x.nonzeroBitCount` |

เหตุที่เร็วกว่า asm: คอมไพเลอร์ **รู้ความหมาย** → พับค่าคงที่, ย้าย/ลบ/inline, จดจำรูปแบบ (เขียน `(x << k) | (x >> (64 - k))` แล้วคอมไพเลอร์ใช้ `ror` เอง), vectorize, เลือกคำสั่งตามรุ่น CPU (asm เป็นกล่องดำที่ปรับแต่งไม่ได้)

ข้อเสนอของผม (ยังไม่ล็อกชื่อ): (1) ไลบรารีบิต/อะตอมมิก/ลำดับหน่วยความจำ ที่คอมไพเลอร์แปลงตรง (2) **จดจำรูปแบบ** ใน IR (หมุนบิต, นับบิต, สลับไบต์) (3) ชนิด SIMD (`vec` → NEON) (4) register ระบบเป็นวัตถุมีชนิด + ตัวชี้ volatile (5) ฟังก์ชัน `naked` + ชุดฟังก์ชัน `Cpu::` ที่จำกัดและครบสำหรับ OS (`set_sp`, `jump`, `wait`, `eret`, `barrier` …) — รายการคำสั่งที่ OS ใช้มีจำกัด ตั้งชื่อให้ครบได้ (6) ผู้เขียนไลบรารีของ J2K เองมี `__asm` ภายในไว้ใช้เฉพาะเมื่อยังไม่มีชื่อ **ไม่เปิดให้ผู้ใช้ทั่วไปและไม่อยู่ในเอกสาร**

### 58.6 ผู้ใช้ถาม (2026-10-09): ย้ายค่าระหว่าง register ใน J2K เขียนอย่างไร — เสนอ (ยังไม่ล็อก)

ตัวอย่างที่ผู้ใช้เขียน: `int^ x0 = x1;` (ผมอ่านว่า "ประกาศ x0 เป็น register พร้อมชนิดตัวชี้ แล้วใส่ค่าจาก x1")

งานตัวอย่าง: x0 ← x1 · x2 ← x0 + 5 · เขียนค่า x2 ไปที่หน่วยความจำที่ x3 ชี้ · อ่านค่าจาก x4 + 8 ใส่ x5

| | หน้าตา | ข้อดี | ข้อเสีย |
|---|---|---|---|
| R1 ชื่อ register เปล่า ๆ (ใน `naked` เท่านั้น) | `x0 = x1;  x2 = x0 + 5;  (int^)x3^ = x2;  x5 = ((int^)x4)[1];` | สั้นสุด ตรงกับ asm | ชนกับชื่อตัวแปรชื่อ `x1` ที่คนตั้งกัน; ต้อง cast ทุกครั้งที่ใช้เป็นตัวชี้ |
| R2 ชื่อมี namespace | `Reg::x0 = Reg::x1;  Reg::x2 = Reg::x0 + 5;` | ไม่ชนกับตัวแปรปกติ | ยาวขึ้นทุกบรรทัด |
| R3 ประกาศตัวแปรผูกกับ register (แบบที่ผู้ใช้เขียน) | `register int^ p @ x3 = ...;` หรือ `int^ x3 = x2;` (ชื่อ=register) | ระบุชนิดตัวชี้ได้ตั้งแต่ประกาศ → เขียน `p^ = v;` ได้เลย | ถ้า "ชื่อ = register" ต้องห้ามใช้ชื่อ `x0`..`x30` เป็นตัวแปรอื่น; ถ้าใช้ `@ x3` ต้องมีเครื่องหมายผูก |

### 58.7 ทำใน jcmp แล้ว (0.9.67) — ชุดแรก (ผู้ใช้สั่ง "ลงมือเลย"; ชื่อกลุ่มยังเปลี่ยนได้)

`Bit::clz` `Bit::ctz` `Bit::popcount` `Bit::rotl` `Bit::rotr` `Bit::bswap` — ชื่อกลุ่ม `Bit` เป็นค่าตั้งต้นของผม (ผู้ใช้ยังไม่ได้เลือกระหว่าง `Bit::` กับ `Cpu::`) · คอมไพเลอร์แปลงเป็นคำสั่งเดียว (หรือสองคำสั่งสำหรับ `ctz`) ไม่มีการเรียกฟังก์ชัน · ส่วน **รูปแบบการเข้าถึง register `x0`–`x31`** (R1/R2/R3 ใน 58.6) ผู้ใช้ให้ "ค่อยกลับมาจัดการทีหลัง" — ยังไม่ทำ

## 59. SIMD (NEON) — ตัวเลือกให้ผู้ใช้เลือก (ยังไม่ล็อก; เสนอเมื่อ 2026-10-09)

**ที่มา:** วัด `tools/bench/run.sh` แล้ว `loop` ช้ากว่า clang -O2 3.6 เท่า และ `nbody` 2.3 เท่า ส่วน scalar (fib, gcd, matmul, mandel) อยู่ที่ 1.2–1.3 เท่า และ sieve เร็วกว่า · clang ใช้ NEON อัตโนมัติ (4 ตัวพร้อมกัน) ในลูปของ `loop` · เป้า "ไม่ด้อยกว่า C แต่ดีกว่า asm"

| ทาง | อะไร | ข้อดี | ข้อเสีย |
|---|---|---|---|
| 1 | ชนิดเวกเตอร์ชัดเจนในภาษา แปลงเป็น q-register / NEON ตรง ๆ | คาดเดาได้ ไม่ต้องเดา compiler; ไม่ต้อง intrinsic แบบ C; ใช้กับเกม/กราฟิกได้เลย | ต้องเลือก syntax; ผู้เขียนต้องเขียนเอง |
| 2 | vectorize อัตโนมัติ (ลูป scalar → NEON) | โค้ดเดิมเร็วขึ้นเอง | งานใหญ่มาก ต้องมี range analysis, dependence analysis, remainder loop; เสี่ยงผิดพลาด |
| 3 | ไม่ทำ SIMD ตอนนี้ | ไม่มีความเสี่ยง | `loop`/`nbody` ยังช้ากว่า C |

**ตัวเลือก syntax ของทาง 1** (ตามกฎ 3 ตัวตาย: ยืมจากภาษาอื่น / คนอ่านง่าย / เครื่องทำง่าย):

| | แบบ | ตัวอย่าง | ยืมจาก | หมายเหตุ |
|---|---|---|---|---|
| ก | ชนิดมีจำนวนช่องในชื่อ | `f64x2 a = {1.0, 2.0}; f64x2 c = a * b + a;` · `i32x4 s = x + y;` · `double r = c.sum();` | Rust `std::simd`, Zig `@Vector` | ใช้ operator เดิม `+ - * /` ทำทุกช่อง; ตรงกับ `vec2/3/4` ที่มี (จะให้ `vec2` = `f64x2` ได้) |
| ข | ชนิดแบบ generic | `vec<double,2> a;` `vec<int32,4> b;` | C++ `std::simd`, GLSL `vec` | ต้องมี generic (ภาษายังไม่มี) |
| ค | บล็อก "ทำทีละ N" ในลูป | `for i in 0..n step 4 simd { s += a[i..i+4] * b[i..i+4]; }` | OpenMP `simd`, Julia `@simd` | อ่านง่ายที่สุด แต่เป็นทาง 2 ครึ่งทาง ต้องมีการวิเคราะห์ |
| ง | ฟังก์ชันในตัว (intrinsic) | `Simd::add_f64x2(a, b)` | C `arm_neon.h` | ง่ายสุดสำหรับ compiler; อ่านยากที่สุด |

**ข้อเสนอของผม:** ทาง 1 แบบ ก (ชื่อชนิด `f64x2 f64x4 i32x4 i64x2 ...` + operator เดิม + เมธอด `sum() min() max() load() store()`) เพราะ `vec2/3/4` ที่คุณออกแบบไว้ใช้ operator อยู่แล้ว เรียนรู้ง่าย และ NEON ใช้ได้ตรง ๆ · ขั้นตอน: (1) `f64x2`/`i32x4` ใน register q พร้อม `+ - *` และ load/store จาก array (2) `f64x4` = สอง q-register (3) ให้ `vec2` ใช้ `f64x2` ภายใน (4) ค่อยพิจารณา vectorize อัตโนมัติ (ทาง 2) เมื่อมี IR ที่ครบ

## 60. The "super low" level: write the instructions themselves, with no import and no runtime (owner, 2026-10-09; the example is only an example)

Owner's words: for people who work at the very bottom, something like `_main; mov x0 #10` and so on, with no import; "that deep", but the lines are only a supposition. Rule of three below; **nothing is decided**.

Idea: a ladder of levels in ONE language and ONE tool, so that nobody has to leave it:

| level | what you write | runtime / import |
|---|---|---|
| 0 bare | the instructions of the CPU as lines of the language | none: nothing is added, the file is the program |
| 1 low | J2K with registers, `naked`, `Bit::` / `Atomic::` / `Cpu::` groups, `volatile` | none unless named |
| 2 normal | J2K as today (structs, strings, memory, `-d`) | prelude as needed |

### 60.1 The look of level 0 (options)

| | A: a file in bare mode | B: a block inside a function | C: typed calls |
|---|---|---|---|
| example | `_main:` / `mov x0 10` / `svc 0` (the whole file is instructions; first line or the extension says "bare") | `bare { add x0 x0 x1 }` with the variables bound to registers: `bare(a -> x0, b -> x1) -> x0 { add x0 x0 x1 }` | `Cpu::mov(x0, 10)` (an instruction is a call) |
| borrowed from | assemblers (GNU as, NASM, flat assembler: `fasm` needs no setup either) | Rust `asm!`, GCC inline asm, Zig `asm volatile` | Zig builtins, intrinsics of C (`arm_neon.h`) |
| easy for people | the most direct: what you know from assembly, no extra syntax | needed to mix with normal code | every instruction is a name with typed operands: autocomplete, checked |
| easy for machine | simple: lines go to the encoder that the compiler has already (`jc_asm.j`) | the compiler must know which registers the block changes (a `clobbers` list or it reads the block) | needs a table of all instructions (the table of `design/08`) |
| cost | low | medium | high (the table) |

A and B can share one reader (the same lines), so the work is once. C comes from the table of design 08 and can later be the checked form of A / B.

### 60.2 Small things that make level 0 easy (all optional, each can be decided alone)
* commas optional (`mov x0 10` and `mov x0, 10` are the same); `#` before a number optional (`mov x0, #10` is the same as `mov x0, 10`); the instruction name is case insensitive;
* an entry name without declaration (`_main` or `_start`), or none (the first instruction is the entry);
* **errors that explain**: "`add x0, x1, #5000`: the number must be 0 - 4095 (12 bits); use `mov x2, 5000` first, or `add x0, x1, #5000 >> 12, lsl #12`" instead of "parse error";
* names for numbers, strings and data (`MSG: "hello"`, `LEN = 5`), and local labels; the constants and the offsets of structs of level 2 can be used (`mov x0, Point::y_offset`);
* a call between the levels: a bare function can be called from J2K and the other way (the register convention is written in one line at the top of the function);
* `-emit-asm` and a listing with the bytes, so that the result can be read;
* no hidden code: a bare file produces exactly its own bytes (plus the ELF header).

### 60.3 Questions for the owner
1. A (a whole file), B (a block inside a function), or both? (Recommended: both, one reader.)
2. Should commas and `#` be optional (a looser look than an assembler) or exactly as in the manual of the CPU?
3. File mode: first line `#bare`, a file extension (`.jb`?), or an option `jcmp -bare file`?
4. Does a bare file need `_main` / `_start` written, or is the first instruction the entry?
5. How much checking in a bare block: only the encoding (what the CPU can do), or also the conventions (a callee-saved register that is changed and not saved gets a warning)?

## 61. Other ways to work at the bottom without writing assembly lines (owner, 2026-10-09: "other people do not want to write like 60")

Nothing is decided. The ideas can be used together; they serve different people.

| # | idea | example | borrowed from | for whom | cost |
|---|---|---|---|---|---|
| 1 | **Named operations** (intrinsics) | `Bit::clz(x)`, `Simd::add(a, b)`, `Atomic::add(p, 1, Order::acquire)` | C intrinsics, Zig builtins | everybody who needs one instruction | low (started: `Bit::`) |
| 2 | **Hardware described as data** | `device Uart @ 0x0900_0000 { data: u32 @ 0x00; flags: u32 @ 0x18 }` then `Uart.data = 'A';` is one `str`, `if Uart.flags.bit(5) == 0 {}` is a read and a test; fields with bit ranges | Rust `svd2rust`, Ada representation clauses, Zig `packed struct`, C bit fields | embedded, drivers, kernels | medium |
| 3 | **Attributes on normal functions** | `naked`, `interrupt`, `section("boot")`, `align(64)`, `noreturn`, `cold`, `inline(always)` | C / Rust attributes | kernels, boot code | low-medium |
| 4 | **The compiler knows the idioms** | `(x << k) \| (x >> (64 - k))` becomes `ror`; a loop that counts bits becomes `popcnt`; `a * 7` becomes shifts | LLVM, GCC | everybody: they write plain code | medium (each idiom is a pass) |
| 5 | **Hints on loops and data** | `@unroll(4)`, `@simd`, `@prefetch(p + 64)`, `@align(16)`, `@likely` | OpenMP, Julia `@simd`, Rust `#[inline]` | numeric code | medium |
| 6 | **Bit layouts as declarations** | `packet Header { version: u4; length: u12; flags: u16 }` gives read and write code, with the byte order | Erlang bit syntax, Kaitai, P4 | protocols, file formats | medium |
| 7 | **Experts write the bottom once, everybody calls it** | `Mem::copy`, `Str::find`, `Crc::crc32` written with idea 1 or level 0 inside the library; the user sees a function | libc / glibc (assembly inside, C outside) | most users never see assembly | the work is in the library |
| 8 | **Tools that show the bottom** | `jcmp explain f` (the instructions of `f` next to its lines, with the cost), `jcmp inst clz` (what the instruction does, the encoding), a listing with bytes, a debugger with registers | Compiler Explorer, `objdump -S`, `llvm-mca` | learning and tuning, no need to write it | medium |
| 9 | **Registers that look like variables (C-like, one statement = one instruction)** | `x0 = 10;` `x0 += x1;` `x2 = [x3 + 8];` `if x0 == 0 goto done;` | "portable assembly": C--, QBE, PL/360, the options R1 / R2 / R3 of 58.6 | people who want the bottom but dislike mnemonics | medium |
| 10 | **Assembly lines (level 0 of 60)** | `mov x0 10` | assemblers | the small group that wants exactly this | low |

Rule of three (human-easy, machine-easy, borrowed): 1, 3, 4, 7 and 8 score highest for "easy to reach"; 2 and 6 score highest for "easy to use at the bottom" because they describe hardware instead of operating it; 9 and 10 give the deepest control and are for the few. A proposal: **the main road is 1 + 3 + 4 + 7 + 8; 2 and 6 come with the freestanding mode; 9 / 10 stay as the expert level**, and the owner chooses the order.

## 62. More ideas for working at the bottom (owner, 2026-10-09: "propose more"). Nothing decided; numbers continue from 61.

| # | idea | example | borrowed from | for whom | cost |
|---|---|---|---|---|---|
| 11 | **Promises about the machine, checked by the compiler** | `ensure stack <= 256;` `ensure no_branch_on(secret);` `ensure cycles <= 40;` `ensure no_alloc;` | SPARK / Ada, Rust `#[no_panic]`, Jasmin and Vale (crypto), WCET tools | kernels, interrupt handlers, crypto, real time | medium-high (stack and call-depth analysis first: cheap) |
| 12 | **The algorithm and its schedule apart** | `kernel blur(img) = (img[x-1] + img[x] + img[x+1]) / 3;` `schedule blur: vectorize(x, 8), unroll(y, 4), tile(64);` | Halide, TVM, Futhark | numeric and image code | high |
| 13 | **Ask for the shortest instruction sequence** | `jcmp superopt f` searches the shortest and fastest sequence of instructions for a small function and proposes it (or keeps it as a rule) | STOKE, Souper | compiler authors, library experts | high, optional |
| 14 | **Run the instructions anywhere (a built-in emulator)** | `jcmp emulate kernel.bin` runs the ARM64 code on any machine with a trace and a time-travel debugger; the tests of boot code and drivers need no hardware | QEMU, Unicorn, rr | OS and driver work, the owner's phone-only setting | high (but the instruction table of `design/08` is the model) |
| 15 | **Instruction selection as rules (data)** | `rule rotl(x, k) -> ror(x, neg(k));` `rule add(mul(a, b), c) -> madd(a, b, c);` in a file per CPU | Cranelift ISLE, LLVM TableGen | whoever adds a CPU (ARM32, x86_64, RISC-V, a custom extension) | high once, then every target is a table |
| 16 | **Calling conventions and frames as declarations** | `abi Syscall { number: x8; args: x0..x5; result: x0 }` then `Syscall::call(64, 1, buf, n)`; `frame Context { x19..x30; sp }` then `Context::save(@c)` / `Context::restore(@c)` | LLVM `callingconv`, Rust `extern "C"`, Zig `callconv` | OS, context switches, FFI | medium |
| 17 | **Carry, overflow and widths as part of the language** | `u12`, `i5`; `a +% b` (wraps), `a +\| b` (saturates); `r, carry = Int::add_carry(a, b, carry)`; `hi, lo = Int::mul_wide(a, b)` | Zig, Rust, Swift (`&+`), Ada ranges | big numbers, crypto, fixed point, codecs | low-medium (adc / sbc / umulh exist) |
| 18 | **The compiler runs your code at compile time** | `const table = comptime { for i in 0..256 { crc(i) } };` unroll by a loop over `x0..x7`; a lookup table, a state machine or a specialised copy built while compiling | Zig `comptime`, D CTFE, Rust `const fn` | everybody who builds tables by hand today | high |
| 19 | **A simulated device in tests** | `mock Uart { flags = 0x20 }` then run the driver code in a test and check what it wrote | embedded test frameworks | drivers | medium (needs 2) |
| 20 | **A live monitor (peek and poke) for a board or the emulator** | `jcmp monitor` : type `Uart.data = 'A'` or `mem[0x4000_0000..+16]` and see it at once; save what worked as a function | Forth, U-Boot console, GDB | the first hour with a new board; teaching | medium (needs 2 and 14) |
| 21 | **Generate the other languages' view of a device** | `jcmp export Uart --c` gives a C header, `--svd` an SVD file, `--doc` a register table | svd2rust in reverse, CMSIS | teams that mix languages | low (needs 2) |

### Reading the table with the rule of three
* **Easy to reach (the owner's goal 1):** 14, 19, 20 (nobody needs the hardware to start), 18 (no hand-made tables), 17 (no carry tricks).
* **Deep (goal 2):** 11, 15, 16, 17, 12.
* **Easy to use (goal 3):** 11 (a promise is read and checked, not hoped), 16 (the convention is written once), 18, 21.

### Proposed order if the owner likes them
1. **17** (widths, wrap, carry: small and useful at once), then **16** and **11**'s cheap half (`ensure stack`, `ensure no_alloc`).
2. **18** (`comptime`) : it also helps the compiler's own tables.
3. **14** (the emulator) together with **2** (devices): after these two, 19, 20 and 21 are nearly free.
4. **15** with the second target (ARM32): the rules replace the hand-made instruction selector.
5. 12 and 13 only if numeric code asks for them.

## 63. Instructions close to the CPU and control of registers (owner, 2026-10-09: "and the things close to the CPU, or controlling registers?"). Proposal, nothing decided. Builds on 58.6 (R1 / R2 / R3), 60 and 62 (16, 17).

What the compiler does today: it keeps whole numbers in `x19..x25` and doubles in `d8..d15` by itself (register pass) and uses `x0..x17` for the work in between; the program cannot ask for any of it. The instruction groups (`Bit::`) exist; the registers are closed.

### 63.1 What "control" can mean (six kinds; each can be decided alone)

| kind | question it answers | example need |
|---|---|---|
| A. where a value lives | "this variable stays in x19", "never use x27" | a per-CPU pointer in a register, a hot loop |
| B. registers at a call | "the arguments are in x8 and x0..x5, the result in x0 and x1" | system calls, quotient and remainder, a custom convention |
| C. read and write a register | "put this in x0, then read x1" | boot code, context switch, syscall stub |
| D. special registers | `sp`, `lr`, `pc`, flags, system registers (`mrs`/`msr`), vector registers | stack switch, interrupt vectors, SIMD |
| E. instruction and order | "this exact instruction", "do not move this", "barrier" | drivers, locks, cache maintenance |
| F. what the compiler may touch | "this region is kept as written", "this function has no frame" | constant-time code, interrupt entry |

### 63.2 Options for each kind

**A. where a value lives**

| | A1 a hint | A2 pinned | A3 reserved for the whole program |
|---|---|---|---|
| example | `register int n = 0;` | `int n @ x19 = 0;` (compile error if impossible) | `#reserve x27, x28` (the compiler never uses them; you do) |
| from | C `register` | GCC `register int x asm("x19")`, Zig | GCC `-ffixed-reg`, Linux (x18 is the per-CPU pointer) |
| human-easy | the most familiar | clear, the name tells everything | one line at the top |
| machine-easy | trivial (a weight) | the register pass must treat the register as taken for that range | easy (remove the register from the pool) |

**B. registers at a call**

| | B1 a declared convention | B2 at the call | B3 attribute on the function |
|---|---|---|---|
| example | `abi Syscall { number: x8; args: x0..x5; result: x0 }` then `Syscall::call(64, 1, buf, n)` | `call write(x8 = 64, x0 = 1, x1 = buf, x2 = n) -> x0` | `callconv(x0 = a, x1 = b) -> (x0, x1) int divmod(int a, int b)` |
| from | LLVM `callingconv`, Zig `callconv` | assembly + C mix | Rust `extern "C"`, Zig `callconv` |
| good for | system calls, interrupts, the same convention used many times | a single odd call | functions that return two values |
| note | the one I would build first: a table, checked, reusable | | |

**C and D. read and write a register, special registers** (the three forms R1 / R2 / R3 of 58.6, now with the roles added)

| | R1 bare names | R2 `Reg::` | R3 names bound to variables |
|---|---|---|---|
| example | `x0 = x1; x2 = x0 + 5;` | `Reg::x0 = Reg::x1;` | `int^ p @ x3 = q;` |
| problem | a variable named `x1` clashes; only allowed inside `naked` or `register { }` blocks | longer | needs the binding sign |
| roles (same on every CPU) | | `Reg::arg0 .. arg7`, `Reg::ret`, `Reg::sp`, `Reg::lr`, `Reg::pc`, `Reg::zero`, `Reg::flags` | |
| system | `Sys::VBAR_EL1 = handler;` , `v = Sys::SCTLR_EL1;` , `Sys::SCTLR_EL1 \|= 1;` — names, types and access rights from the table of `design/08` | | |
| SIMD | `Vec::v0.lane(1)` or the typed `f64x2` of 59 | | |

Proposal: **R2 with roles** inside `naked` functions and `register { }` blocks (so that normal code can never be broken by a register write), R1 allowed in the same places as a shorter alias if the owner wants it.

**E. instruction and order**

| name | what it does |
|---|---|
| `Mem::barrier(Order::full / acquire / release)` | `dmb` |
| `Cpu::isb()`, `Cpu::dsb()`, `Cpu::wait()`, `Cpu::yield()`, `Cpu::halt()` | `isb`, `dsb`, `wfi`, `yield` |
| `Cache::clean(p)`, `Cache::invalidate(p)`, `Cache::zero(p)` | `dc cvac`, `dc ivac`, `dc zva` |
| `Cpu::inst("name", a, b)` | the last resort: any instruction of the table, operands typed and checked (not text) |
| `@keep` on a statement or a read of a device | the optimiser may not remove or merge it (`volatile` for a whole variable) |

**F. what the compiler may touch**

| form | meaning |
|---|---|
| `naked` function | no prologue, no epilogue, no saves: the body is all there is |
| `leaf` / `noframe` function | no frame when nothing needs the stack (the compiler checks) |
| `@no_reorder { ... }` | the instructions of the block are in this order and none is removed (constant-time code, device sequences) |
| `register { ... }` block | inside it R1 names work and the compiler keeps its hands off the registers that are written; at the end it checks that the callee-saved ones are as they were (or says which are not) |

### 63.3 Real uses written in the options above (pictures)

```
// 1. system call stub (B1 + C)
abi Syscall { number: x8; args: x0..x5; result: x0 }
int write(int fd, char^ buf, int n) { return Syscall::call(64, fd, buf, n); }       // mov x8,64 / svc 0

// 2. context switch (C + D, naked): save the callee-saved registers and the stack pointer of 'from', load those of 'to'
frame Context { x19..x30; sp }
naked void switch_to(Context^ from, Context^ to) {
    Context::save(from);          // stp x19,x20,[x0] ... ; mov x9,sp ; str x9,[x0,#96]
    Context::restore(to);         // ldp ... ; mov sp,x9
    ret;
}

// 3. a per-CPU pointer that lives in x18 for the whole program (A3)
#reserve x18
Cpu^ this_cpu() { return (Cpu^)Reg::x18; }

// 4. an interrupt handler (F + D): the entry saves what the handler may change
interrupt void on_timer() { Timer.ack(); ticks += 1; }                    // the compiler saves and restores, ends with eret

// 5. division with two results (B3)
callconv(x0 = a, x1 = b) -> (x0, x1) int divmod(int a, int b) { return (a / b, a % b); }

// 6. a hot loop with a value kept in a chosen register (A2, rare)
int sum(int^ p, int n) { int acc @ x9 = 0; for i in 0..n { acc += p[i]; } return acc; }
```

### 63.4 Order (proposal; each step is a release and has a test)
1. **`naked` and `leaf` functions** (F): easy, the base for the rest.
2. **`Reg::` read and write inside `naked` / `register { }`** (C), with the roles; a test that is an exact copy of a syscall stub.
3. **`abi` declarations and `Syscall::call`** (B1).
4. **`Cpu::`, `Mem::barrier`, `Cache::`, `Atomic::`** (E) — the names are the usual ones; the table of `design/08` later replaces the hand-written part.
5. **`Sys::` system registers and `volatile` / `device`** (D).
6. **`#reserve` and pinned variables `@ x19`** (A): needs the register pass to know pinned ranges.
7. **`interrupt` functions** (F + D) and `frame` / `Context::save`.
8. **`@no_reorder`** (F), the last one: the optimiser must learn to leave a region alone.

### 63.5 Questions for the owner
1. Roles (`Reg::arg0`, `Reg::ret`, `Reg::sp`) next to the CPU names (`Reg::x0`): yes?
2. Are bare names (R1) allowed in `naked` / `register { }`, or only `Reg::`?
3. Pinned variable: `int n @ x19` , `register(x19) int n`, or another look?
4. Is `Cpu::inst("name", ...)` accepted as the last resort?
5. Should a `register { }` block warn when a callee-saved register is left changed?

### 63.6 Answers of the owner and decisions taken for him (2026-10-09, night; he went to sleep and said "follow the plan")
* A pinned variable is written `int n @ x19` (owner's choice).
* `Cpu::inst("name", ...)` as a last resort: accepted ("any way is fine").
* Not answered, decided by delegation (the owner can change them): the roles (`Reg::arg0 .. arg7`, `Reg::ret`, `Reg::sp`, `Reg::lr`, `Reg::zero`) are allowed next to the CPU names; bare names (`x0`) are allowed **inside `naked` functions and `register { }` blocks only**, as a short alias of `Reg::x0`; a `register { }` block warns when it leaves a callee-saved register changed.
* Work order: the steps of 63.4, each one a release with tests; then a round of bug hunting; then a summary for the owner; then more optimisation.

### 63.7 Status (0.9.77)
Done: step 1 (`naked`; `noreturn` is read and has no effect yet) and step 2 (`Reg::` / bare names / roles in naked functions, statements as in `docs/LANGUAGE.md`), `Cpu::` (a first group), `Sys::` read and write (`mrs` / `msr`), `Cpu::inst`. `leaf` / `noframe` is not a keyword: the compiler will drop the frame of a leaf function by itself (to do, an optimisation). `register { }` blocks inside normal functions, `abi`, `device`, `#reserve`, pinned variables `int n @ x19`, `interrupt`, `frame` and `@no_reorder` are the next steps.

### 63.8 Status (0.9.78)
Step 4 done: `Cpu::`, `Mem::barrier*`, `Cache::`, `Atomic::` (the memory order is not an argument yet: all are sequentially consistent; `Order::` variants and the LSE forms `swpal` / `ldaddal` are to do).

### 63.9 Status (0.9.79)
Step 3 done: `abi` with `number: args: result: via:` and `Name::call(...)`. Not yet: `frame` / `Context::save`, calling conventions per function (`callconv`), returning two values.

### 63.10 Status (0.9.80)
Step 5 done: `Sys::name` (read and write, in every function) and `device` (idea 2 of section 61) with bit fields. Not yet: `volatile` as a word for a pointer, `mock` devices for tests.

### 63.11 Status (0.9.81)
Step 6 done: `#reserve`, pinned variables `int n @ x19` (the look the owner chose), `Reg::` in normal code for reserved registers and x18, `register { }` blocks (question 5: yes, a warning). Not yet: `interrupt`, `frame`, `@no_reorder`.

### 63.12 Status (0.9.82): the plan of 63.4 is done
Steps 7 and 8: `frame` with `save` / `restore` / `size`, `interrupt` functions (x0 .. x18 saved in the frame, `eret`), `align(N)`, `@no_reorder { }`. Open ideas from 61 / 62 that are not done: `Order::` arguments for `Atomic::`, LSE forms, `callconv` per function and two return values, `volatile` as a word, `mock` devices, the instruction table (design 08), SIMD (59).

## 64. `cout` / `cin` need no import (owner, 2026-10-13)
Decided by the owner: `cout`, `cin`, `coutf`, `cinf` stay usable in every program without `import` / `using` ("otherwise there would be no way to show a result"). They stay built into the compiler; this closes question E.1 of `open-questions.md`.

## 65. `using ...` ends with `;` (owner, 2026-10-13)

The owner asked: "`using stdlib;` must be closed". Decision (done in 0.9.87): every `using` statement ends with `;`
(`using stdlib;`, `using cpu::thread;`, `using enum Color;`). A missing `;` is an error with the usual message.
Also asked in the same message: the compiler should show several mistakes at once; done for a missing `;` at the end of a line
(0.9.87, `docs/error-messages-plan.md`).

## 66. A file marker for the bare level: `#!...` and raw hex / bytes (owner, 2026-10-13; a concept, nothing decided)

Owner's idea: when a file has no `#import`, a marker line such as `#!import` could say "this file is raw": assembly, hex and machine code with nothing added.
Question: what does this look like in other languages, and what does the owner's idea give?

### 66.1 What exists in other languages (the rule of three: borrow)
| language | form | meaning |
|---|---|---|
| Unix scripts (sh, Python, Perl) | `#!/bin/sh` first line | the "shebang": the kernel reads the line and picks the program that runs the file |
| Rust | `#![no_std]`, `#![no_main]` (inner attribute at the top of the file) | the file declares what it does not use: no standard library, no runtime start code. This is the closest to the idea |
| C / C++ | `#pragma ...`, `-ffreestanding`, `-nostdlib` | the same, as a pragma or a command line option |
| D | `-betterC`, `module` with `@nogc` | a subset without the runtime |
| Zig | `export fn _start()`, `@import("std")` is explicit; `comptime` flags | nothing is imported unless written |
| assemblers (GNU as, NASM, fasm) | `.text`, `.global _start`, `BITS 64`, `format ELF64` | the file is the program, the first lines say the mode |

### 66.2 Options for the marker (nothing locked)
| | A: shebang style | B: Rust style | C: option / extension |
|---|---|---|---|
| look | `#!bare` first line | `#![bare]` or `#![no_runtime]` | `jcmp -bare file`, or the extension `.jb` |
| easy for humans | known by everyone who wrote a script | known by Rust users, more to type | nothing to write in the file; a reader of the file does not see the mode |
| easy for machine | one line test at the start of the lexer | a small attribute parser (needed later for other attributes) | an option flag; the extension is a test of the name |
| risk | `#!` looks like a command that the OS would run; the OS reads `#!` of an executable only, a `.jk` is not run, so no conflict | none | the mode is hidden from the file |

The existing `#import <x>` already starts with `#`, so a line `#!import` would be read as "import" with a mark, which is confusing: `#!` is better used for modes (`#!bare`, `#!freestanding`) and `#import` kept for libraries.

### 66.3 Raw bytes (hex / machine code)
| | what is written | note |
|---|---|---|
| A: data directives | `.word 0xd503201f` / `.byte 0x1f, 0x20` / `.hex "1f2003d5"` | as in every assembler; the bytes are placed as they are; checked by `-emit-asm` listing |
| B: one statement | `raw 0xd503201f;` or `raw { 1f 20 03 d5 }` | inside naked / bare functions and at the top level |
| C: a call | `Cpu::raw(0xd503201f)` | consistent with `Cpu::inst("name", ...)` |

Notes for all of them: the compiler cannot know what a raw word does to registers, so a function that has one is opaque (as `register { }` is, 63.4 step 6) and the passes skip it (the same as `@no_reorder`); a raw word is endian fixed (little endian for ARM64) and four bytes per word; the listing shows both the hex and the decoded text if the assembler knows the encoding.

### 66.4 The assistant's view
The marker is a good idea: it makes level 0 explicit, costs one line, and lets the rest of the compiler stay silent (no prelude, no helpers, no runtime). `#!bare` (A) is the easiest to read and to implement, and does not take the meaning of `#import`. Raw bytes as a statement `raw` (B) next to the existing instruction lines is enough; A and C can be sugar later. Questions: (1) marker A, B or C? (2) one name or two (`#!bare`, `#!freestanding`)? (3) raw bytes: A, B or C? (4) in bare mode is the ELF entry the first instruction or `_start`?

### 66.5 Owner's answer (2026-10-13) and what was done (0.9.89)

The owner: "`#!library`" (spelled right from `#!libary`), "used for the raw mode, and `#pragma` for forbidding changes of data".
* **`#!library` is the marker of the raw mode** (taken from option A of 66.2, with the name the owner chose instead of `#!bare`). Done in 0.9.89: a file whose first lines contain `#!library` gets no start code, no helpers, no runtime and no `main` is needed; the first instruction of the first function is the entry (the file is the program, plus the 176 bytes of the ELF header). Every function of the file is written (none is left out as unused); built-in libraries are not loaded unless imported.
* **Open (nothing decided):** the form of raw bytes (66.3 A / B / C) and `#pragma ...` "for forbidding changes of data": what it applies to (a variable, a block, a file; a read-only data section?), its name (`#pragma const`, `#pragma readonly`, ...), and what is an error (a store to it at compile time, or a fault at run time through a page that is not writable). Proposed next step: write the options in a section here before any code.

## 67. Span / slice: a view into an array without copying (from `plan-test.md`, 2026-10-14; a proposal, nothing decided)

Today `String.slice(a, b)` copies. There is no view type. Wanted: a pointer + a length, indexing checked in `-d`, writes go to the original, nothing to free.
Already open in 57.4 (option ค): `int^ p = a[0..12];`. The cases are collected here so that one choice covers arrays, Strings and the standard library.

| | A: `a[1..5]` gives a view | B: a type `Span<T>` | C: a method `a.view(1, 5)` |
|---|---|---|---|
| look | `int[] s = a[1..5];` (range inside the index brackets, the same `..` as `for i in 0..n`) | `Span<int> s = a.span(1, 5);` | `Span<int> s = a.view(1, 5);` |
| borrowed from | Go, Python, Rust (`&a[1..5]`) | C++20 `std::span`, Rust `&[T]`, D `T[]` | C#, Java `subList` |
| easy for people | shortest; the range already exists in `for` | a name that says what it is; the type is written | clear but wordy |
| easy for machine | the index parser sees `..` after the first expression; result is the existing `T[]` header (ptr, len, cap) with `cap = len` and a flag "not owned" | a generic struct in the library (no compiler change); `s[i]` and `s.len` by operator methods | the same as B |
| risk | `a[0..12]` in 57.5 meant a pool slice (a transfer): two meanings; the view of a `T[]` must not be freed or pushed to (`push` would write over the original) | the type has to be written | none |

Rules that every option needs: a view does not own (no `free`, no `push`); a view that outlives the array is a bug (`-d` guard pages find it after `free`); `s.len` is the length of the view; bounds are checked against the view in `-d`; a view of a view is a view of the original.
Assistant's view: **B first** (it needs no change in the compiler, works today as a generic struct in `std/collections.j`, and does not take the meaning of `a[x..y]` that 57.4 ค wants for pools); A can be added later as sugar that builds the same type. Question for the owner: (1) B now, A later, or A at once? (2) the name `Span` or `Slice`?

## 68. The `_. { ... }` block of `plan-test.md` against what exists (2026-10-14; a comparison, nothing decided)

`plan-test.md` §7.1 proposes `_. { mov x0, #42 ... }`, `_. { in x1 = value  out x0 = result  clobber x3, nzcv  add ... }` and a named one `_.exit { ... }` called as `_.exit;`, plus raw `.byte` / `.word` inside.
What the compiler has today (63.4, 66.5): `naked` functions, `register { }` blocks, `Reg::` names, `Cpu::inst("name", ...)`, `abi`, `#!library` (raw file).

| need in `_.` | what exists | gap |
|---|---|---|
| a block of instruction lines inside a function | `register { ... }` (63.4 step 6) | the name only: `_.` is shorter and has no letters |
| `in x1 = value` / `out x0 = result` / `clobber ...` | `register(value -> x1) -> x0 { }` form of 60.1 B, pinned variables `int n @ x19` | the keyword form `in/out/clobber` is more readable than arrows; nothing decided |
| a named block `_.exit` called by name | a `naked` function and a call | `_.exit;` is a call written without parentheses: a second way to call |
| raw `.byte` / `.word` inside | none (66.3 is open: A directives, B `raw`, C `Cpu::raw`) | open question 66.3 |

Assistant's view: the block with `in / out / clobber` is a good readable form of what `register { }` already does, and costs little (the lines go to the same reader). The `_.` spelling has two risks: `_` is already the "ignore" name in some places and `_.exit;` as a call with no parentheses is a second call syntax. Options: (a) keep `register { }` and add `in/out/clobber` lines inside it; (b) add `_. { }` as a short alias of `register { }`; (c) take `_.` only for the anonymous block, and names stay normal `naked` functions. Recommended: (a) plus (c) the alias later. Questions: (1) is `in / out / clobber` wanted inside `register { }`? (2) is the `_.` spelling wanted as an alias? (3) raw bytes: 66.3 A, B or C?

### 67 / 68: owner's answer (2026-10-14) and what was done

The owner answered "67 68 ได้" (agreed): the assistant's recommendations stand, recorded as chosen by the owner's agreement.
* **67:** B first: `Span<T>` in `std/collections.j` (0.9.108): `span<int>(a, lo, hi)`, `get`, `set`, `len`, `sub`, `to_array`; the index is checked and throws `span index out of range`. `a[1..5]` stays open (A, later as sugar for the same type).
* **68:** (a) `in xN = expr;`, `out xN = variable;`, `clobber xN, ...;` inside `register { }` (0.9.108). The `_.` spelling as an alias (c) is not done yet (later).

## 69. Owner's answers on the five open items (2026-10-14) - recorded, nothing implemented yet

| item | owner's answer | status |
|---|---|---|
| 1 fmadd | "option ข has too many functions, people will be confused; take it or find another way" | DONE in 0.9.113: way 1 of the table below (fused by default when the product is used once by the next add or subtract; `-nofma` for the exact two roundings); no new function |
| 2 SIMD | "explain more, break it into steps" | explanation and steps written; owner to choose the first step |
| 3 32-bit | "i32 is int32 shortened, u is unsigned" and "ก is fine": option ก, the types `i32` / `u32` compute in 32 bits (wrap around, `ror w`) | decided by the owner; to do |
| 4.1 `#pragma` data | "all of them are fine" (a variable, a block and a file) | decided by the owner; name and error to be proposed |
| 4.2 raw bytes | asks for the pros and cons of `raw<type>[values];` | answered; "yep" = accepted; DONE in 0.9.115 (statement inside naked / register / `_.` blocks; u8 u16 u32 u64) |
| 5.1 `a[1..5]` | "which is better" | assistant's pick: a view (Span); accepted by the owner ("ได้"); DONE in 0.9.114: `a[lo..hi]` is `span(a, lo, hi)` |
| 5.2 `_.` | "can be named: `_.start { }` defines, `_.start;` calls it" | decided by the owner; DONE in 0.9.112: `_.name { ... }` is a function without arguments (`__blk_name`, `ret` added), called `_.name;`; `_. { }` is `register { }` |

fmadd without a new function: (1) fuse `a * b + c` inside ONE expression by default, as Go and clang do, and never across statements; a switch `-nofma` gives the exact two-rounding result (tests, comparison with other machines). No `fma()` function, no new syntax. (2) or: never fuse unless `-ffma` is given. Rule of three: (1) is the same as C / Go (borrow), nothing new to learn (human), one peephole (machine); the cost is that the last bit of a result can differ from a machine without FMA.

## 70. `#pragma` for data that must not change (owner, 2026-10-13 / 2026-10-14: "#pragma for forbidding changes of data"; "all of them are fine": a variable, a block, a file). A proposal, nothing decided

What exists today: `const` is not a keyword of the language; constants are `#define NAME value` (text). Globals and locals are plain variables.

### 70.1 Names
| | A: `#pragma readonly` | B: `#pragma const` | C: `#pragma rom` |
|---|---|---|---|
| borrowed from | Rust `static` (not mut), D `immutable` | C `const`, C++ `constexpr` | embedded C (`const` in flash) |
| easy for people | the word says the effect | known, but `const` in C means "this name cannot be assigned", not "the memory is protected" | known to embedded people only |
| risk | none | the C meaning can mislead | too narrow (not only ROM) |

### 70.2 Where it applies (the owner's answer: all of them)
| scope | written | meaning |
|---|---|---|
| a variable | `#pragma readonly` on the line before `int table[16] = {...};` | that variable only |
| a block | `#pragma readonly begin` ... `#pragma readonly end` | every global variable declared between |
| a file | `#pragma readonly` as the first line (like `#!library`) | every global of the file |

### 70.3 What a write does (to be decided)
| | what happens | note |
|---|---|---|
| 1 compile time | a store to the name is an error: `'table' is read-only (#pragma readonly)` | cheap, covers the direct writes, not writes through a pointer |
| 2 run time | the variable is placed in a page that is not writable (`mprotect`, or a read-only section of the ELF): a write through any pointer stops the program (segmentation fault with the text of the `-d` handler) | covers everything; needs the data in its own page |
| 3 both | 1 for what the compiler sees, 2 for the rest | the two together are what "forbidding" means |

Assistant's view: name A (`readonly`), the three scopes as above (one reader), and 3 (both). Locals: a local with the pragma is only the compile time check (the stack cannot be made read-only per variable). Questions for the owner: (1) the name A / B / C; (2) 3 (both) or 1 only first; (3) does the first line form (`#pragma readonly` for a file) need an end, or is the whole file enough?

### 70.4 Owner's answer (2026-10-14) and what was done in 0.9.116
The owner: "`#pragma read` is fine". Taken as: the name `read` (`readonly` is accepted as the same word), all three scopes (the next variable / `begin` ... `end` / the first line of a file) and the assistant's pick 3 (a compile time error for direct writes and a page that is not writable at run time).

### 59.x Owner's answer on SIMD (2026-10-14): "S1"
Step S1 (the types `f64x2`, `i64x2`, `f32x4`, `i32x4`, written `#import <simd>`, lanes `x y z w`) was done in 0.9.117 as library structs of 16 bytes. S2 (the operators in NEON instructions), S3 (loads / stores from arrays), S4 (lanes, sums) and S5 (the compiler makes loops into vectors) are open.

### 59.y Owner's answer: "S2" (2026-10-14) and what was done in 0.9.118
The operators `+ - * /` of the four simd types are one NEON instruction each (`fadd v0.2d, ...`), also with a number on one side (`dup` into every lane). Not allowed (compile time error): `i64x2 * i64x2`, `/` on whole-number lanes, `%`, comparisons, mixed types. Open: S2b (the vectors in the IR and the register allocator, so a loop of them stays in registers), S3, S4, S5.

### 59.z Owner's answer: "ทำเลย" on S3 (2026-10-14) and what was done in 0.9.120
Taken as the "methods `load()` `store()`" of the proposal in 59: `f64x2::load(@a[0], i)` is a static method (the pair `a[i]`, `a[i+1]`), `v.store(@a[0], i)` a method; the array is given as a pointer (the language does not turn an array into a pointer by itself: `@a[0]`). Alternatives that were not chosen and can still be asked for: a free function `simd_load(a, i)` (one name for the four types), or `a[i..i+2]` as a span that converts to a vector. Lane sums and `min / max` (S4) and the loops that the compiler makes into vectors (S5) are open.

### 59.zz S4 (owner's "yep", 2026-10-14) and what was done in 0.9.121
`sum()`, `min()`, `max()` as methods (the `c.sum()` form of the proposal in 59). Left out: a function form `Simd::sum(v)`, and `argmin` / `dot` (a `dot` of two vectors is `(a * b).sum()`).

## 71. Libraries: `.sj` and `.so` (owner asked 2026-10-14: ".sj = static jk, or .so? plan it tight")
Proposal only, nothing decided: see `docs/design/11-libraries.md` (what a library file holds, `.sj` as precompiled IR,
`.so` for the C border and plugins, the order L0-L6, the questions). The names `.jk` / `.j` are already decided.

### 71.1 Owner's answer (2026-10-14)
"Not `.sj`, it is `.so`, only that it works with our language." Recorded: the J2K library extension is `.so`
(J2K programs only). The form inside (IR / real ELF) stays as the proposal of design 11. Also: the owner wants the other
plans finished first, because there is no real GPU module yet (design 12).

## 72. Logic gates written short (owner asked 2026-10-15: a `switch` of AND / OR / XOR / NAND / NOR; "how to write it shorter for bool"). A proposal, nothing decided
What works today: `!(a & b)` for NAND and `!(a | b)` for NOR (`!` gives 0 / 1), `a xor b`; on `bool` values `&&`, `||`, `!` and `a != b` for XOR.
| Option | Form | Pros | Cons |
|---|---|---|---|
| A nothing new | `return !(a & b);` | no new word; already works | NAND / NOR are two words of symbols |
| B words `nand` `nor` `xnor` as operators (like `xor`) | `a nand b`, `a nor b` | reads like the table of a gate; one rule with `xor` | three more reserved words; on whole numbers it is bitwise (`~(a & b)`), which is not what `!(a & b)` gives: needs a rule |
| C functions in the library | `Logic::nand(a, b)` | no new words, the inliner makes it one instruction | longer than A |
| D a table | `gate(g, a, b)` = bit `a*2+b` of a constant per gate | one expression for any gate; branch free | hard to read |
Assistant's view: A for now (it is already short); if the owner wants words, B with the bitwise meaning (`nand` = `~(a & b)`, a `bool` operand gives a `bool`). Question: A, B or C?

## 73. `using <module>;` makes the functions of a module plain names (owner asked 2026-10-16: "if there is a module net it must be `Net::` ... that is heavy; let `using net;` let me write the functions normally")

Owner's request, implemented the same day. `using Net;` already worked for any struct; the new part is that the **lower-case
name of a module** is accepted too: `using net;` means `using Net;`, `using fs;` means `using Fs;` (the struct with the same
name and a capital first letter). After it a call of a static function of that struct is written without the prefix:

```
#import <net>
using net;
int l = tcp_listen(8080).unwrap();
send(c, "hi").unwrap();
```

Rules: a function of the program with the same name wins over the module's; `using` inside a function holds for that
function only, outside for the file (as `using stdlib;`). Also: a call used as a statement can be followed by `.method()`
(`pair(@p).unwrap();`). Test: `t433_using_module`. Open: whether two modules with the same function name (`close` of `net`
and of `fs`) should be an error or the first one wins (not checked yet; the order of the structs decides today).

## 74. How a program uses the network: what is written today, and options that are easier to remember (owner asked 2026-10-16: "make calling functions easy; summarise how net is written; let us take the syntax apart so that people remember it and write it easily"). A proposal, nothing decided

### 74.1 What is written today (0.9.163)
A handle is a plain `int`. Every function can fail and returns `Result<..., Error>`; the caller writes `?` (pass the error on) or `.unwrap()` (stop with a panic).

```
#import <net>
using net;                                   // since 0.9.163: no "Net::" in front

Result<int, Error> serve() {
    int l = tcp_listen(8080)?;               // 0 = let the system pick the port; port_of(l) tells which
    while true {
        int c = accept(l)?;
        String req = recv(c, 4096)?;         // the second number is the most bytes to take
        send(c, "HTTP/1.1 200 OK\r\n\r\nhello")?;
        close(c);                            // the program must remember this
    }
    return Result<int, Error>::Ok(0);
}
client:   int s = tcp_connect("127.0.0.1", 8080)?;   send(s, "hello")?;   String r = recv(s, 100)?;   close(s);
inside the program:  int p[2];  pair(@p)?;           // p[0] and p[1] are joined to each other
```
Functions: `tcp_listen(port)`, `port_of(fd)`, `accept(fd)`, `tcp_connect(ip_text, port)`, `pair(@two_ints)`, `send(fd, text)`, `recv(fd, max)`, `close(fd)`; IPv4 numbers only; no name lookup, no UDP, no timeout.

### 74.2 What is hard to remember or easy to get wrong
1. `recv(c, 4096)` - the second number means nothing to a beginner; nearly every call uses the same value.
2. `close(c)` is forgotten on one of the exits (an `?` leaves the function) -> the descriptor leaks. The language already has `free(self)` that runs on every exit.
3. A handle is an `int`: `send(l, ...)` on the listening socket compiles and fails at run time; a file number and a socket are the same type.
4. `int p[2]; pair(@p)?;` - an array and `@` for two values.
5. `tcp_listen` / `tcp_connect` repeat the name of the module; `accept(l)` and `close(c)` are short but `close` is also a file word (`fs`).
6. `?` and `.unwrap()` after every call is noisy for a small script.

### 74.3 Options (each is a style of the library; none needs new syntax in the compiler)
**A. Keep the functions, make them shorter** - `listen(8080)`, `connect("127.0.0.1", 8080)`, `recv(c)` with a default size (a second function `recv_max(c, n)`, because overloading is not allowed, 9a), `pair()` returning both handles in a struct `Pair`.
```
int l = listen(8080)?;   int c = accept(l)?;   String req = recv(c)?;   send(c, "hi")?;   close(c);
```
**B. Handles are structs with methods and close themselves** (`free(self)` runs on every exit, so there is no `close` to forget):
```
Listener l = Listener::on(8080)?;            // Listener, Conn: two types, so send(listener) cannot be written
while true {
    Conn c = l.accept()?;
    String req = c.read()?;                  // up to 4096 by default; c.read_max(n) for another size
    c.write("HTTP/1.1 200 OK\r\n\r\nhello")?;
}                                            // c is closed here, on every exit
Conn s = Conn::to("127.0.0.1", 8080)?;       // client
```
(A struct with `free(self)` cannot be copied, 39.x: pass `Conn^` to a function. This is the rule that already exists for `File`-like owners.)
**C. B plus one call that does the loop** - `Net::serve(8080, handle)` where `handle` is a function `void handle(Conn^ c)`; the library accepts, calls it, closes. A server of ten lines. Needs function pointers (exist) and, for a closure with state, lambdas (not yet in the tree path, but they work).
```
void handle(Conn^ c) { c.read()?; c.write("hello")?; }     // ? inside a void function: see question 5
int main() { Net::serve(8080, handle)?; }
```
**D. Text addresses** (`"127.0.0.1:8080"`) in one string: `Conn::to("127.0.0.1:8080")`, `Listener::on(":8080")` (as Go does). One argument less to remember; the library splits the text.

### 74.4 Score (rule of three: borrowed from other languages / easy for a person / easy for the machine; 1-3 each)
| | borrowed | person | machine | note |
|---|---|---|---|---|
| A short functions | 3 (C, Python `socket`) | 2 | 3 | the descriptor leak stays |
| B handle structs | 3 (Rust `TcpStream`, Go `net.Conn`, Python `with`) | 3 | 3 | closes itself; types stop a wrong call; uses what the language has |
| C `serve` | 3 (Go `http.ListenAndServe`, Node) | 3 | 2 | best for a first program; hides the loop |
| D address text | 3 (Go, Rust `ToSocketAddrs`) | 3 | 3 | works with A, B, C |
Recommendation (the owner decides): **B + D**, with **C** as a later shortcut. Old names (`tcp_listen`, `accept`, ...) stay working until 1.0.0.0 (as `name__len` did, 73).

### 74.5 Questions for the owner (also in `docs/open-questions.md`)
1. A, B, B+D, or B+C+D? 2. Names: `Listener` / `Conn`, or `Server` / `Client`, or `Socket` for both (then `send(listener)` stays possible)? 3. Methods `read` / `write`, or `recv` / `send`? 4. Does `read()` with no size take up to 4096 and return what arrived (like today), or all until the other side closes? 5. May `?` be used in a `void` function (the error is then printed and the function returns)? Today `?` needs a Result in the return type.

## 75. One way to call every library: `module.function(...)` (owner, 2026-10-16: "the other libraries should have the dot too and be made alike, easy to use, agreed, and restructure in a big way"). Designed by the assistant at the owner's request, adjustable

Implemented in 0.9.164 (text path and syntax tree):
1. **The module name is the struct name in lower case.** `fs.read_text(p)` = `Fs::read_text(p)`, `json.parse(t)`, `math.sqrt(x)`, `time.now()`, `path.join(a, b)`, `env.get(name)`, `tcp.listen(8080)`. The old `Struct::function` keeps working.
2. A local variable, a global, a function or an enum of the same name wins (`int path = 5;` hides the module `path` in that scope). Only a **static** function of the struct is reached this way; `name.field` and `object.method()` keep their meaning.
3. `using net;` (73) still makes the names bare (`listen(8080)`); the dot form is the one to teach because it reads the same in every file.
4. **Naming rules for a module** (to be applied one module at a time, old names stay until 1.0.0.0): the module name is a noun (`tcp`, `fs`, `json`); a function is a verb without the module name in it (`tcp.listen`, not `tcp.tcp_listen`); the same verb means the same thing everywhere (`read`, `write`, `open`, `close`, `parse`, `text`, `get`, `set`, `find`, `len`); a size or option that has a usual value is not asked (`tcp.recv(c)`; `tcp.recv_max(c, n)` for another, because overloading is not allowed, 9a).
5. **Errors:** a function of the short form **throws** a text on failure (`try { ... } catch (e) { ... }`, or the program stops with the text); `try_name(...)` is the same function returning `Result<T, Error>` for `?` and `switch`. First module made this way: `tcp` (`std/net.j`, struct `Tcp`; test `t434_tcp_module`). Not decided by the owner yet: whether the throwing form is the right default for every module (open question 10).
6. Order of conversion: tcp (done), fs, json, path, env/proc, time/random, csv/toml, regex, hash, math, str. Each step adds the short names and keeps the old ones; a module is finished when its header example uses only the new form.

## 76. Keyboard input: a wrong word is an error (owner, 2026-10-16)
Asked: should there be a safe reader (`input.int("number: ")` that asks again)? **Owner's answer: no, keep it as it is.** `cin >> x` with `x` a number throws a text when the word is not a number (the message says what was expected and what was found); a program that must accept anything reads a `char` or a `String` and checks it itself. The wrong word stays in the input; a program that catches the error skips it with `cin >> word;` (test `t173_cin`). No `input` module is made.

## 77. Names of the library: `Namespace::module.function`, and `using` removes the layers (owner, 2026-10-16). Answers recorded; the rest designed by the assistant at the owner's request, adjustable. Supersedes the automatic form of 75 (`fs.read(...)` without `using`) and changes 73

The full name has three layers: `Fs::fs.read(p)`, `Net::tcp.listen(8080)`, `Path::path.join(a, b)`.
| written | meaning |
|---|---|
| `Fs::fs.read(p)` | the full name; always valid |
| `using Fs;` then `fs.read(p)`, `fs.write(...)` | `using` takes the namespace layer away for every module of `Fs` |
| `using Fs::fs.read;` then `fs.read(p)` | only that function is made available (`fs.write` stays unknown) |
Rules:
1. (owner) **Without `using` the short form is an error:** `fs.read(p)` says `unknown name 'fs'` with `help: write Fs::fs.read(...) or add using Fs;` (it names the layer that is missing). This replaces the automatic form of 0.9.164.
2. (owner asked "abbreviate or not?", assistant's choice) **No abbreviation:** one rule for every module, no exceptions (`Path::path.join(...)`, not `Path::join`); `using` is what makes it short. A namespace can then hold several modules (`Net` = `tcp`, later `udp`).
3. (owner) After `using Fs::fs.read;` the call is still written `fs.read(p)`; there is no bare `read(p)`. The bare form of 73 (`using net;` -> `send(c, "hi")`) is **kept for the old names only** until the owner says otherwise (question: drop it at 1.0.0.0?).
4. The old names (`Fs::read_text`, `Net::tcp_listen`) keep working until 1.0.0.0.
5. The syntax tree reads all of these forms (not only the text path), with tests for each.
Work list: docs/design/14-modules.md section 6.

## 78. `nl`: a new line without a backslash (owner, 2026-10-17: "have both `nl` and `\n`")
Asked because `\` is awkward to type on a phone keyboard. Owner's answer: **both** `\n` (as before) and a word `nl`. `nl` is the character 10 and is used like any value: `cout << x << nl;`, `cout << "a" << nl << "b";`. A variable or function named `nl` hides it. `endl` is not added. Test: `t439_nl`. Also noted: `cout << x;` with one item adds the new line by itself (rule from earlier), `(char)10` always worked.

## 79. Helpers of a module are marked with `__` (owner, 2026-10-17: "use A")
Open question 9 answered: a function that is not part of the API of a module starts with `__` (as `__Arr`, `__Str`, `__Files` already do): `Net::__parse_ip`. It is a convention that every reader sees at once; the compiler does not forbid the call (a keyword `private` can come later, after 1.0.0.0). The helpers of the library are renamed one module at a time; the old public names stay until 1.0.0.0.
The owner also gave an example of how names should read for the network: `Net::open.port(8080)` ("open a port"). Open question 10 (objects for sockets) is continued with names like this: the module word is an action or a thing in plain words, the function says what is given. Proposals are made without scores and without "another language does it" (owner, 2026-10-17: take the ways apart and find the neutral one).

### 79.1 Network objects: owner's answers (2026-10-17)
1. `Net::open.port(8080)` is a direction, not a decision.
2. A connection may close itself only when ownership **moves** and only with **a command and the owner's consent**: nothing closes silently.
3. The names are formal, not chatty: the type that waits is `Listener`, the type of a connected line is `Connection`; the verbs are the formal ones (`accept`, `receive`, `send`, `close`).
Open (needs the owner): which command asks for the closing. Ways, side by side, without a score: (a) `defer c.close();` - exists today, the owner writes it where the connection is made, nothing new in the language; (b) a struct with `free(self)` closes at the end of the block (already the rule for structs that free themselves, approved earlier) - nothing to write, which the new answer may not allow for this type; (c) a word at the declaration (`own Connection c = ...;`) - new syntax, the closing is visible on the line that makes the connection.

### 79.2 The owner's answer on closing (2026-10-17): "just `int c = l.close();` or `free(...)`, that is all"
No automatic closing, no `defer` needed: the owner closes by hand, as memory is freed by hand. `Listener::close()` and `Connection::close()` give 0, or the number of the system error. Implemented in 0.9.175 (`std/net.j`, test `t453_net_objects`): `Listener::on(port)`, `l.port()`, `l.accept()`, `Connection::to(ip, port)`, `c.receive()`, `c.receive_max(n)`, `c.send(text)`, `c.close()`. The two creating names (`on`, `to`) are the assistant's, adjustable; the owner's direction `Net::open.port(8080)` stays open for a later renaming.

## 80. The interface file of a module has the extension `.jh` (owner, 2026-10-17)
The file that separate compilation writes for a module (names, types, sizes of structs, signatures with ownership, small functions for inlining, a hash) is named `name.jh`
(see `docs/design/16-separate-compilation.md`). It is written by the compiler, never by hand; the name of the extension is the owner's decision. The format is not locked yet.

## 81. `jget` version 0 (designed by AI at user request, adjustable; owner: "build jget", 2026-10-17)
* A library is **one J2K source file** `NAME.j`; `NAME` is letters, digits and `_` only (it becomes a file name). Nothing of a library runs when it is installed.
* The index is a text file: one line `NAME VERSION URL SHA256`, `#` starts a comment. Where it is read from: the environment variable `JGET_INDEX` (an address or a `file://` path), else the public index of the project
  (`https://raw.githubusercontent.com/C2k-studio/Jexcmp-libs/main/index.txt`; **this repository does not exist yet**, so `jget list` fails until the owner creates it).
* `jget list`, `jget install NAME`, `jget remove NAME`, `jget installed`. `install` downloads with `curl`, compares the SHA-256 with the index, and only then moves the file into the library folder
  (`JGET_LIB`, default `~/.j2k/Library`, where `#import <NAME>` looks). A wrong checksum installs nothing.
* Not in version 0 (open): names with an owner (`owner/name`), versions (`NAME@1.2`), a lock file, signatures, packages of several files, `jget publish`, `jget update`.

### 81.1 The words of `jget` (owner, 2026-10-17: "make jget useful like curl and wget, not only for jcmp")
* `jget -h URL [-o FILE]` fetches the data at URL (the owner wrote `jget -h https://...`; `-h` is "http", so help is `jget --help`). `jget URL` is the same.
* `jc lib install NAME`, `jc lib uninstall NAME`, `jc lib list`, `jc lib installed` for libraries (`-li` = library; the owner's wording). The v0 words `install remove list installed` still work.
* The download is done by `curl`, else `wget`. A web client of its own needs a name lookup (DNS, over UDP) and TLS; that is a larger piece of work (after 1.0.0.0, or earlier if the owner wants).
* `NAME` of a library that is inside the compiler (`cpu`, `net`, `math` ...): nothing to install, `jget` says so.

## 82. `Sys`: the system by names, `syscall(number, ...)` warns (owner's idea, 2026-10-17; the names and the checks are the assistant's, adjustable)
The owner asked for a layer `Sys` between programs and the kernel (as libc is for C) so that nobody writes system call numbers, the numbers of one machine stay in one place (a port changes
that place), and the dangerous calls are guarded. Done in 0.9.186:
* `std/sys.j`: a function for each call used by the library and more (files, folders, pipes, processes, the clock, random bytes, memory, IPv4 sockets, terminal), `Sys::call(n, ...)` for the rest. Results are the kernel's (>= 0 or -errno).
* Guards: a null buffer with a size gives -14, a negative size or a bad signal gives -22, `close(-1)` gives -9, `munmap`/`mprotect` of an address that is not a page give -22, `kill(pid <= 0, ...)` (a whole group, or everything) is refused.
  The flags of `open` are the numbers of the machine; `open_read / open_write / open_append / open_dir` need none.
* The whole standard library (std/*.j except the runtime `rt_*.j`, which is the layer under `Sys`) and the tests of the network were moved from `syscall(...)` to `Sys::`.
* The compiler warns about `syscall(number, ...)` in a program (not in the library): `[-Wsyscall]`, an error with `-st`. `#allow syscall` (a new directive, next to `#reserve`) turns it off for the program; the compiler's own source has it.

## 83. A compiled J2K library has the extension `.jo` (owner's idea, 2026-10-20: "a lib like `.so` but in J2K, e.g. `libcore.jo`")
* Replaces the name `.so` of design 11 / section 71 for libraries that only J2K programs use (the C border and plugins stay a later question).
* What is inside (the assistant's proposal, adjustable): the interface (`.jh`, section 80) and the code of each function as symbolic IR (not ARM64 text), bound to the version of the compiler. A program that uses it is compiled with the IR of the library functions in view (inlining across files stays possible) and is still ONE ELF file; no loader, no libc.
* It needs the syntax tree to make all the code (A6) and then the IR files per function (`docs/design/16-separate-compilation.md` section 9). The same format serves the ARM32 and x86_64 back ends. Not started; the order is A6, then `.jo`, then `jcmp -lib NAME`.
* Open points (docs/open-questions.md): the name of the tool command (`jcmp -lib`?), whether a library may hide its source, how the version binding is shown, the rule that owners (String, T[], alloc) do not cross the border of a library that is called, not inlined.

## 84. The CPU level on the ARM32 target (designed by AI at user request, adjustable; owner, 2026-10-21: "the work at the CPU level must exist")
The statements of the low level (section 63, `register { }`, `naked`, `abi`, `raw<>`, `Reg::`) and the library layer (`Cpu`, `Atomic`, `Mem::barrier*`, `Cache`) are the same words on both targets; what a word means on ARM32 is:
* **Register names stay `x0 .. x30`** (the same source builds for both targets). On ARM32 they are the virtual registers of the compiler: a `register { }` block or a `naked` function is compiled like the other code (64-bit values, the `in` and `out` moves, the arithmetic, loads and stores, `goto` and `if ... goto`, `svc(n)` with the number of the ARM64 table, `call` / `tail`, `Bit::` functions). The instructions are the ones the target needs, not the ones written; the result is the same.
* `raw<u32>[...]` / `raw<u8>[...]` are the machine words of the target, put in the code as written (ARM mode, little endian). Around a run of them `r0 .. r9` hold `x0 .. x9` (the low 32 bits) and the registers are stored back after the run (the high word of `x0` is all ones for a number -4095 .. -1, else 0). `r10` is the thread block, `r11`, `r12` are free inside the run, `sp` is the stack; a function that has raw words keeps no variable in `r4`, `r5`, `r8`, `r9`.
* `Cpu::inst("name", ...)` on ARM32: an instruction that the compiler has a meaning for (`add`, `sub`, `mov` ... the same as on ARM64) is compiled like the other code; these ARM32 instructions are assembled into machine words (the registers are `Reg::x0 .. Reg::x9`, which are `r0 .. r9`): `and eor sub rsb add adc sbc rsc orr bic` (a register or a number that fits the immediate form of ARM; a trailing `s` sets the flags), `mov mvn tst teq cmn`, `mul mla umull smull udiv sdiv`, `uxtb uxth sxtb sxth`, `ubfx sbfx`, `ldr str ldrb strb ldrex strex`.
* Not on ARM32 (the compiler says so): `Sys::name` registers (`mrs` / `msr`), `Cache::clean / invalidate / zero` (privileged), the other instructions of ARM64 written as text.
* `Cpu::wait / event / send_event / pause / nop / isb` are `wfi wfe sev yield nop isb`; `Cpu::counter / frequency` read the virtual counter (`mrrc` / `mrc p15`); `Cpu::id` is the system call `getcpu`; `Mem::barrier*` are `dmb` / `dsb`; `Cache::clean_code / invalidate_code` are `cacheflush`; `Atomic::*` are `ldrexd` / `strexd` loops on the 8-byte word.

## 85. Decisions of the owner on `docs/decisions-for-1.0.md` (2026-10-22)
Answers given by the owner (the words are the owner's; what is marked "AI" is the assistant's design at the owner's request, adjustable):
* 1 `.jo` is the extension of a compiled J2K library: **confirmed**. Its goal (owner, 2026-10-22): **like a `.so` when making apps** — a library that is built once, shipped and replaced on its own, and used by programs and apps without building them again. (This changes the answer to 2 below.)
* 3 The command is  `jcmp core.jk -o core -l`  (the option `-l` turns the source into a library: `core.jo`).  Not written yet; waits for the syntax tree to make all the code (A6).
* 5 The register names stay `x0 .. x30` on ARM32 (the same source for both targets): **ok**.
* 8 The wording of the ownership messages: the assistant drafts, the owner edits: **ok**.
* 9 `Regex` and `Toml` grow later (planned after 1.0): **ok**.
* 10 `net` as objects (`Listener` / `Connection`): **ok** (as answered before; after 1.0).
* 11 Flags of the CPU for the writer: **ok** — `Bit::add_carry(a, b, c)` (the sum and the carry out) and `Flags::c / z / n / v` readable inside `register { }` (AI: the shape of the result of `add_carry` is a struct with two fields, to be written).
* 12 Single-instruction wide arithmetic: **ok** — `Bit::mul_hi`, `Bit::mul_wide`, `Bit::div_rem`, `Bit::add_sat` (AI: names as written here).
* 13 A variable pinned to a register: the owner's final form (2026-10-22) is **`reg<int x19> c = 0;`** (the type and the register inside `< >`, then the name and `= value` as for every variable).
* The export marker for JNI (2026-10-22): the owner does not want both words (option C); between `export` (C rules) and `jni` (names of JNI) the owner has not chosen yet; JNI waits ("follow the plan first").
* 14 `jcmp -show NAME` (done) and `#expect instructions <= N`: **ok**.
* 15 `Cache::prefetch(p)`, `Cpu::speculation_barrier()`: **ok**.
* 16 `#require cpu "crc32"` and the functions of that extension: **ok**.
* 17 The order 14, 11, 12, 13, 15, 16 (one release for each): **acknowledged**.
* **1b, the real aim of `-l` (owner, 2026-10-22): "like C: write the `.jk`, compile it to a library, link it with JNI, and it is the brain"** — the library must be a real native shared library that an Android app (Java/Kotlin through JNI) loads: an ELF shared object with exported functions in the C calling rules (`libcore.so` for `System.loadLibrary("core")`; the Android loader wants that name), for ARM64 and ARM32. This replaces the idea of an IR file as the base: IR stays an optional extra for J2K-to-J2K inlining. Needs (not started): an ELF shared-object writer, exported functions with C-ABI entry thunks, a way to mark an export (the owner's syntax, not chosen yet), calls out to C (the JNI function table) through `abi`, and a global area that does not sit at a fixed address. See docs/open-questions.md, "JNI".
* 2 (what is inside `.jo`): the owner's worry (2026-10-22): *if it has to be built again often there may be problems* — so IR alone (it is tied to the compiler version) is not enough for a library that apps load like a `.so`. Proposed: **machine code with a fixed interface (C) plus the interface file `.jh`**, loaded at run time; the IR for inlining is an addition, not the base. Waits for the owner.
* Still open (the owner asked for more explanation): 4 (the input functions: wait for Enter, a raw line, the keys one by one), 6 (the hardware divide on ARM32), 7 (`cerr`). 4 (the input functions: wait for Enter, a raw line, the keys one by one), 6 (the hardware divide on ARM32), 7 (`cerr`).

## 86. `#expect instructions <= N` (owner's idea, 2026-10-22, item 14 of the decisions for 1.0; the form is the assistant's, adjustable)
* A directive in front of a function: after the code is made, the function must have **N instructions or fewer**; if it has more the compiler stops with `file:line:1: error: the function 'f' is made of K instructions, but #expect allows N at most` and a `help:` line (`jcmp FILE -show NAME` shows the code).
* The count is the number of instruction lines of the function in the final assembler text (ARM64), after the optimizer and the inlining; a function that is inlined everywhere is not counted (it is part of its callers). The limit is a guard against a change of the program or of the compiler that makes the code longer without notice.
* On the ARM32 target the limits are not checked (the code has no register allocation yet, so its counts are another thing).

## 87. The wide arithmetic of `Bit` and the flags of the CPU (owner's choice 11 and 12, 2026-10-22; the names of the structs and the details are the assistant's, adjustable)
* There is no tuple (section 36): a function that has two results gives a struct. `Bit::add_carry(a, b, cin)` and `Bit::sub_borrow(a, b, bin)` give `BitCarry { int sum; int c; }` (the result cut to 64 bits and the carry or borrow out, 0 or 1; the numbers are unsigned for the carry). A number of many words is added word by word with them.
* `Bit::mul_hi(a, b)` is the high 64 bits of the 128-bit product of two unsigned numbers; `Bit::mul_wide(a, b)` gives `BitWide { int lo; int hi; }`; `Bit::div_rem(a, b)` gives `BitDivRem { int q; int r; }` (signed; the quotient goes towards 0; `b` is not 0); `Bit::add_sat(a, b)` is the signed sum that stops at the largest or the smallest number.
* In this version they are functions of the library that give the same result on both targets (written with the operations of the language). The owner's aim is "one instruction that is guaranteed": the optimizer will turn them into `adds` / `adc`, `umulh` and `sqadd` kind of instructions step by step, and `jcmp -show NAME` shows what was made.
* `x1 = Flags::c;` (also `z`, `n`, `v`) inside `register { }` and `naked` reads the flag of the CPU, 0 or 1, as the last instruction that sets the flags (`adds`, `subs`, `cmp`, ... written with `Cpu::inst`) left it. ARM64 only (`mrs x1, nzcv` and a shift); not on ARM32.

## 88. `cerr` (owner's choice 7, 2026-10-22: "cerr, put it in stdlib")
* `cerr << a << b;` is a statement like `cout`, with the same rules, that writes to the standard error (file 2). It is part of the standard library (`#import <stdlib>`), a word that cannot be used as a name, as `cout` is.
* How: the printing routines of the runtime write to the file `1 + (the word at 864 of the global area)`; a `cerr` statement sets the word to 1 for its length. So an exception thrown in the middle of a `cerr` statement leaves the output on the standard error until the next `cout` statement (a known limit).
* Not in the syntax tree yet (a function that uses `cerr` is made from the text).

## 89. Printing defaults of `cout` (owner's choice A of design 20, 2026-10-22)
* A `bool` prints as `true` / `false` (it was `1` / `0`); this holds for variables and for comparisons such as `cout << (n > 3)`.
* A pointer variable, and the address `@x`, print as `0x` and the address in hex; `null` prints as `0x0`. `(int)p` still prints a number and `p^` the value.
* The same in the tree path and the text path (`__print_bool`, `__print_ptr` in the runtime). Struct / enum printing, `hex()`, `ptr()`, `bytes()`, `show` and `dbg()` (options B-E) are not decided.
* Tests: t486 and the changed expected outputs of the tests that printed a `bool`.

## 90. `Input::read`: the keyboard as a library (owner's decision 4, 2026-10-22; names designed by AI at user request, adjustable)
* Namespace `Input`, module `read` (short names with `using Input;`): `read.line()` (a line without the new line, `""` at the end), `read.number()` / `read.try_number()` (a line as a whole number; the first throws), `read.enter()` (wait for Enter), `read.yes("question")` (asks `[y/n]`), `read.key()` (one key, no Enter, no echo).
* `read.key()` returns the code of the key; Escape 27; arrows 257 up, 258 down, 259 right, 260 left; -1 at the end of the input. On a terminal it switches the terminal to raw mode for one key and puts it back; when the input is not a terminal it is the next byte.
* It reads the file 0 byte by byte, so it does not share the buffer of `cin`: use one of the two in a program.
* Added after the first version (the names are the assistant's, adjustable): more keys from `read.key()` (261 Home, 262 End, 263 Delete, 264 PageUp, 265 PageDown, 266 Insert, 270 .. 273 F1 .. F4), `read.key_timeout(ms)` (the same key, -2 when none came in time), `read.password()` (a line without an echo), `read.decimal()` (a line as a number with a decimal part; throws when it is not one). Test t493 drives them through a pseudo terminal (tools/ptytest.py).
* The struct is `Input` (`Input::line()`), the short names live in `__System` like `term`.

## 91. `reg<int x19> c = 0;` (owner's choice 13, 2026-10-22)
* A variable pinned to a register is declared `reg<TYPE xN> name = value;` (N = 18 or 19 .. 25). It is the same thing as the older `int n @ x19 = 0;` (both stay; same rules and messages): the variable lives in that register for the whole function, also across calls.
* `reg` is a word only before `<`; a variable may still be named `reg`. Test t488 (the same program as t297), t489 (a wrong register).

## 92. `Cache::prefetch`, `Cpu::speculation_barrier` (owner's choice 15) and `#require cpu "crc32"` (choice 16) (2026-10-22; the names of the functions are the assistant's, adjustable)
* `Cache::prefetch(p)`: a hint that the line at the address is wanted soon (`prfm pldl1keep` on ARM64, `pld` on ARM32); it never faults, `null` is allowed. `Cpu::speculation_barrier()`: nothing after it runs ahead of the branches before it (`dsb nsh; isb` on ARM64, `dsb; isb` on ARM32). Test t490.
* `#require cpu "crc32"` at the top of a file says that the program needs that extension of the CPU. Then `Cpu::crc32(crc, 8 bytes)`, `Cpu::crc32c(crc, 8 bytes)`, `Cpu::crc32_u8(crc, byte)`, `Cpu::crc32c_u8(crc, byte)` work (the instructions `crc32x`, `crc32cx`, `crc32b`, `crc32cb`). Without the directive a call is a compile error ("this function needs the CPU extension crc32"); an unknown name is an error; on `-target arm32` the directive is an error (ARMv7 has no crc32). Tests t491 (checked against zlib: the crc32 of "123456789" is 3421780262, the crc32c 3808858755), t492.
* A program with `#require cpu "crc32"` checks at the start of `main` (`Cpu::require_check`, the bits of AT_HWCAP from the auxiliary vector) and stops with the message "this program needs the CPU extension crc32 ..." (exit code 1) on a CPU that lacks it, instead of an illegal instruction. Checked by hand with a library whose bit was changed (the CPU here has the extension).
* Open: more extension names (aes, sha2, lse) and the same on ARM32 later.

## 93. AI: models and training (owner's choices 2026-10-22; the exact spelling is OPEN)
* **Decided by the owner:** matrix product is `@` (`y = x @ w + b;`, `*` stays element by element); training has **both** forms: a one-line command and a hand-written loop (the command is sugar for the loop).
* **Owner's idea (to confirm):** the model is declared in a block written like `train.ai { ... }` (the owner asked "something like `train.ai{}`?").
* **Sketch for discussion (nothing is implemented, names may change):**
  ```
  model Chat {                       // or: train.ai Chat { ... }
      embed(256, 64);
      dense(64, 128);
      relu;
      dense(128, 256);
  }
  train Chat on data epochs 10 rate 0.01;          // one line
  for e in 0..10 { float loss = Chat.step(data.next()); }   // the same by hand
  Chat.save("chat.jw");  String out = Chat.ask("hi");
  ```
* Open: the keyword (`model`, `train.ai`, `ai`), whether layer names are functions or words, `@` needs a `Tensor` type first (library `#import <xtorch>`), the file format of weights.

### 93.1 Decided 2026-10-22: the keyword is `model` (owner); the rest below is designed by AI at user request, adjustable
* `model Name { ... }` declares the model (the name, e.g. `Chat`, is the name of the AI); inside it, one line per layer. A layer of neurons is `dense(in, out)` (every input to every xtorch); others: `embed(vocab, size)`, `attention(heads)`, `norm`, `relu`, `gelu`, `softmax`, `dropout(p)`, `repeat(n) { ... }` (for a transformer with n blocks). A small language model (SLM) and a large one (LLM) are the same declaration with other sizes.
* **What a model compiles to:** two things. (1) The code of the model is ordinary J2K compiled by `jcmp` into a program or a library (`-l`, so the app can call `Chat.ask`). (2) The knowledge is a **weights file `NAME.jw`** (architecture, vocabulary, numbers in float32; the library loads it at run time; it is not inside the program, so it can be trained again without compiling).
* **Data:** training data is plain text or **JSON** (`data.json`: a list of `{"in": "...", "out": "..."}` or of lines). `makej model` is the planned mode: it reads `makej.toml`/the `.jk` files, checks the JSON, and packs the program, `NAME.jw` and the data into one bundle `NAME.jm` (a tar the app and `jget` can install: `jget model NAME`).
* Open: the JSON field names, the layer list, quantised weights (int8) for the phone, and whether `.jm` is signed.

### 93.2 Decided 2026-10-22 (owner): the library is `#import <xtorch>` (not `<ai>`)
* Weights file: `.jw` was the assistant's own name ("J2K weights"), not a standard. Standards: **GGUF** (llama.cpp; the common format of small and large language models, one file with the weights, the vocabulary and the settings), safetensors (PyTorch), ONNX. Proposal (adjustable): `xtorch` **reads GGUF** (so existing open SLMs run in the app) and **saves its own trained model as GGUF too**; `.jw` is dropped. Owner to confirm.

### 93.3 Decided 2026-10-22 (owner): the weights file stays `.jw`; the runner of models is the library `xtorch`
* `.jw` is the format of J2K (own, simple: header, layer list, vocabulary, float32). A reader for GGUF may come later as an importer (not decided).
* Note for the implementation: `@` is already the prefix "address of" (`@x`). A binary `a @ b` can be told apart by position (after an operand), but the lexer/parser must be checked and a test added (cost: low, risk: the error message for `a @b`).

## 94. `read_*` become the module `read`: `Fs::read.text(p)` (owner, 2026-10-23: "the `read_` names as `read.key`"; designed by AI at user request, adjustable)
The same shape as `Input::read.key()` (90): the group of names that begin with `read_` is one module `read`. For files (namespace `Fs`, with `using Fs;` just `read.text(p)`): `read.text(path)`, `read.bytes(path)`, `read.lines(path)` throw on failure; `read.try_text`, `read.try_bytes`, `read.try_lines` return `Result`. The old names (`Fs::read_text` ...) stay until 1.0.0.0 (75). The other groups (`write_`, `tcp_`, ...) are not converted yet: the owner decides which next. Known limit: the result of a module call cannot be followed by `.len` directly (put it in a variable first). Test t508.

## 95. Inheritance: `struct Dog : Animal` (owner, 2026-10-23: "inheritance can be done too"; designed by the assistant at the owner's request, ADJUSTABLE, not implemented yet)
**Goal:** reuse fields and methods, and call the right method through a pointer to the base (a list of different animals), without a garbage collector and without hidden costs when it is not used.
**Proposed spelling** (the owner may change any word):
```
struct Animal {
    String name;
    virtual void speak(self) { cout << "...\n"; }        // virtual: the call is decided when the program runs
    void rename(self, String n) { self.name = n; }       // not virtual: decided when the program is compiled (as today)
}
struct Dog : Animal {                                     // a Dog has the fields and methods of an Animal, then its own
    int tricks;
    override void speak(self) { cout << self.name << ": woof\n"; }    // override: must match a virtual method of a base (an error otherwise)
}
Animal^ a = alloc Dog;                                    // a pointer to the base can hold a Dog
a^.speak();                                               // woof (the Dog's)
```
**Rules:** (1) one base only (no multiple inheritance); (2) the fields of the base come first, in the same order, so a `Dog^` can be used as an `Animal^` (no copy); (3) a struct with a `virtual` method, or derived from one, starts with one hidden pointer to its table of methods; a struct without any is exactly as before (same size, same speed); (4) a call through a value (`Dog d; d.speak()`) or a `Dog^` is decided at compile time (no table); only a call through a pointer to a base whose method is `virtual` goes through the table; (5) `override` without a matching `virtual` in a base is an error, a missing `override` is a warning; (6) assigning a `Dog` value to an `Animal` variable cuts the extra fields (a warning: "slicing"); (7) `base::method(self)` calls the base version (the spelling `Animal::speak(self)`); (8) `is` / `as` (a test of the real type and a safe cast) are a later step; (9) owned memory: freeing an `Animal^` frees the whole `Dog` (the size is in the table); the destructor-like free of fields of the derived struct runs first.
**Compared** — C++: `class Dog : public Animal`, `virtual`, `override` (the same words; no multiple inheritance, no private bases, no constructors that call each other: J2K has none); C#/Java: single inheritance, `override`; Go/Rust: no inheritance (composition + interfaces/traits): an alternative for the owner is interfaces without data inheritance (`interface Speaker { void speak(self); }` and `struct Dog impl Speaker`) which is simpler to implement and safer; both can exist. **Question for the owner:** data inheritance as above, interfaces only, or both?
**Work:** parser (`: Base`, `virtual`, `override`), field layout with a base prefix, lookup of a method through the chain of bases, the table of methods in the global data and its pointer written when an object is made (`Dog d;`, `alloc Dog`, array of Dog), the call through the table, the checks of the rules, tests. About 600 lines in `jc_stmt.j` / `jc_expr.j` / `jc_ast.j` / `jc_astlow.j` (both the text path and the tree path).

## 96. Interfaces (proposal of the assistant, 2026-10-23; NOT decided — the owner said both data inheritance and interfaces are wanted)
Rule of three: borrowed from other languages / easy for a person / easy for the machine.
| Option | Shape | Borrowed from | Person | Machine |
|---|---|---|---|---|
| **A** list the interfaces | `interface Speaker { void speak(self); }` and `struct Dog : Animal impl Speaker { ... }` ; a call through `Speaker^ s` | C# / Java / Rust (`impl`) | clear: the struct says what it promises; the compiler checks it | a pointer to an interface = the object pointer + a table (2 words) made where the conversion `(Speaker^)@dog` happens; no change to the layout of the struct |
| **B** by shape (structural) | the same `interface`, but any struct that has the methods fits, no `impl` | Go, TypeScript | shortest to write; a method renamed by accident drops out silently | same as A |
| **C** only virtual structs | no new word: a base struct with `virtual void speak(self);` (no body = must be overridden) is the interface; a struct can still have one base | C++ abstract classes | no new idea, but one base only (no "implements two") | already built (vtable of 1.2.0.0) |
Recommendation: **A** (explicit, checked, no hidden surprise; multiple interfaces per struct). C is the cheap first step if the owner wants it sooner.

## 97. Concurrency forms (proposal; superseded by section 130 for `async`/`await`/`spawn`/`chan`; today: `Thread`, `Mutex`, `Atomic` in `<cpu>`)
* **A library first (no new syntax):** `Task<T> t = Task::run(f, arg); T r = t.wait();` on a thread pool, and `Channel<T>` (`send`, `receive`, `close`). Easy to read, easy for the machine (threads), no change to the compiler.
* **B keywords `async` / `await`** (C#, JS, Rust, Python): a function marked `async` returns a `Task<T>`, `await` waits without blocking a pool thread; needs the compiler to turn the function into a state machine (a big step).
* **C coroutines `yield`** (Python, Lua, Kotlin): the function pauses itself; also a state machine.
Recommendation: **A now**, B later when the use is clear (the engine and the store need tasks, not the keywords).

## 98. Default arguments and named arguments (DECIDED 2026-10-27: A, designed by AI at user request "ตัดสินใจเลย", adjustable; B can be added later)
* **A** default in the declaration: `void draw(int x, int y, int color = 0xFFFFFF)`; the call may leave it out. Borrowed from C++/C#/Kotlin; the compiler fills the missing value at the call (no overloads).
* **B** A plus named arguments at the call: `draw(10, 20, color: 0xFF0000)` (C#, Kotlin, Python) — good for engine APIs with many options.
Recommendation: A first, B when the owner likes it.
**Decision:** A. A default value is a constant expression after `=` in the declaration, only on the last parameters; the compiler fills the missing value at the call. Named arguments (B) stay open.
**Built** 2026-10-27: constants only (whole number, bool, char, null, enum member), also on methods; test t519.

## 99. Text with values inside (DECIDED 2026-10-27 by the owner: A; see docs/design/20-printing.md for `cout`)
* **A** interpolation `"x = {x}, y = {y + 1}"` (C#, Python f-strings, Kotlin `$x`): the least to write; the compiler builds the String.
* **B** a function `Fmt::text("x = {}, y = {}", x, y)` (Rust `format!`, C++ `std::format`): no new syntax in the string; the arguments are checked by count only.
* **C** keep `+` and `str(x)` (today).
Recommendation: A for a plain `{name}` / `{expression}` (escape with `{{`), B stays as the library form.
**Decision (owner):** A, interpolation `"x = {x}, y = {y + 1}"`, `{{` and `}}` for literal braces; `Fmt::text` may come later as a library form.

## 100. Interfaces: the word is `itf` (owner, 2026-10-28; option A of section 96 with the short keyword; not built yet)
`itf Speaker { void speak(self); }` and `struct Dog : Animal impl Speaker { ... }`; a call through `Speaker^ s`. The owner chose the spelling `itf` (short, like `int`). Everything else of section 96 A stays as written there.
**Built 2026-10-28 (version 1, designed by the AI at the owner's request "ทำให้เสร็จ", adjustable):** `itf Name { methods; }` is a struct whose methods are all virtual and have no body (the compiler makes a body that stops the program with a message); `struct Dog impl Name` is `struct Dog : Name` with checks: the name must be an `itf`, every method of it must be written (compile error otherwise), and no `override` word is needed. A pointer to the interface is a pointer to the struct (`Name^`, the same table of methods as inheritance), so there is no second pointer. Limits of version 1: a struct has ONE base or ONE interface (`: Animal impl Speaker` is refused); several `impl` and `itf` that extend another are the next step (they need a table of methods per interface and a pointer adjust). A virtual method without a body is also allowed in a plain struct. Tests t530 to t532. ARM32: virtual calls work (fixed 2026-10-28: main fills the tables of methods when it begins, because the ARM32 start only copies numbers).
**Next step for itf (design note, not built):** several `impl` and `: Base impl X` need every object to have its table pointer at a place the caller knows. Plan: the hidden pointer `__vt` of a struct that has virtual methods or implements an itf is always the FIRST field (offset 0; today it is put where the first virtual method is written, after the fields before it), and the table of methods gets a fixed block per itf (the id of the itf is its number in the program), so `p^.speak()` through `Speaker^` is `table = *p; fn = table[block(Speaker) + slot]`. This changes the layout of existing virtual structs (fields move 8 bytes) and the tables (bigger), in both code paths and on ARM32. Do it only when a program needs a base and an interface together, or two interfaces.

## 101. Library names for the camera and vision (DECIDED 2026-10-29 by the owner; no syntax, names only)
* The camera API for J2K programs is the library **`<camcv>`** (the camera and the computer-vision calls that go with it: open, frames, snapshot, record, preview with overlays) and the vision library is **`<vision>`** (image operations, detection). The first draft of the plan had `<cam>`: it is `<camcv>` now.
* Recording video may use the **hardware recorder** of the phone (MediaRecorder / MediaCodec); the owner's rule "our own decoders" is for playing, and stays.
* The first detectors of faces and hands: the owner said **wait, plan first**: nothing is chosen yet (not the phone's own detectors, not a model); the plan keeps the question open (docs/open-questions.md).

## 102. Small numbers for AI and sound: `f16`, `bf16`, `i8`, `i4` (PROPOSAL 2026-10-29, asked by the owner "f16 and i8, how?"; NOT decided; the owner chooses)
**What the phone can do** (`/proc/cpuinfo` of the Kirin 990, Cortex-A76: `fphp asimdhp asimddp`): FP16 arithmetic in NEON (8 half floats in a 128-bit register, twice the speed of f32 and half the memory), and the int8 dot product `SDOT` (16 int8 x 16 int8 into 4 int32 in one instruction): the base of fast quantised neural nets. No bf16 hardware (`bf16` is only a storage format: it is the top 16 bits of an f32).
**What exists in J2K now:** `i8`, `u8`, `i16`, `i32`, `u32`, `u64`, `f32`, `f64` (floats are `f32`/`f64`, section about names in LANGUAGE.md), vectors `f32x4 f64x2 i32x4 i64x2` in `<simd>`. So only the following are new.
**Proposal (A, my recommendation): storage types + explicit conversion, then vectors**
* New scalar types **`f16`** (IEEE half) and **`bf16`** (brain float), in the same family as `f32`/`f64`; **`i4`/`u4`** only as packed array elements (two per byte), not as variables. `i8`/`u8` are already there.
* **Arrays and structs store them with their real size** (`f16[] a` is 2 bytes an element; a block of quantised weights is a struct of `f16` scale + 32 `i4`).
* **Arithmetic is done in the wide type:** `h + h` is an `f32` (like `u8 + u8` is an `int`), so there is no hidden loss; the narrow result is written with a cast `(f16)x`. Conversions are explicit casts `(f32)h`, `(f16)x`, `(i8)v` (with saturation by a library call `Sat::i8(v)`).
* **`<simd>` gets the vector forms that matter:** `f16x8` (`+ - *`, fused multiply-add, convert to two `f32x4`), `i8x16` / `u8x16`, `i16x8`, and the operations `a.dot(b)` (SDOT: `i8x16` . `i8x16` -> `i32x4`), `a.widen_lo()/widen_hi()`, `sat_add`, `shift_narrow`.
* **Pros:** small change in the compiler (a type with a size and two conversion instructions `fcvt`; the vector forms are NEON instructions the backend learns one by one); no surprises in arithmetic; exactly what a quantised matmul and a mixer need. **Cons:** a loop written with `f16` scalars is not faster by itself: the speed comes from the vector forms.
**Option B (smaller first step):** only the vector types and array loads/stores (`f16x8::load(@a[0], i)`, `i8x16::load`), no scalar `f16`; add the scalar type later. **Option C (bigger):** full scalar arithmetic in `f16` (`fadd h0, h1, h2`), keeping the narrow type through expressions: nicer, rarely needed.
**Order I would build:** B first (two weeks of work: `i8x16.dot` and `f16x8` give the fast matmul), then the scalar types of A. Tests: golden values for conversions (rounding, subnormals, inf/nan), a dot-product test against a scalar loop, a matmul benchmark in `bench/` against C intrinsics (the numbers of bench/README.md: C NEON 7-8 GFLOPS).

## 103. Decisions of the owner, 2026-10-29 (names and directions; no syntax)
* **The browser of Jaric is called `Jrawser`** (the window and the tool; the engine is the system WebView: accepted). The small web server of the plan keeps its working name `jserve` until the owner says otherwise.
* **The assistant is local only** (nothing goes over the network; the plan's tier 2 is dropped). The AI framework `xtorch` is to be made usable **fast** (the first work after the benchmarks).
* **mulap** is to look and work like a lap/lab app (the owner: "like lap"; to be confirmed what is meant) and its screen is **landscape** (a wide studio: pads at the left, the timeline above, the mixer below).


## 104. `i8x16` and `a.dot(b)` (built 2026-10-30; the owner chose option B of section 102 and asked to continue; names as proposed there)
Built as proposed in 102, option B (vector types first): `i8x16` in `<simd>` with `load(i8^ p, i)` / `store`, `+` `-` lane by lane, and `a.dot(b)` -> `i32x4` (SDOT: four sums of four products). Not built yet from 102: `f16x8`, `u8x16`, `i16x8`, `widen`, scalar `f16`/`bf16`/`i4`. Not on ARM32 (compile error). Designed by AI at user request; adjustable.


## 105. `jout` and `jin` (owner's decision, 2026-11-03)

The owner decided that `cout` is also written `jout` and `cin` is also written `jin` ("it does not affect the users": the old names keep working). The compiler reads `jout` as `cout` and `jin` as `cin` in the lexer, so everything that works with the old names works with the new ones, in the same program too. New texts (README, tutorial, lessons) use `jout` and `jin`; the old pages are changed step by step. `cerr`, `coutf` and `cinf` are not renamed yet (question for the owner in `docs/open-questions.md`: `jerr`?). A variable called `jout` or `jin` is no longer possible (as `cout` and `cin` were never). Test t567.


## 106. `cout`, `cin`, `cerr` go away; `jerr` (owner's decision, 2026-11-03)

The owner decided that the old names leave the language: `jout`, `jin` and `jerr` are the names (`jerr` is the new spelling of `cerr`; the compiler reads it as `cerr` from now on). The plan so that nobody is hurt:
1. **1.2.11:** `jerr` works; `jcmp migrate [-c] FILE...` rewrites `cout` / `cin` / `cerr` to the new names in the code of a file (not in strings or comments); the old names still work with no message.
2. **1.2.12:** the standard library, the tests, the examples and all the documents are migrated with `jcmp migrate` (one commit, checked by the whole suite and `doccheck`); `-Wold-io` (off by default) warns about the old names.
3. **1.3.0.0:** the warning is on by default (it names the line and says `jcmp migrate`).
4. **2.0 (or when the owner says):** the old names are an error with the same help line. A program that had a variable called `jout` / `jin` / `jerr` must rename it (they are reserved words from 1.2.10).
`coutf` and `cinf` follow the same way when the owner chooses their new names (question in `docs/open-questions.md`). Test t568.


## 107. Layout helpers for `jout` (owner's decision, 2026-11-03)

The owner chose option C for formatted output: **no `joutf`/`jinf` keywords and no format strings.** Layout is done with ordinary functions in the stream:
`jout << fmt(x, 2)` (fixed digits), `tohex(n)`, `tobin(n)` (named so, because `hex` is the object of `using Hex`), `pad(s, w)` (left aligned, spaces on the right), `padl(s, w)` (right aligned). They are plain functions of `std/fmt.j` over `Fmt::fixed / hex / bin / pad_right / pad_left`; the long names stay. Reading stays `jin >> x`. Other forms (`{}` as in Rust, `%` as in C) were offered and not chosen; they can be added later as a shortcut because they do not conflict with this. Test t570.


## 108. Owner's answers on the open language questions, 2026-11-03 (recorded by the assistant; the forms are the ones proposed in 67, 97, 101-107 and design 25)
1. **Slices:** accepted: option B first (a library type `Span<T>`, no compiler change), the sugar `a[1..5]` can come later. Name: **`Span<T>`** (owner, 2026-11-03: "เอาspan").
2. **`comptime` vs `init`:** accepted: keep `init {}`; `comptime` is added later.
4. **Tests:** accepted: `test "name" { ... }` blocks, run by a test runner (`jc test` / `makej test`). The exact form is built after the runner exists.
5. **volatile / device reads:** accepted: `@keep` stays the way to say it (a word `volatile` may be added later as a name for it).
6. **async:** the answer to "what should we do": keep threads + `Task<T>` + `Channel<T>` (a library, no new keywords); `async`/`await` are not built now.
7. **Names:** `::` separates a group (`Fs::read_text`, like `std::cout` in C++); `.` calls on a value or a module object (`f.read`, `s.len`). Nothing changes; `_` inside long names stays. (Option "read.text" of the old question is not taken: it would mix the two meanings.) The owner also accepts the long function names behind a module object, `fs.read_text(p)` (with `using Fs;`): added as aliases of `fs.read`, `fs.write`, `fs.append`, `fs.lines` (`fs.read_text`, `fs.write_text`, `fs.append_text`, `fs.read_lines`), test t571.
8. **Language server:** asked "which way": proposal: one program, `jcmp lsp` as a mode of it; split into a library only if it proves too slow.


## 109. Writing short and keeping the identity (the owner asked on 2026-11-04: "I want it written short, but the identity kept"; designed by AI at user request, adjustable; the options and the measurements are in `docs/design/30-less-to-write.md`)
**The test that a shortening must pass** (so that the language stays itself): (1) it removes a shape that really repeats in real programs (counted in design 30); (2) it adds no symbol where a word does the work; (3) it keeps these as they are: `self.` written in methods, `xor`, the pointer `^` and `@`, the module names `Fs::`, `for i in a..b`, `jout <<`, `int` as the 64 bit whole number, no `a ? b : c`.
**What is decided as the plan (each one is built in 1.3.x with tests and with a line in the tutorial; until then the long forms stay valid and nothing is removed):**
1. **A local with its type from the value: `var x = expr;`** (borrowed from Kotlin, C#, Swift and JavaScript; the type is the type of the value, fixed for the life of the name). It removes the long types that the right side already says: `var r = Json::parse(line);` instead of `Result<JsonDoc, Error> r = Json::parse(line);`. A name needs an initial value. The word is `var` (a word, not a symbol).
2. **`if` that gives a value: `double m = if h < w { h } else { w };`** Both branches are required, each one a single expression in braces, both of the same type. No `? :`.
3. **An array literal: `["-c", cmd]`, `[1, 2, 3]`** The element type comes from the left side (`String[] a = [...]`) or from `var` and the first element; all elements have that type; `[]` needs the left side. It builds the same array as `arr(n)` and the pushes.
4. **The missing sized types `i16`, `u16`** (and `i32`, `i8` everywhere they are accepted): the family of 8 / 16 / 32 / 64 bits, signed and unsigned (`u8 u16 u32 u64`, `i8 i16 i32` and `int` for 64). A value read from memory as `i16` is a whole number that is already extended.
5. **No change** (the owner's words kept): `self.` explicit, methods with `(self)`, `xor`, `^` for pointers, no ternary symbol, no implicit fields, `jout <<`.
**Writing rules** (the style that goes with them, in `docs/STYLE.md`): use the short forms that exist (`jout << "n={n + 1}\n"`, `.or(default)`, `min` `max` `abs` `clamp`, the short module names `fs.read_text(p)`), no pointer cast unless the element type changes, one statement on a line, a name in snake_case, a type in CamelCase.
**Already true and not used enough** (found while writing real programs): `else` may start a new line; `@arr` converts to a pointer of the same element type without a cast; `Option` and `Result` have `.or(default)`; a text may hold `{expression}`.

## 110. `int` becomes 32 bits, `i64` is the 64-bit integer (owner's decision, 2026-11-06)
The owner decided (option C of the width discussion): `int` is the 32-bit integer (what is `i32` today); `i64` stays the 64-bit integer. Reason: the speed of games and training (cache, NEON lanes, the same size as C and Java), and the same names as the other languages. Today `int` is 64 bits.
Open details, recorded in `docs/open-questions.md` (Thai) for the owner; defaults the assistant will use until answered (designed by AI at user request, adjustable):
* `i32` stays as another name of `int` (no code breaks that already writes `i32`).
* an integer literal that does not fit 32 bits has the type `i64`; arithmetic of two `int` stays 32-bit and wraps (as in C/Java); mixing `int` and `i64` widens to `i64`.
* array length, index and `sizeof` have the type `i64` internally (an `int` index is widened); `arr.len` is `int`.
* pointers cast to `i64`, not `int`.
Migration (the compiler is written in J2K and uses `int` as 64-bit everywhere): (1) rename every existing `int` of the compiler, `std/`, libraries, tests and documents to `i64` mechanically (the meaning stays), bootstrap and test; (2) switch the meaning of `int` to 32 bits in the compiler and the seed assembler is not touched; (3) then narrow `i64` back to `int` where a value is small, file by file, with the tests as the guard. Release as a major step (2.0.0.0 or 1.3.0.0, the owner chooses) because the meaning of `int` changes for every user program.
Owner's answers, 2026-11-06 (they settle the open details of section 110): (1) `i32` becomes `int` (`i32` stays only as another name of it); (2) yes: a literal that does not fit 32 bits is `i64`, and `int + int` wraps; (3) yes: array length and index are `i64` internally and `arr.len` is `int`; (4) no release of this change now: "the speed is not good yet"; it ships later with the speed work, the version is chosen then.
Owner's choice, 2026-11-06: option C for the name `i32`. After the switch `i32` is still accepted and means the same as `int`, but it is the old name: the documents, examples and new library code write `int` only. The word can be removed later in one place (the lexer) if the owner wants no `i32` at all. SIMD names (`i32x4`, `i64x2`) and pointers like `i32^` keep working.

## 111. Sized integers, `fn` / `fnv`, `main` without `return`, `for` (owner's decisions of 2026-11-25; built in 1.2.30.0 unless marked)
* **`i16` and `u16`** (item 4 of section 109 done): 16-bit whole numbers, the family `i8 i16 int i64` and `u8 u16 u32 u64`; `i32` stays as another name of `int` (the vector code uses it: `i32x4`). `char` stays one byte (explained in the README).
* **`fn` returns `int`, `fnv` returns nothing**; other types keep the full form (`f64 area()`). The old forms keep working.
* **A `main` that gives a value and has no `return`** warns (`[-Wmain-return]`) and returns 0; `fnv main()` has no result and no warning.
* **`;` stays** (the owner: it shows where a statement ends).
* **No `var`** (the owner): withdraws item 1 of section 109; a local is written with its type in front, a long type in full.
* **`for` is the C form without parentheses** (as `if` and `while`, sections 18 and 56): `for int i = 0; i < n; i++ { ... }`; nested loops are nested blocks. The range form `for i in a..b` is planned to go at a later migration (not in this release; it still works).
* Other decisions of the same day are recorded in the private notes until they are built.
* **Built in 1.2.31.0:** a lambda written `fn(int a, int b) { ... }` / `fnv(...) { ... }` (the old `int(int a, int b) { ... }` stays); `alloc<type name>(count)` and `free<name>` (the bracket forms stay); the line `#!using asm` (accepted; the low-level words are open in every file for now); the result of a function with a small result type (`i8 i16 u8 u16 char`) is cut to it at `return`.
* **`for x in list` goes too (owner, 2026-11-25):** with `for i in a..b` the only loop with a counter is the C form `for int i = a; i < b; i++ { ... }`; a walk over a collection is written with an index (std: 2 uses, the compiler: 4, tests: 34; the range form: std 896, tests 684, tutorial 217: a migration tool does it). The migration keeps the one thing the range form promised: its end is worked out once, so a bound that is not a constant or a plain variable is kept in a variable first (this needs several declarations in the head: `for int i = 0, n = f(); i < n; i++`).
* **`int` arithmetic wraps at 32 bits everywhere (owner asked "should it?", 2026-11-25; the assistant's answer: yes, it is the documented rule and C's result):** today only a store cuts the value (`a + a < 0` with a = 2000000000 is false, C says true). Planned: the value is cut at 32 bits where it is used (compare, divide, remainder, shift right, conversion to a wider type or to a float, argument, result, index); the optimiser drops a cut that a value cannot need.
* **Built in 1.2.33.0:** `int a = 1, b = 2;` (the type belongs to every name; also in the head of a `for`; a `<` in the statement means it is not read as a list) and `using A, B;`.
* **Built in 1.2.34.0:** the ending `.jex` for a program (`jcmp hello.jex` -> `hello`) and for an import; `.j` stays the ending of a component.
* **The counting loop (owner, 2026-11-26, chosen from options; PLANNED, not built):** `for i = 0 < n; i++ { ... }`: the counter `i` is an `int` and only an `int` (no type word is written; the loop declares it). A counter of another type is declared before the loop (`double x;` and then a C `for x = 0.0; x < 1.0; x += 0.1 { }`). The older `for i in a..b` and the C form with a type word are replaced by it in the migration.
* **No rounding (owner, 2026-11-26: "no need to round anymore"):** a double that becomes an int loses its fraction, as in C (`(int)2.666` is 2, `(int)2.444` is 2). A rounding stays something the program writes (`round(x)`).
* **Roots and math (owner, 2026-11-26):** the prefix sign `√x` is the square root (chosen from the options; PLANNED, not built): `√x`, `√(a * a + b * b)`, a double, the same as `sqrt` (an ASCII name for people who cannot type the sign). `math.sqrt(x)` stays valid; after `using Math;` the short names are bare (`sqrt(x)`): no exception to section 77 is needed. `abs`, `min`, `max` are taught in the tutorial and are to work for whole numbers and doubles (today `abs` takes a double only and a whole number needs `iabs`, `imin`, `imax`). The sign of the power (`**` proposed) and the meaning of `%%` are open.
* **Roots and powers, final (owner, 2026-11-26):** no `√` sign (the idea is dropped): the square root stays `sqrt(x)` / `math.sqrt(x)`. The power is written `**` (`x ** 2`, `a ** 0.5`): PLANNED, not built. Open: the type rules (a whole number to a non-negative whole power gives a whole number; two doubles give a double; a mixed pair needs a cast as everywhere), the order (right to left, tighter than `*`), and what `%%` means.

## 112. Decisions made by the assistant at the owner's request ("decide the plan", 2026-11-26): designed by AI at user request, adjustable
Each one is judged by the rule of three (borrowed from other languages, easy for a person, easy for the machine) and by what it costs to read. Nothing here is built yet unless it says so.
1. **The counting loop** `for i = 0 < n; i++ { }` (the owner's form): `i` is an `int` declared by the loop; the bound `n` is worked out once at the start; `i` may not be assigned in the body (an error): this is what lets the optimiser unroll and vectorise it as it does the range form today. The step is `i++` or `i += k` with a constant `k > 0`. Anything else (another type, a step down, a condition of several parts, a counter that the body changes) is the C `for` with a declared variable: `double x; for x = 0.0; x < 1.0; x += 0.1 { }`. Measured on the neural network: 535 tokens (8 % shorter than C; the full C form is 568).
2. **`for i in a..b` and `for x in list` are removed** at the migration; there is no special form for the xtorch library (a switch of syntax by a `using` is a hidden change of the meaning of the code). Both keep working with a warning until then.
3. **Struct literal** `Point p = {x: 1, y: 2};` (names show what is set, the order is free): YES. **Array literal** `String[] a = ["-c", cmd]; int v[3] = [1, 2, 3];` (spec 109): YES. **A two-dimensional array from a list** uses nested braces as in C: `double m[2][3] = {{1, 2, 3}, {4, 5, 6}};`; the flat list is not accepted (it hides which row a value is in).
4. **`loop { }`** for an endless loop: YES (one word instead of `while true`; the cost is the same). **`elif`: NO** (it saves one token and adds a word; `else if` stays). **`view<T>(p)`** for a pointer seen as another type: YES (1000 pointer casts in the library: the name says that nothing is converted, the bits are only read again as T; the cast `(T^)p` stays and gets a warning at the migration).
5. **The power `**`:** a whole number to a whole non-negative power gives a whole number (it wraps at 32 bits like the other `int` arithmetic; a negative constant exponent is an error, a negative one found at run time stops a `-d` build); two doubles give a double; a mixed pair needs a cast (the rule of the language). Right to left (`a ** b ** c` is `a ** (b ** c)`), tighter than `*` and than the minus of its left side (`-x ** 2` is `-(x ** 2)`), as in Python. A small constant exponent (2, 3) is written out as multiplications. `%%` is NOT adopted (no agreed meaning): `%` stays.
6. **abs, min, max** are generic (`abs(-5)`, `abs(-2.5)`, `min(3, 9)`, `max(1.5, 2.5)`): the same names for whole numbers and doubles; they are taught in the tutorial and reached as `math.min(...)` or bare after `using Math;`.
7. **Order of the work:** (a) correctness first: `int` wraps at 32 bits where used (decided), the text-path bugs; (b) the syntax set above in two releases (the counting loop with its checks and `**` first; then the literals, `loop`, `view`, generic abs/min/max); (c) speed: the ARM32 register allocator (the gate before x86_64) in parallel with the ARM64 gaps; (d) game benchmarks and the engine's needs; (e) the migration tool and the library arrangement by layers as one migration release; (f) x86_64 when both speed tables pass.
* **Division and remainder (owner, 2026-11-26: "// should exist"):** `//` is the division that rounds down (floor): `-7 // 2` is -4, while `/` stays the C division that cuts the fraction (-3). PLANNED, not built. `%` stays the C remainder (essential: hashes, wrap-around, digits, time). Proposed by the assistant, not yet answered: `%%` is the remainder that goes with `//` (never negative for a positive divisor: `-7 %% 3` is 2), so that `a == (a // b) * b + a %% b`. A big matrix product stays a named call (`a.matmul(b)` in `<xtorch>`: the cost is visible); a small `mat3`/`mat4` product is `a * b` through `operator mul` as today; `@` is not used as an operator (it is the address-of sign).

* **Owner, 2026-11-26 (final answers):** `for i in` (and `for x in list`) is REMOVED (the counting loop `for i = 0 < n; i++` and the C `for` remain); `%%` does NOT exist (no such operator; `%` and `//` stay). Priority order of the work: see docs/plan-parts.md "Plan in order of importance".
* **Owner, 2026-11-26: `local` hides a name.** `local` before a function, a global variable or a struct at file level means: only this file sees it (another file that imports it gets an error that names the declaring file and says to remove `local` if it should be public). Chosen over `static` (which already means "no instance needed" in a struct) and `private`; reason from the owner: in a game nobody else should see or change the internals. The optimiser may remove or inline an unused `local` function. `local` hides names in the language; it does not hide the code: for that the library is built as a `.jo` without the source (plan part 3). Not built yet.

* **Owner, 2026-11-26: constants of the compiler and conditional compilation.** (1) The compiler defines constants before a program is read, as ordinary `#define` lines (the text replaces the name; a `#define` of the program with the same name replaces them): `ARCH` ("arm64" or "arm32"), `VERSION` (the version of the compiler as a text), `POINTER_BITS` (64 or 32), `BIG_ENDIAN` (0), `DEBUG` (1 with -d, else 0). More may be added (file and line, the features of the CPU) when the owner asks. (2) `#if CONDITION` ... `#else` ... `#end`: the lines of the part that is not chosen are not read at all (they may be anything, even wrong code); the condition has numbers, "texts", names (an undefined name is 0), `== != < > <= >= && || !` and `( )`; `#if` can be nested; `#else` is optional. Chosen by the owner from three spellings (Compiler::, __ARCH__, #define) and two ways of conditions (#if or a plain `if`). Built in 1.2.38; test t638.

## 113. `str` is the short name of `String` (owner's request, 2026-11-26)
`str s`, `str[] v`, `fn f(str name)` mean the same as `String`. `str(x)` is still the call that makes text from a value, and a variable
called `str` still works: the word is the type only when a name or `[]` follows it (`str xor 1`, `str and x` keep a variable).
`String` stays valid (`jex migrate` may rewrite it later). Built by a rewrite in the lexer (`str_is_type_here`), test t645.

### 113a. `stg(x)` makes text from a value (owner's choice, 2026-11-26)
`stg(n)` is the call that `str(x)` was, so the call does not repeat the type name `str`. `str(x)` still works (kept for old code; a later
`jex migrate` can rewrite it). Built in the lexer next to `str`, test t646.

## 114. `int a, b = 5;` gives the value to every name before it (owner's request, 2026-11-26)
A name in a declaration list that has no `=` takes the value of the next name that has one: `int a, b = 5;` is `int a = 5; int b = 5;`,
`double x, y = 2.5;` both 2.5, `int e = 7, f, g = 9;` makes f = 9. Names with no value after them (`int c;`) stay uninitialised as before.
This is different from C (where only `b` is set); written in LANGUAGE.md. Built in `decl_commas` (jc_expr.j), test t647.

## 115. Decisions of 2026-11-27 on shortening (owner)
* **Early return stays:** `if c { return x; }` (no `return x if c;`).
* **`=>` for a one-expression function** (`int f(int a) => a * 2;`): YES. Only one expression; more lines use braces as before.
* **`p^.field` stays** (no auto-deref: a pointer must be seen).
* **`alloc<n>(...)` and `free<n>` are reserved words of the language**: written without `Mem::` and without any `#using`. The other functions of the group
  `Mem` (`copy`, `fill`, `compare` ...) are used after `using Mem;` at the top of the file (then `copy(a, b, n)`); without it they are written `Mem::copy(...)`.
  **Correction (same day):** `using NAME;` (no `#`) ALREADY EXISTS (`using stdlib;`, `using Mem;`, `using Sys, Fmt;`, `using enum Kind;`) and works for the group
  `Mem`; so no new `#using` is made, the existing `using Mem;` is the way, and only `alloc<n>` / `free<n>` are built as reserved words. A name of the file itself wins over a used one.
  Related: `#!using asm` (decision of docs/design/34) is the low-level mode of a file and is a different directive.
* **Struct literal with field names** `Enemy{ x: 10, y: 4 }` (missing fields = 0), next to the positional `{7}` that exists: asked for, option shown, built with `=>` and `#using` in 1.2.40.0 (owner has not yet said no).
* Open: item 3 (automatic widening of a number, the assistant recommends yes, a warning when a product may overflow before it widens).
* There is only `struct` (value type with methods, `static`, one base, `virtual`/`override`, `itf`); no `class`. A reference `class` would need a decision on memory (no GC).

* **Low-level file mode is written `#!asm`** (owner, 2026-11-27; it was `#!using asm` in docs/design/34): at the top of a file, the whole file may have raw instruction
  lines; without it the names of the instructions (`mov`, `x0`) are not reserved. `#!asm` starts with `#!`, so it cannot be mixed up with `using NAME;`.
  Built with the other low-level steps (WP3); not yet in the compiler.

## 116. The compiler and its Library folder share an ABI number, not the exact version (owner chose option B, 2026-11-27)
`Library/ABI` holds one number; the compiler has `JCMP_ABI` (jcmp/jcmp.jk). A Library folder with an `ABI` file is used when the numbers are equal, whatever
`Library/VERSION` says (so a small release needs no new library). A different number is refused with both numbers named. A folder with no `ABI` file keeps the
old rule (the same version). `gen_std.sh` writes `Library/ABI`; `release.sh` ships it. Raise `JCMP_ABI` only when the compiler and the library stop fitting
together (a renamed runtime function, a changed layout). Test: the extlib block of run_all_tests.sh.

## 117. `str(x)` is removed; `stg(x)` is the only call that makes text from a value (owner, 2026-11-27: "cut str() so that they do not repeat")
`str` is the name of the type only. `str(5)` is an error that says so and names `stg`. All the library, tests, tools and teaching documents were changed
(183 calls in 47 files); the `{x}` in a text writes `stg(x)`. A method called `str` (`reader.str()`) and a user function called `stg` are not touched.

## 118. `=>` for a function with a name (built 2026-11-27, owner's decision of section 115)
`int sq(int a) => a * a;` is `int sq(int a) { return a * a; }`. It works for functions, methods and `static` functions that give a value (`fnv` and `void` keep
their braces). The expression ends at the `;`. A lambda cannot use it yet (a lambda is copied from the text of the file; its braces stay): the compiler says so.
Built in the lexer (`fat_arrow`, jc_lex.j), test t650. Next in the plan: arguments with names, `#assert`, ranges in `switch`.

**Correction to 117 (2026-11-27, after the suite and the other repositories were checked):** `str(x)` is not an error yet. It works for two releases with the warning `[-Wdeprecated]`
("str(x) is the old name of stg(x) and stops working in 1.2.42.0"), the same policy as the old `alloc[...]`; jget (36 files), Jaric and the other repositories use it. A method or
a function that is called `str` (`rd.str()`, `String str(self)`) is not touched: only a call in the place of an expression is read as `stg`.

## 119. The command of the ecosystem is `ex` (owner, 2026-11-27: "the shell commands are not `jc`, change them to `ex`")
`ex` is the one front-end that people type; it replaces `jc` (and the planned `jex` of the Jex plan: one name, not two). The compiler keeps its own name (`jcmp`, later `jexcmp`);
`ex` calls it. Proposed set (adjustable): `cnf run file.jk` · `ex build` (makej) · `cnf install NAME` / `cnf update` / `cnf remove NAME` / `cnf list` (the work of jget: tools and libraries,
patches included) · `cnf lib ...` · `ex fmt`, `ex lint`, `ex test`, `ex migrate` (track T of the plan) · `cnf doctor` (versions, paths, what is missing). `jc` stays as a name that
prints "use ex" and does the same for two releases, like the other old names. Note: in other systems `ex` is the old line editor of vi; in exos there is no such tool, so the name is free.

**Amendment to 119 (2026-11-27, later the same day):** the owner also said `jc` becomes `jex`. The two are made to agree: the program is **`jex`** (the name that goes with the language Jex), and `ex` is its short
form that exos makes (a link, as `cc` is for a compiler). `jc` prints "use jex" for two releases. (If the owner wants only one of the two names, remove the other; nothing else changes.)

**Final form of 119 (owner, 2026-11-27, replaces the two proposals above): two commands with two jobs.**
* **`jex`** (was `jc`) is for the **language only**: `jex run file.jk`, `jex build` (makej), `jex fmt`, `jex lint`, `jex test`, `jex migrate`, `jex lib ...` (the libraries of the language), `jex doc`, `jex doctor`
  (is the toolchain whole). The compiler keeps its own name (`jcmp`, later `jexcmp`); `jex` calls it.
* **`ex`** is for the **commands of the system** (exos): `cnf install NAME` / `cnf update` / `cnf remove NAME` / `cnf list` / `ex rollback NAME` (tools and apps, with patches; the work of jget),
  `cnf doctor` (the whole system: versions, paths, what is missing), and the commands that ask the phone through `OSC 7777`: `cnf set font NAME`, `cnf set theme NAME`, `ex open FILE` (the file picker or the app that opens it),
  `ex clip` (the clipboard), `ex play FILE`, `cnf info`. A new system command is a new word of `ex`, not a new program.
* `jc` stays two releases: for a language word it prints "use jex ..." and does the job; for install / update it prints "use ex ...". `jget` is the name of the engine under `cnf install` and stays as a program for two releases.

**Scope of `jex` (owner, 2026-11-27, replaces the lists of 119 for `jex`):** `jex` manages **the language** and nothing else: the language toolchain (install, update, switch the version of the compiler and its Library), **install libraries** (`jex lib install NAME`, `list`, `remove`, `update`),
**create a library** (`jex lib new NAME`: the folder, the header comment, a test and a chapter to fill in, the registration), and the **language add-ons** (`jex addon install NAME`: the formatter, the linter, the migrator, the language server, the test runner; each add-on is a tool of the
language that `jex` installs and keeps up to date). Building, running, testing and packaging a project are the job of **`makej`** (`makej run`, `makej build`, `makej test`, `makej apk`), and a command of the system is the job of **`ex`**.
Examples: `jex lib install geom`, `jex lib new myparser`, `jex addon install fmt`, `jex update`, `jex doctor`.

**`ex` is for `jsh` (owner, 2026-11-27: "ex is for jsh to use").** The commands of `ex` belong to the shell of the system: `jsh` has `ex` built in (a command typed in jsh does not start another program for the words the shell can do itself), completes its words
and their arguments (`cnf install <Tab>` lists what can be installed), shows its help in the same way as the shell's own commands, and runs it with the right environment of exos (the drives, the prefix). The same `ex` also exists as a program, so a script,
another shell or an app can call it. One implementation: the library `<ex>` (in J2K) that both `jsh` (built in) and the program `ex` use.

**The old tool `jc` is split into three names (owner, 2026-11-27: "take jc apart into jex; jc becomes cgate, it only downloads URLs, it does the job of curl").**
* what `jc` did for **the language** (libraries, add-ons) goes to **`jex`** (`jex lib install NAME`);
* what it did for **tools and apps** (install, update, remove, list, patches) goes to **`ex`** (the package tool is `expkg` inside exshell until `ex` has it built in);
* **`cgate`** is the program that downloads a URL and nothing else, the job of `curl`: `cgate URL`, `-o FILE`, `-O`, follow redirects (`-L`), headers (`-H`), a body (`-d`), the method (`-X`), resume (`-C`), a progress bar, the status code (`-w`/`-i`), a timeout, https with the trust list of `<crypto>`; it is the engine under `cnf install` and `cnf update` (they fetch the index and the files with it). The tool `jget` (download with a bar) becomes `cgate` (the old name warns for two releases), and the name `jc` is not used any more.


## 120. Working without an OS and reaching the CPU directly (designed by AI at the owner's request 2026-11-27, adjustable)
The owner: "do everything for this kind of work, because in the future we will make an OS: it must start without an OS, and the OS should be better". The rule of the design: **the core of the language knows no OS; what needs an OS is a library on top (`Sys`, `cpu` threads, `jout`)**, and the compiler never adds a hidden call, a hidden allocation or a hidden library. A program that imports nothing that needs an OS runs on Linux, on a board and in an emulator without change. The owner chose a) for the registers of the hardware (section 120.2); the other points follow the proposal in `docs/open-questions.md` and wait for the owner's yes.
1. **Instructions of the CPU as built-in functions** (`cpu::` names, one instruction each, nothing around them): `cpu::read_sysreg(name)`, `cpu::write_sysreg(name, v)`, `cpu::irq_off()`, `cpu::irq_on()`, `cpu::wait_for_interrupt()`, `cpu::fence()` (dmb/dsb/isb), `cpu::nop()`, the cache operations. The name means the same on every target; the instruction depends on the target. What the language does not have yet: `#!asm`, `naked`, `raw<u32>[...]` (the machine word).
2. **A variable at an address** (owner's choice a): `int gpio_out @ 0x40020014;`. The width of the type is the width of the access (`char` 8 bits, `i16` 16, `int` 32, `i64` 64). Every read and every write in the text is one access in the program: none is joined, moved over another one, repeated or left out. A struct at an address (`Gpio port @ 0x40020000;`) gives its fields the same rule.
3. **`interrupt void name() { }`**: a handler. The compiler puts it in the table of vectors under the name that the target gives, saves what the hardware does not save (only the registers that it uses), and ends it with the return of an interrupt. It has no parameter and no result. A variable that an interrupt and the main program share is read again every time (a variable at an address, or one that is marked as shared; the word is not chosen yet).
4. **`#target NAME { flash A S; ram A S; stack S; heap S; vectors { ... } }`**: the memory of the board and the table of vectors in the file itself, no separate linker script. The compiler writes the start code (the stack pointer, the copy of the variables with a start value from flash to RAM, the zero fill of the others, the FPU on, then `main`), checks that nothing is larger than its place and reports "RAM 9.2K of 128K". No `heap` line: `alloc` is an error.
5. **`#freestanding`**: the program has no start stub that reads the arguments, no `exit` system call; `jout` and the library that needs an OS are refused with the reason. The output of `jout` can be given to the target (a UART, semihosting) by a line of the target.
**Built 2026-11-27 (point 2, ARM64):** `int reg @ 0x50000000;` (also `char`, `i16`, `i64`, a pointer, a bool; not a float or a struct yet). The variable has no place in the global area; each read in the text is one `ldar` / `ldarb` / `ldarh` / `ldarw` and each write one `stlr` family instruction (the compiler does not join, move, repeat or drop them; a function that has one is made from the text, so the IR passes leave it alone). `reg += 3` is one read and one write. Test t657 (a page mapped at the address stands in for the registers). The ARM32 target does not have it yet.
**Built 2026-11-27 (points 4 and 5, ARM64): `#target`.** At the top of a file:
```
#target virt {
    entry 0x40000000;        // where the file is loaded (a multiple of 64K); the first instruction is `b j2k_start`
    ram 0x40100000 1M;       // the RAM: the global area starts at its first byte, the stack goes down from its end
    stack 64K;  heap 64K;    // the heap is the range under the stack: alloc, arrays and String take their memory from it
    console 0x09000000;      // optional: the byte register that jout writes to
    input 0x09000000;        // optional: the UART that jin reads from (data at +0, flags at +0x18)
    exit 0x09100000;         // optional: the result of main is written here when main returns; then the CPU waits (wfi)
    format elf;              // elf (default): a loader reads it; bin: the bytes of the code only, a flash image
}
```
The block makes an ordinary program with another start code: the base of the globals and the stack, the global area and the heap set to zero, the start values of the globals, then `main`. **The whole runtime works** (`jout`, `jin`, `alloc`, `arr`, `String`, `Arena`): the runtime asks the system with `svc 0` as on Linux, and on a #target machine the assembler makes that a call of a small routine (`j2k_bare_svc`, written by `emit_target_stub`) that knows the five calls it makes: *memory* (a piece of the heap), *write* (to the console register), *read* (from the input register), *give back* (nothing) and *end* (the exit register). **The lower layer may be written by the program**: functions called `os_write`, `os_read`, `os_map`, `os_unmap` and `os_exit` take the place of the defaults (owner, 2026-11-27: "the lower layers should be defined by yourself"). `<os>` is the library of the layer above (Console, Heap, Pool). The first design (`jout` refused, `<console>` `<pool>` `<heap>` as three libraries) was dropped on the same day because it made two ways to do one thing. Names for the program: `TARGET_ENTRY TARGET_RAM TARGET_RAM_SIZE TARGET_STACK TARGET_STACK_TOP TARGET_HEAP_START TARGET_HEAP_SIZE TARGET_CONSOLE TARGET_EXIT` (`char uart @ TARGET_CONSOLE;`). A division by zero or an index error stops with the code 254 / 253 / 252 at the exit device. The ARM32 / Thumb-2 target of a board is not built yet. The tests: t658 - t670 (the layout of the files, the refusals, the runtime and the lower layer compile) and the kernel test K0 / K0b of Jaric (they run in `jemu --system`).
Order of the work: (1) the `cpu::` instructions on ARM64, (2) the variable at an address (testable on Linux with a page at a fixed address), (3) `#freestanding` and `#target` with a flat image, (4) `interrupt`, (5) the Thumb-2 and the x86_64 back ends, (6) a board or `jemu`. The first board proposed: STM32 / Cortex-M4F.


## 120.1 Kernels easier than in C and Rust, and no silent bugs (designed by AI at the owner's request 2026-11-27, adjustable)
The owner: "writing a kernel must be easier than C and Rust, and watch for silent bugs"; "perf is a must"; "ARM32 must be within 2x of C first, the rest later". The rule: **the compiler knows what the person would have to remember, and a mistake must be loud, not silent.**
1. **A variable that an interrupt writes is shared by itself.** A global that a function marked `interrupt` writes (directly, or through the functions that it calls) is read and written as a shared variable everywhere (no copy kept in a register over a loop, no read joined with another). `shared int x;` says it by hand (for a variable that a device or another core changes). A read-modify-write of such a variable (`ticks += 1`, a read and a write in two statements) outside `critical { }` and outside the handler gives a warning `[-Wshared-rmw]` (the interrupt can come between the read and the write).
2. **`critical { ... }`**: the interrupts are off in the block and come back as they were (also on `return` / `break` out of it).
3. **A barrier where the hardware wants one.** `Cpu::write_sysreg(NAME, v)` of a register that needs a context synchronization (`vbar_el1`, `sctlr_el1`, `ttbr0_el1`, `tcr_el1`, `mair_el1`, `cpacr_el1`, ...) is followed by `isb` by the compiler (and a `dsb` before `ttbr` writes of the MMU where the manual says so).
4. **Vectors in the `#target` line**: `vectors { timer: on_timer; svc: on_svc; }` makes the table of vectors (the 16 entries, aligned) from the names of the entries; a name that is not an entry of the table, a handler that is not an `interrupt` function, or a handler that is declared twice is an error. No numbers such as `VBAR - 640` in the program.
5. **`#panic NAME;`**: the function that runs on a division by zero, an index out of range, an `-d` check, a stack guard, or a call of `panic()`; it gets the code and the name of the function (`__fntab`) and must not return.
6. **`-d` on a `#target` program** adds a guard word at the end of every stack and checks it when a function returns (a stack that grew into the data is a panic with the function that was running, not a silent change of a variable).
7. **Perf**: `jcmp -prof prog.jk` runs the program with a sampler (a timer signal) and prints the hot functions and ranges of instructions (with the names of `__fntab`); it is the tool for the speed work (the phone has no `perf`).
8. **ARM32**: the work stops at "within 2 x of clang -O2" on the programs that compare (the register allocation per block); new features of ARM32 (Thumb-2, boards) wait.

## 120.2 `jout << a, " ", b << nl;` (the owner's choice, 2026-11-27)
In a `jout` / `cout` chain a comma joins the next item to the line like `<<` does; it writes nothing (no space, no newline). `nl` is the newline. The short forms are measured with `tools/shortcount.py` (eight small programs in `tools/bench/short/` in Jex, C, Rust, Java, C# and Python). `?:`, `m[k]` for Map and `unwrap_or` were NOT added (the owner: no; `.or(x)` exists). Test t671.

## 121. `fnf` and `fnd`: a function that returns float / double (the owner's decision, 2026-11-30)
The owner: "fnf is the form with float, fnd with double" (the words proposed in open-questions). Meaning: `fnf name(args) { ... }` is a function whose result type is `float`; `fnd name(args) { ... }` one whose result type is `double`; they are the short form of `float name(args)` / `double name(args)` (like `=>` makes a short function, section 117). Status: **built in 1.2.41.8** (t678; it was planned as: the lexer takes the two words as keywords, the parser makes the same tree as `float name(...)` / `double name(...)`; a test of each, also with `=>`; the docs and the lessons follow). The rest of the family (`fn` for the default int) is not decided.

## 122. `flt` is the short name of `float` (owner's decision, 2026-12-01: "ย่อ float เป็น flt")
`flt x`, `flt[] v`, `flt^ p`, `flt f(flt a)`, `(flt)n`, `sizeof(flt)`, `alloc<flt n>(8)`, `Box<flt>` mean the same as `float`. A variable
called `flt` still works: the word is the type only in a type's place (as for `str`, section 113). `float` stays valid; whether it is ever
removed is not decided. `Option<str>` and `Box<flt>` are the same types as `Option<String>` and `Box<float>`. Test t686.

## 123. Rounding-down division is `fdiv(a, b)`; no `if` that gives a value (owner's decision, 2026-12-01)
* `//` of section 112 is **not** built: it would be read as the start of a comment. The call `fdiv(a, b)` divides whole numbers and rounds down
  (`fdiv(-7, 2)` is -4, `-7 / 2` stays -3). Doubles: `Math::floor(a / b)`.
* The form `x = if c { a } else { b }` of section 109.2 is **not** built (with `var` and `? :` already refused): write the `if` as a statement.

## 124. Literals, as built (sections 109 and 112.3; 1.2.41.9)
`int[] a = [x, y];` and `a = [x];` make a new array and push each value (`[]` is an empty one; the left side gives the element type); a list
may not name the array it is making. `Point p = {x: 1, y: 2};` declares `p` and sets the named fields (the others are as after `Point p;`).
`int v[3] = [1, 2, 3];` is the brace list of a fixed array; `double m[2][3] = {{1, 2, 3}, {4, 5, 6}};` sets each place. Many lines and comments
are allowed; the messages keep the line numbers (they show the lines as the compiler wrote them out). A literal stands only at the start of a
statement or after a type: not yet inside a call or after `return` (designed by AI at user request, adjustable). Test t687.

## 125. Arrays of arrays: `push` copies, `move(row)` hands the row over (owner's decision, 2026-12-01: "A, and keep a move command")
For `T[][]` (docs/design/39-nested-arrays.md; built after 1.2.41.10, t691): `grid.push(row)` **copies** the row, as `String[]` copies a pushed text, so `row`
goes on being usable and separate. `grid.push(move(row))` **hands the row over** without a copy; `row` is empty afterwards. A new array
(`grid.push(arr(n))`, or the result of a function that makes one) is taken as it is. A row is changed, not replaced (`grid[i] = x` is an error
for now: designed by AI, adjustable). `move` is the
word the language already has for giving memory away (section on ownership), so no new word is added.


## 126. Source files are `.jex`; a module file stays `.j` (owner's decision, 2026-12-01)
"ที่เป็น jk ให้มาเป็น .jex ให้หมด หรือ .j ก็เป็น .j เดิม". Every source file of the project, its libraries' examples, the tools, the tests
and the documents (fences ```` ```jex ````) use `.jex`; `.j` files (modules) keep their name. The compiler still reads `.jk` (old programs);
an import by name looks for `name.j`, then `name.jex`, then `name.jk` (designed by AI: `.jex` before `.jk`, adjustable).

## 127. A `local` name belongs to its file (completes section 112's `local`, 2026-12-01)
The owner decided in 2026-11-26 that `local` hides a name; he asked on 2026-12-01 to fix the limitation that the word stayed taken in the whole
program. Now a `local` function or global is its file's own: another file (or the program) may use the same word for its own thing, and two files may
each have a hidden `count`. Using a hidden name from outside, without declaring one's own, is still the error "... is local to another file".
Members after `.` / `::` and the fields and methods of a struct keep their names. `local struct` is not part of the language. (How: designed by AI —
the name is written with a mark when the file is read.)

## 128. A list after `return` (the first part of "a list inside a call or after return", 2026-12-01)
`return [a, b, c];` in a function that returns an array makes a new array of that kind; the caller owns it. `return [];` is an empty one; rows are
written as lists (`return [[1, 2], []];`). Values have the element type (no silent int to flt). A list **inside a call** (`f([1, 2])`) is not built
yet: it waits for the owner's choice of how long that array lives (open question).

## 129. Temporary arrays passed to a function (owner's decision, 2026-12-01: "ค")
A function that **keeps** an array that it was lent (stores it in a struct field, a global or an array) gets **its own copy**; a temporary array
passed to a call (`f(row_of(3))`, and then `f([1, 2])`) is given back at the end of the statement. Not built yet (a change of behaviour: until now
the same array was shared and temporaries were never freed). To work out before building: every place that stores a lent array, and `move(x)` to
hand an array over without a copy.

## 130. Memory zones, pools and tasks: the words `arena`, `pool`, `async`, `await`, `spawn`, `chan` (designed by AI at user request, 2026-12-05: "เอาเป็นคำพิเศษหมดและ arena{} ได้ แต่ไวยากรณ์ออกแบบมาหน่อย"; adjustable; `pool` is built (1.2.45.0), the rest is NOT built yet)
The owner chose special words (not a library) for all of these and accepted the name `arena`. This replaces the "no async" of section 54 and the "library first" recommendation of section 97. Aim: a program that runs for days keeps its memory flat (pool, arena), and many waiting jobs need no thread each (async). Each form is **close to the machine** (a bump pointer, a free list, a stack switch), **easy to read** (the place where a program waits or lets go of memory is written in the source), and uses a word that is known from another language.

### 130.1 `arena { ... }`: everything made inside is released together at the end
```
loop {                                   // one frame of a game, one request of a server
    arena {
        String[] words = text.split(" ");        // made in the arena
        Item[] items = arr(100);                 // made in the arena
        ...
    }                                            // here: the whole arena is given back at once (one pointer reset)
}
```
* Inside the block every `arr`, `String` made by an operation, `new` and struct that frees itself takes its memory from a **bump region** (a pointer that only moves forward: the fastest allocation there is). A `free` or the end of life of such a value inside the block does nothing.
* At the end of the block (also on `return`, `break`, `continue` and a thrown error) the region is reset. It keeps one chunk for the next time, so a loop that opens an arena every turn does not touch the system at all; it gives chunks back above the first one.
* `arena(size) { }` sets the first chunk (`arena(64k)`); more chunks are added when it fills. Blocks nest: the inner one ends first.
* **What may not leave:** a value made inside must not be stored in a variable, field, array or global that lives outside, and must not be returned. The compiler refuses a store it can see (`error: a value of the arena is stored outside; write keep(x) to copy it out`). `keep(x)` makes a copy in the heap outside the block (`outside_total = keep(total_text);`). A pointer that escapes in a way the compiler cannot see is caught by a `-d` build (the memory of an ended arena is filled with 221 and unmapped).
* An arena is per thread (each thread has its own current arena).

### 130.2 `pool<T>`: a fixed stock of equal things (bullets, particles, connections)
```
pool<Bullet> bullets(1000);              // 1000 places made once, here
Bullet^ b = bullets.take();              // one place, in a few instructions; null when all are in use (it never grows by itself)
b.x = 10;
bullets.give(b);                         // the place goes back to the stock
jout << bullets.used << " of " << bullets.cap << "\n";
```
* `pool<T> name(n)` is a variable like an array: it owns its memory and gives it back when it goes out of scope (a global lives to the end). `take()` gives a place filled with zeros; `give(p)` takes it back (the free list is inside the places, no extra memory).
* A pool never moves its places (a pointer stays good until `give`), never fragments, and never grows: a program that runs for days uses the same memory. `pool<T> name(n, grow)` allows more blocks of n places when it is full.
* `-d`: `give` of a place twice, of a place of another pool, or a use after `give` is a panic with the place where it was taken.

**Built (1.2.45.0):** `pool<T> name(n)` / `pool<T> name(n, grow)` for a variable of a function; `Pool<T>` of stdlib is the struct behind it. Differences from the text above: a `give` of a place twice or of a foreign place **throws** in every build (one bit per place is kept; not only with `-d`); a global pool is declared `pool<T> name;` and sized with `name.size(n, grow)` in `main` (a global cannot have an initial call); the method named `init` of a struct is the constructor, so the library uses `setup`.

### 130.3 `async`, `await`, `spawn`: many jobs that wait, without a thread each
```
async int fetch_size(String url) {
    Conn c = await Net::connect(url);          // while it waits, other tasks run
    String text = await c.read_all();
    return text.len;
}

fnv main() {
    Task<int> a = spawn fetch_size("https://a.example");     // starts at once, runs on the scheduler
    Task<int> b = spawn fetch_size("https://b.example");
    jout << await a << " " << await b << "\n";                // both were fetched at the same time
}
```
* `async` before a function type says the function **may wait** (it may contain `await`). `spawn f(args)` starts it as a task and gives a `Task<T>` at once; `await t` gives its value and waits if it is not ready. `await` is written at **every place where a task can be paused**, so a reader sees the pauses; in an ordinary function (`main`) `await` blocks that thread until the task is done (the scheduler runs while it waits).
* **How it is made (machine-easy):** not a rewrite of the function into a state machine. Each task gets its **own small stack** (64 KB of address space, the pages come when used, a guard page below) and a pause is a **stack switch** (save a few registers, load the others): the same idea as the scheduler of chapter 8 of the lessons. One scheduler thread runs the tasks and waits for events with `epoll` (files, sockets, timers). Tasks of one scheduler never run at the same moment, so they need no `Mutex` among them. More scheduler threads (a task on every core) are a later step.
* What can be awaited: a `Task<T>`, `Wait::ms(n)`, `Wait::readable(fd)`, `Wait::writable(fd)`, and the operations of the library that wait (`Net`, `Conn`, `chan`). The library adds the `async` versions; the blocking ones stay for ordinary programs.
* `await` outside a task or an ordinary function that has no scheduler: the first `await` or `spawn` starts the scheduler.

### 130.4 `chan<T>`: a queue between tasks
```
chan<int> jobs(16);                      // holds up to 16 values
async void producer() { for i in 0..100 { await jobs.send(i); } jobs.close(); }
async void consumer() { loop { Option<int> v = await jobs.recv(); if v.is_none() { break; } ... } }
```
* `send` waits when the queue is full, `recv` waits when it is empty and gives `None` when it is closed and empty. `chan<T> c(0)` is a hand-over (both sides meet). The existing library `Channel<T>` (for threads, section 97 A) stays.

### 130.5 Choices and scores (rule of three: borrowed, human-easy, machine-easy; 3 is best)
| piece | chosen form | borrowed | human | machine |
|---|---|---|---|---|
| arena | a block `arena { }` (a bump region, reset at the end) | C++ `pmr`, Zig, Odin `context.allocator` + a block like `defer` | 3 (the lifetime is the block, written) | 3 (a pointer reset) |
| arena | the other way: a value `Arena a; a.alloc()` (a library) | Zig, C | 2 (you must pass it around) | 3 |
| pool | the type `pool<T> p(n)` with `take`/`give` | game engines, Rust `slab` | 3 | 3 (a free list) |
| async | stack switch + `await` at each pause | Go goroutines (stacks), C# `await` words | 3 (visible pauses) | 2 (a small stack for each task) |
| async | state machine (C#, Rust) | | 3 | 1 (a big transform of the compiler) |

### 130.7 Owner decisions of 2026-12-06
* The words stay as written: `async int f() { ... }` and `await` (no short forms such as `afn` or `aw`).
* `select` is accepted: `select { v = jobs.recv() { ... } done.recv() { break; } after 100ms { ... } }` (the first ready branch runs; `after` is a time-out). Designed by AI at user request, adjustable.
* The stack of a task: a default of 256 KB of reserved address space (pages come when used), and a task that is deep may ask for more. **How the request is written is NOT decided** (to propose when the owner asks).

### 130.6 What this costs (to decide before building)
* **Six new reserved words** (`arena`, `pool`, `async`, `await`, `spawn`, `chan`). Names that use them today (the library has `Arena` and `Pool` in capitals: not affected; small letters in programs are) get a **warning for one release** ("`pool` becomes a word of the language; rename it"), then an error, like `str`.
* **Order of work (each step has tests and a commit):** (1) `pool<T>` (a type of the compiler plus a free list); (2) `arena` blocks: current-arena of the allocator `Mem` (bump), the check of stores, `keep`; (3) `chan<T>` and `async`/`spawn`/`await` with stack switching on ARM64, then ARM32; (4) the libraries that wait (`Net`, timers) in `async` form; (5) `Mem::stats` and the soak test of plan M.
* Open (for the owner, in `docs/open-questions.md`): the size of a task stack (64 KB, can it grow?), whether `spawn` may also start on another thread, a `select` over several `chan`.

## 131. The machine in `#target`, `Mem`, and `airn -psr` (designed by AI at user request, 2026-12-07: "ตัดสินใจเลย"; adjustable; NOT built yet)

**131.1 `#target` goes down to the kernel (option ก, then ข; owner 2026-12-07: ก is the main way, and the raw way ค stays as the second: a program may use the addresses directly with no key, as `BARE.md` section 5 shows).** The block gets new keys, one layer at a time; every key is optional and the old keys do not change.
* Layer 1, the CPU: `level 1;` (EL1 / ring 0), `vectors NAME;` (the table is placed in `vbar_el1`), `cores 4;` (the secondary cores start at `#start`'s second name), `mmu on|off;`, `cache on|off;`.
* Layer 2, memory: `region NAME ADDR SIZE ATTR;` (`ATTR` = `rom`, `ram`, `device`, `nocache`), one line per region; the old `ram`/`stack`/`heap` stay as the short form of a region. A page mapping is a statement in the program (`Mmu::map(virt, phys, flags)`), not a key.
* Layer 3, devices: `uart ADDR;` `timer ADDR;` `irq ADDR;` `gpu ADDR;` `disk ADDR;` `net ADDR;` each gives the base address and makes the word set of that device usable in `-nostd` (read, write, wait, ack).
* Layer 4, handlers: a function with the attribute `#irq NAME`, `#fault`, `#syscall` is put in the vector table by the compiler (the table is made, not written by hand).
* Layer 5, boot: `format elf|bin|uimage;` (already), `load ADDR;`, `before main:` clears bss and sets the stack as today.
* Presets (`#target rpi4`, `#target qemu-virt`) come last and only expand into the full block; they never hide a key.
* Why: "เล็ก · เร็ว · ใกล้เครื่อง · ควบคุมเองได้ทั้งชั้น": each key shows a cost or an address; nothing is chosen for the person. Order of work: layers 1 and 2 first (tests on qemu-virt and simu86), docs (`TARGET.md`, `BARE.md`, lessons 13+) with each layer.

**131.2 `Mem` is folded into the standard library (owner answer 2026-12-07).** CPU and memory words need no separate import: `#import <stdlib>` brings them. The names open with `using stdlib::mem;` (the group), `using stdlib::cpu;`, or one function alone, `using stdlib::alloc;` (any function of `Mem`, `Cpu`, `Sys`, `Str`, `Math`, `File`; the others of its group stay closed). A `using` inside a function closes at its end. The qualified `Mem::alloc` keeps working. The teaching texts stop saying `Mem`; the reference is `docs/MEMORY.md`. **Built (test t715).**

**131.3 `airn FILE.jex -psr` opens a public server until it is stopped.** `-psr` is the word of the owner ("open server"). Decided shape: listens on `0.0.0.0` (all interfaces), port `-p N` (default 8080); prints every address people can use (the local and the hotspot addresses) when it starts; each request is one line in the log; stops on Ctrl-C or `airn stop`. Without `-psr` the server listens on `127.0.0.1` only (off by default). It serves only the project folder and the routes the program declares, never a path outside them. A tunnel to the internet (a name outside the local network) is NOT part of it; it is a later step that needs a service chosen by the owner.


## #multitask replaces #multithread (owner decision, 2026-12-12)

`#multitask` is the directive of a loop whose iterations run in parallel (it was `#multithread`). The old name is still accepted, so no program breaks; new text and lessons use `#multitask`. Same rules (no break/return/defer inside, no nesting).


## 132. `fnos NAME { ... }`: the block of an operating system (owner's decision, 2026-12-13: "use fnos, so nobody has to remember #target"; the keys inside: designed by AI at the owner's request, adjustable)

**The word.** `fnos` is "function of an OS": a block that says what the machine is and where the OS starts. It is the same block as `#target NAME { ... }` (which stays and works as before: `fnos` is the new, easier name; every key, every default and every error of `#target` is the same). `fnos` must be the first word on its line.

```
fnos mykernel {
    cpu arm64;                       // the CPU (arm64 now; arm32 and x86_64 when their start code exists: an unknown or not built CPU is an error that says so)
    entry 0x40000000;                // where the file is loaded
    ram 0x40100000 1M;               // the memory that can be written
    stack 64K;  heap 256K;
    console 0x09000000;  exit 0x09100000;
}
```

**The keys** are those of `#target` (`entry ram stack heap console input exit format`) and, as layers (section 131.1, built one layer at a time, every key optional): `cpu`, then `level`, `vectors`, `cores`, `mmu`, `cache`; `region NAME ADDR SIZE ATTR`; the devices `uart timer irq gpu disk net`; the handlers `#irq NAME`, `#fault`, `#syscall`; the boot keys `format`, `load`. Presets (`fnos rpi4 { ... }`) come last and only expand into the full block.

**Status:** `fnos` is the same as `#target` (built 2026-12-13); the key `cpu arm64;` is accepted; the other keys of the layers are not built yet.

**What stays:** `#target`, `#start`, `#!library`, the names `TARGET_*`; the name after `fnos` is a label (any name; `bare` is the language-only mode as in `#target bare`).

**132.2 What the machine shows and hears through: the modes of output and input of `fnos` (designed by AI at the owner's request, 2026-12-13: "which modes show through what; add what should be added"; adjustable; NOT built yet).** Every key is optional; the old keys (`console`, `input`, `exit`) do not change; a key that the machine does not have is simply left out (a program that uses it gets a clear error, as in `<os>` today).
| key | what it is | the names the program gets / the library | where the simulator shows it |
|---|---|---|---|
| `console ADDR;` | the byte register of a serial port: `jout` writes here (built) | `TARGET_CONSOLE`, `jout` | the terminal of simucli |
| `input ADDR;` | the serial port that `jin` reads (built) | `TARGET_INPUT`, `Console::get()` | the keyboard of the terminal |
| `log ADDR;` | a second serial port (or a debug channel) for the log of the kernel, so that the log does not mix with the program's output | `TARGET_LOG`, `Log::line()` | a second pane or the file `simucli.log` |
| `screen W H FORMAT ADDR;` | a screen: a block of memory with the pixels (`FORMAT`: `rgb888`, `argb8888`, `rgb565`; `stride` = the width unless `stride N;` follows) | `TARGET_SCREEN_*`, `Screen::pixel / rect / present` (a library over `<os>`) | the popup of the app, the window app, or a window of simucli (the `virt` machine shows the block that the program writes at `0x0B000000`) |
| `display popup\|window\|text\|none;` | where a hosted screen is shown (not a hardware fact: how the simulator or the app shows the `screen`): the popup of the app (full screen has no border, only the cross), a window, text only | read by simucli / the app | `popup` = the popup of the app |
| `fps N;` | the frame rate lock of the screen (24 30 60 90 120 or your own) | `TARGET_FPS`; `/video fps` of simucli sets the same | the pace of `present` |
| `keyboard ADDR;` `touch ADDR;` `mouse ADDR;` | input devices that deliver events (`Event::next()`); the touch is what the app sends (`7777;touch;...`) | `TARGET_KEYBOARD / TOUCH / MOUSE`, `Input::poll` | the keys / the touch of the app |
| `audio ADDR;` `mic ADDR;` | a block of PCM samples out / in (the `audio` library of the friend's design note) | `TARGET_AUDIO`, `Audio::write` | a `.wav` file or the speaker of the app |
| `disk ADDR;` `net ADDR;` | a block device (virtio-blk) and a network card | `TARGET_DISK`, `TARGET_NET` | the disk image of simucli (`/disk`), the host network |
| `timer ADDR;` `rtc ADDR;` | the timer and the clock | `TARGET_TIMER` | the clock of simucli |
| `level 1\|2;` `cores N;` `cpu NAME;` | the CPU side (layer 1 of 131.1); `cpu` is built (arm64 only) | | `/cpu`, `/set cpu` |
**The order in the plan:** console / input / exit (built) -> `log` -> `screen` + `display` + `fps` -> keyboard / touch -> disk -> audio / mic -> net; each one is a library step of `<os>` and a device of the simulator (the friend), one at a time, each with a test and a lesson.

**132.3 The core layer (owner 2026-12-13, "do A"; the names do not change).** Section 131.2 folded the words of the CPU and the memory into the standard library; with `-nostd` that library is left out, and the words went with it. Now there are layers like Rust's `core` / `alloc` / `std`: the **core** has the language and the words of the machine (`Cpu::`, `Atomic::`, `Bit::`, `Cache::`, `Mem::barrier*`), the **runtime** has the heap, `String`, arrays, `jout`, `try`, and `std` has the rest. `-nostd` / `#!nostd` / `#target bare` = the core only. `using stdlib::cpu;` and the other groups of 131.2 work as before.


## 133. `packed` and bit-fields (owner's decision, 2026-12-14; `packed struct` is built for ARM64 (t832); bit-fields are not built yet)
* **`packed struct S { ... }`**: `packed` is a word before `struct` (the owner chose the short form over `struct S packed`). No filling between the fields: the size is the sum of the fields; a field may sit at any byte.
* **Bit-field: `u32 en : 1;`** inside a `packed struct`: the number after `:` is the number of bits (the owner chose this over a `[hi:lo]` range). The bits are given from bit 0 (the low bit) of the unit of the type; the fields that fill a unit are one word.
* Not decided yet: reading a field that crosses a unit, the signed fields, the order on a big-endian machine. Ask when it is built (round 2 item 3, second half; the offset per field `u32 len @ 0x01;` of round 1 item 4 stays a separate way).


## 134. The bottom of the machine, step 1: `Mem::read/write`, `section` and `align`, `isr` (owner's decisions, 2026-12-20; 134.1 BUILT the same day (test t833), 134.3 `isr` BUILT (t834, alias of `interrupt`), 134.2 BUILT for variables (t835, t836) and functions (t837, t838); proposals and comparison: design 54)
* **134.1 Volatile accesses are named operations:** `Mem::read8/16/32/64(address)` and `Mem::write8/16/32/64(address, value)` (the owner chose option A of Q1). Each is one access of that width; the compiler never removes it, merges it or moves it across another volatile access. The variable at an address (`char uart @ 0x09000000;`, section 131 and `#target`) stays for fixed addresses. The volatile pointer type and "the device as data" are NOT decided (later, by the owner).
* **134.2 Places:** two words before a declaration, like `naked`: `section("name")` and `align(N)` (the owner chose option A of Q2: "OK"); the addresses of the sections are in a layout file read by the compiler (`-layout FILE`), option C of Q2. **Built for variables (2026-12-20):** `section("name") [align(N)] T x;` and `align(N) T x;`; the layout file has lines `section .name at ADDRESS` (`#` comments, decimal or 0x numbers); the variable gets a fixed address like `@ ADDRESS`, no start value. **Functions (built the same day, ARM64 only):** `section(".name") int f() {...}`; the text of each function begins with a `.sec NAME` line (only when `-layout` is given, so a normal build is unchanged) and at the end the chunks are put in the order of the layout file; the layout line may be `section .a at ADDRESS` (the assembler pads with nops to that address: `.org`), `section .b after .a align 4096` (`after` names a section above it; the order is the order of the file) and `.text` is the section of the functions without a word (first if the file does not list it). Variables need `at`. Not built: separate segments with different rights, x86-64/ARM32 targets, `section` for data that is loaded (start values).
* **134.3 Interrupt handlers:** the word is **`isr`** (the owner chose it over `interrupt`, `irq`, `trap`, `handler`, 2026-12-20): `isr void timer() { ... }`. The compiler writes the entry and the exit (registers used by the body are kept; the return instruction of the target). Rules in the documents: no heap and no `String` in a handler. The vector table as data (option B) is not decided.
* Teaching page: `docs/learn/23-device-words.md` (Thai: `docs/learn/th/23-device-words.md`); it marks what works today and what is not built.

## 135. Ownership, borrowing and lifetimes (PROPOSAL, options, waits for the owner; nothing is built; 2026-12-21)
**Owner's words:** "Memory Safety needs an Ownership System ... I suggest an idea like Rust, but not all of Rust." The audit of what exists and the six measured gaps: `docs/memory-safety-audit.md`.
Rule of three score for each way: B = borrowed from other languages, H = easy for a human, M = easy for the machine (the compiler). 1 = poor, 3 = good.

**The gap in one sentence:** the compiler knows who *owns* a block (a local from `alloc` / `arr`), but it does not know who only *looks* at it (a copy of the pointer, a parameter, `@a[0]`), so it cannot refuse a free, a store or a use that comes later.

### Way A — keep as now and add run-time checks (`-san`, bounds on) — B 2, H 3, M 3
Nothing new in the language. The sanitizer (step 10.3) finds what it can at run time. **Not enough** for the owner's goal: m1-m6 are found only when the line runs.

### Way B — "second-class references": the light system (my proposal, recommended) — B 3 (Rust, Swift `inout`, Hylo / Val), H 3, M 3
Five rules; **no lifetime annotations at all** (the part of Rust that people find hard):
1. **One owner.** Every heap block has exactly one owner: a local, a field, an array slot. The owner frees it (exists). Copying an owning pointer (`q = p`) is a **move**; a use of the moved name is an **error** (today `-Wmoved` is a warning).
2. **A borrow** is what a parameter, a local reference or `@a[0]` is: a pointer that does **not** own. Passing an owner to a function without `move` is a borrow for the time of the call.
3. **A borrowed pointer is "second class":** it may be read, written, passed on as a borrow, but it **cannot be freed, moved, stored in a struct / global / array, or returned** (except a result that is derived from a parameter: see 4). That is why no lifetime names are needed: a borrow cannot live longer than the block that has it.
4. **Return of a borrow:** a function that has exactly one borrowed parameter may return a pointer derived from it (`first(a)` gives a borrow of `a`); the caller sees the result as a borrow of the argument. A pointer to a local (`return @x`) is an error.
5. **While a borrow into a container is alive the container may not change shape:** `first = @a[0]; a.push(..)` is an error until `first` is not used again (a simple rule on the straight line of the code, no complex graph).
**Escape hatches for the low level (an OS needs them):** a pointer that is not checked, marked in the code (the word is the owner's choice: `raw`, `unsafe`, a pointer type `T^!`...); these are the pointers of today. The checks apply to the pointers that are not marked; the `-san` run-time check covers the marked ones.
**Rollout (the same as other new checks):** first a warning (`-Wown`), after three clean releases an error; the library is moved to the rules before that.
**What the six programs do:** m1, m2: `q = p` moves, so `free(p)` is an error ("p was moved to q"). m3: a callee cannot free a borrowed pointer ("x is lent, it cannot be freed here; take it with `own` / `move`"). m4: `return @x` is an error. m5: storing a borrow into a global is an error. m6: the borrow `first` is used after `a.push`: an error.

### Way C — the full system of Rust (lifetime names `'a`, a borrow checker with regions, shared / unique references) — B 3, H 1, M 1
The strongest, but the lifetime names make the code hard, the checker is big (many months), and it changes how people write every data structure. Not recommended now; Way B can grow into it later.

**Questions for the owner (the syntax and the words are his):**
1. Way A, B or C? (recommended: B)
2. How is a parameter that **takes ownership** written? Options: (a) `own int^ p` (a word before the type), (b) `move int^ p`, (c) the type itself: `int^^ p`?? (a second caret, not recommended), (d) the call writes it: `eat(move(p))` (as today) and the parameter is a plain `int^`.
3. The word for an unchecked pointer: `raw`, `unsafe`, or a mark on the type?
4. Is a move by plain assignment (`q = p`) acceptable, or must a move always be written `move(p)` (more explicit, like today's `int[] b = move(a)`)?
5. The first stage as a warning (`-Wown`) and later an error: yes?

### 135.1 THE OWNER'S ANSWERS (2026-12-21) — what is decided
| Question | Decision |
|---|---|
| Way | **B** (second-class references, no lifetime names) |
| A parameter that takes ownership | `own int^ p` in the declaration, and `move(p)` at the call: `destroy(move(p));` |
| A pointer that is not checked | the word **`unsafe`**: a block `unsafe { ... }` (the low-level pointer operations are written only inside) |
| Run time safety | keep `-d`, and add **`-san`** (the sanitizer, step 10.3) |
| Moving ownership | `move()` is a **compile time** operation: the checker knows at compile time that the name is empty after it; a use of the name afterwards is an error |
The example of the owner (a **design proposal**; the exact syntax is not final until the checker is built and the examples are tried):
```
void inspect(int^ p) { jout << p^; }          // a borrow: it reads, it cannot free / move / store
void destroy(own int^ p) { }                  // p is owned here: freed at the end of the scope
fnv main() {
    int^ p = alloc<int>(10);
    inspect(p);
    destroy(move(p));                         // p cannot be used any more
}
unsafe { /* low-level pointer operations */ }
```
**The owner's warnings (rules for the work):**
1. **The system must not be a warning that only looks like safety.** If the checker sees a use after a move and the program still builds in a release build, the system gives no guarantee. The warning is only the first stage of the roll out.
2. **Roll out in four releases:** (1) `-Wown` is a warning; (2) the next release: every warning of the library, the tools and the tests is repaired; (3) the third release: an **error** by default; (4) the fourth: the error is forced (no switch turns it off; only `unsafe` goes round it).
3. **`unsafe` is not mixed with safe code without a border:** (a) the operations that need `unsafe` are listed in the manual (the use of a raw pointer: `^` on an unchecked pointer, pointer arithmetic, a cast of a pointer, `@` of an element to keep, `Mem::`, `Cpu::`, a `device` register, a call of a function marked `unsafe`); (b) an unchecked pointer cannot become a checked pointer (or the other way) without a visible `unsafe` conversion; (c) a function that has `unsafe` inside may be safe for its callers only if it keeps the rules of its signature (the author states it); (d) the compiler prints the **count and the places of `unsafe`** of a program (`-Wunsafe`), so that a review sees the whole surface.
4. **The six programs of `test/ms_audit/` are the regression gate** of the ownership system: every change of the compiler runs them again (stage 1: each gives the warning; stage 3 and 4: each is refused; the repaired versions are accepted).
Details still open (not blocking): the `own` for a field and a return type; whether `own` is also allowed on a local reference; the exact text of the messages; the form of the unsafe function (`unsafe void f()`); the file level `#unsafe`.

### 135.2 The call site of an `own` parameter (owner, 2026-12-21: "use `eat(own(...))` too")
`destroy(own(p));` is allowed as the call-site form for a parameter that is `own`, beside `destroy(move(p));` (`move(p)` stays: it already exists for `int[] b = move(a);` and for fields).
Both do the same: a **compile time** move (`p` is empty after the call). For an `own` parameter the argument must be `own(p)` or `move(p)`; a plain `p` is an error ("this parameter takes ownership: write own(p)").
`own(p)` is only allowed where a parameter is `own` (elsewhere: an error with help "use move(p)"). Design proposal; the final form is checked when the parser step 10.5a is built.
**Owner (2026-12-21), confirmed:** the form for giving ownership to a function is **`eat(own(p))`** ("the function eats it"): `own(p)` is the standard spelling of an argument for an `own` parameter; `move(p)` stays for the other places (`int[] b = move(a);`, a field, an array slot) and is accepted for an argument as an old form (the messages and the examples use `own(p)`).

## 136. Traits for plugins (PROPOSAL, options, waits for the owner; nothing is built; 2026-12-21)
**Owner's words:** "the language should have traits like Rust, which make plugins easy; it was proposed in the roadmap (jex_nn 4.3 / Jex_Roadmap); keep it orderly."
**What there is today (read from docs/LANGUAGE.md and the compiler):** `itf Name { methods }`; `struct S impl Name { ... }` must write every method (a missing one is a compile error); a pointer to the interface takes any struct that implements it (a run time table of methods, like `virtual`); one base struct with `virtual` / `override`; generics `T f<T>(...)`, `struct Box<T>`. **What a trait of Rust has that `itf` has not:**
| Feature | Today | Why a plugin needs it |
|---|---|---|
| (1) a **bound** on a generic type (`T: Shape`) | none: a generic body that calls `a.area()` is checked only where it is used | the plugin host writes `run<T: Plugin>(T p)` and the error is told at the declaration |
| (2) a **default method** (a body inside the interface) | none (no bodies in `itf`) | a plugin implements 2 methods of 10; the others come from the default |
| (3) `impl Name for Type` for a type that **already exists** (`int`, a struct of a library) | `impl` only where the struct is written | a plugin can add `Plugin` to a type of another library without changing it |
| (4) an **associated type / constant** (`type Item;`) | none | `Reader` with `Item = u8` |
| (5) **static or dynamic** calls by the use (`T` known: no table; a pointer to the interface: the table) | only the table through the pointer | speed for the hot paths (a monomorphised call is as fast as a plain call) |
| (6) a **stable table layout across a library** (`.cll`) | the layout is not fixed or documented | a plugin built by one compiler version is loaded by another: the ABI of the table (first word: the size, second: the version, then the method pointers in the order of the interface) |
| (7) **coherence**: one `impl` of one interface for one type | not needed yet | two plugins must not give two `impl`s |
**Options** (B = borrowed from other languages, H = easy for a human, M = easy for the compiler; 1 poor, 3 good):
* **A. Grow `itf` (no new word):** bounds `T impl Name`, default methods with a body in the `itf`, associated types later. `impl Name for Type` as a separate statement. Same words as today; the table ABI is written. **B 2 (Rust, Swift protocols, but our own words), H 3 (nothing new to learn: the word is the one already known), M 2.** *Recommended.*
* **B. Rust traits entire** (`trait`, `impl Trait for Type`, `where`, associated types, trait objects `dyn`): the most power, the words of Rust. **B 3, H 2, M 1** (a big checker: coherence, orphan rules, object safety).
* **C. Structural interfaces (Go):** a struct is of the interface when it has the methods; no `impl` written. **B 2, H 3, M 2**; a plugin cannot say what it means; a rename of a method breaks silently.
**For the plugins in all options:** the table of an interface is **fixed in an ABI document** (version word first); a plugin file (`.cll`) exports one function `plugin_create(version) -> Interface^`; the host checks the version and the methods before it calls; a bad plugin is refused with a message (the same as the extensions of simucli, P9).
**Questions for the owner:** (1) A, B or C? (2) the word for a default method: a body in `itf`, or a separate `default` word? (3) is `impl Name for Type` written as one statement `impl Shape for Circle;` before the methods, or `struct Circle impl Shape` only? (4) static calls (5): chosen by the type of the call (no new word), or marked? (5) the first plugin that should use it (the board extension of simucli, a library of the games, a tool)?

### 136.1 THE OWNER'S CHOICE (2026-12-21): "expand `itf`" = option A
Traits for plugins are made by **growing the interface `itf`**, with no new word for the idea. The work, in this order (each a small step, with tests and a detailed changelog; the details of the syntax below are NOT decided: each has a recommended form and waits for the owner):
| Step | What | Recommended form (a proposal) | Question |
|---|---|---|---|
| A1 | a **bound** on a generic type | `T largest<T impl Shape>(T a, T b)` : the same word `impl` as in a struct; the error is told at the declaration | the form |
| A2 | a **default method** | a body in the `itf`: `itf Shape { double area(self); fnv describe(self) { jout << self.area(); } }`; a struct that writes it replaces it | a body in `itf`, or a word `default`? |
| A3 | `impl` for a **type that exists** | a statement outside the struct: `impl Shape for Circle { double area(self) { ... } }` (and for `int`, or a struct of a library); the old `struct S impl Shape` stays | the form |
| A4 | calls **static or by the table** | no new word: a call on a value of a known type `T` is a plain call; a call through `Shape^` uses the table | marked or not |
| A5 | the **ABI of the table** (for `.cll` plugins) | written in a document: the first word is the size, the second the version, then the method pointers in the order of the `itf`; a plugin exports `plugin_create` | where it is |
| A6 | associated types | later | |
**Not now:** coherence rules (the compiler refuses two `impl` of one interface for one type in one program), orphan rules. The first plugin that uses it (the board extensions of simucli, P9; on hold until the language supports it) tests A1-A5.
## 137. A name for an existing type: `alias` (PROPOSAL; asked by the renaming of the libraries; waits for the owner; 2026-12-21)
**Why:** to give a library a name that says what it is (docs/plan-lib-names.md), the old name must keep working for the programs that exist. 56 of the 94 libraries have a struct with a state (`Busy b = ...; b.x()`); a thin file cannot give the old struct name to the new struct because **the language has no name for a type** (checked: no `typedef`, no `alias` in docs/LANGUAGE.md). Options (score: B borrowed, H human, M machine; 1-3):
* **A. `alias Old = New;`** at the top level (`alias Busy = Spinner;`): `Busy::start()`, `Busy b;` and the methods work as `Spinner`. A small feature: a name in the table of the types that points to the other. **B 3 (Rust `type`, C `typedef`, Go `type X = Y`), H 3, M 3.** *Recommended.*
* **B. `using Old = New;`**: the same through the word `using` (which already means "bring in names"): one word less, but `using` would then mean two things. B 2, H 2, M 3.
* **C. No alias:** the library is renamed with the old file as a **full copy** of the old code until 1.2.50. B -, H 1, M 3: the code twice, the bugs fixed twice; **not recommended**.
**Until the owner chooses:** only the **38 libraries without a state struct** (pure functions) are renamed (a thin file with the same static functions is enough); the 56 with a state wait for the alias.

## 138. The forms of the growth of `itf` (the owner said "ok" to the recommended forms of section 136.1, 2026-12-22; alias waits)
The owner answered "ok" to the recommendations of the assistant, so these are now **decided** (to build, in the order A1-A5 of 136.1):
* **A1, a bound on a generic type:** `T largest<T impl Shape>(T a, T b)`: the word `impl`, as in a struct; the error is told at the declaration of the generic function.
* **A2, a default method:** a **body inside the `itf`**: `itf Shape { double area(self); fnv describe(self) { jout << self.area(); } }`; a method of the `itf` without a body must be written by the struct; a method with a body may be written again by the struct, which replaces it. No new word.
* **A3, `impl` for a type that already exists:** a separate statement `impl Shape for Circle { double area(self) { ... } }` (also for `int` and for a struct of a library); the old form `struct S impl Shape { ... }` stays.
* **A4:** a call on a value of a known type is a plain call; a call through `Shape^` uses the table (nothing is written for it). **A5:** the table of an interface is fixed in an ABI document (the first word the size, the second the version, then the method pointers in the order of the `itf`); a plugin exports `plugin_create`. **A6** (associated types) later.
* **`alias` (section 137): NOT decided.** The owner asked what it is; the assistant explained (a second name for a type that exists, so that a renamed library keeps its old name: `alias Busy = Spinner;`) and waits for his answer.

## 139. Decisions of the owner of 2026-12-23: `alias`, `arena`, `select`, bit-fields (the owner chose the recommended form of each, in the chat)
* **`alias`** (section 137): the form is **`alias Busy = Spinner;`**: a second name for a type that exists already (a struct, an enum, a number type, a pointer `char^`, an array `u8[]`, a generic instance `Task<int>`). It is not a new type: `Busy` and `Spinner` are the same type everywhere (a function that takes a `Spinner` takes a `Busy`). A struct or a function with the same name is an error. At the top of a file, or inside a module, not inside a function. **Not built yet.**
* **`arena { ... }`** (section 130.1): when a value made inside the arena leaves the block (stored in a variable or a field that lives outside, or returned): **the compiler refuses the store that it can see, and the run with `-d` stops at a store that it could not see**; the normal run does not check (no cost). **Not built yet.**
* **`select`** (section 130): the block form, like `switch`: `select { c1.recv(v): ...  c2.recv(w): ...  timeout 100: ... }`: each line waits on one channel (`recv(name)` puts the value in `name`, `send(x)` waits for room), `timeout N` (milliseconds) and `default` are the last lines; the first channel that is ready runs its block; with no `default` and no `timeout` the select waits. **Not built yet** (after the scheduler).
* **Bit-fields** (sections 133-134): **not built**: write the registers with `Bit::` and a mask as today; the question is opened again when a real driver finds it painful. The text of 134 stays: `u32 en : 1;` is not in the language.

## 140. Decision of the owner of 2026-12-23: shaders (the owner chose option A in the chat)
* **A shader is a kind of function**: `shader vec4 frag(vec2 uv, Texture2D t) { return t.sample(uv) * tint; }`. The compiler checks the types and turns it into GLSL (ES 3.x) first, SPIR-V later. (The other options were: GLSL as text in a `String`, a separate `.jsh` file, and the same function running on the CPU and the GPU: not chosen. The assistant recommended B first, then A and D together; the owner chose A.)
* **Not decided yet (the assistant will propose, the owner decides):** how the stage is named (a vertex, a fragment and a compute shader: a different keyword or a word after `shader`?), how the inputs are written (`in`/`out` or parameters), how a uniform (a value the program gives to the shader) is declared, the subset of the language that a shader may use (no heap, no pointers, no recursion, no strings), and whether the same function can also run on the CPU (option D, for tests). Section 141 will hold them.
* Status: **not built**. The engine `pix2d` (docs of the engine plan) is the first user: the CPU version first, the shader version after the compiler has the keyword.

## 141. Decisions of the owner of 2026-12-23 (answers in the chat): reserved words, window tools, shader details
* **Reserved words (section 140's question, D's findings):** the owner said "do it, make it consistent". Meaning taken: the list of `docs/RESERVED.md` and the compiler must agree: **a reserved word is refused as a name** (an error with a `help:` line that says which word and what to write instead), and a word that the list reserves but the language does not use yet (`case default goto new delete view test class module`) stays reserved and is marked "not yet" in `RESERVED.md`. Built in steps: a warning first (`-Wreserved-name`, counted over the tests and libraries), then the error. (Not built yet.)
* **Window tools:** the names `pixsgui` (for the engine pix2d) and `sfxsgui` (for the engine sfxss) are accepted (the pattern of `simucli` / `simugui`). Not built.
* **Shader details (section 140, option A): designed by AI at user request, adjustable** (the owner answered "ได้", OK, to the open list; these are proposals until built):
  * A **stage** is a word after `shader`: `shader vertex`, `shader fragment`, `shader compute`: `shader fragment vec4 frag(vec2 uv, Texture2D t, vec4 tint) { return t.sample(uv) * tint; }`.
  * **Inputs and outputs** are the parameters and the return value (no `in` / `out` words); a vertex shader returns a struct whose fields are the values that go on to the fragment shader.
  * **Uniforms** (values that the program gives to every run of a shader) are the parameters that come after the inputs, marked `uniform`: `shader fragment vec4 f(vec2 uv, uniform float time) { ... }`.
  * **The subset:** numbers (`int`, `float`, `vec2/3/4`, `mat4`), `Texture2D`, structs of those, `if` / `for` with a counted bound, no heap, no pointers, no recursion, no strings, no calls of normal functions (only other `shader` functions and the built-in math).
  * **On the CPU too (option D):** a `shader` function can be called from a normal function on the CPU (a slow loop over the dots): that is how it is tested and how a program runs where there is no GPU. Decided as a goal, built after the GLSL output.
