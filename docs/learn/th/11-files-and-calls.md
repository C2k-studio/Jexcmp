# 11. ไฟล์และการเรียกระบบ: โปรแกรมขอ kernel ทำงานอย่างไร

โปรแกรมแตะดิสก์ เครือข่าย หรือโปรแกรมอื่นเองไม่ได้ ต้อง **ขอ kernel** ด้วย *system call* คือใส่เลขกับอาร์กิวเมนต์ลงรีจิสเตอร์ แล้วรันคำสั่งเดียว (`svc` บน ARM64, `syscall` บน x86-64) ตัวประมวลผลกระโดดเข้า kernel, kernel ทำงาน แล้วคำตอบกลับมาในรีจิสเตอร์ เลขที่ต่ำกว่าศูนย์คือข้อผิดพลาด

ใน Jex คุณไม่เคยเขียนเลข: `Sys::open`, `Sys::read` ... คือการเรียกด้วยชื่อ ส่วนธงและข้อผิดพลาดเป็นคำ (`OPEN_WRITE`, `ERR_NOENT`) เลขเป็นของเครื่องเครื่องเดียว (`read` คือ 63 บน Linux ARM64 และ 0 บน Linux x86-64) และอยู่ในไฟล์เดียวของไลบรารี คือตารางของเป้าหมาย ทุกคำอธิบายอยู่ใน[สารบัญศัพท์](../../GLOSSARY.th.md)

## ไฟล์: เปิด เขียน อ่าน ปิด
```jex
#import <stdlib>

// write a file, read it back, and say what each call gave
fnv main() {
    i64 fd = Sys::open("note.txt", OPEN_WRITE | OPEN_CREATE | OPEN_TRUNC, MODE_FILE);
    jout << "open for writing gave " << fd << "\n";
    Sys::write(fd, "hello, kernel\n".c(), 14);
    Sys::close(fd);

    i64 rd = Sys::open("note.txt", OPEN_READ, 0);
    char buf[32];
    i64 n = Sys::read(rd, @buf, 31);
    buf[n] = 0;
    jout << "read " << n << " bytes: " << buf;
    Sys::close(rd);

    i64 missing = Sys::open("there-is-no-such-file", OPEN_READ, 0);
    if missing == ERR_NOENT { jout << "no such file: " << Error::reason(missing) << "\n"; }
    Sys::unlink("note.txt");
}
```
ผลลัพธ์:
```
open for writing gave 3
read 14 bytes: hello, kernel
no such file: there is no file or folder with this name
```
* หมายเลขไฟล์แรกที่ว่างคือ 3: หมายเลข 0, 1, 2 คือแป้นพิมพ์ จอ และจอสำหรับข้อผิดพลาด ที่ทุกโปรแกรมมีอยู่แล้ว หมายเลขไฟล์คือ *handle*: เลขเล็กๆ ที่แปลว่า "ไฟล์ที่ kernel เปิดให้ฉัน"
* `OPEN_WRITE | OPEN_CREATE | OPEN_TRUNC` คือสามบิตที่รวมกันด้วย `|`: เขียน, สร้างไฟล์ถ้ายังไม่มี, ทิ้งของเดิมในไฟล์ `MODE_FILE` คือสิทธิ์ของไฟล์ใหม่
* การเรียกที่ล้มเหลวให้เลขติดลบ: `ERR_NOENT` คือ -2 และ `Error::reason(n)` บอกเป็นคำ

## อีกโปรเซส ท่อ และสัญญาณ
```jex
#import <stdlib>

// a child process, a pipe between the two, and a signal
fnv main() {
    i32 fds[2];
    Sys::pipe(@fds);
    i64 pid = Sys::fork();
    if pid == 0 {                                       // the child: it writes into the pipe and ends with the code 7
        Sys::write(fds[1], "from the child".c(), 14);
        Sys::exit(7);
    }
    char buf[32];
    i64 n = Sys::read(fds[0], @buf, 31);                // the parent: it waits for what the child wrote
    buf[n] = 0;
    i64 state = 0;
    Sys::wait(pid, @state);
    jout << buf << ", the child ended with the code " << ((state >> 8) & 255) << "\n";

    i64 sleeper = Sys::fork();
    if sleeper == 0 { Sys::sleep_ms(10000); Sys::exit(0); }
    Sys::kill(sleeper, SIG_TERM);                       // a signal: please end
    Sys::wait(sleeper, @state);
    jout << "the sleeper was ended by the signal " << (state & 127) << " (SIG_TERM is " << SIG_TERM << ")\n";
}
```
ผลลัพธ์:
```
from the child, the child ended with the code 7
the sleeper was ended by the signal 15 (SIG_TERM is 15)
```
* `Sys::fork()` ทำสำเนาของโปรแกรมที่กำลังรัน: ในสำเนา (ลูก) ให้ 0 ในตัวเดิม (พ่อแม่) ให้หมายเลขของลูก ทั้งสองไปต่อจากบรรทัดเดียวกัน
* `Sys::pipe` ให้หมายเลขไฟล์สองตัว: สิ่งที่เขียนลงตัวที่สองจะออกมาที่ตัวแรก shell ต่อโปรแกรมสองตัวด้วย `|` แบบนี้
* `Sys::wait` รอให้ลูกจบ รหัสออกอยู่ในไบต์ที่สองของสถานะ ส่วนสัญญาณที่ทำให้จบ (ถ้ามี) อยู่ในบิตต่ำ

## คำถาม
1. `Sys::read(rd, @buf, 31)` ให้อะไรเมื่อไฟล์ว่าง
2. ทำไมพ่อแม่ต้องเรียก `Sys::wait` (ลองค้นคำว่า *zombie process*)
3. เปลี่ยน `SIG_TERM` เป็น `SIG_KILL`: เลขสัญญาณที่เห็นคืออะไร
