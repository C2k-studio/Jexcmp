# 16. MMU: ทุกโปรแกรมมีที่อยู่ของตัวเอง

ที่อยู่ในโปรแกรมไม่ใช่ตำแหน่งบนชิปหน่วยความจำ **MMU** (memory management unit) ซึ่งอยู่ในตัวประมวลผล แปลงที่อยู่ **เสมือน** เป็นที่อยู่ **จริง** โดยค้นใน **ตารางหน้า** ที่เคอร์เนลดูแล หน่วยความจำถูกแบ่งเป็น **หน้า** (4096 ไบต์ทั้ง ARM64 และ x86-64) ตารางหนึ่งต่อหนึ่งโปรแกรมให้สี่อย่าง: โปรแกรมมองกันไม่เห็น, หน้าหนึ่งตั้งเป็นอ่านอย่างเดียวหรือรันไม่ได้, หน้าอาจยังไม่มีจนกว่าจะถูกใช้ครั้งแรก, และไฟล์ปรากฏเป็นหน่วยความจำได้ (`mmap`)

## ตารางหน้าใน 30 บรรทัด
เครื่องเล็ก: ที่อยู่ 16 บิตถูกตัดเป็นสาม 4 บิตเลือกช่องของ **directory** 4 บิตเลือกรายการของ **ตาราง** 8 บิตคือตำแหน่งในหน้า รายการเก็บเลขเฟรมกับสอง flag
```jex
#import <stdlib>

// a software MMU: a 16-bit virtual address = 4 bits (directory) | 4 bits (table) | 8 bits (offset in the page)
// an entry = (frame number << 2) | writable << 1 | present;   0 = not present
i64[] dir;                      // 16 entries: the number of a table (+1), or 0
i64[] tables;                   // 16 tables x 16 entries
i64[] ram;                      // the physical memory: 16 frames x 256 bytes

// the physical address of `va`, or -1 for a page fault
i64 translate(i64 va, bool write) {
    i64 d = (va >> 12) & 15;
    i64 t = (va >> 8) & 15;
    i64 off = va & 255;
    if dir[d] == 0 { return -1; }                           // no table: fault
    i64 e = tables[(dir[d] - 1) * 16 + t];
    if (e & 1) == 0 { return -1; }                          // not present: fault
    if write && (e & 2) == 0 { return -1; }                 // read-only: fault
    return (e >> 2) * 256 + off;
}

fnv main() {
    dir = arr(16);
    tables = arr(256);
    ram = arr(4096);
    for i = 0 < 16; i++ { dir.push(0); }
    for i = 0 < 256; i++ { tables.push(0); }
    for i = 0 < 4096; i++ { ram.push(0); }
    dir[0] = 1;                                             // directory slot 0 uses table 0
    tables[0] = (5 << 2) | 2 | 1;                           // page 0x0000: frame 5, writable
    tables[1] = (9 << 2) | 1;                               // page 0x0100: frame 9, read-only
    i64 pa = translate(0x0042, true);
    jout << "0x0042 -> " << pa << "\n";                     // 5 * 256 + 0x42 = 1346
    ram[pa] = 99;
    jout << "read back " << ram[translate(0x0042, false)] << "\n";
    jout << "write to 0x0105: " << translate(0x0105, true) << "\n";    // read-only: -1
    jout << "read of 0x0105: " << translate(0x0105, false) << "\n";    // 9 * 256 + 5 = 2309
    jout << "read of 0x3000: " << translate(0x3000, false) << "\n";    // no table: -1
}
```
ผลลัพธ์แสดงแนวคิดทั้งหมด: `0x0042` ไปที่ที่อยู่จริง `1346` การเขียนหน้าที่อ่านอย่างเดียว และที่อยู่ที่ไม่มีตาราง ให้ `-1` ซึ่งในตัวประมวลผลคือ **page fault** เป็น exception ไปหาเคอร์เนล ([บท 13](13-interrupts.md)) แล้วเคอร์เนลตัดสิน: โหลดหน้า ให้หน้าใหม่ หรือหยุดโปรแกรมด้วยข้อความ `Segmentation fault`

## ของจริงบน ARM64
* ตารางมี 4 ระดับ ระดับละ 512 รายการ (9 บิต) `Sys::ttbr0_el1` เก็บที่อยู่ตารางของ *โปรแกรม* `Sys::ttbr1_el1` เก็บตารางของ *เคอร์เนล* `Sys::tcr_el1` บอกวิธีอ่านตาราง `Sys::mair_el1` ตั้งชื่อชนิดของหน่วยความจำ (ปกติ, อุปกรณ์, ไม่ผ่าน cache) และบิตหนึ่งของ `Sys::sctlr_el1` เปิด MMU ([อภิธานศัพท์](../../GLOSSARY.md))
* ตัวประมวลผลเก็บคำตอบล่าสุดไว้ใน **TLB** หลังเคอร์เนลแก้ตาราง ต้องทิ้งคำตอบเก่า (`tlbi`) ไม่เช่นนั้นตัวประมวลผลใช้คำตอบที่ล้าสมัย เป็นความผิดแบบเดียวกับ instruction cache ใน[บท 15](15-jit.md)
* โปรแกรมบนระบบปฏิบัติการพบทั้งหมดนี้ผ่าน `Sys::mmap`, `Sys::mprotect` (ใครอ่าน เขียน รันได้) และ `Sys::munmap`

## ภาษาให้อะไร และอะไรที่ยังไม่มี
อ่านและเขียนรีจิสเตอร์ข้างบนด้วยชื่อได้ คำที่สร้างตาราง (`Mmu::map(virt, phys, flags)` และบรรทัด `region` ของ `#target`) เป็นข้อเสนอ ยังไม่ได้สร้าง ตอนนี้เติมตารางด้วยการเก็บค่าลงอาเรย์ของตัวเลขธรรมดาอย่างข้างบน และตั้งรีจิสเตอร์เอง ดู[แผนที่โหมด](../../TARGET.th.md)

## แบบฝึกหัด
ทำให้หน้า `0x0200` มีอยู่ เขียนได้ ในเฟรม 3 เขียน 7 ที่ที่อยู่ `0x0210` แล้วอ่านกลับ จากนั้นล้างบิต present ของรายการและแสดงว่าการอ่านเดิมกลายเป็น fault
