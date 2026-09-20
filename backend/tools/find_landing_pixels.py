import sys, os, time, zlib, struct

def analyze(filename="backend/tools/nav_01_landing.png"):
    if not os.path.exists(filename):
        print(f"File not found: {filename}")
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

    print(f"=== {filename} ({width}x{height}) ===")
    
    # Check navbar Y=20..60
    nav_pixels = []
    for y in range(20, 60):
        for x in range(width):
            r = unf[y * width * bpp + x * bpp]
            g = unf[y * width * bpp + x * bpp + 1]
            b = unf[y * width * bpp + x * bpp + 2]
            if r < 240 or g < 240 or b < 240:
                nav_pixels.append((x, y, (r, g, b)))
    
    # Find all contiguous horizontal bands of non-white pixels in navbar
    active_cols = set(p[0] for p in nav_pixels)
    bands = []
    if active_cols:
        sorted_cols = sorted(active_cols)
        b_start = sorted_cols[0]
        prev_c = sorted_cols[0]
        for c in sorted_cols[1:]:
            if c - prev_c > 12:
                bands.append((b_start, prev_c))
                b_start = c
            prev_c = c
        bands.append((b_start, prev_c))
    print("Navbar horizontal content bands:")
    for i, (s, e) in enumerate(bands):
        print(f"  Band {i+1}: X={s}..{e} (width {e-s+1}px)")
    
    print(f"Total non-white pixels in navbar (Y 20..60): {len(nav_pixels)}")
    if nav_pixels:
        xs = [p[0] for p in nav_pixels]
        print(f"Min X: {min(xs)}, Max X: {max(xs)}")
        
    # Inspect top 100 rows for X >= 800
    top_right = []
    for y in range(100):
        for x in range(800, width):
            r = unf[y * width * bpp + x * bpp]
            g = unf[y * width * bpp + x * bpp + 1]
            b = unf[y * width * bpp + x * bpp + 2]
            if r < 240 or g < 240 or b < 240:
                top_right.append((x, y, (r, g, b)))
    print(f"Total non-white pixels in top 100 rows with X >= 800: {len(top_right)}")
    right_wide = [p for p in top_right if p[0] >= 900]
    print(f"Total non-white pixels with X >= 900: {len(right_wide)}")
    if right_wide:
        print(f"  X range: {min(p[0] for p in right_wide)}..{max(p[0] for p in right_wide)}")
        print(f"  Y range: {min(p[1] for p in right_wide)}..{max(p[1] for p in right_wide)}")
        print(f"  Sample pixels: {right_wide[:5]}")
    else:
        print("  Row 40 pixels from 800 to 850:")
        samples = [(x, [unf[40*width*bpp + x*bpp + c] for c in range(3)]) for x in range(800, 850, 10)]
        print(" ", samples)

def check_hashes():
    import urllib.request, hashlib
    disk_path = "build/web/main.dart.js"
    if not os.path.exists(disk_path):
        print(f"Disk file not found: {disk_path}")
        return
    with open(disk_path, "rb") as f:
        disk_bytes = f.read()
    disk_hash = hashlib.sha256(disk_bytes).hexdigest()
    try:
        url = "http://127.0.0.1:5055/main.dart.js"
        req = urllib.request.urlopen(url, timeout=3)
        served_bytes = req.read()
        served_hash = hashlib.sha256(served_bytes).hexdigest()
        print(f"Disk size: {len(disk_bytes)} bytes | Hash: {disk_hash}")
        print(f"Served size: {len(served_bytes)} bytes | Hash: {served_hash}")
        print(f"Hashes match: {disk_hash == served_hash}")
    except Exception as e:
        print(f"Failed to fetch served main.dart.js: {e}")

if __name__ == "__main__":
    check_hashes()
    target = sys.argv[1] if len(sys.argv) > 1 else "backend/tools/nav_01_landing.png"
    analyze(target)
