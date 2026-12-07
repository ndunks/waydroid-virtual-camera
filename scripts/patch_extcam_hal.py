#!/usr/bin/env python3
"""
Extract and patch Waydroid's camera.device@3.4-external-impl.so so the virtual
V4L2 camera reports as a standard internal camera (BACK or FRONT, LIMITED level)
instead of EXTERNAL.
"""

import argparse
import hashlib
import pathlib
import subprocess
import sys

VENDOR_IMG = pathlib.Path("/var/lib/waydroid/images/vendor.img")
VENDOR_SO_PATH = "lib/camera.device@3.4-external-impl.so"

# Verified offsets in vendor.img's x86 (Android 33) camera.device@3.4-external-impl.so
# .text vaddr=0x0002acf0, file_offset=0x029cf0 (delta = -0x1000)
HW_LEVEL_INSN_OFFSET = 0x2BE9B
HW_LEVEL_EXPECTED = bytes.fromhex("c644243f04")  # mov BYTE PTR [esp+0x3f], 0x4 (EXTERNAL)
HW_LEVEL_VAL_OFFSET = 0x2BE9F

LENS_FACING_INSN_OFFSET = 0x2C1BD
LENS_FACING_EXPECTED = bytes.fromhex("c644242d02")  # mov BYTE PTR [esp+0x2d], 0x2 (EXTERNAL)
LENS_FACING_VAL_OFFSET = 0x2C1C1

# ExternalCameraDeviceSession::configureV4l2StreamLocked:
#   437a4: 39 c6                cmp esi, eax
#   437a6: 0f 87 ba 01 00 00    ja  43966
# v4l2loopback reports sizeimage = w*h*4 (3686400 for 1280x720), which exceeds w*h*2 (1843200).
SIZE_CHECK_OFFSET = 0x427A6
SIZE_CHECK_EXPECTED = bytes.fromhex("0f87ba010000")
SIZE_CHECK_NOP = b"\x90" * 6

FACING_MAP = {
    "front": 0x00,  # ANDROID_LENS_FACING_FRONT
    "back": 0x01,   # ANDROID_LENS_FACING_BACK
    "external": 0x02,
}

HW_LEVEL_MAP = {
    "limited": 0x00,   # ANDROID_INFO_SUPPORTED_HARDWARE_LEVEL_LIMITED
    "full": 0x01,      # ANDROID_INFO_SUPPORTED_HARDWARE_LEVEL_FULL
    "legacy": 0x02,    # ANDROID_INFO_SUPPORTED_HARDWARE_LEVEL_LEGACY
    "external": 0x04,  # ANDROID_INFO_SUPPORTED_HARDWARE_LEVEL_EXTERNAL
}


def extract_from_vendor_img(vendor_img: pathlib.Path, out_path: pathlib.Path) -> None:
    out_path.parent.mkdir(parents=True, exist_ok=True)
    cmd = ["/usr/sbin/debugfs", str(vendor_img), "-R", f"dump {VENDOR_SO_PATH} {out_path}"]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0 or not out_path.exists():
        raise RuntimeError(f"debugfs failed: {res.stderr.strip()}")


def patch_so(
    input_so: pathlib.Path,
    output_so: pathlib.Path,
    facing: str,
    hw_level: str,
    bypass_size_check: bool,
) -> None:
    data = bytearray(input_so.read_bytes())

    actual_hw = bytes(data[HW_LEVEL_INSN_OFFSET : HW_LEVEL_INSN_OFFSET + len(HW_LEVEL_EXPECTED)])
    if actual_hw != HW_LEVEL_EXPECTED:
        raise ValueError(
            f"Unexpected bytes at 0x{HW_LEVEL_INSN_OFFSET:x}: "
            f"got {actual_hw.hex()}, expected {HW_LEVEL_EXPECTED.hex()}"
        )

    actual_facing = bytes(
        data[LENS_FACING_INSN_OFFSET : LENS_FACING_INSN_OFFSET + len(LENS_FACING_EXPECTED)]
    )
    if actual_facing != LENS_FACING_EXPECTED:
        raise ValueError(
            f"Unexpected bytes at 0x{LENS_FACING_INSN_OFFSET:x}: "
            f"got {actual_facing.hex()}, expected {LENS_FACING_EXPECTED.hex()}"
        )

    data[HW_LEVEL_VAL_OFFSET] = HW_LEVEL_MAP[hw_level]
    data[LENS_FACING_VAL_OFFSET] = FACING_MAP[facing]

    if bypass_size_check:
        actual_size_chk = bytes(data[SIZE_CHECK_OFFSET : SIZE_CHECK_OFFSET + len(SIZE_CHECK_EXPECTED)])
        if actual_size_chk != SIZE_CHECK_EXPECTED:
            raise ValueError(
                f"Unexpected bytes at 0x{SIZE_CHECK_OFFSET:x}: "
                f"got {actual_size_chk.hex()}, expected {SIZE_CHECK_EXPECTED.hex()}"
            )
        data[SIZE_CHECK_OFFSET : SIZE_CHECK_OFFSET + len(SIZE_CHECK_NOP)] = SIZE_CHECK_NOP

    output_so.parent.mkdir(parents=True, exist_ok=True)
    output_so.write_bytes(data)

    print(f"Input : {input_so} (sha256={hashlib.sha256(input_so.read_bytes()).hexdigest()[:16]}...)")
    print(f"Output: {output_so} (sha256={hashlib.sha256(data).hexdigest()[:16]}...)")
    print(f"Patched ANDROID_INFO_SUPPORTED_HARDWARE_LEVEL -> {hw_level.upper()} (0x{HW_LEVEL_MAP[hw_level]:02x})")
    print(f"Patched ANDROID_LENS_FACING                 -> {facing.upper()} (0x{FACING_MAP[facing]:02x})")
    print(f"Bypassed V4L2 max buffer size check         -> {bypass_size_check}")


def main() -> int:
    parser = argparse.ArgumentParser(description="Patch Waydroid ExternalCameraDevice 3.4 HAL")
    parser.add_argument(
        "--input",
        type=pathlib.Path,
        default=None,
        help="Path to original camera.device@3.4-external-impl.so (default: extract from vendor.img)",
    )
    parser.add_argument(
        "--output",
        type=pathlib.Path,
        default=pathlib.Path("out/camera.device@3.4-external-impl.so"),
        help="Output path for patched .so",
    )
    parser.add_argument(
        "--facing",
        choices=sorted(FACING_MAP.keys()),
        default="back",
        help="Target ANDROID_LENS_FACING value (default: back)",
    )
    parser.add_argument(
        "--hw-level",
        choices=sorted(HW_LEVEL_MAP.keys()),
        default="external",
        help="Target ANDROID_INFO_SUPPORTED_HARDWARE_LEVEL value (default: external)",
    )
    parser.add_argument(
        "--no-bypass-size-check",
        action="store_true",
        help="Do not NOP out the V4L2 max buffer size check in configureV4l2StreamLocked",
    )
    args = parser.parse_args()

    input_so = args.input
    if input_so is None:
        input_so = pathlib.Path("out/camera.device@3.4-external-impl.orig.so")
        extract_from_vendor_img(VENDOR_IMG, input_so)

    patch_so(input_so, args.output, args.facing, args.hw_level, not args.no_bypass_size_check)
    return 0


if __name__ == "__main__":
    sys.exit(main())
