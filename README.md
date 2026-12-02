# VIctory on an RTX 4060 Laptop (8 GB VRAM, 16 GB RAM)

## Run the Windows build

Download and extract the Windows x64 ZIP from the [private releases](https://github.com/codec-d/cool_fox/releases/latest). Open PowerShell in the extracted folder and point the launcher at your own complete Xbox dump.

```powershell
$env:VICTORY_GAME_DIR = 'D:\Games\MyDump'
.\Play-VIctory.cmd pareto-residency
```

The launcher selects **Series S** and the RTX-tested residency settings (see `Play-VIctory.cmd`). It builds its shader cache locally under `%LOCALAPPDATA%\VIctory\cache-pareto`. Set `VICTORY_CACHE_DIR` to reuse an existing cache outside the checkout. Windows x64, an AVX2 CPU, and a Direct3D 12 GPU with shader model 6.6 and mesh shader support are required.

To build from this checkout, install the pinned Rust toolchain and the MSVC C++ build tools with a Windows SDK, then run `cargo build --release --locked -p victory`. The same launcher finds `target\release\victory.exe`.

With a Microsoft GDKX installed or extracted, `. .\scripts\gdkx.ps1` points the shader differential tests (`cargo test -p victory-shader translated`) at the console's own `dxc.exe`; `.\scripts\gdkx.ps1 -Check` sets it up and runs them. Nothing from the GDKX is committed: put a local copy under `third_party\gdkx` (git-ignored) or pass `-Root`.

---

A fork of [VIctory](https://github.com/Marvisak/VIctory), a compatibility layer that runs an Xbox Series title natively on Windows from files the user supplies. This one targets **an RTX 4060 Laptop (8 GB VRAM, 16 GB RAM)**: the world at 30 frames a second, without giving up the picture. It is not there yet.

**This repository contains no game files, code or assets.** You need your own copy of the game. It is not affiliated with or endorsed by the game's developer or publisher.

## Where it stands (2026-12-02)

Tested on one machine only: Windows 11, RTX 4060 Laptop 8 GB, 16 GB RAM, NVMe, 2560×1440, Series S profile.

| Scene | Frame time | FPS |
|-------|------------|-----|
| Menus, videos, loading screens | 33 ms | 30 |
| Prologue / indoors (early) | 300–400 ms | 2.5–3.3 |
| Street / open world | 300–500 ms | 2–3.3 |
| Longest session so far | ~20 minutes, clean exit | — |
| Memory | 18–19 GB commit, ~7.5 GB VRAM | 16 GB physical exhausted |

Known issues:
- **Main bottleneck**: thread preparing submissions (~1700 ms/frame in heavy scenes), GPU ~22% busy while that thread works, texture refreshes wait 80 ms/frame for title memory to stop remapping.
- Trees, plants and far buildings flicker outdoors in some places.
- Textures of what just came into view appear late while the title streams.
- The first run with a new driver or a new build stutters while the driver makes pipelines (`victory warm --used` makes them ahead).
- Recording a frame in the world makes the title's own watchdog end it.
- 16 GB RAM is a hard limit: the layer's 40–46 GB private footprint causes paging, frame times become seconds when physical memory runs out.

## How to run it

You need Windows 10/11 x64, a CPU with AVX2, a Direct3D 12 GPU with shader model 6.6 and mesh shaders, Rust (the toolchain is pinned), the MSVC build tools, and your own dump of the title.

```powershell
git clone https://github.com/avatarmanz/VIctory-4060
cd VIctory-4060
copy victory.example.toml victory.toml      # then set your paths, outside this folder
cargo build --release --locked -p victory
.\Play-VIctory.cmd pareto-residency
```

`Play-VIctory.cmd` is the tuned launcher for 8 GB VRAM / 16 GB RAM (Series S, 1280×720 window, adaptive VRAM, no texture catch-up, 100 ms pipeline wait).

Before the first run, ahead of time (both can be stopped and resumed later):

```powershell
target\release\victory.exe shaders <the shader archives>   # every shader translated, minutes
target\release\victory.exe warm --used                     # pipelines earlier runs drew with, for a new driver or build
```

Commands, debugging switches and upstream's own description:
[docs/README-fxceless.md](docs/README-fxceless.md). Every `VICTORY_...` switch is described in a comment where it is read.

## What is different here

In short; the reasons and the measurements are in [docs/findings.md](docs/findings.md).

- **List calls are written down, not carried out, on the title's threads** (`VICTORY_THIN`): eight threads of ours translate them.
- **Submissions are prepared by a thread of ours and joined** (`VICTORY_ASYNC_SUBMIT`, `VICTORY_JOIN_PARTS`), with what can be spread over threads spread: refreshes, compares (AVX2), descriptor records, landings.
- **What shaders wrote comes back beside the write guards**, by the dwords that changed, on a thread of its own (`VICTORY_RELAY`, `VICTORY_LAND`).
- **Buffer fills that need bytes still on the card are done on the card** (`VICTORY_CARD_STEPS`) instead of waiting for it.
- **The title's writes are caught more cheaply**: one view opened at a fault, blocks that rest, places in the title's code that look before they write.
- **Textures go up on a copy queue of their own** and a slot shows one only after its upload ran, which also ended a device loss that came every 15 minutes or so.
- **Boats float**: textures that shaders write and the title's CPU reads go back to title memory (from fxceless and Geckomacabre, on by default here).
- **Frame record and replay** with per-pass times and shader variants compared turn by turn ([docs/replay.md](docs/replay.md)).
- **Console shader compiler integration**: `scripts/gdkx.ps1` points tests at the Xbox GDKX `dxc.exe`; 20/20 compute differential tests pass on RTX 4060.
- **Wave32 lowering**: the test host now reports real host wave size/RDNA capability, so translated shaders lower console wave64 correctly on NVIDIA.

## Credits

This is a tree of other people's work with more on top. The history is kept, and commits taken from elsewhere name the commit and its author.

- **[VIctory](https://github.com/Marvisak/VIctory)** by Marvisak and its contributors: the loader, the runtime services, the Direct3D 12 back end and the shader recompiler.
- **[fxceless/victory-fork](https://github.com/fxceless/victory-fork)**: the fork this one started from, and the people whose pull requests it carries.
- **[DexNom/VIctory](https://github.com/DexNom/VIctory)**: ray tracing fixes, cube gradients, sparse textures.
- **[Belobug/VIctory-Belobug-AMD](https://github.com/Belobug/VIctory-Belobug-AMD)**: the ambient light idea, pipeline workers, and work by romainhedouin.
- **[FQY55kai/ZJOU-VICTORY](https://github.com/FQY55kai/ZJOU-VICTORY)**.
- **[myokex/victory-amd](https://github.com/myokex/victory-amd)**: the guard over every view of a page (with Spexivus, joroyt and tightfall), and Joshua Odom's reads into title memory.
- **Geckomacabre** and **cxy0072019-sketch**: the texture read-back.
- **[XCL](https://github.com/ivall/xcl)** (GPL-2.0-only) was read for how the same title behaves under another layer; no code of it is here.
- This fork's changes were made with [Claude Code](https://claude.com/claude-code).

## License

GPL-3.0-or-later, as VIctory. See [LICENSE](LICENSE); the one file that is not covered is named in [docs/asset-policy.md](docs/asset-policy.md).