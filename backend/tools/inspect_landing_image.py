import sys, os, zlib, struct

def inspect(filename="backend/tools/nav_01_landing.png"):
    if not os.path.exists(filename):
        print("Not found:", filename)
        return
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

    print(f"Image: {filename} ({width}x{height})")
    for y in range(0, 100, 5):
        row_colors = []
        for x in range(0, width, 20):
            r = unf[y * width * bpp + x * bpp]
            g = unf[y * width * bpp + x * bpp + 1]
            b = unf[y * width * bpp + x * bpp + 2]
            if not (r > 245 and g > 245 and b > 245):
                row_colors.append((x, r, g, b))
        if row_colors:
            print(f"Row y={y}: {len(row_colors)} non-white samples. First x={row_colors[0][0]}, Last x={row_colors[-1][0]}")

if __name__ == "__main__":
    inspect()
