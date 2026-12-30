# Surface RT: native EFI boot patches

Patches and the devicetree for booting a mainline-style ARM EFI kernel on the Microsoft Surface RT
(Tegra 3 / T30) instead of over APX. The kernel starts from the ARM EFI Shell (booted from USB on
2026-11-12), not from U-Boot, so the EFI memory map, the Windows secure monitor (Trusted
Foundations) and the firmware's CPU-idle protocol matter here.

> **CC6 and C7 are experimental.** The CPU idle states in `0006`-`0035` (C7: a single core
> power-gated, CC6: the whole CPU cluster) are off by default and have to be switched on with the
> `surface-rt-idle` module parameters. They have frozen the machine: with C7 on, a run froze after
> 8-52 minutes; later runs with screen tracing and the console on VT2 lasted 4 to 8.6 hours without a
> freeze, and it is **not known** whether that configuration prevents the freeze or only hides it.
> CC6 has been entered in the earlier cluster trials (build #62 and srt66/67) but not in the C7 runs of
> `0034`/`0035`. Leave idle off unless you are debugging it. Everything else in this folder
> (`0001`, `0002`, `0005`) does not depend on idle; `0030` is a devicetree change made for the idle work and applies on top of `0006`.

Nothing here is a complete, supported boot setup: a working ARM EFI loader chain and a root
filesystem are still needed, and the Windows boot files and firmware are not touched.

## Applying

Kernel target: [libre-tegra/linux](https://codeberg.org/libre-tegra/linux) `v7.0.1-stable`
(`bfffc6d6656e87f3de3aa4c09d852849081ef088`). Apply the kernel patches in `../patches/` first, then
the ones in `patches/` here in numeric order (there is no `0003` or `0004` file, see the table), with `patch -p1`. The numbering is local to this EFI
series. `0034` and `0035` apply on top of `0033` (the whole series was applied in order with `patch --fuzz=0`). Two more fixes that the EFI boot needs but that are not EFI-specific, the grate job-count fix and the sdhci UHS fix, are in the root series as `../patches/0038` and `0039`.

`tegra30-microsoft-surface-rt-efi.dts` is the resulting EFI devicetree (after `0001`, `0006` and
`0030`), kept here for reading; it `#include`s `tegra30-microsoft-surface-rt.dts` from the repo root,
so the patches, not this copy, are what to apply.

## Patches

| Patch | What | State |
|---|---|---|
| `0001` | EFI devicetree: drop the obsolete DT memory cap (the EFI map decides), add PL310 prefetch properties and the GPIO-function / WLAN-wake adjustments from the Arch Surface RT project. No guessed reservations or SMCs. | in the tested builds |
| `0002` | Trusted Foundations: zero-initialize the platform data so other boards cannot pick the Surface firmware operations at random. | in the tested builds |
| `0003`, `0004` | Not repeated here: they are the root series' `../patches/0033` (DRM connector hotplug detection, HDMI status did not follow the cable) and `../patches/0032` (tps65910 keeps the external control of always-on rails at shutdown; credit: jberclaz). The numbers are kept so the rest of the series keeps its numbering. | in the root series |
| `0005` | Debugging only: boot parameters that keep display, backlight and panel on at shutdown. | debug |
| `0006`-`0029`, `0031`, `0032` | `surface-rt-idle`: CPU idle on the stock EFI firmware (C7 on cpu1-3, CC6 for the whole cluster), the parking-mailbox resume, the DT change that restores the board's LP2 timings (`nvidia,suspend-mode`), the ACTLR.FLZ restore through the secure SMC, L2 shutdown handed to the firmware's idle service, and a long trail of screen checkpoints and opt-in diagnostics (`screen_trace`, `stage_barrier`, `stage_compact`, `l2_pre_disable`, `srt_poke_retry`, ...). | **experimental**, off by default |
| `0030` | Devicetree: disable the unused Cortex-A9 TWD timer, which removes a synchronous DVFS notifier cross-call during cluster idle. | experimental |
| `0033` | cpuidle-tegra: re-raise a call-function IPI that the GIC lost while the cluster was powered off, once the GIC is back after `cpu_pm_exit()`. Counters from `0032` showed that every poke needing a retry found a non-empty call queue. Fixed the slowdown seen with CC6 (49 min, 0 retries, ping fine); compiled and run on the tablet, but not a proven fix for the freezes. | **experimental** |
| `0034` | C7: let IRQ/FIQ wake a power-gated core (as upstream `tegra30_enter_sleep` does). Hypothesis for the C7 freeze, not verified. | **experimental** |
| `0035` | C7 diagnostics: per-core SMC entry/return counts and a CPU0 heartbeat on screen and as root-only module parameters. | **experimental**, diagnostic |

## Installing

See [INSTALL.md](INSTALL.md): make a boot stick, then optionally install to the internal eMMC.

## Example `startup.nsh`

[`examples/startup.nsh`](examples/startup.nsh) is a script for the ARM EFI Shell on the USB stick: it waits for a key (Q gives the shell, any other key boots), saves the EFI memory map and starts the kernel as an EFI application with the EFI devicetree, an optional initramfs and `cpuidle.off=1`. Fill in the root PARTUUID and check that `fs0:` is the stick (`map -r`). Keep `cpuidle.off=1` unless you are testing the experimental CC6/C7 idle. The file uses CRLF line endings, as the EDK2 shell expects.

## What was seen with idle on

Each step below is one tested kernel build; nothing here is a fix that is known to hold.

- **Build #62** (`0001`-`0030`, opt-in poke retry `srt_poke_retry`, no-TWD DTB): booted with automatic
  C7 and full-cluster CC6 without screen tracing. Four concurrent 1,500-round dirty-memory checks plus
  USB/Wi-Fi traffic passed with `ondemand` active and SSH responsive.
- **CC6 slowdown** (srt66, `0032` counters): after 27 minutes ping averaged 276-331 ms with 13-64% loss.
  With CC6 disabled for 22 s it dropped to 0% loss and 72 ms. Every poke that needed a retry found its
  target's call queue already non-empty (about 1900 of 1900, none of about 15000 pokes to an empty
  queue); the reading is that the GIC loses a pending SGI at power-off.
- **srt67** (`0033`, re-raise the lost IPI): the slowdown went away (49 min, 0 retries, ping 0% loss at
  about 60 ms). It did not stop the freezes: srt67 stopped completely (ping, SSH, logger) after 28 and 49
  minutes idle with the screen off, and with C7 on a run froze after 8-52 minutes. A long `s2idle` waking
  from cluster-off is the unproven suspect.
- **srt68** (`0034`, IRQ/FIQ wake for C7): froze once after 52 minutes, then ran 8.6 h, 4.5 h and 4 h+
  without a freeze, with `screen_trace`, deferred mode and the console on VT2. In the 8.6 h run each of
  CPU1-3 entered C7 about 1.5 million times and CC6 was never entered. Whether this configuration prevents
  the freeze or only hides it is not known. `0035` (srt69) adds counters to show which core stops first.

Not yet shown: CC6 and C7 together stable for hours, and the cause of the freezes. The runs above are one
device, 2026-11 to 2026-12.

## Not in this folder

Logs, captures, the reverse-engineering notes on the secure monitor and the image build tooling live
in the private working repository.
