"""Prints the size of a PNG picture, or stops with an error unless every part of it is there and can be read.
Accepts only the kind of PNG that grim makes, up to the size of an 8K screen. usage: picture.py FILE"""
import struct, sys, zlib


def need(right, what):
    if not right:
        sys.exit(f"This is not a complete PNG picture: {what}")


with open(sys.argv[1], "rb") as file:
    data = file.read()
need(data[:8] == b"\x89PNG\r\n\x1a\n", "it starts wrongly")
at, kinds, pixels = 8, [], b""
while at < len(data):
    need(len(data) - at >= 12, "the end is missing")
    size, kind = struct.unpack(">I4s", data[at:at + 8])
    end = at + 12 + size
    need(end <= len(data), "the end is missing")
    need(zlib.crc32(data[at + 4:end - 4]) == int.from_bytes(data[end - 4:end], "big"), "a part is damaged")
    need(kind != b"IEND" or size == 0, "the end holds something")
    kinds.append(kind)
    if kind == b"IHDR":
        header = data[at + 8:end - 4]
    if kind == b"IDAT":
        pixels += data[at + 8:end - 4]
    at = end
need(kinds == [b"IHDR"] + [b"IDAT"] * (len(kinds) - 2) + [b"IEND"], f"unexpected parts {set(kinds)}")
need(len(header) == 13, "the header is wrong")
width, height, *form = struct.unpack(">IIBBBBB", header)
need(form in ([8, 2, 0, 0, 0], [8, 6, 0, 0, 0]) and 0 < width <= 8192 and 0 < height <= 8192, "unexpected size or format")
row = 1 + width * (3 if form[1] == 2 else 4)  # every row starts with the number of its filter, 0 to 4
unpacked = zlib.decompressobj()
try:
    rows = unpacked.decompress(pixels, row * height + 1)
except zlib.error:
    need(False, "the pixels are damaged")
need(unpacked.eof and not unpacked.unused_data and len(rows) == row * height and max(rows[::row]) <= 4, "the pixels are damaged")
print(width, height)
