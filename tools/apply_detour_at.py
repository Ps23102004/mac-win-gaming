#!/usr/bin/env python3
"""Apply a prebuilt ntdll detour payload at an explicit x86_64 hook site.
usage: apply_detour_at.py <src ntdll.dll> <dst> <payload.bin> <hook_rva> <stolen_hex> <payload_rva>"""
import struct, sys

src, dst, payload_path, hook_rva, stolen_hex, payload_rva = sys.argv[1:7]
hook_rva, payload_rva = int(hook_rva, 16), int(payload_rva, 16)
stolen = bytes.fromhex(stolen_hex)
d = bytearray(open(src, 'rb').read())
payload = open(payload_path, 'rb').read()

pe = struct.unpack_from('<I', d, 0x3c)[0]
nsec = struct.unpack_from('<H', d, pe + 6)[0]
sec = pe + 24 + struct.unpack_from('<H', d, pe + 20)[0]

def off(rva):
    for i in range(nsec):
        s = sec + i * 40
        vsize, va, rsize, rptr = struct.unpack_from('<IIII', d, s + 8)
        if va <= rva < va + max(vsize, rsize):
            return rptr + rva - va
    raise SystemExit(f'rva {rva:#x} not in any section')

h, c = off(hook_rva), off(payload_rva)
if d[h:h + len(stolen)] != stolen:
    raise SystemExit(f'hook site holds {d[h:h+len(stolen)].hex()}, expected {stolen.hex()}')
if any(d[c:c + len(payload)]):
    raise SystemExit('code cave is not zero-filled')
if len(stolen) < 5:
    raise SystemExit('need at least 5 stolen bytes for a rel32 jump')
d[c:c + len(payload)] = payload
rel = payload_rva - (hook_rva + 5)
d[h:h + len(stolen)] = b'\xE9' + rel.to_bytes(4, 'little', signed=True) + b'\xCC' * (len(stolen) - 5)
open(dst, 'wb').write(d)
print(f'patched {dst}: jmp at {hook_rva:#x} -> {payload_rva:#x} (rel {rel:#x}), payload {len(payload)} bytes')
