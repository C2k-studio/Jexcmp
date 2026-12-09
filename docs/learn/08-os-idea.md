# 8. What an operating system does: sharing

A computer has a few CPU cores, one memory, one screen and one disk. A person wants to run an editor, music and a download **at the same time**. The operating system (the kernel at its centre) does the work that makes this look natural:

| the job | the question it answers | chapter |
|---|---|---|
| **scheduling** | who gets the CPU now, and for how long | this one |
| **memory** | who owns which part of memory, and nobody touches another's | 9 |
| **files** | names and folders on top of blocks of a disk | 11 |
| **drivers** | one way to talk to many different devices | 18 |
| **system calls** | how a program asks the kernel for something | 11 |
| **protection** | a bug in one program does not stop the others | 9, 16 |

## Scheduling
A core runs one instruction stream at a time. (An **interrupt** is the hardware stopping the running program and jumping into the kernel: chapter 13.) To share it, the kernel lets a task run for a short **time slice**, then **saves its registers**, picks another task and **restores that one's registers**. This is a *context switch*. The timer of the CPU gives the kernel a periodic **interrupt**, and that interrupt is how the kernel takes back control from a task that never gives up the CPU.

Here is the idea as a normal program. Three tasks need 5, 3 and 4 ticks of work. Each gets a slice of 2 ticks in turn (**round robin**):

```jex
// A round-robin scheduler: three tasks share one CPU, each runs for a "time slice" of 2 ticks, then the next one gets its turn.
fnv main() {
    String[] name = arr(3);
    i64[] left = arr(3);
    name.push("editor");  left.push(5);
    name.push("music");   left.push(3);
    name.push("download"); left.push(4);

    i64 slice = 2;
    i64 tick = 0;
    i64 alive = 3;
    i64 cur = 0;
    while alive > 0 {
        if left[cur] > 0 {
            i64 run = slice;
            if left[cur] < run { run = left[cur]; }
            jout << "tick " << tick << ": " << name[cur] << " runs " << run << "\n";
            tick += run;
            left[cur] = left[cur] - run;
            if left[cur] == 0 { alive -= 1; jout << "         " << name[cur] << " is finished\n"; }
        }
        cur = (cur + 1) % 3;
    }
}
```
Output:
```
tick 0: editor runs 2
tick 2: music runs 2
tick 4: download runs 2
tick 6: editor runs 2
tick 8: music runs 1
         music is finished
tick 9: download runs 2
         download is finished
tick 11: editor runs 1
         editor is finished
```
In a real kernel the loop is the same shape, but "runs" means: restore the saved registers of the task, return from the interrupt into the task's code, and later the timer interrupt comes back to the kernel.

## What to change
* A bigger slice: fewer switches (less overhead), but the music waits longer (more delay). A smaller slice: the other way. Try `slice = 1` and `slice = 4` and count the lines.
* **Priority:** a task that must answer fast (the screen) goes before one that computes (the download). Change the order in which `cur` moves.
* **Blocking:** a task that waits for the disk should not use its slice. Add a `waiting` array and skip a task that waits.

## Questions
1. With `slice = 1`, at which tick does `music` finish?
2. Why must the kernel, not the task, decide when a task stops?
3. What does the kernel have to save in a context switch so the task can go on later without knowing it was stopped?
