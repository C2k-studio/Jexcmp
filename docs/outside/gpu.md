# Outside lessons: the GPU, Vulkan and drivers

> **These pages are not ours.** They are links to lessons made by other people, collected here so that you do not have to search. Our own lessons are in [the learn hub](../LEARN_HUB.md); where we add something on top of an outside lesson, the box **Our supplement** names it. Only links: check the licence of a page before you copy anything from it. **(searched 2026-12-06)** = found by a web search that day and read as a title and a summary; **(known)** = a well known free text that was not re-checked.

## Vulkan, shaders and compute
| page | what it gives | our lesson that comes with it |
|---|---|---|
| [Khronos Vulkan Tutorial](https://docs.vulkan.org/tutorial/latest/00_Introduction.html) (searched) | the up-to-date way to start with Vulkan (Vulkan 1.4, the Slang shading language) | [3 The GPU](../learn/03-gpu.md), [The GPU in depth](../GPU.md) |
| [Vulkan Tutorial: compute shader](https://vulkan-tutorial.com/Compute_Shader) (searched) | storage buffers and a compute shader step by step | same |
| [Advanced Vulkan Compute](https://docs.vulkan.org/tutorial/latest/Advanced_Vulkan_Compute/introduction.html) (searched) | workgroups, compute units, occupancy: why a GPU is fast | 15 The GPU from the driver up (to write) |
| [Arm Mali Vulkan SDK: basic compute](https://arm-software.github.io/vulkan-sdk/basic_compute.html) (searched) | a compute sample made for Mali GPUs (the GPU of many phones) | same |
| The Mesa documentation, Panfrost (open driver for Mali) and Turnip (Adreno) (known) | how an open GPU driver is built from the command stream up. **Not re-checked in the search: open it and read the state of your chip.** | 15 |
| LearnOpenGL (learnopengl.com) (known) | OpenGL from the first triangle: the graphics pipeline | 3 |

## Closed drivers (Mali, Kirin)
The userspace driver of a phone GPU is closed, but **the interface is open**: Vulkan and OpenGL ES of Android. A program written for them runs on every GPU of the phone, so a game emulator (or a game) does not need the source of the driver. The source matters only when you tune a driver or fix a bug of it.

**Our supplement:** [3 The GPU](../learn/03-gpu.md), [The GPU in depth](../GPU.md), the libraries `<gpu>`, `<compute>`, `<vulkan>`, `<opengl3>`, `<native>`. Lessons 19 (the GPU from the driver up) is to write: see [the map](../learn/MAP.md).
