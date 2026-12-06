#!/usr/bin/env python3
"""Verify the thin iOS arm64 dylib build contract, not full Mach-O validity."""
import struct
import sys
from pathlib import Path

# Apple mach-o/loader.h and mach/machine.h; little-endian arm64 output.
MH_MAGIC_64, CPU_TYPE_ARM64, MH_DYLIB = 0xFEEDFACF, 0x0100000C, 6
LC_BUILD_VERSION, LC_ID_DYLIB, PLATFORM_IOS = 0x32, 0xD, 2
MIN_IOS = 15 << 16
INSTALL_NAME = b"@rpath/AdBlock.dylib"


def verify(data):
    def require(ok, message):
        if not ok:
            raise ValueError(message)

    require(len(data) >= 32, "truncated Mach-O header")
    magic, cpu, subtype, kind, count, size, _, _ = struct.unpack_from("<8I", data)
    require(magic == MH_MAGIC_64, "expected thin little-endian Mach-O 64")
    require(cpu == CPU_TYPE_ARM64 and subtype == 0, "expected generic arm64")
    require(kind == MH_DYLIB, "expected MH_DYLIB")
    end = 32 + size
    require(end <= len(data) and count <= size // 8, "invalid load-command table")
    offset = 32
    versions, names = [], []
    for _ in range(count):
        require(offset + 8 <= end, "truncated load command")
        cmd, length = struct.unpack_from("<2I", data, offset)
        require(length >= 8 and length % 8 == 0 and offset + length <= end,
                "invalid load-command length")
        if cmd == LC_BUILD_VERSION:
            require(length >= 24, "truncated build-version command")
            platform, minimum, sdk, tools = struct.unpack_from("<4I", data, offset + 8)
            require(length == 24 + 8 * tools, "invalid build-version tool table")
            versions.append((platform, minimum, sdk))
        elif cmd == LC_ID_DYLIB:
            require(length >= 24, "truncated dylib ID")
            name_offset, = struct.unpack_from("<I", data, offset + 8)
            require(24 <= name_offset < length, "invalid dylib name offset")
            name, sep, _ = data[offset + name_offset:offset + length].partition(b"\0")
            require(bool(sep), "unterminated dylib name")
            names.append(name)
        offset += length
    require(offset == end, "load-command count/size mismatch")
    require(len(versions) == 1, "expected one LC_BUILD_VERSION")
    platform, minimum, sdk = versions[0]
    require(platform == PLATFORM_IOS, "expected device iOS, not simulator or macOS")
    require(minimum == MIN_IOS and sdk >= minimum, "expected minimum iOS 15.0 and compatible SDK")
    require(names == [INSTALL_NAME], "unexpected dylib install name")
    return "Mach-O contract OK: arm64 / MH_DYLIB / iOS 15.0 / @rpath/AdBlock.dylib"


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("usage: verify_macho.py FILE")
    try:
        print(verify(Path(sys.argv[1]).read_bytes()))
    except (OSError, ValueError) as exc:
        sys.exit(f"Mach-O verification failed: {exc}")
