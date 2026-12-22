# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Firmware for the Open Source Scan Converter (OSSC, the Cyclone IV board, not OSSC Pro): upstream `marqs85/ossc`, branch `v1-series`, plus local changes. The target hardware is an OSSC rev 1.8. See `README.md` for the full Quartus, JTAG and SD card procedures.

There are no tests or linters. A change is verified by compiling it and then running it on the board.

## Building the software

The host has no RISC-V toolchain or Quartus. Build in a container with GCC 15; GCC 14 and older fail on `bool` in the IT6613 driver.

```sh
docker build -t ossc-sw-build-sid - <<'EOF'
FROM debian:sid-slim
RUN apt-get update && apt-get install -y --no-install-recommends make gcc libc6-dev libc-bin gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf picolibc-riscv64-unknown-elf
EOF

docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/w" -w /w/software/sys_controller ossc-sw-build-sid \
  sh -c 'touch ../sys_controller_bsp/bsp_timestamp && make clean && make'
```

- Output is `software/sys_controller/mem_init/flash.bin`.
- `make OSDLANG=JP` builds the Japanese menu. Run `make clean` when switching languages. `src/menu_sjis.c` and `src/userdata_sjis.c` are generated from the UTF-8 sources, so edit only the originals.
- `make APP_CFLAGS_DEBUG_LEVEL="-DDEBUG"` enables `printf` over JTAG UART (it is compiled out otherwise).

### Releases

`scripts/build_release.sh` does the build and packaging below in one step (output in `output_files/release/`). `.github/workflows/release.yml` runs it on the fork `DavPow16/ossc` for pushes to `av1-audio-source`, and publishes a GitHub release for tags matching `v*-av1aud*` (notes in `.github/release_notes.md`).

### Packaging an SD card image without Quartus

While `rtl/`, `ip/` and `sys.qsys` are unchanged from a release, its bitstream (the first 0x50000 bytes after the 512-byte header) can be reused:

```sh
gcc tools/create_fw_img.c -o tools/create_fw_img
mkdir -p output_files && cd output_files
gh release download v1.22 -R marqs85/ossc -p ossc_1.22-aud.bin
tail -c +513 ossc_1.22-aud.bin | head -c 327680 > bitstream_padded.rbf
../tools/create_fw_img bitstream_padded.rbf ../software/sys_controller/mem_init/flash.bin 0x50000 1.22 suffix
```

The suffix is at most 7 characters and shows on the update confirmation screen. RTL changes need Quartus (`ossc.qpf`; init the `ip/ibex_qsys` submodule first).

A firmware that fails to boot cannot run the SD updater, so recovery then needs a USB Blaster and Quartus Programmer. `fw_update_commit()` runs from on-chip RAM while flash is erased: nothing it calls may live in flash.

## Architecture

The FPGA holds both the video pipeline (`rtl/`: TVP7002 frontend, line buffers, scan converter, OSD) and a small RISC-V (Ibex) CPU system defined in `sys.qsys`. The CPU runs `software/sys_controller`, which drives the external chips over I2C (TVP7002 video ADC, THS7353 filter, IT6613 HDMI TX, PCM1862 audio ADC) and configures the FPGA logic through memory-mapped registers (`ip/*/inc/*_regs.h`). The board support package in `software/sys_controller_bsp` is committed.

Audio never passes through the FPGA: the PCM1862 input mux selects a jack and feeds the HDMI TX directly, so audio routing is a software matter. `PCM_INPUT4` is AV1 (SCART), `PCM_INPUT3` AV2, `PCM_INPUT2` AV3. Boards older than rev 1.6 have no PCM1862, hence the `pcm1862_active` guard.

### Settings flow (`av_controller.c`)

- The menu (`src/menu.c`) and profile loading write the target config `tc`. The main loop compares it with the applied config `cm.cc` and acts on the differences.
- An input change is handled by the `target_input != cm.avinput` block in `main()`, which picks the video, sync and audio routing. At that point a just-loaded profile is only in `tc`, not `cm.cc`.
- Everything else is applied in `get_status()`, which ends with `cm.cc = tc`.
- Field order in `avconfig_t` (`inc/avconfig.h`) matters: changes before `sl_mode` trigger a full mode change, changes from `sl_mode` up to `sync_vth` a scan converter update, and later fields need their own comparison.

### Adding a persistent setting

1. Add the field to `avconfig_t` (profile) or `settings_t` (global), with its default in `tc_default` / `ts_default`.
2. Apply it as described above.
3. Add the menu item in `src/menu.c`; strings use `LNG(english, japanese)` and the LCD is 16 characters wide.
4. Add a `UDE_ITEM` in `src/userdata.c`. Stored items are matched on ID, version and size, so IDs must be unique and never reused. Local additions start at profile ID 100 to stay clear of upstream.

## Local changes

- **AV1 audio source** (`tc.av1_audio_src`, Audio options menu): AV1 video can take audio from the SCART connector (default) or the AV2 or AV3 jack. It does not apply to AV3 inputs that borrow AV1's RGB pins via "AV3 use alt. RGB".
