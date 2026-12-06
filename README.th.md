# Jex และ Jexcmp

**Jex** คือภาษาโปรแกรมระดับระบบที่ออกแบบเองตั้งแต่ศูนย์ ใกล้ฮาร์ดแวร์
**Jexcmp** คือคอมไพเลอร์ของมัน อ่านซอร์ส `.jex` / `.j` แล้วเขียนไฟล์รันบน Linux ARM64 ตรงๆ
(มี assembler และตัวเขียน ELF ในตัว ไม่ใช้ LLVM, GCC, `as` หรือ `ld`)

คอมไพเลอร์เขียนด้วย Jex เอง และคอมไพล์ตัวเองได้ (self-hosting) พัฒนาทั้งหมดบนมือถือ (ARM64, Termux)

> **เริ่มที่นี่** [ศูนย์สารบัญบทเรียน](docs/LEARN_HUB.th.md): ทุกบทเรียนเรียงตามลำดับ แยกเป็นส่วน (ภาษา, เครื่องและ kernel, ไลบรารี, เครื่องมือและแอป) · [แผนที่การเรียน](docs/learn/MAP.md): จากโปรแกรมแรกถึง kernel, GPU และ emulator

## ติดตั้ง
ต้องใช้เครื่อง Linux **ARM64** (มือถือที่มี Termux ได้) และ `curl` หรือ `wget` (Termux: `pkg install curl wget`)
คอมไพเลอร์เป็นไฟล์เดียว ปล่อยเป็น [release](https://github.com/C2k-studio/Jexcmp/releases)

**วิธีที่ 1 — `install.sh` (แนะนำ)** โหลดรุ่นล่าสุด ตรวจ SHA-256 แล้ววาง `jcmp` ในโฟลเดอร์:

```
curl -fsSL https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh
```

```
wget -qO- https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh
```

เลือกโฟลเดอร์เอง เช่น bin ที่อยู่ข้างโปรเจกต์ (../bin):

```
curl -fsSL https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh -s -- --dir ../bin
```

```
wget -qO- https://raw.githubusercontent.com/C2k-studio/Jexcmp/main/install.sh | sh -s -- --dir ../bin
```
ตัวเลือก: `--dir โฟลเดอร์`, `--version 0.9.158` (เลือกรุ่น), `--with-assembler` (ติดตั้ง `j2k_asm` ด้วย)
โฟลเดอร์เริ่มต้นคือ `$PREFIX/bin` (Termux) หรือ `~/.local/bin` รันซ้ำเพื่ออัปเดต ลบไฟล์เพื่อถอนการติดตั้ง

**วิธีที่ 2 — คำสั่งเดียวด้วย `tar` (ไฟล์ที่ได้รันได้ทันที):** ไฟล์ธรรมดาที่โหลดจาก release จะ **ไม่มีสิทธิ์รัน** (GitHub ไม่เก็บสิทธิ์ของไฟล์)
แต่ `jcmp.tar.gz` เก็บสิทธิ์ไว้ ข้างในมีแค่โปรแกรม `jcmp`:

```
mkdir -p ../bin
```

```
curl -fL https://github.com/C2k-studio/Jexcmp/releases/latest/download/jcmp.tar.gz | tar xz -C ../bin
```

```
wget -qO- https://github.com/C2k-studio/Jexcmp/releases/latest/download/jcmp.tar.gz | tar xz -C ../bin
```

```
../bin/jcmp -version
```

**วิธีที่ 3 — ทำเองทีละขั้นด้วยไฟล์ธรรมดาลง `../bin` (ต้อง `chmod +x`):**

```
mkdir -p ../bin && cd ../bin
```

```
curl -fLO https://github.com/C2k-studio/Jexcmp/releases/latest/download/jcmp     # หรือ wget URL เดียวกัน
```

```
curl -fLO https://github.com/C2k-studio/Jexcmp/releases/latest/download/SHA256SUMS
```

```
sha256sum -c --ignore-missing SHA256SUMS      # ต้องขึ้น: jcmp: OK
```

```
chmod +x jcmp && rm SHA256SUMS
```

**ใช้งาน:** ใส่โฟลเดอร์ใน `PATH` แล้วลอง

```bash
export PATH="$PWD:$PATH"                      # รันในโฟลเดอร์ที่ลง jcmp
jcmp -version
printf '#import <stdlib>\nusing stdlib\nvoid main() { jout << "hi\\n"; }\n' > hi.jex
jcmp hi.jex -o hi && ./hi
```
ไม่ตั้ง `PATH` ก็เรียกด้วยที่อยู่เต็มได้ เช่น `../bin/jcmp hi.jex -o hi`
ถ้าอยากอ่าน/สร้างคอมไพเลอร์เอง: `git clone https://github.com/C2k-studio/Jexcmp.git` (มี `bin/jcmp` พร้อมใช้)

## สถานะ
* **ภาษา:** จำนวนเต็ม (`int i32 i8 char bool`, `u8 u32 u64`), `float/double`, array (สูงสุด 3 มิติ, เริ่มต้นด้วยลิสต์ค่า `int a[3] = {1, 2, 3};`),
  pointer, function pointer และ lambda, struct + method + **operator method** (`operator vec3 add(self, vec3 o)` ทำให้ `a + b`, `-a`, `2.0 * a` ใช้ได้),
  enum (แบบมีข้อมูลด้วย `Shape::Circle(r)`), `switch` ที่แกะค่า, `Option<T>` / `Result<T, E>` และ `?`, `defer`, `try`/`catch`/`throw`,
  panic พร้อม stack trace, dynamic array (`T[]`), `String` (UTF-8, `+`, `==`, `<`), generics แบบเดาชนิดให้, `#define`, `#import`
* **ไลบรารีมาตรฐาน** (`#import <stdlib>`): `Sys Mem Str Math File Fs Dir Env Time Random Num Term List Map Set Json Sha256 Proc Path Hex Base64`
* **คณิตศาสตร์และกราฟิก:** `#import <math>` + `using math::vector;` (`vec2 vec3 vec4`, swizzle `v.xy` `c.rgb`), `matrix`, `quat`, `complex`, `stats`;
  `#import <gfx>` + `using gfx::canvas;` (ตัวอักษร + depth buffer) หรือ `using gfx::screen;` (จุดสี เส้น วงกลม ไล่สี เรืองแสง)
* ข้อความ error/warning แบบ `ไฟล์:บรรทัด:คอลัมน์: error: ...` พร้อมบรรทัดซอร์สและ `^`
* thread (`#import <cpu>`), `jin`, `-d` ตรวจขอบเขต array และรายงานหน่วยความจำที่ไม่ได้คืน
* ความเร็ว: ช้ากว่า `clang -O2` ประมาณ 1.5–4 เท่าในลูปและการเรียกซ้ำ (จะปรับต่อ)
* รองรับเฉพาะ Linux **ARM64**

## เอกสาร
* ศูนย์สารบัญบทเรียนทั้งหมด: [docs/LEARN_HUB.th.md](docs/LEARN_HUB.th.md)
* บทเรียนทีละขั้น: [docs/TUTORIAL.th.md](docs/TUTORIAL.th.md) (ภาษาอังกฤษ: [docs/TUTORIAL.md](docs/TUTORIAL.md))
* วิธีใช้และการ build/ทดสอบ: [docs/USAGE.md](docs/USAGE.md)
* ทัวร์ภาษา: [docs/LANGUAGE.md](docs/LANGUAGE.md) (ภาษาอังกฤษ)
* สเปกภาษา (ภาษาไทย): [docs/syntax-design.md](docs/syntax-design.md)
* ประวัติแต่ละรุ่น: [CHANGELOG.md](CHANGELOG.md)

## สัญญาอนุญาต
โครงการนี้เป็น **proprietary แบบเปิดซอร์สให้อ่าน**: อ่านและรันเพื่อศึกษา/ใช้ส่วนตัวแบบไม่แสวงกำไรได้
ห้ามคัดลอก เผยแพร่ซ้ำ หรืออ้างว่าเป็นผลงานตนเอง ดูรายละเอียดใน [LICENSE](LICENSE)

ผู้เขียน: **Jao** (C2k-studio) ประเทศไทย
