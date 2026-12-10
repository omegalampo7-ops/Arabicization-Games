#!/usr/bin/env python3
"""Compare two screenshots by content, ignoring a moving background.

ffmpeg is not guaranteed on the runner and produced no signature at all in the
last run, which made every comparison return an error code that the caller read
as "the screen changed". This decodes the PNG itself and downsamples to an 8x8
grey grid, so a real screen change moves most of the 64 cells and an animated
background moves only a few.

usage: sig.py before.png after.png   -> prints the number of changed cells (0-64)
Exit status 3 means a file could not be decoded; callers must treat that as a
failure, never as a change.
"""
import struct
import sys
import zlib


def read_png(path):
    with open(path, "rb") as handle:
        data = handle.read()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        raise ValueError("not a png")
    pos = 8
    width = height = None
    bit_depth = color_type = None
    idat = b""
    while pos < len(data):
        length, kind = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            width, height, bit_depth, color_type = struct.unpack(">IIBB", body[:10])
        elif kind == b"IDAT":
            idat += body
        elif kind == b"IEND":
            break
    if width is None or bit_depth != 8:
        raise ValueError("unsupported png")
    channels = {0: 1, 2: 3, 3: 1, 4: 2, 6: 4}[color_type]
    raw = zlib.decompress(idat)
    stride = width * channels
    grid = [[0] * 8 for _ in range(8)]
    counts = [[0] * 8 for _ in range(8)]
    prev = bytearray(stride)
    offset = 0
    for y in range(height):
        filter_type = raw[offset]
        offset += 1
        line = bytearray(raw[offset:offset + stride])
        offset += stride
        if filter_type == 1:
            for i in range(channels, stride):
                line[i] = (line[i] + line[i - channels]) & 0xFF
        elif filter_type == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 0xFF
        elif filter_type == 3:
            for i in range(stride):
                left = line[i - channels] if i >= channels else 0
                line[i] = (line[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif filter_type == 4:
            for i in range(stride):
                a = line[i - channels] if i >= channels else 0
                b = prev[i]
                c = prev[i - channels] if i >= channels else 0
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pred = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pred) & 0xFF
        gy = y * 8 // height
        for x in range(width):
            gx = x * 8 // width
            i = x * channels
            if channels >= 3:
                value = (line[i] + line[i + 1] + line[i + 2]) // 3
            else:
                value = line[i]
            grid[gy][gx] += value
            counts[gy][gx] += 1
        prev = line
    return [[grid[y][x] // counts[y][x] if counts[y][x] else 0 for x in range(8)] for y in range(8)]


def main():
    if len(sys.argv) != 3:
        print("usage: sig.py before.png after.png", file=sys.stderr)
        return 2
    try:
        a = read_png(sys.argv[1])
        b = read_png(sys.argv[2])
    except Exception as error:  # noqa: BLE001
        print(f"cannot compare: {error}", file=sys.stderr)
        return 3
    changed = sum(1 for y in range(8) for x in range(8) if abs(a[y][x] - b[y][x]) > 10)
    print(changed)
    return 0


if __name__ == "__main__":
    sys.exit(main())
