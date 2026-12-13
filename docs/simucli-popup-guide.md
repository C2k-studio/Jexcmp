# simucli and the popup window of our app (exshell) — a guide for whoever works on the simulator

The Android app (exshell) can open a **screen window** (the popup) for a program that runs in its terminal. The program talks to the app with **escape sequences on stdout** (`ESC ] 7777 ; ... BEL`) and reads the answers (touch, keys, window events) from stdin. **simucli already uses this for the screen of the ARM64 `virt` machine** (`simu/simu.j`, `--gfx FILE`); the same way can show a Windows window of siwin or the screen of an x86 machine.

## The messages simucli sends (program -> app), as in `simu/simu.j` and `popupcanvas.j`
| message | meaning |
|---|---|
| `ESC ] 7777 ; gfx ; open ; W ; H ; PATH ; fill BEL` | open a window of W x H dots; the pixels are in the file PATH (RGBA, 4 bytes a dot); `fill` = fit the screen |
| `ESC ] 7777 ; gfx ; present BEL` | the file has a new picture: show it (write the pixels with `pwrite` first) |
| `ESC ] 7777 ; gfx ; minimize BEL` | put the window away (the terminal comes back) |
| `ESC ] 7777 ; gfx ; keys ; ... BEL` | the keyboard of the window |
| `ESC ] 7777 ; gfx ; back ; N BEL` | what the back key does |
| `ESC ] 7777 ; gfx ; close BEL` | close the window |

## The messages the app sends (app -> program), read from stdin
`7777;touch;D|M|U;x;y;id` (a finger down / moved / up, in dots of the picture, `id` = the finger), `7777;gfx-view;H` (how many dots of the height are seen: the keyboard hides a part), `7777;gfx-back` (the back key), `7777;gfx-closed` (the person closed the window: end the program). Keys come as the bytes of the terminal (the terminal must be in raw mode while the window is open, as `PopupCanvas::open` does: `Sys::tty_get` / `Sys::tty_set`).

## The library that wraps it for programs: `popupcanvas` (Jcmp-libs)
`PopupCanvas win = PopupCanvas::open(480, 270); ... win.present(); PopupEvent e = win.poll(30); ... win.close();` — it draws with the calls of `<canvas2d>`. `win.ok` is false when the program does not run in exshell (so the same program runs in a plain terminal). A program in a pseudo terminal that plays the part of the app is the test (`tools/popupcanvas_test.py`).

## How to connect siwin / an x86 machine (the task B2 / B4 of TASKS)
1. When a Windows program calls `CreateWindow` / `ShowWindow` (USER32 of siwin), open a popup (`gfx;open`) with the client size; keep the pixels in a file under the temp folder; on `InvalidateRect` / `EndPaint` / `SwapBuffers` do `pwrite` + `gfx;present`.
2. Turn `7777;touch;...` into mouse messages (`WM_LBUTTONDOWN`, `WM_MOUSEMOVE`, `WM_LBUTTONUP`) and keys into `WM_KEYDOWN` / `WM_CHAR` for the message loop of the program; `gfx-closed` = `WM_CLOSE` / `WM_DESTROY`.
3. Outside exshell (no app) the same code must not fail: print one line ("no screen window here: run it in exshell") and go on without a window, as `PopupCanvas` does with `win.ok == false`.
4. Test without a phone with the pseudo terminal script of `popupcanvas_test.py` (it plays the app): send a touch, read the `present`.
