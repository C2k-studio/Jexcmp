// The table of this target: Linux on x86-64. THE ONLY FILE WITH THE NUMBERS OF THE MACHINE.
//
// Every system call has a number, and every flag, signal, error and request has a value, and they differ from one system and one processor to
// the next (on Linux ARM64 `read` is call 63, here it is 0). The programs and the libraries write the NAMES below; Sys (sys.j) and the rest of
// the library use only the names. A port to another machine is another file like this one (sys_linux_x64.j ...), with the same names.
// Words: SYS_* the calls   OPEN_* ways to open a file   MODE_* the rights of a new file   SEEK_* where a seek counts from   SIG_* signals
//        ERR_* what a call gives back when it fails (a number below zero)   TTY_* PTY_* requests of a terminal   MEM_* memory   NET_* sockets   WAIT_* FD_*
// See docs/GLOSSARY.md for each name in plain words.

// ---- the calls (the number of each on this machine; the name is the one the kernel uses, without its first letters sys_)
// (the x86-64 kernel has the calls open, stat, mkdir ... without the folder argument; the words use the newer forms openat ... that ARM64 has only, so that Sys is the same on both)
#define SYS_GETCWD 79
#define SYS_DUP3 292
#define SYS_FCNTL 72
#define SYS_IOCTL 16
#define SYS_MKDIR 258
#define SYS_UNLINK 263
#define SYS_SYMLINK 266
#define SYS_LINK 265
#define SYS_RENAME 264
#define SYS_STATFS 137
#define SYS_ACCESS 269
#define SYS_CHDIR 80
#define SYS_CHMOD 268
#define SYS_OPEN 257
#define SYS_CLOSE 3
#define SYS_FSYNC 74
#define SYS_PIPE 293
#define SYS_GETDENTS 217
#define SYS_LSEEK 8
#define SYS_READ 0
#define SYS_WRITE 1
#define SYS_PREAD 17
#define SYS_PWRITE 18
#define SYS_PPOLL 271
#define SYS_READLINK 267
#define SYS_STAT 262
#define SYS_FSTAT 5
#define SYS_EXIT 60
#define SYS_EXIT_ALL 231
#define SYS_FUTEX 202
#define SYS_NANOSLEEP 35
#define SYS_CLOCK 228
#define SYS_CPU_SET 204
#define SYS_YIELD 24
#define SYS_KILL 62
#define SYS_SIGACTION 13
#define SYS_SETSID 112
#define SYS_GETPID 39
#define SYS_GETPPID 110
#define SYS_GETUID 102
#define SYS_GETGID 104
#define SYS_GETTID 186
#define SYS_SOCKET 41
#define SYS_SOCKETPAIR 53
#define SYS_BIND 49
#define SYS_LISTEN 50
#define SYS_CONNECT 42
#define SYS_SOCKNAME 51
#define SYS_SENDTO 44
#define SYS_RECVFROM 45
#define SYS_SETSOCKOPT 54
#define SYS_GETSOCKOPT 55
#define SYS_SHUTDOWN 48
#define SYS_MUNMAP 11
#define SYS_CLONE 56
#define SYS_EXEC 59
#define SYS_MMAP 9
#define SYS_MPROTECT 10
#define SYS_ACCEPT 288
#define SYS_WAIT 61
#define SYS_RANDOM 318
#define SYS_JARIC_FRAME 400          // the calls of the Jaric kernel (not Linux: on a plain Linux they fail with ENOSYS)
#define SYS_JARIC_TOUCH 401

// ---- how a file is opened: add the ones you need with |   (OPEN_WRITE | OPEN_CREATE | OPEN_TRUNC: write a new or an emptied file)
#define OPEN_READ 0
#define OPEN_WRITE 1
#define OPEN_RDWR 2
#define OPEN_CREATE 64
#define OPEN_EXCL 128
#define OPEN_NOCTTY 256
#define OPEN_TRUNC 512
#define OPEN_APPEND 1024
#define OPEN_NONBLOCK 2048
#define OPEN_DIR 65536
#define OPEN_CLOEXEC 524288
#define OPEN_PATH 2097152
// the rights of a new file or folder (octal 0644, 0755, 0600, 0755)
#define MODE_FILE 420
#define MODE_DIR 493
#define STAT_MODE_AT 24              // where the type and rights of a file are in the answer of stat (a 32-bit number at this byte)
#define MODE_PRIVATE 384
#define MODE_PROGRAM 493
// where a seek counts from: the start, the place now, the end
#define SEEK_START 0
#define SEEK_HERE 1
#define SEEK_END 2
// a name that is relative to the folder you are in
#define FD_HERE (0 - 100)
// wait: do not wait for a child that has not ended
#define WAIT_NOW 1

// ---- signals
#define SIG_HUP 1
#define SIG_INT 2
#define SIG_QUIT 3
#define SIG_KILL 9
#define SIG_USR1 10
#define SIG_USR2 12
#define SIG_PIPE 13
#define SIG_ALARM 14
#define SIG_TERM 15
#define SIG_CHILD 17
#define SIG_CONT 18
#define SIG_STOP 19
#define SIG_WINCH 28

// ---- what a call gives back when it fails (a number below zero; Error::reason(n) says it in words)
#define ERR_PERM (0 - 1)
#define ERR_NOENT (0 - 2)
#define ERR_NOPROC (0 - 3)
#define ERR_INTR (0 - 4)
#define ERR_IO (0 - 5)
#define ERR_BADF (0 - 9)
#define ERR_NOCHILD (0 - 10)
#define ERR_AGAIN (0 - 11)
#define ERR_NOMEM (0 - 12)
#define ERR_ACCESS (0 - 13)
#define ERR_FAULT (0 - 14)
#define ERR_EXIST (0 - 17)
#define ERR_NOTDIR (0 - 20)
#define ERR_ISDIR (0 - 21)
#define ERR_INVAL (0 - 22)
#define ERR_NOTTY (0 - 25)

// ---- the terminal (the requests of ioctl) and the pseudo terminal
#define TTY_GET 21505
#define TTY_SET 21506
#define TTY_CLAIM 21518
#define TTY_SIZE 21523
#define TTY_RESIZE 21524
#define PTY_UNLOCK 1074025521
#define PTY_NUM 2147767344

// ---- memory: who may use it, and how it is shared
#define MEM_READ 1
#define MEM_WRITE 2
#define MEM_RUN 4
#define MEM_SHARED 1
#define MEM_COPY 2
#define MEM_ANON 32
#define MEM_LAZY 16384

// ---- sockets: the family, the kind, the level and the options
#define NET_LOCAL 1
#define NET_IP 2
#define NET_STREAM 1
#define NET_DGRAM 2
#define NET_SOCKET 1
#define NET_RCVTIME 20
#define NET_SNDTIME 21
#define NET_STOP_SEND 1
// questions about a network interface (ioctl): its name, flags, address, mask, hardware address (MAC) and the biggest packet (MTU)
#define NET_IF_NAME 35088
#define NET_IF_FLAGS 35091
#define NET_IF_ADDR 35093
#define NET_IF_MASK 35099
#define NET_IF_MTU 35105
#define NET_IF_MAC 35111
