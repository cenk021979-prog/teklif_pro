import os, zlib, struct

def slice_bands(filename="backend/tools/nav_01_landing.png"):
    with open(filename, "rb") as f:
        data = f.read()
    pos = 8
    width = height = None
    idat = bytearray()
    while pos < len(data):
        chunk_len = struct.unpack(">I", data[pos:pos+4])[0]
        chunk_type = data[pos+4:pos+8]
        chunk_data = data[pos+8:pos+8+chunk_len]
        pos += 12 + chunk_len
        if chunk_type == b"IHDR":
            width, height = struct.unpack(">II", chunk_data[:8])
            bit_depth, color_type = chunk_data[8], chunk_data[9]
        elif chunk_type == b"IDAT":
            idat.extend(chunk_data)
        elif chunk_type == b"IEND":
            break

    decompressed = zlib.decompress(idat)
    bpp = 4 if color_type == 6 else 3
    stride = width * bpp + 1
    unf = bytearray(height * width * bpp)
    prev = bytearray(width * bpp)
    for y in range(height):
        filt = decompressed[y * stride]
        curr = decompressed[y * stride + 1 : (y + 1) * stride]
        row = bytearray(width * bpp)
        for i in range(width * bpp):
            x = curr[i]
            a = row[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if filt == 0: v = x
            elif filt == 1: v = (x + a) & 0xFF
            elif filt == 2: v = (x + b) & 0xFF
            elif filt == 3: v = (x + ((a + b) >> 1)) & 0xFF
            elif filt == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                v = (x + pr) & 0xFF
            else: v = x
            row[i] = v
        unf[y * width * bpp : (y + 1) * width * bpp] = row
        prev = row

    # Let's check non-white pixels between Y=10 and Y=70 across X=0..1348
    active_by_x = {}
    for x in range(width):
        col = []
        for y in range(10, 70):
            r = unf[y * width * bpp + x * bpp]
            g = unf[y * width * bpp + x * bpp + 1]
            b = unf[y * width * bpp + x * bpp + 2]
            if r < 240 or g < 240 or b < 240:
                col.append((y, r, g, b))
        if col:
            active_by_x[x] = col

    xs = sorted(active_by_x.keys())
    print(f"Active columns in Y=10..70: count={len(xs)}, min={xs[0]}, max={xs[-1]}")
    # Group into contiguous spans
    spans = []
    curr_start = xs[0]
    prev_x = xs[0]
    for x in xs[1:]:
        if x - prev_x > 15:
            spans.append((curr_start, prev_x))
            curr_start = x
        prev_x = x
    spans.append((curr_start, prev_x))

    for i, (s, e) in enumerate(spans):
        # determine dominant color in span
        colors = []
        for x in range(s, e + 1):
            if x in active_by_x:
                for y, r, g, b in active_by_x[x]:
                    colors.append((r, g, b))
        avg_r = sum(c[0] for c in colors) // len(colors)
        avg_g = sum(c[1] for c in colors) // len(colors)
        avg_b = sum(c[2] for c in colors) // len(colors)
        print(f"Span {i+1}: X={s:4d}..{e:4d} (width {e-s+1:3d}px) | {len(colors):5d} pixels | avg RGB=({avg_r:3d}, {avg_g:3d}, {avg_b:3d})")

if __name__ == "__main__":
    slice_bands()
