# ศูนย์รวมบทสอน: บทเรียนทุกบทอยู่ตรงไหน

หน้าเดียวที่ชี้ไปบทสอนทั้งหมดของโปรเจกต์ เรียงตามลำดับที่ควรอ่าน บทสอนอยู่ใน 4 รีโปของ [C2k-studio](https://github.com/C2k-studio) ไฟล์ในรีโปนี้ลิงก์แบบสัมพัทธ์ ไฟล์ของรีโปอื่นลิงก์ด้วยที่อยู่เต็ม ฉบับอังกฤษ: [LEARN_HUB.md](LEARN_HUB.md)

## 1. เริ่มจากตรงนี้ (ไม่เคยเขียนโค้ด)
| บท | ได้อะไร |
|---|---|
| [LEARN](LEARN.md) | เส้นเดียวจากศูนย์ ไม่กระโดด |
| [BASICS ไทย](BASICS.th.md) · [English](BASICS.md) | โปรแกรมแรกๆ: พิมพ์ ตัวเลข ข้อความ `if` ลูป |
| [CHEATSHEET](CHEATSHEET.md) | ภาษาทั้งภาษาในหน้าเดียว |
| [FAQ](FAQ.md) | คำถามที่คนถามก่อน |

## 2. ตัวภาษา
| บท | ได้อะไร |
|---|---|
| [TUTORIAL ไทย](TUTORIAL.th.md) · [English](TUTORIAL.md) | ประมาณ 150 บท ทุกตัวอย่างคอมไพล์และรันได้ |
| [COOKBOOK](COOKBOOK.md) | สูตร: ไฟล์ ข้อความ JSON เครือข่าย |
| [LANGUAGE](LANGUAGE.md) | เอกสารอ้างอิงของภาษา |
| [ไลบรารีมาตรฐาน](LIBRARIES.md) | `#import <stdlib>` และไลบรารีอื่นให้อะไร |
| [บทเรียนของไลบรารี](https://github.com/C2k-studio/Jcmp-libs/tree/main/lessons) | หนึ่งบทต่อไลบรารี: xtorch (tensor, ฝึก, GPT, layer), stats, png, qr, simd, web ... |

## 3. เครื่องคอมพิวเตอร์ จากบิตถึง kernel
| บท | ได้อะไร |
|---|---|
| [ภาษานี้ทำอะไรได้ (0)](learn/th/00-what-you-can-make.md) | แผนที่ว่าภาษาไปถึงไหน |
| [1 คอมพิวเตอร์กับบิต](learn/01-computer-and-bits.md) | บิต ไบต์ ตัวเลข ตัวอักษร |
| [2 CPU](learn/02-cpu.md) | รีจิสเตอร์ แคช คอร์ |
| [3 GPU](learn/03-gpu.md) | ทำไมบางงานเร็วขึ้น 20 เท่า |
| [4 ไบนารีกับแอสเซมบลี](learn/04-binary-and-assembly.md) | โค้ดเครื่อง คอมไพเลอร์เขียนอะไร |
| [5 ชั้นของโปรแกรม](learn/05-code-structure.md) | จากไฟล์ต้นฉบับถึงไฟฟ้า |
| [6 GitHub](learn/06-github.md) | เก็บ แชร์ ปล่อยงานของคุณ |
| [7 อ่านโค้ดของคนอื่น](learn/th/07-read-code.md) | วิเคราะห์โปรแกรมที่ไม่ได้เขียนเอง |
| [8 OS ทำอะไร](learn/th/08-os-idea.md) | scheduler, timer, context switch |
| [9 หน่วยความจำ](learn/th/09-memory.md) | การจอง หน้า page fault |
| [10 สู่ kernel ของตัวเอง](learn/th/10-boot-and-kernel.md) | บูต bare metal บันไดทีละขั้น |
| [**10b Bare metal: โปรแกรมที่ไม่มี OS**](BARE.th.md) | **โหมดดิบ**: `#target` ที่อยู่ รีจิสเตอร์ของฮาร์ดแวร์ ตัวเลขมาจากไหน (หัวข้อ 12) |
| [11 ไฟล์และการเรียกระบบ](learn/th/11-files-and-calls.md) | โปรแกรมขอ kernel ทำงานอย่างไร: ไฟล์ โปรเซส ท่อ สัญญาณ |
| [12 รีจิสเตอร์กับตัวจำลอง](learn/th/12-registers-and-simulator.md) | system register ของ ARM64 และ simucli สำหรับดูข้างใน |
| [13 อินเทอร์รัปต์](learn/th/13-interrupts.md) | fault, system call, interrupt: ตารางเวกเตอร์ สวิตช์ และช่วงที่ห้ามถูกขัด |
| [14 ตัวประมวลผลที่เป็นโปรแกรม](learn/th/14-cpu-emulator.md) | fetch, decode, execute: เขียน emulator เล็กๆ; interpreter, decode ครั้งเดียว, JIT |
| [15 JIT](learn/th/15-jit.md) | เขียนโค้ดเครื่องลงหน่วยความจำแล้วรัน: cache, สิทธิ์, บล็อกที่แปลแล้ว |
| [16 MMU](learn/th/16-mmu.md) | ที่อยู่เสมือนและจริง ตารางหน้า page fault และ TLB |
| [17 x86-64 ในระดับไบต์](learn/th/17-x86-64-bytes.md) | โครงของคำสั่ง (REX, ModRM, SIB) อ่านจากโปรแกรมจริง และตัวถอดรหัสเล็กๆ |
| [18 Driver และอุปกรณ์](learn/th/18-drivers.md) | รีจิสเตอร์ที่ที่อยู่ polling / interrupt / DMA และ driver ของพอร์ตอนุกรม |
| [19 GPU จากฝั่ง driver](learn/th/19-gpu-from-the-driver.md) | ชั้นต่างๆ ring กับกริ่ง fence และส่วนที่ driver ปิดอยู่ |
| [20 พลังงานและทรัพยากรต่ำ](learn/th/20-power-and-low-resources.md) | พลังงานหายไปที่ไหน การทำเป็นชุด หน่วยความจำเมื่อมีน้อย และการวัด |
| [21 `fnos`: ทั้งเครื่องในบล็อกเดียว](learn/th/21-fnos.md) | ไฟล์ถูกโหลดที่ไหน หน่วยความจำส่วนไหน CPU ไหน คำบนสุดของภาษา |
| [22 รีจิสเตอร์ใน kernel](learn/th/22-registers-in-a-kernel.md) | คอมไพเลอร์เก็บอะไรในแต่ละรีจิสเตอร์ การบูต การสลับงาน |
| [**สร้าง OS ของตัวเอง: เส้นทาง**](learn/th/OS-PATH.md) | **ต้องเรียนอะไรตามลำดับ และแต่ละขั้นเริ่มตรงไหน** (สำหรับคนที่ไม่เคยสร้าง OS) |
| [แผนที่การเรียน](learn/MAP.md) (อังกฤษ) | **ตารางเดียวตั้งแต่โปรแกรมแรกถึง kernel, GPU, CPU และ emulator**: บทเรียนของเรา ไลบรารี และบทที่ยังต้องเขียน |
| [บทเรียนจากข้างนอก](outside/README.th.md) | **ไม่ใช่ของเรา แยกไว้ต่างหาก:** บทเรียนฟรีของคนอื่นเรื่องเครื่อง การบูต kernel emulator และ JIT, GPU และไดรเวอร์ พร้อมบทของเราที่ใช้คู่กัน |
| [เป้าหมายและโหมด](TARGET.th.md) · [English](TARGET.md) | แผนที่: hosted, ภาษาเปล่า, เครื่อง (`#target`), ไฟล์ดิบ ได้อะไรและขาดอะไร |
| [Bare metal เจาะลึก](BARE.th.md) · [English](BARE.md) | โปรแกรมที่ไม่มีระบบปฏิบัติการ |
| [สารบัญศัพท์ของ `Sys`](GLOSSARY.th.md) · [English](GLOSSARY.md) | ทุกชื่อของชั้นระบบและ system register ของ ARM64 เป็นภาษาง่าย |
| [GPU เจาะลึก](GPU.md) | compute shader และเส้นทาง GPU |

## 4. เส้นทาง (เรียนอะไรก่อนหลัง)
| หน้า | ได้อะไร |
|---|---|
| [เส้นทาง CS](CS_PATH.th.md) · [English](CS_PATH.md) | หัวข้อวิชาวิทยาการคอมพิวเตอร์จับคู่กับบทสอน |
| [เส้นทาง 0-100](learning-path-th.md) | จากเขียนโค้ดได้ถึงสร้างระบบได้ |
| [หนังสือ](book/README.md) | บทของโปรแกรมเรียน จากศูนย์ |

## 5. เครื่องมือและแอพ
| หน้า | ได้อะไร |
|---|---|
| [คู่มือ exshell](https://github.com/C2k-studio/CMF-repo/blob/exshell/docs/GUIDE.th.md) | แอพเทอร์มินัล: หน้าต่าง ตั้งค่า ปุ่ม |
| [คู่มือ cnf-pkg](https://github.com/C2k-studio/cnf-pkg/blob/main/docs/GUIDE.md) | ติดตั้งและใช้เครื่องมือ (`cnf install`, `cgate`, `fcode`, `airn`, `airc`) |
| [ติดตั้ง](https://github.com/C2k-studio/cnf-pkg/blob/main/docs/INSTALL.md) · [ข้อผิดพลาด](https://github.com/C2k-studio/cnf-pkg/blob/main/docs/ERRORS.md) | ทำให้รันได้ และข้อความแต่ละอันแปลว่าอะไร |

ถ้าบทไหนหายไปจากหน้านี้ ถือเป็นบั๊กของหน้านี้: ตัวตรวจ `tools/hubcheck.py` จะล้มเมื่อไฟล์ที่ลิงก์ในรีโปนี้ไม่มีอยู่จริง

## 6. เขียนงานให้โปรเจกต์
ก่อนเขียนเครื่องมือ แอป หรือไลบรารีให้โปรเจกต์นี้ อ่าน [WORK-STANDARD.th](WORK-STANDARD.th.md) (ฉบับอังกฤษ: [WORK-STANDARD](WORK-STANDARD.md)): รูปแบบของการออกแบบ ชื่อ เครื่องมือบรรทัดคำสั่งที่มีล็อกอิน สไตล์ไลบรารี เอกสาร การส่งมอบ และเช็กลิสต์ เป็นไฟล์เดียวสำหรับทุกคนที่เขียนงานให้โปรเจกต์
