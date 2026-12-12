# The OS layer (`Sys::`, the runtime) on Linux and Windows

One program, two systems: the compiler chooses the path with the constant `OS` (`"linux"` or `"win"`, set by `-target`). On Linux the layer calls the kernel (`syscall`). On Windows (`-target win64`) it calls **kernel32** through the numbers `65536 + i` of `syscall` (i = the place of the function in the import list of the compiler, `pe_imp_name` in `jc_x64g.j`). A Linux system call written by hand is **not** translated on Windows: the compiler stops with "a Linux system call: on Windows use the OS layer".

Status: **step 3**. The runtime and `Sys::` files, folders and time work on Windows. `Sys::` methods call `os_*` in `std/sys_linux.j` or `std/sys_win.j`. Edit `std/`, then run `gen_std.sh`; `Library/` is generated.

## Services of the runtime (Library/runtime_x64.j, names `rt_*`)
| Function | Does | Linux | Windows | Returns |
|---|---|---|---|---|
| `rt_write(fd, p, n)` | write n bytes (fd 1 = output, 2 = errors) | `write` | `WriteFile` on `GetStdHandle` | bytes written, or a negative number |
| `rt_read(fd, p, n)` | read up to n bytes (fd 0 = input) | `read` | `ReadFile` | bytes read, 0 at the end or on error |
| `rt_mmap(n)` | n bytes of zeroed memory | `mmap` | `VirtualAlloc` | the address, or a negative number |
| `rt_munmap(p, n)` | give the memory back | `munmap` | `VirtualFree` | 0 |
| `rt_mprotect(p, n, prot)` | prot 0: no access (guard page), else read + write | `mprotect` | `VirtualProtect` | 0 |
| `rt_yield()` | let another thread run | `sched_yield` | `SwitchToThread` | - |
| `rt_exit(code)` | end the program | `exit_group` | `ExitProcess` | does not return |
| `rt_ioctl(fd, req, p)` | terminal modes | `ioctl` | not available yet | -25 (not a terminal) on Windows |

Not on Windows yet (the compiler says so when the program reaches them): threads (`futex`, CPU sets), sockets, fork / exec, pipes, mmap through `Sys::`.

## Constants
| Name | Value | Meaning |
|---|---|---|
| `OS` | `"linux"` / `"win"` | the system of the program (compile time: `#if OS == "win"`) |
| `W_EXITPROCESS` .. `W_GETCURRENTPROCESSID` | 65536 .. 65547 | numbers of the kernel32 functions that the runtime calls (Windows only; the list lives in the compiler) |
| `SYS_*` | numbers of Linux | Linux only; on Windows only exit (93, 94) is accepted |

## One line that runs on both
```
fn main() { jout << "hello\n"; return 0; }
```
Build: `jexcmp hello.jex -o hello` (Linux) and `jexcmp -target win64 hello.jex -o hello.exe` (Windows exe). Check on Windows: `tools/win_check.sh` (from WSL, no administrator).

## Limits of step 2
One Windows version tested (10.0.26300); the image base is 0x400000 and the code at most 16 MB; `argc()` / `arg(i)` work (made from `GetCommandLineW` by `rt_win_args`, with the quoting rules of the C runtime; UTF-16 to UTF-8); a Windows call may change the registers rdx, r8-r11 and xmm0-5: `__win_sys` keeps the integer ones, so a `double` held in xmm across a call is not guaranteed yet (programs with doubles are tested in step 3).

## `Sys::` on both systems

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


Paths are UTF-8. Errors are the Linux numbers: -2 not there, -13 not allowed, -17 already there, -20 not a folder, -39 folder not empty, others -5. `stat` on Windows fills only the mode (byte 24), size (48) and change time in seconds (88). Lessons: `os-layer-01` .. `05`.
