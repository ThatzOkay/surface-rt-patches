# Microsoft Surface RT (Tegra 3): kernel, Mesa and userspace patches

Patches, a reference devicetree and one extraction script for running Linux
(postmarketOS) on a Microsoft Surface RT (Tegra 3 / T30), booted from a microSD card over APX
(Fusée Gelée) so the Windows RT install on the eMMC is never touched. The longer notes, test tools
and measurement data live in a private working repo; this one holds only what is useful to apply.

Kernel target: [libre-tegra/linux](https://codeberg.org/libre-tegra/linux) `v7.0.1-stable`
(commit `bfffc6d6656e87f3de3aa4c09d852849081ef088`), the tree postmarketOS ships as
`linux-postmarketos-grate`. Userspace: Grate Mesa 26.2.6.

## Status

Measured on one device, 2026-10-29 to 2026-11-05.

| Area | State |
|---|---|
| Display, backlight, touchscreen, USB Ethernet | work |
| Shutdown / reboot | works with patch 0032 (verified on the UEFI and APX/U-Boot boot paths) |
| Suspend (deep, LP1) | works on the APX/U-Boot boot path with patches 0034-0036: about 33 mA in suspend (LP2: about 63 mA), resume in about 0.3 s; wakes on the RTC alarm, the power button and the Windows button. Under UEFI only `s2idle` is offered |
| CPU hotplug, CPU idle (C7, CC6) | work on the APX/U-Boot boot path with patch 0034 (no `cpuidle.off=1` needed). The EFI devicetree disables cpuidle |
| Cover keyboard | works with patch 0002 |
| Audio (speakers) | works with patch 0001 |
| Wi-Fi (Marvell 88W8797) | works with NetworkManager after patch 0025 |
| Bluetooth | works alongside Wi-Fi (patches 0026–0028 and the combo firmware below); pairing and use of Bluetooth headphones confirmed |
| 3D (Grate Mesa, GLES 2.0) | works: Weston, Phosh and the Catacomb panel (Epitaph) run accelerated (Mesa patches 0001–0037). Blending covers any source/destination factor pair of ZERO, ONE and the (inverse) source/destination colour and alpha, the equations ADD, SUBTRACT and REVERSE_SUBTRACT, separate RGB and alpha state and the colour mask; `GL_EXT_blend_func_extended` (dual-source) is drawn in two passes, which is what makes Epitaph's text and icons render. Limits: GLES 2.0 only (GTK4 and Firefox's WebRender need ES 3.0, so Firefox composites in software; WebGL 1 uses the GPU); maximum texture size 2048 (Epitaph's 4096 glyph atlas needs a one-line patch, not in this repo); register rows are declared like NVIDIA's compiler does (patch 0034): programs with many live values run at full speed (an ALU-heavy shader 3.4 → 29 Mpixel/s, a plain texture draw 90 → 140); constant-colour blend factors, SRC_ALPHA_SATURATE, MIN/MAX and logic ops are not supported; Phosh is still somewhat slow |
| Front camera | raw Bayer capture works (patches 0003–0022); the rear camera has never answered |
| H.264 decode, 2D engine | work for a subset, from userspace |
| Microphone (on-board digital) | works with `arecord` (patches 0023, 0024 and 0030). The clock is on the codec's GPIO2 and Tegra GPIO S3 powers the microphones. Without an ALSA UCM2 profile PipeWire shows it as "unplugged"; with the profile in [`tools/audio/ucm2/`](tools/audio/ucm2/README.md) it is listed as "Built-in Microphone" and `parecord` records live samples |
| HDMI output | works at 1920x1080@60 once GPIO PDD4 is driven high (confirmed at runtime with a userspace register write, with hotplug); patch 0029 does this from the devicetree and has not been booted yet |
| Light, motion and temperature sensors | enumerate over I2C/IIO; cover response untested |

## Building Grate Mesa natively on Alpine / postmarketOS (armv7)

Heads-up for GCC builds on armv7, for example with `pmbootstrap`: Mesa's meson picks `-mtls-dialect=gnu2`, and
the result can be unusable (a `pmbootstrap` build of this branch crashed in `glCreateShader`, and Weston segfaulted
after "failed to detect GLES version"). Alpine attributes this to a binutils bug with TLS descriptors on armv7 and builds its own Mesa package for
armhf/armv7 with the plain dialect instead. Do the same before building:

    export CFLAGS="$CFLAGS -mtls-dialect=gnu"
    export CXXFLAGS="$CXXFLAGS -mtls-dialect=gnu"

Upstream: [aports#14140](https://gitlab.alpinelinux.org/alpine/aports/-/issues/14140), Alpine's fix
[aports!85304](https://gitlab.alpinelinux.org/alpine/aports/-/merge_requests/85304) and
[mesa#13236](https://gitlab.freedesktop.org/mesa/mesa/-/issues/13236). Found by
[jberclaz](https://github.com/ThatzOkay/surface-rt-patches/issues/17#issuecomment-7028279301).
A clang/lld cross build needs nothing: clang rejects `-mtls-dialect` for ARMv7, and the library built that way has no TLS-descriptor relocations.

## `patches/` (kernel)

Apply in numeric order with `patch -p1` to the kernel tree above.

| Patch | What |
|---|---|
| `0001-ASoC-wm8962-restore-SYSCLK_ENA-after-bclk-setup.patch` | Silent audio: a cold stream start clears the codec's `SYSCLK_ENA` bit and nothing set it again. |
| `0002-ARM-dts-tegra30-surface-rt-keep-vdd_cover-always-on.patch` | Cover keyboard: its supply rail was switched off before the cover could be detected. |
| `0023-ASoC-tegra_wm8962-do-not-dereference-a-missing-runtime-.patch` | Oops when unbinding the codec: the card's remove hook dereferenced a PCM runtime that is already gone. |
| `0024-ARM-dts-tegra30-surface-rt-configure-the-WM8962-GPIOs-.patch` | Digital microphone: codec GPIO configuration and the `Digital Mic` route. Its GPIO guess was wrong; 0030 corrects it. |
| `0025-ARM-dts-tegra30-surface-rt-enable-WiFi-via-GPIO-D4.patch` | Wi-Fi power: PD4 as an output without tristate plus a fixed regulator as SDMMC3's `vmmc-supply`. |
| `0026-ARM-dts-tegra30-surface-rt-configure-Bluetooth-UARTC-pins.patch` | Bluetooth: UARTC TX/RX/RTS/CTS pinmux. |
| `0027-wifi-mwifiex-sdio-add-opt-in-legacy-scan.patch` | `mwifiex_sdio.force_legacy_scan=1`: needed for scanning with the combo firmware below. |
| `0028-ARM-dts-tegra30-surface-rt-hold-Bluetooth-PD1-active.patch` | Bluetooth: PD1 as a kernel-owned output-low GPIO hog. |
| `0029-ARM-dts-tegra30-surface-rt-enable-HDMI-via-GPIO-DD4.patch` | HDMI: PDD4 as a fixed regulator, the connector's `hdmi-pwr-supply`. Windows RT holds it high; with it low HPD stays low and DDC reads return zeros. Not yet booted. |
| `0030-ARM-dts-tegra30-surface-rt-clock-the-digital-microphone-from-GPIO2.patch` | Microphone: DMICCLK on the codec's GPIO2 and Tegra GPIO S3 held high as the microphones' power, matching the values the Windows driver leaves while recording. Verified: the microphone records live samples. |
| `0031-drm-tegra-gr3d-accept-relocations-on-the-PSEQ-command-odd-slots.patch` | 3D engine: the sequencer's DMA commands (used by NVIDIA's driver for fragment programs with more than one epoch, i.e. more than 32 uniform scalars) carry a buffer address in an odd `PSEQ_COMMAND` slot (`0x521 + 2n`). The Grate command stream patcher (`drivers/gpu/drm/grate`) only resolves relocations on registers in `gr3d_addr_regs[]`, so the address reached the sequencer unpatched. Adds the 16 odd slots; every word written there is then a relocation, so userspace must clear the command slots through the even slots only (Mesa patch 0046). Verified on the tablet: the constant and program DMAs and NVIDIA's two-epoch program give the expected pixels. |
| `0038-drm-grate-make-v1-job-completion-count-atomic.patch` | Each v1 job queues its own free work, so two workers could increment a context's `completed_jobs` at once and lose a count, stalling later waits. The counter is now atomic. Adapted from Moudoux/surface-rt-arch `212105a`; compiled, hardware stress test pending. | |
| `0039-mmc-sdhci-tegra30-clock-card-during-uhs-check.patch` | Forces the Tegra30 card clock during the UHS DAT0 check after the 1.8 V switch (the reset clears the clock override). Tegra30 only. Adapted from Moudoux/surface-rt-arch `212105a`; compiled, cold-boot UHS, eMMC and SDIO regressions untested. | |
| `0032-regulator-tps65910-keep-external-control-of-always-on-rails-at-shutdown.patch` | Shutdown/reboot hang (black screen, needs a long press): `tps65910_shutdown()` released the EN1 control of the always-on CPU rail `vddctrl`, whose sleep voltage is 0 V, so the CPU lost power before the PMIC got DEV_OFF/restart. Keeps external control on always-on rails. Traced with netconsole + `initcall_debug`. Verified on the UEFI boot path (7.3.1): poweroff and reboot complete. |
| `0033-drm-grate-arm-connector-hotplug-detection-once-the-connectors-exist.patch` | HDMI hotplug: `drm_kms_helper_poll_init()` runs before the connectors exist, so the HPD callback of the `display-connector` bridge was never set and the connector status did not follow the cable (it only updated after `echo detect > .../status`). Re-arms polling just before `drm_dev_register()`. Verified on the UEFI boot path: the status follows plug and unplug. |
| `0034-ARM-tegra-add-CFI-type-hashes-to-indirectly-called-sleep-functions.patch` | CPU hotplug, cpuidle and suspend hang (U-Boot path, clang build with `CONFIG_CFI`): `tegra{20,30}_hotplug_shutdown()` and `tegra{20,30}_sleep_core_finish()` are assembly functions called through C function pointers but declared with `ENTRY()`, so they have no kCFI type hash and every indirect call traps (`udf #0x83e1`), which looks like a silent hang with the console suspended or on a dying CPU. Declares them with `SYM_TYPED_FUNC_START()`. Found with a die notifier that saved the faulting PC in a PMC scratch register. Verified: 5 rounds of cpu1-3 offline/online, cpuidle CC6, repeated LP1 suspend/resume. |
| `0035-soc-tegra-pmc-count-the-LP1-CPU-power-good-time-in-CLK_M-cycles.patch` | LP1 never woke up (U-Boot path): the CPU rail (TPS65911 VDDCTRL, EN1 <- CPU_PWR_REQ, 0 V sleep voltage) really goes off in LP1, and on wake-up the interrupt bursts SCLK, and with it the PMC clock, to CLK_M (12 MHz). The kernel converted `nvidia,cpu-pwr-good-time` with 32 kHz, so 2000 us became 66 ticks, a few microseconds: CPU0 was released before the rail was back and never ran (the wake interrupt was pending, the reset handler never reached). Counts the power-good time in CLK_M cycles (24000 ticks). Verified: LP1 resume with the stock devicetree timing. |
| `0036-ARM-dts-tegra30-surface-rt-use-LP1-for-system-suspend.patch` | Switches the non-EFI devicetree from LP2 (`nvidia,suspend-mode = <2>`) to LP1 (`<1>`): SDRAM self-refresh, CPU rail off, clocks at 32 kHz. About 33 mA in suspend instead of about 63 mA. Needs 0034 and 0035. The full devicetree in this repo has the same change. |

Sub-series:

- [`patches/camera/`](patches/camera/README.md): `0003`–`0022`, the OV9726 sensor driver and Tegra30 CSI/VI support ported to the grate host1x stack.
- [`patches/upstream-csi-v7/`](patches/upstream-csi-v7/README.md): unmodified copy of the upstream series the camera patches are ported from (Svyatoslav Ryhel, v7, linux-media 2026-03-03). All credit for that work is the original author's.
- [`patches/mesa/`](patches/mesa/README.md): `0001`–`0084` (`0052` is not in this repo) against `libre-tegra-mesa` (`0001`–`0019` were written on branch `grate-26.2.3`; `0001`–`0037` are also commits on `grate-26.2.6` of [ThatzOkay/libre-tegra-mesa](https://github.com/ThatzOkay/libre-tegra-mesa); `0045`–`0049` are the commits of the branches `grate-derivatives`, `grate-pseq-clear`, `grate-epoch-driver` and `grate-epoch-compiler` there; `0050` and `0051` are `grate-fragment-max` and `grate-vertex-sqrt-seq`; `0053` and `0054` are `grate-fragment-copies` and `grate-blend-epochs`; `0073`–`0075` are `grate-layout-discard`; `0076` is `grate-tex-in-place`; `0081` is `grate-flush-region`, `0082` is `grate-vertex-0082`, `0083` is `grate-frag-loop-0083`, `0084` is `grate-vertex-peephole-0084`).
- [`patches/gnome-session/`](patches/gnome-session/): two patches for the Phosh session (select GLES before the GTK probe; guard the X11 helper and empty EGL config results).
- [`efi/`](efi/README.md): native EFI boot instead of APX, 33 patches and the EFI devicetree. The CPU idle states CC6 and C7 in that series are experimental.

## Bluetooth/Wi-Fi combo firmware (not included)

Bluetooth needs the SDIO+UART combo firmware `14.62.17.p215` installed as
`/lib/firmware/mrvl/sd8797_uapsta.bin` (or `/usr/lib/firmware/updates/mrvl/`), together with patch
0027 (`mwifiex_sdio.force_legacy_scan=1`), PD1 held LOW (patch 0028) and an H4 attach at 3 Mbaud with
RTS/CTS. Booting the stock `p59` firmware instead (user test, 2026-11-03) left UART Bluetooth non-functional while Wi-Fi worked, so p215 is required for Bluetooth.

The image is Marvell/Microsoft firmware taken from the Surface RT Windows driver, and extracting it
does not give a redistribution licence, so it is **not in this repository**. Instead,
[`tools/bluetooth/extract-windows-uart-firmware.py`](tools/bluetooth/extract-windows-uart-firmware.py)
cuts it out of the driver you already have:

    python3 tools/bluetooth/extract-windows-uart-firmware.py mwls97w8arm.sys sd8797_uapsta.bin

- Input: `mwls97w8arm.sys` from the Windows RT 8.1 IR5 driver package
  (`Devices/Nvidia/SurfaceRT/Install/mwls97w8arm.inf_arm_*`), SHA256
  `ac47a0927099cffac55d51dbc91da32f848481f04987a8de5027548245a87fde`. Other versions are refused.
- Output: 434264 bytes (RVA `0xb2830`, size `0x6a058`), SHA256
  `97cc4df3d978db1485c3531c13749cc91d12eae7570c38edeabfd2dd9e6d8b74`, identity string
  `$Id: w8797-B0, RF878X, FP62_WIN7, 14.62.17.p215, BT_UART $`. The script verifies all of this and
  refuses to overwrite an existing file; it never installs anything.

## `tegra30-microsoft-surface-rt.dts`

The full Surface RT devicetree (`arch/arm/boot/dts/nvidia/tegra30-microsoft-surface-rt.dts`) with
the devicetree patches applied: 0002, 0024, 0025, 0026, 0028, 0029 and 0030 from this repository. It
compiles with `dtc` (only the usual `tegra30.dtsi` warnings). Use it to see the end result of the
devicetree patches or as a starting point; the patches remain the way to apply the changes.
