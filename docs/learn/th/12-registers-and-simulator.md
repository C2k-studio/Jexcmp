# 12. รีจิสเตอร์ของตัวประมวลผล และตัวจำลองไว้ดูข้างใน

นอกจากรีจิสเตอร์ทั่วไป 31 ตัวที่เก็บเลขของคุณ ตัวประมวลผล ARM64 ยังมี **system register**: ที่เก็บนาฬิกา, ว่านี่คือตัวประมวลผลรุ่นไหน, page table ของหน่วยความจำ, การขัดจังหวะ Jex อ่านและเขียนมันด้วยชื่อ: `Sys::cntvct_el0` โปรแกรมที่ไม่ใช่ kernel อ่านได้เพียงบางตัว ตัวอื่นทำให้โปรแกรมหยุด [สารบัญศัพท์](../../GLOSSARY.th.md) บอกว่าแต่ละตัวเก็บอะไรและตัวไหนอ่านได้

## อ่านบางตัว และใช้ตัวนับเป็นนาฬิกา
```jex
#import <stdlib>

// read the registers of the processor that a program may read, and use the counter as a clock
fnv main() {
    i64 freq = Sys::cntfrq_el0;                          // ticks in one second
    i64 t0 = Sys::cntvct_el0;                            // the counter now
    i64 sum = 0;
    for i = 0 < 2000000; i++ { sum += i % 7; }                // some work to measure
    i64 t1 = Sys::cntvct_el0;
    i64 ticks = t1 - t0;
    jout << "the counter runs at " << freq << " ticks a second\n";
    jout << "the loop took " << ticks << " ticks = " << ticks * 1000000 / freq << " microseconds (sum " << sum << ")\n";
    i64 midr = Sys::midr_el1;                            // which processor: the maker is the byte 24..31, the model the bits 4..15
    jout << "maker code " << ((midr >> 24) & 255) << ", model code " << ((midr >> 4) & 4095) << "\n";
    jout << "this core is number " << (Sys::mpidr_el1 & 255) << "\n";
}
```
บนมือถือเครื่องหนึ่งพิมพ์:
```
the counter runs at 1920000 ticks a second
the loop took 11610 ticks = 6046 microseconds (sum 5999995)
maker code 72, model code 3392
this core is number 0
```
(เลขของคุณจะต่างไป นั่นแหละประเด็น: มันคือตัวประมวลผลของ *คุณ*) `cntvct_el0` นับติ๊กตั้งแต่เครื่องเริ่ม หารด้วย `cntfrq_el0` ได้เป็นวินาที รหัสผู้ผลิต `0x48` (72) ใน `midr_el1` คือรหัสของ HiSilicon ผู้ผลิตแต่ละรายมีรหัสของตัวเอง

## โปรแกรมเดียวกันบนตัวประมวลผลจำลอง
`simucli` รันโปรแกรมบนตัวประมวลผลที่เป็นโปรแกรมเอง: หยุดที่คำสั่งไหนก็ได้และดูรีจิสเตอร์กับหน่วยความจำ (บทที่ 4 แสดงคำสั่ง)
```
simucli run prog              # รัน
simucli stats prog            # แล้วบอกว่าทำคำสั่งชนิดไหนบ้าง
```
ตัวจำลองไม่มีนาฬิกาจริง: ตัวนับของมันนับสิ่งที่มันทำ ลูปเดิมจึงให้เลขเดิมทุกครั้ง: รอบหนึ่งบอก `30000010` ติ๊กและ `maker code 0` (ตัวประมวลผลจำลองไม่มีผู้ผลิต) ตัวจำลองช้ากว่าตัวจริง แต่ **เหมือนเดิมทุกครั้งและดูข้างในได้** จึงเป็นเครื่องมือสำหรับเรียน ทดสอบ และเขียนระบบปฏิบัติการก่อนจะมีบอร์ดให้รัน

## คำถาม
1. รันโปรแกรมสองครั้งบนมือถือ แล้วสองครั้งใน `simucli` เลขไหนเปลี่ยนและเลขไหนอยู่เหมือนเดิม ทำไม
2. ทำให้ลูปยาวขึ้น 10 เท่า: กี่ไมโครวินาที มากขึ้น 10 เท่าพอดีไหม
3. ลอง `Sys::currentel` (ระดับสิทธิ์) เกิดอะไรขึ้นและทำไม (คำตอบอยู่ในสารบัญศัพท์)
