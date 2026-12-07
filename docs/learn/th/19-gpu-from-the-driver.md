# 19. GPU จากฝั่ง driver ขึ้นไป

[บท 3](../03-gpu.md) บอกว่า *ทำไม* GPU เร็ว บทนี้คือ **โปรแกรมคุยกับ GPU อย่างไร** GPU เป็นอุปกรณ์แบบเดียวกับพอร์ตอนุกรมในบท [18](18-drivers.md) แต่โปรแกรมไม่ได้ย้ายพิกเซลทีละครั้งของการเขียนรีจิสเตอร์ โปรแกรมสร้างรายการ **คำสั่ง** ในหน่วยความจำ แล้วบอก GPU ว่ารายการอยู่ที่ไหน

## ชั้นต่างๆ
| ชั้น | ทำอะไร | อยู่ที่ไหน |
|---|---|---|
| แอปพลิเคชัน | ขอให้ทำงานผ่าน API (Vulkan, OpenGL ES หรือ `<gpu>` / `<compute>` ใน Jex ดู[GPU](../../GPU.md)) | โปรแกรมของคุณ |
| **user driver** | แปลงแต่ละการเรียกเป็น **คำสั่งในรูปแบบของ GPU ตัวนั้น** และคอมไพล์โปรแกรม shader เป็นคำสั่งของ GPU เอง | ไลบรารี (`libvulkan`, Mesa) |
| **kernel driver** | เป็นเจ้าของอุปกรณ์: ให้หน่วยความจำและตารางหน้าแก่ GPU แบ่งเวลา ตอบอินเทอร์รัปต์ จัดการพลังงาน | เคอร์เนล |
| ฮาร์ดแวร์ | อ่านคำสั่ง รัน เขียนผล | ชิป |

## บทสนทนา: ring กับกริ่ง
CPU กับ GPU ใช้หน่วยความจำร่วมกัน CPU เขียนคำสั่งลงใน **ring** (คิวเป็นวง) แล้วขยับ **head** จากนั้นเขียนรีจิสเตอร์เดียว คือ **doorbell** GPU อ่านจาก **tail** ถึง head แล้วขยับ tail เมื่อชุดงานเสร็จ GPU ส่งอินเทอร์รัปต์ ([บท 13](13-interrupts.md)) หรือเขียนเลข **fence** ลงหน่วยความจำให้ CPU อ่าน โปรแกรมข้างล่างเล่นทั้งสองฝั่งด้วย GPU ปลอมที่รู้คำสั่งสองคำสั่ง
```jex
#import <stdlib>

// a pretend GPU, to see how a driver talks to one: a ring of commands in shared memory and a doorbell
// command = op (8 bits) | x (8 bits) | y (8 bits) | size or colour (8 bits);   op 1 = fill a square, op 2 = set the colour
i64[] ring;                     // the ring: 8 commands
i64 head;                       // where the CPU writes next (the driver owns it)
i64 tail;                       // where the GPU reads next (the GPU owns it)
i64[] screen;                   // 8 x 8 pixels
i64 colour;

// the driver: put a command in the ring, or say the ring is full
bool submit(i64 op, i64 x, i64 y, i64 v) {
    if (head + 1) % 8 == tail { return false; }             // full: the GPU has not caught up
    ring[head] = (op << 24) | (x << 16) | (y << 8) | v;
    head = (head + 1) % 8;
    return true;
}

// the GPU: the doorbell was rung, read every command from tail to head
fnv gpu_run() {
    while tail != head {
        i64 c = ring[tail];
        i64 op = (c >> 24) & 255;
        i64 x = (c >> 16) & 255;
        i64 y = (c >> 8) & 255;
        i64 v = c & 255;
        if op == 2 { colour = v; }
        if op == 1 {
            for yy = y < y + v; yy++ {
                for xx = x < x + v; xx++ {
                    if xx < 8 && yy < 8 { screen[yy * 8 + xx] = colour; }
                }
            }
        }
        tail = (tail + 1) % 8;
    }
}

fnv main() {
    ring = arr(8);
    screen = arr(64);
    for i = 0 < 8; i++ { ring.push(0); }
    for i = 0 < 64; i++ { screen.push(0); }
    submit(2, 0, 0, 1);                                     // colour 1
    submit(1, 1, 1, 3);                                     // a 3 x 3 square at (1,1)
    submit(2, 0, 0, 2);                                     // colour 2
    submit(1, 5, 5, 2);                                     // a 2 x 2 square at (5,5)
    gpu_run();                                              // ring the doorbell: the GPU works
    for y = 0 < 8; y++ {
        String row = "";
        for x = 0 < 8; x++ { row = row + stg(screen[y * 8 + x]); }
        jout << row << "\n";
    }
}
```
พิมพ์ภาพของสี่เหลี่ยมสองอัน สิ่งที่ในนี้แค่สมมุติ และเป็นงานจริงของ driver: ring อาจ **เต็ม** (`submit` บอก และ driver ต้องรอ), GPU ทำงาน **พร้อมกัน** กับ CPU จึงให้ head กับ tail มีเจ้าของฝั่งละตัว, หน่วยความจำที่ GPU อ่านต้อง **มองเห็นได้** (cache ในบท [15](15-jit.md)) และถูกระบุที่อยู่ผ่าน **MMU ของ GPU เอง** ([บท 16](16-mmu.md))

## ส่วนที่ปิดอยู่ตรงไหน
สองชั้นบนมีแบบเปิดสำหรับ GPU บางรุ่น (โปรเจกต์ Mesa: *Panfrost* สำหรับ ARM Mali, *Freedreno* สำหรับ Qualcomm Adreno) และมีแต่ไบนารีปิดสำหรับรุ่นอื่น ในโทรศัพท์หลายเครื่อง kernel driver และ user driver ของ GPU (เช่น Mali ในชิป Kirin) เป็นไฟล์ปิดจากผู้ผลิต โปรแกรมของเราจึงเข้าถึง GPU **ผ่าน API ของผู้ผลิต** (`Vk::open()` ใน[GPU](../../GPU.md)) ไม่ใช่ผ่านรีจิสเตอร์ การเขียน driver เองต้องมีสามอย่าง: เอกสารหรือผลการวิศวกรรมย้อนกลับของรูปแบบคำสั่ง เคอร์เนลที่ยอมให้แมปอุปกรณ์ และบอร์ดที่ GPU เป็นของที่คุณเอามาใช้ได้ นี่คือเหตุที่ GPU ตัวแรกของเครื่องของเจ้าของโครงการควรเป็นตัว *จำลอง*

## บทเรียนสำหรับภาษาของเรา
`Vk::make_buffer` คือหน่วยความจำร่วมที่สองฝั่งเห็น `run(gx, gy, gz)` คือ *ส่งงานแล้วกดกริ่ง* การรอผลคือการรอ **fence** การรู้เรื่อง ring บอกว่าทำไมการเรียกเล็กๆ จำนวนมากช้า (แต่ละครั้งคือการส่งงาน) และทำไมชุดใหญ่ชุดเดียวเร็ว

## แบบฝึกหัด
เพิ่มคำสั่งที่สาม `op 3`: ล้างจอ แล้วเพิ่ม **fence**: ตัวเลขที่ GPU ตั้งเป็นจำนวนคำสั่งที่ทำแล้ว ให้ CPU วนจนกว่า fence เท่ากับจำนวนที่ส่งไป
