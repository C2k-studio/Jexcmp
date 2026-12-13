# `using`: ชื่อสั้นของสิ่งที่คุณใช้

ชื่อใน Jex มี**ที่อยู่**ของมัน: `Math::sqrt`, `Fs::read_text`, `Kind::Plus` `using` ให้คุณเขียนชื่อสั้น (`sqrt`, `read_text`, `Plus`) เป็นแค่วิธีเขียนให้สั้น โปรแกรมเหมือนเดิม

## รูปแบบ
| เขียน | ได้อะไร | ใช้เมื่อ |
|---|---|---|
| `using stdlib;` | ชื่อของทุกโมดูลของไลบรารีมาตรฐานโดยไม่ต้องมี prefix | สคริปต์สั้น |
| `using stdlib::str;` (และ `::mem`, `::math`, `::cpu`) | ชื่อของกลุ่มเดียว | โปรแกรมใหญ่: กลุ่มบอกว่าคุณใช้อะไร |
| `using cpu::thread;` `using cpu::mutex;` | ส่วนหนึ่งของไลบรารีที่ import (`#import <cpu>`) | thread และ lock |
| `using enum Kind;` | สมาชิกของ enum: `Plus` แทน `Kind::Plus` | `switch` บน enum |
| `using Util;` | ฟังก์ชัน `static` ของ struct: `twice(21)` แทน `Util::twice(21)` | struct ที่เป็นถุงของฟังก์ชัน |
| `using Math, stdlib;` | เหมือน `using Math; using stdlib;` | หลายอันพร้อมกัน |

`jout`, `jin`, `jerr`, `nl`, ข้อความ (`String`), อาร์เรย์ (`arr`, `push`) และ `stg(x)` **ไม่ต้อง import และไม่ต้อง `using`**

## โปรแกรมที่รันได้
```jex
#import <stdlib>
using stdlib::str;
using stdlib::math;
enum class Kind { Plus, Minus };
using enum Kind;
struct Util { static int twice(int x) { return x * 2; } }
using Util;
int main() {
    Kind k = Plus;
    jout << twice(21) << " " << sqrt(16.0) << " " << (k == Plus) << "\n";
    return 0;
}
```
พิมพ์ `42 4.000000 true`

## กติกาที่ควรทำ
1. **เอากลุ่มเล็กที่สุด** `using stdlib::math;` ดีกว่า `using stdlib;` คนอ่านไฟล์ยาวเห็นว่า `sqrt` มาจากไหน และสองกลุ่มที่ชื่อซ้ำไม่มาชนกัน
2. **ชื่อที่ซ้ำกัน** (`write` อยู่ทั้งใน `Sys` และ `Fs`) เป็น error เมื่อใช้ชื่อสั้น: เขียน prefix (`Fs::write`) ให้อันใดอันหนึ่ง
3. **`using` เป็นของผู้ใช้ ไม่ใช่ของไลบรารี** ไลบรารีไม่เขียน `using` ให้ผู้ใช้ คนที่ import เป็นคนเลือกชื่อสั้น
4. **ไลบรารีที่อยากให้ส่วนของตัวมีชื่อสั้น** ตั้งชื่อกลุ่ม (`using kall::mem;`, `using stdlib::str;`): หนึ่งชื่อต่อหนึ่งงาน เขียนไว้ใน README

## ดูเพิ่ม
`docs/LANGUAGE.md` (ภาษา), `docs/LIBRARY-STANDARD.md` (ไลบรารีตั้งชื่อกลุ่มอย่างไร), บทเรียน [learn 05](learn/05-code-structure.md) (วางโครงโปรเจกต์)
