#!/usr/bin/env python3
"""Inject an LC_LOAD_DYLIB command into a 64-bit little-endian arm64 Mach-O binary."""
import struct
import sys

MH_MAGIC_64 = 0xFEEDFACF
LC_LOAD_DYLIB = 0xC
LC_LOAD_WEAK_DYLIB = 0x80000018
LC_SEGMENT_64 = 0x19


def inject_load_dylib(binary_path: str, dylib_path: str, weak: bool = False) -> None:
    with open(binary_path, "r+b") as f:
        data = f.read(4096)
        magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved = struct.unpack_from(
            "<IIIIIIII", data, 0
        )
        if magic != MH_MAGIC_64:
            raise RuntimeError(f"Unsupported Mach-O magic: {hex(magic)} (expected 64-bit Mach-O)")

        # Read full header + load commands
        f.seek(0)
        hdr_and_cmds = bytearray(f.read(32 + sizeofcmds))

        # Check existing dylibs and find minimum section offset in __TEXT
        off = 32
        min_sec_off = None
        for _ in range(ncmds):
            cmd, cmdsize = struct.unpack_from("<II", hdr_and_cmds, off)
            if cmd in (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB):
                name_off = struct.unpack_from("<I", hdr_and_cmds, off + 8)[0]
                raw_name = hdr_and_cmds[off + name_off : off + cmdsize].split(b"\x00", 1)[0]
                existing = raw_name.decode("utf-8", errors="replace")
                if existing == dylib_path:
                    print(f"[inject_dylib] Already contains {dylib_path}, skipping.")
                    return
            elif cmd == LC_SEGMENT_64:
                nsects = struct.unpack_from("<I", hdr_and_cmds, off + 64)[0]
                sec_off = off + 72
                for _ in range(nsects):
                    s_file_off = struct.unpack_from("<I", hdr_and_cmds, sec_off + 48)[0]
                    if s_file_off > 0 and (min_sec_off is None or s_file_off < min_sec_off):
                        min_sec_off = s_file_off
                    sec_off += 80
            off += cmdsize

        # Build new LC_LOAD_DYLIB command (8-byte aligned)
        name_bytes = dylib_path.encode("utf-8") + b"\x00"
        cmd_code = LC_LOAD_WEAK_DYLIB if weak else LC_LOAD_DYLIB
        raw_size = 24 + len(name_bytes)
        cmdsize = (raw_size + 7) & ~7
        pad_len = cmdsize - raw_size
        new_cmd = (
            struct.pack("<IIIIII", cmd_code, cmdsize, 24, 2, 0x00010000, 0x00010000)
            + name_bytes
            + (b"\x00" * pad_len)
        )

        insert_pos = 32 + sizeofcmds
        if min_sec_off is not None and insert_pos + cmdsize > min_sec_off:
            raise RuntimeError(
                f"Not enough header padding: need {cmdsize} bytes at {insert_pos}, first section at {min_sec_off}"
            )

        # Verify padding bytes are zero
        f.seek(insert_pos)
        existing_pad = f.read(cmdsize)
        if any(b != 0 for b in existing_pad):
            raise RuntimeError(f"Header padding at {insert_pos} is not zeroed; aborting to avoid corruption.")

        # Write new load command and updated header
        f.seek(insert_pos)
        f.write(new_cmd)
        f.seek(16)
        f.write(struct.pack("<II", ncmds + 1, sizeofcmds + cmdsize))
        f.flush()
        print(
            f"[inject_dylib] Injected {dylib_path} ({cmdsize} bytes) into {binary_path} "
            f"(ncmds: {ncmds} -> {ncmds + 1}, sizeofcmds: {sizeofcmds} -> {sizeofcmds + cmdsize})"
        )


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print(f"Usage: {sys.argv[0]} <macho_binary> <dylib_install_name> [--weak]")
        sys.exit(1)
    inject_load_dylib(sys.argv[1], sys.argv[2], weak="--weak" in sys.argv[3:])
