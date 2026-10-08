# ProjectM (vendored)

Dynamic builds of [libprojectM](https://github.com/projectM-visualizer/projectm) **4.1.7** (LGPL-2.1) for BananaScope’s MilkDrop engine.

- `lib/` — `libprojectM-4` and `libprojectM-4-playlist` (shared)
- `Sources/CProjectM` — C API headers + module map
- `Sources/ProjectM` — Swift `ProjectMEngine` wrapper

Rebuild into `Vendor/projectM-dist` with CMake, then copy dylibs here and into `App/Bananas/Frameworks`.
