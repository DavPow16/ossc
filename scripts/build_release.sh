#!/bin/sh
# Build an SD card firmware image without Quartus, reusing the bitstream of the
# upstream release. Needs docker, gcc, curl and git (with upstream tags).
# Result: output_files/release/ossc_<version>-av1aud.bin
set -eu
cd "$(dirname "$0")/.."

SUFFIX=av1aud
FW_H=software/sys_controller/inc/firmware.h
VERSION=$(awk '$2=="FW_VER_MAJOR"{a=$3} $2=="FW_VER_MINOR"{b=$3} END{printf "%d.%02d", a, b}' "$FW_H")
# Checksum of the official ossc_1.22-aud.bin; update together with the FW version
OFFICIAL_SHA256=69bf03c86ba873c90a5ebcdbef104bd7707253351f03d42ffd925463fb9d5d76

if ! git diff --quiet "v$VERSION" -- rtl ip sys.qsys ossc.qsf ossc.sdc; then
    echo "Gateware differs from v$VERSION (or the tag is missing): build the bitstream with Quartus" >&2
    exit 1
fi

docker build -t ossc-sw-build-sid - <<'DOCKERFILE'
FROM debian:sid-slim
RUN apt-get update && apt-get install -y --no-install-recommends make gcc libc6-dev libc-bin gcc-riscv64-unknown-elf binutils-riscv64-unknown-elf picolibc-riscv64-unknown-elf
DOCKERFILE

docker run --rm -u "$(id -u):$(id -g)" -v "$PWD:/w" -w /w/software/sys_controller ossc-sw-build-sid sh -ec '
    case $(riscv64-unknown-elf-gcc -dumpversion) in
        15*) ;;
        *) echo "Expected GCC 15, review before releasing" >&2; exit 1 ;;
    esac
    touch ../sys_controller_bsp/bsp_timestamp
    make clean
    make'

OUT=output_files/release
rm -rf "$OUT"
mkdir -p "$OUT"
gcc tools/create_fw_img.c -o "$OUT/create_fw_img"
cd "$OUT"
curl -fsSL -o official.bin "https://github.com/marqs85/ossc/releases/download/v$VERSION/ossc_$VERSION-aud.bin"
echo "$OFFICIAL_SHA256  official.bin" | sha256sum -c -
tail -c +513 official.bin | head -c 327680 > bitstream_padded.rbf
./create_fw_img bitstream_padded.rbf ../../software/sys_controller/mem_init/flash.bin 0x50000 "$VERSION" "$SUFFIX"
rm create_fw_img official.bin bitstream_padded.rbf
