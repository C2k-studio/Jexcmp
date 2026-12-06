# 9. หน่วยความจำ: การเป็นเจ้าของและการป้องกัน

หน่วยความจำคือแถวไบต์ยาวๆ ที่มีที่อยู่ ปัญหาสองข้อของ kernel: **ใครเป็นเจ้าของไบต์ไหน** (การจอง) และ **จะกันไม่ให้โปรแกรมหนึ่งอ่านของอีกโปรแกรมได้อย่างไร** (การป้องกัน)

## การจอง
ตัวจัดการที่ง่ายที่สุดเก็บแผนที่ของบล็อก จองคือหาช่วงบล็อกว่าง คืนคือทำเครื่องหมายว่างอีกครั้ง `#` ใช้อยู่ `.` ว่าง:

```jex
// A memory manager in a few lines: 16 blocks of memory, a map that says which are used, "allocate" finds a free run.
fnv show(bool[] used) {
    for i = 0 < used.len; i++ { if used[i] { jout << "#"; } else { jout << "."; } }
    jout << "\n";
}

i64 alloc(bool[] used, i64 want) {                 // the first run of `want` free blocks, or -1
    i64 run = 0;
    for i = 0 < used.len; i++ {
        if used[i] { run = 0; } else { run += 1; }
        if run == want {
            i64 start = i - want + 1;
            for j = start < (i + 1); j++ { used[j] = true; }
            return start;
        }
    }
    return 0 - 1;
}

fnv release(bool[] used, i64 start, i64 n) { for j = start < (start + n); j++ { used[j] = false; } }

fnv main() {
    bool[] used = arr(16);
    for i = 0 < 16; i++ { used.push(false); }
    i64 a = alloc(used, 4);  show(used);
    i64 b = alloc(used, 6);  show(used);
    release(used, a, 4);     show(used);
    i64 c = alloc(used, 5);  show(used);          // 5 blocks do not fit in the hole of 4: they go after b
    jout << "a=" << a << " b=" << b << " c=" << c << "\n";
}
```
ผลลัพธ์:
```
####............
##########......
....######......
....###########.
a=0 b=4 c=10
```
หลัง `release(a)` มีหลุม 4 บล็อกที่ต้นแถว คำขอ 5 บล็อกไม่พอดีกับหลุมจึงไปต่อท้าย `b` หลุมยังอยู่ นี่คือ **fragmentation**: หน่วยความจำรวมพอแต่ไม่ได้อยู่ก้อนเดียว ตัวจองจริงจึงใช้วิธีอื่น (รายการชิ้นว่าง ขนาดเป็นชั้น ระบบ buddy)

## การป้องกัน: หน่วยความจำเสมือน
แต่ละโปรแกรมได้พื้นที่ที่อยู่ **เสมือน** ของตัวเอง CPU มีหน่วย (MMU) ที่แปลทุกที่อยู่ด้วย **page table** ที่ kernel กรอก หน่วยความจำถูกตัดเป็นหน้า (4096 ไบต์ทั่วไป) ที่อยู่เสมือนคือ *หมายเลขหน้า* กับ *offset* ในหน้า:

```jex
// Virtual memory: a program uses virtual addresses; the CPU looks the page up in a table and finds the real (physical) place.
fnv main() {
    i64 page_size = 4096;
    i64[] table = arr(4);              // virtual page -> physical page (-1: not there: a "page fault")
    table.push(7); table.push(2); table.push(0 - 1); table.push(5);
    i64[] ask = arr(4);
    ask.push(100); ask.push(4096 + 8); ask.push(2 * 4096 + 1); ask.push(3 * 4096 + 4095);
    for i = 0 < ask.len; i++ {
        i64 v = ask[i];
        i64 page = v / page_size;
        i64 offset = v % page_size;
        if table[page] < 0 { jout << "virtual " << v << ": page fault (the kernel must bring page " << page << ")\n"; }
        else { jout << "virtual " << v << " -> physical " << (table[page] * page_size + offset) << "\n"; }
    }
}
```
ผลลัพธ์:
```
virtual 100 -> physical 28772
virtual 4104 -> physical 8200
virtual 8193: page fault (the kernel must bring page 2)
virtual 16383 -> physical 24575
```
* สองโปรแกรมใช้ที่อยู่เสมือน 100 เหมือนกันได้แต่ไปถึงหน่วยความจำจริงคนละที่ เพราะแต่ละโปรแกรมมีตารางของตัวเอง นี่คือการป้องกัน
* หน้าที่ไม่อยู่ในตารางทำให้เกิด **page fault**: CPU หยุดโปรแกรมและเรียก kernel kernel อาจโหลดหน้าจากดิสก์ สร้างหน้าใหม่ หรือจบโปรแกรม ("segmentation fault" ที่คุณเคยเห็น)
* ตารางยังมี **บิต** ของแต่ละหน้า: เขียนได้ไหม รันได้ไหม โปรแกรมผู้ใช้แตะได้ไหม kernel เก็บหน้าของตัวเองให้พ้นมือ

## คำถาม
1. ที่อยู่เสมือนไหนไปที่ physical 8200 หน้าและ offset ของมันคืออะไร
2. ใน `alloc.jex` คำขอแบบไหนจะไม่พอดีที่ไหนเลยหลังขั้นสุดท้าย
3. ทำไม page fault ไม่ใช่ข้อผิดพลาดเสมอไป
