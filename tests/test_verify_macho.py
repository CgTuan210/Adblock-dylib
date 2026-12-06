import struct
import sys
import unittest
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from verify_macho import verify


def fixture(cpu=0x0100000C, subtype=0, kind=6, platform=2, minimum=0xF0000,
            sdk=0x1A0000, name=b"@rpath/AdBlock.dylib"):
    tail = name + b"\0"
    tail += b"\0" * (-len(tail) % 8)
    commands = struct.pack("<6I", 0x32, 24, platform, minimum, sdk, 0)
    commands += struct.pack("<6I", 0xD, 24 + len(tail), 24, 0, 0, 0) + tail
    return struct.pack("<8I", 0xFEEDFACF, cpu, subtype, kind, 2, len(commands), 0, 0) + commands


class ContractTests(unittest.TestCase):
    def test_valid(self):
        self.assertIn("contract OK", verify(fixture()))

    def test_wrong_contract(self):
        for kw in ({"cpu": 0x01000007}, {"subtype": 2}, {"kind": 2}, {"platform": 7},
                   {"platform": 1}, {"minimum": 0x100000}, {"sdk": 0xE0000},
                   {"name": b"wrong.dylib"}):
            with self.subTest(kw=kw), self.assertRaises(ValueError):
                verify(fixture(**kw))

    def test_all_truncations(self):
        data = fixture()
        for size in range(len(data)):
            with self.subTest(size=size), self.assertRaises(ValueError):
                verify(data[:size])

    def test_malformed_commands(self):
        for offset, value in ((0, 0xCAFEBABE), (16, 1), (16, 3), (36, 0), (36, 7),
                              (36, 0xFFFFFFF8), (52, 1), (64, 8), (64, 999)):
            data = bytearray(fixture())
            struct.pack_into("<I", data, offset, value)
            with self.subTest(offset=offset, value=value), self.assertRaises(ValueError):
                verify(data)


if __name__ == "__main__":
    unittest.main()
