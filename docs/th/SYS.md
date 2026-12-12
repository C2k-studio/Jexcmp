# ชั้น OS (`Sys::` และ runtime) บน Linux และ Windows

โปรแกรมเดียว ใช้ได้สองระบบ: คอมไพเลอร์เลือกทางด้วยค่าคงที่ `OS` (`"linux"` หรือ `"win"` ตั้งตาม `-target`) บน Linux ชั้นนี้เรียกเคอร์เนล (`syscall`) บน Windows (`-target win64`) ชั้นนี้เรียก **kernel32** ผ่านเลข `65536 + i` ของ `syscall` (i คือลำดับของฟังก์ชันในรายการ import ของคอมไพเลอร์ ที่ `pe_imp_name` ใน `jc_x64g.j`) syscall ของ Linux ที่เขียนเองจะ**ไม่ถูกแปล**บน Windows คอมไพเลอร์จะหยุดพร้อมข้อความ "a Linux system call: on Windows use the OS layer"

สถานะ: **ขั้น 3** runtime และ `Sys::` ส่วนไฟล์ โฟลเดอร์ เวลา ใช้บน Windows ได้แล้ว `Sys::` เรียก `os_*` ใน `std/sys_linux.j` หรือ `std/sys_win.j` ให้แก้ใน `std/` แล้วรัน `gen_std.sh` (`Library/` ถูกสร้างจากมัน)

## บริการของ runtime (Library/runtime_x64.j ชื่อ `rt_*`)
| ฟังก์ชัน | ทำอะไร | Linux | Windows | คืนค่า |
|---|---|---|---|---|
| `rt_write(fd, p, n)` | เขียน n ไบต์ (fd 1 = ผลลัพธ์, 2 = ข้อผิดพลาด) | `write` | `WriteFile` กับ `GetStdHandle` | จำนวนไบต์ที่เขียน หรือเลขลบ |
| `rt_read(fd, p, n)` | อ่านได้ถึง n ไบต์ (fd 0 = อินพุต) | `read` | `ReadFile` | จำนวนไบต์ที่อ่าน 0 เมื่อจบหรือผิดพลาด |
| `rt_mmap(n)` | หน่วยความจำ n ไบต์ที่เป็นศูนย์ | `mmap` | `VirtualAlloc` | ที่อยู่ หรือเลขลบ |
| `rt_munmap(p, n)` | คืนหน่วยความจำ | `munmap` | `VirtualFree` | 0 |
| `rt_mprotect(p, n, prot)` | prot 0: ห้ามเข้าถึง (หน้ากั้น) นอกนั้นอ่าน + เขียน | `mprotect` | `VirtualProtect` | 0 |
| `rt_yield()` | ให้เธรดอื่นทำงาน | `sched_yield` | `SwitchToThread` | - |
| `rt_exit(code)` | จบโปรแกรม | `exit_group` | `ExitProcess` | ไม่คืนค่า |
| `rt_ioctl(fd, req, p)` | โหมดเทอร์มินัล | `ioctl` | ยังไม่มี | -25 (ไม่ใช่เทอร์มินัล) บน Windows |

ยังไม่มีบน Windows (คอมไพเลอร์จะแจ้งเมื่อโปรแกรมใช้): เธรด (`futex`, CPU set), socket, fork / exec, pipe, mmap ผ่าน `Sys::`

## ค่าคงที่
| ชื่อ | ค่า | ความหมาย |
|---|---|---|
| `OS` | `"linux"` / `"win"` | ระบบของโปรแกรม (ตอนคอมไพล์: `#if OS == "win"`) |
| `W_EXITPROCESS` .. `W_GETCURRENTPROCESSID` | 65536 .. 65547 | เลขของฟังก์ชัน kernel32 ที่ runtime เรียก (เฉพาะ Windows รายการอยู่ในคอมไพเลอร์) |
| `SYS_*` | เลขของ Linux | เฉพาะ Linux บน Windows รับแค่ exit (93, 94) |

## หนึ่งบรรทัดที่รันได้ทั้งสองระบบ
```
fn main() { jout << "hello\n"; return 0; }
```
สร้าง: `jexcmp hello.jex -o hello` (Linux) และ `jexcmp -target win64 hello.jex -o hello.exe` (exe ของ Windows) ตรวจบน Windows: `tools/win_check.sh` (จาก WSL ไม่ใช้สิทธิ์ Administrator)

## ข้อจำกัดของขั้น 2
ทดสอบ Windows รุ่นเดียว (10.0.26300) ฐาน image คือ 0x400000 และโค้ดใหญ่ได้ไม่เกิน 16 MB `argc()` / `arg(i)` ใช้ได้ (สร้างจาก `GetCommandLineW` โดย `rt_win_args` ตามกติกาการใส่เครื่องหมายคำพูดของ C runtime แปลง UTF-16 เป็น UTF-8) การเรียก Windows อาจเปลี่ยนรีจิสเตอร์ rdx, r8-r11 และ xmm0-5 `__win_sys` เก็บส่วนจำนวนเต็มไว้ให้ แต่ `double` ที่ค้างใน xmm ข้ามการเรียกยังไม่รับประกัน (โปรแกรมที่ใช้ double ทดสอบในขั้น 3)

## `Sys::` บนสองระบบ

| `Sys::` | Linux | Windows |
|---|---|---|
| `open / open_read / open_write / open_append / open_dir` | openat | CreateFile2 |
| `close` | close | CloseHandle |
| `read / write` | read / write | ReadFile / WriteFile |
| `lseek` | lseek | SetFilePointerEx |
| `unlink / rmdir` | unlinkat | DeleteFileW / RemoveDirectoryW |
| `rename` | renameat | MoveFileExW (replaces) |
| `mkdir` | mkdirat | CreateDirectoryW (mode ignored) |
| `stat / fstat` | newfstatat / fstat | GetFileAttributesExW / GetFileInformationByHandle |
| `getdents` | getdents64 | GetFileInformationByHandleEx |
| `getcwd / chdir` | getcwd / chdir | Get/SetCurrentDirectoryW |
| `sleep_ms / nanosleep` | nanosleep | Sleep (milliseconds) |
| `clock_gettime` | clock_gettime | GetSystemTimeAsFileTime / QueryPerformanceCounter |
| `yield` | sched_yield | SwitchToThread |
| `chmod` | fchmodat | answers -38 |
| `readlink` | readlinkat | answers -22 |


พาธเป็น UTF-8 เลข error เป็นแบบ Linux: -2 ไม่มี, -13 ไม่อนุญาต, -17 มีอยู่แล้ว, -20 ไม่ใช่โฟลเดอร์, -39 โฟลเดอร์ไม่ว่าง นอกนั้น -5 บน Windows `stat` เติมแค่ mode (ไบต์ 24) ขนาด (48) และเวลาแก้ไขเป็นวินาที (88) บทเรียน: `os-layer-01` .. `05`
