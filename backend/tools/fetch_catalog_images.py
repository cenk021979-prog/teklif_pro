"""Acquire and validate official/distributor product images for Teklif Pro catalog.

Reads `backend/tools/catalog_image_manifest.json`, resolves product pages from
public official vendor sitemaps/catalogs without bypassing any access controls or
CAPTCHAs, validates and resizes images with Pillow (max 360x360), saves them under
`assets/product_images*`, writes `backend/tools/product_images_candidates.json`
for newly resolved `no_reference` items, and writes `catalog_image_backfill_report.md`.
"""

from __future__ import annotations

import hashlib
import html as html_lib
import io
import json
import re
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from typing import Any

from PIL import Image

TOOLS_DIR = Path(__file__).resolve().parent
BACKEND_DIR = TOOLS_DIR.parent
REPO_ROOT = BACKEND_DIR.parent
MANIFEST_PATH = TOOLS_DIR / "catalog_image_manifest.json"
BACKFILL_JSON_PATH = TOOLS_DIR / "product_images_candidates.json"
REPORT_PATH = TOOLS_DIR / "catalog_image_backfill_report.md"

HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36"
    ),
    "Accept-Language": "tr-TR,tr;q=0.9,en-US;q=0.8,en;q=0.7",
}

TURKISH_MAP = str.maketrans("ıİğĞüÜşŞöÖçÇ", "iigguussoocc")
ASSET_PATH_RE = re.compile(
    r"^assets/product_images(?:_v073|_v075)?/[^/]+\.(?:png|jpg|jpeg|webp)$",
    re.IGNORECASE,
)
BAD_URL_SUBSTRINGS = (
    "logo",
    "icon",
    "favicon",
    "banner",
    "sprite",
    "default",
    "placeholder",
    "urunler.jpg",
    "arkaplan",
    "/nav/",
    "/assets/images/nav/",
    "/images/svg",
    "3BZABt4oB5I2kVUO0M0l7n19N1E",  # Makim header logo
    "eNVTI5dSgDdDUUR0NtsCg6xII",   # Makim nav sprite
    "HC1chBck3HMgnzugihr3BJUWKs",  # Makim generic OG share card
)

_LOCK = threading.Lock()


def norm_alnum(text: str) -> str:
    s = (text or "").translate(TURKISH_MAP).lower()
    return re.sub(r"[^a-z0-9]+", "", s)


def norm_tokens(text: str) -> list[str]:
    s = (text or "").translate(TURKISH_MAP).lower()
    return [t for t in re.split(r"[^a-z0-9]+", s) if t]


def safe_url(url: str) -> str:
    url = html_lib.unescape(url).strip()
    parsed = urllib.parse.urlsplit(url)
    path = urllib.parse.quote(urllib.parse.unquote(parsed.path), safe="/:@&+$,;=-._~%()")
    return urllib.parse.urlunsplit((parsed.scheme, parsed.netloc, path, parsed.query, ""))


def fetch_text(url: str, timeout: int = 18) -> tuple[int, str]:
    req = urllib.request.Request(safe_url(url), headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.status, resp.read().decode("utf-8", errors="ignore")


def fetch_bytes(url: str, timeout: int = 20) -> tuple[int, bytes, str]:
    req = urllib.request.Request(safe_url(url), headers=HEADERS)
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        return resp.status, resp.read(), resp.headers.get("Content-Type", "")


def extract_locs(xml_text: str) -> list[str]:
    return [html_lib.unescape(x.strip()) for x in re.findall(r"<loc>(.*?)</loc>", xml_text, re.I)]


def slug_from_url(url: str) -> str:
    path = urllib.parse.unquote(urllib.parse.urlsplit(url).path).rstrip("/")
    if not path:
        return ""
    seg = path.rsplit("/", 1)[-1]
    seg = re.sub(r"\.(?:html?|php|aspx)$", "", seg, flags=re.I)
    return seg


def is_valid_image_candidate(url: str) -> bool:
    low = url.lower()
    if any(b in low for b in BAD_URL_SUBSTRINGS):
        return False
    return bool(re.search(r"\.(?:png|jpe?g|webp)(?:$|\?)", low))


def save_validated_image(raw_bytes: bytes, dest_path: Path) -> tuple[bool, str, tuple[int, int] | None, str]:
    if len(raw_bytes) < 1200:
        return False, "too_small_bytes", None, ""
    head = raw_bytes[:200].lstrip().lower()
    if head.startswith(b"<!doctype") or head.startswith(b"<html") or head.startswith(b"<svg"):
        return False, "html_or_svg_payload", None, ""
    try:
        probe = Image.open(io.BytesIO(raw_bytes))
        probe.verify()
        img = Image.open(io.BytesIO(raw_bytes))
        img.load()
    except Exception as exc:
        return False, f"pillow_invalid:{exc}", None, ""

    w, h = img.size
    if w < 80 or h < 80:
        return False, f"too_small_dim:{w}x{h}", None, ""
    ratio = w / max(h, 1)
    if ratio < 0.2 or ratio > 5.0:
        return False, f"bad_aspect:{ratio:.2f}", None, ""

    if max(w, h) > 360:
        img.thumbnail((360, 360), Image.Resampling.LANCZOS)

    dest_path.parent.mkdir(parents=True, exist_ok=True)
    ext = dest_path.suffix.lower()
    out_buf = io.BytesIO()
    if ext in (".jpg", ".jpeg"):
        if img.mode in ("RGBA", "LA") or ("transparency" in img.info):
            rgba = img.convert("RGBA")
            bg = Image.new("RGB", rgba.size, (255, 255, 255))
            bg.paste(rgba, mask=rgba.split()[3])
            rgb = bg
        else:
            rgb = img.convert("RGB")
        rgb.save(out_buf, format="JPEG", quality=84, optimize=True)
    elif ext == ".webp":
        img.save(out_buf, format="WEBP", quality=85)
    else:
        if img.mode not in ("RGBA", "RGB", "LA", "L", "P"):
            img = img.convert("RGBA")
        img.save(out_buf, format="PNG", optimize=True)

    final_bytes = out_buf.getvalue()
    dest_path.write_bytes(final_bytes)
    sha = hashlib.sha256(final_bytes).hexdigest().upper()
    return True, "ok", img.size, sha


class VendorIndex:
    def __init__(self) -> None:
        self.hikvision_urls: list[tuple[str, str]] = []  # (norm_slug, url)
        self.tplink_urls: list[tuple[str, str]] = []
        self.mercusys_urls: list[tuple[str, str]] = []
        self.makim_urls: list[tuple[str, str]] = []
        self.makim_chrome: set[str] = set()
        self.zkteco_urls: list[tuple[str, str]] = []
        self.teknoline_urls: list[tuple[str, str]] = []
        self.tekniksat_map: dict[str, str] = {}  # norm_title_or_model -> img_url
        self.hepsiuydu_urls: list[tuple[str, str]] = []
        self.blocked_domains: dict[str, str] = {}

    def build(self) -> None:
        sitemaps = [
            ("hik_tr", "https://www.hikvision.com/tr/sitemap.xml"),
            ("hik_en", "https://www.hikvision.com/en/sitemap.xml"),
            ("tp_tr", "https://www.tp-link.com/tr/sitemap.xml"),
            ("tp_en", "https://www.tp-link.com/en/sitemap.xml"),
            ("tp_us", "https://www.tp-link.com/us/sitemap.xml"),
            ("omada_us", "https://www.omadanetworks.com/us/sitemap.xml"),
            ("mercusys_tr", "https://www.mercusys.com/tr/sitemap.xml"),
            ("makim_tr", "https://makim.com.tr/sitemap_tr.xml"),
            ("makim_en", "https://makim.com.tr/sitemap_en.xml"),
            ("zkteco_en", "https://www.zkteco.com/en/sitemap.xml"),
            ("teknoline", "https://www.teknoline.net/sitemap.xml"),
            ("hepsiuydu", "https://www.hepsiuydu.com/sitemap.xml"),
        ]

        raw_xml: dict[str, str] = {}
        with ThreadPoolExecutor(max_workers=6) as ex:
            futs = {ex.submit(fetch_text, url, 25): key for key, url in sitemaps}
            for fut in as_completed(futs):
                key = futs[fut]
                try:
                    _, text = fut.result()
                    raw_xml[key] = text
                except Exception as exc:
                    self.blocked_domains[key] = str(exc)

        for key in ("hik_tr", "hik_en"):
            for u in extract_locs(raw_xml.get(key, "")):
                if "/products/" in u.lower():
                    s = norm_alnum(slug_from_url(u))
                    if s:
                        self.hikvision_urls.append((s, u))

        for key in ("tp_tr", "tp_en", "tp_us", "omada_us"):
            for u in extract_locs(raw_xml.get(key, "")):
                low = u.lower()
                if any(x in low for x in ("/support/", "/faq/", "/download/", "/emulator", "/document/")):
                    continue
                s = norm_alnum(slug_from_url(u))
                if s:
                    self.tplink_urls.append((s, u))

        for u in extract_locs(raw_xml.get("mercusys_tr", "")):
            if "/product/" in u.lower():
                s = norm_alnum(slug_from_url(u))
                if s:
                    self.mercusys_urls.append((s, u))

        for key in ("makim_tr", "makim_en"):
            for u in extract_locs(raw_xml.get(key, "")):
                s = norm_alnum(slug_from_url(u))
                if s:
                    self.makim_urls.append((s, u))

        # Auto-detect Makim Framer common chrome images using two distinct pages
        try:
            _, p1 = fetch_text("https://makim.com.tr/gecis-kontrol-sistemleri/bg-1000-otopark-bariyeri", 15)
            _, p2 = fetch_text("https://makim.com.tr/gecis-kontrol-sistemleri/bg-lcd-100-otopark-bariyeri", 15)
            i1 = set(re.findall(r"https://framerusercontent\.com/images/[^\s\"'<>?]+", p1))
            i2 = set(re.findall(r"https://framerusercontent\.com/images/[^\s\"'<>?]+", p2))
            self.makim_chrome = i1 & i2
        except Exception:
            pass

        for u in extract_locs(raw_xml.get("zkteco_en", "")):
            s = norm_alnum(slug_from_url(u))
            if s:
                self.zkteco_urls.append((s, u))

        for u in extract_locs(raw_xml.get("teknoline", "")):
            if "/urun/" in u.lower():
                s = norm_alnum(slug_from_url(u))
                if s:
                    self.teknoline_urls.append((s, u))

        for u in extract_locs(raw_xml.get("hepsiuydu", "")):
            if "urun-" in u.lower():
                s = norm_alnum(slug_from_url(u))
                if s:
                    self.hepsiuydu_urls.append((s, u))

        self._crawl_tekniksat()

    def _crawl_tekniksat(self) -> None:
        try:
            _, root_html = fetch_text("https://www.tekniksatgroup.com.tr/urunler", 15)
        except Exception as exc:
            self.blocked_domains["tekniksatgroup"] = str(exc)
            return

        cat_urls = sorted(
            set(
                re.findall(
                    r'href=["\'](https://www\.tekniksatgroup\.com\.tr/kategori/[^"\']+)["\']',
                    root_html,
                    re.I,
                )
            )
        )
        pages = [root_html]
        with ThreadPoolExecutor(max_workers=4) as ex:
            futs = [ex.submit(fetch_text, cu, 12) for cu in cat_urls[:30]]
            for fut in as_completed(futs):
                try:
                    _, h = fut.result()
                    pages.append(h)
                except Exception:
                    pass

        for page_html in pages:
            for src, alt in re.findall(
                r'<img[^>]+src=["\']([^"\']+)["\'][^>]*alt=["\']([^"\']*)["\']',
                page_html,
                re.I,
            ):
                if is_valid_image_candidate(src) and alt.strip():
                    self.tekniksat_map.setdefault(norm_alnum(alt), src)
            for alt, src in re.findall(
                r'<img[^>]+alt=["\']([^"\']*)["\'][^>]*src=["\']([^"\']+)["\']',
                page_html,
                re.I,
            ):
                if is_valid_image_candidate(src) and alt.strip():
                    self.tekniksat_map.setdefault(norm_alnum(alt), src)
            for src in re.findall(r"https://www\.tekniksatgroup\.com\.tr/uploads/images/[^\s\"'<>]+", page_html):
                if is_valid_image_candidate(src):
                    stem = Path(urllib.parse.urlsplit(src).path).stem
                    self.tekniksat_map.setdefault(norm_alnum(stem), src)


def match_best_url(model_variants: list[str], indexed: list[tuple[str, str]]) -> str | None:
    keys = [norm_alnum(v) for v in model_variants if len(norm_alnum(v)) >= 3]
    if not keys:
        return None

    # 1. Exact slug match
    for k in keys:
        for slug, url in indexed:
            if slug == k:
                return url

    # 2. Exact prefix slug match (slug starts with key followed by non-digit/end, e.g. 'tt603fvillatip...')
    for k in sorted(keys, key=len, reverse=True):
        if len(k) < 4:
            continue
        best: tuple[int, str] | None = None
        for slug, url in indexed:
            if slug.startswith(k):
                # Prefer /tr/ and shorter slug
                score = (0 if "/tr/" in url else 1, len(slug))
                if best is None or score < best[0:1] + (len(best[1]),):
                    best = (len(slug), url)
        if best:
            return best[1]

    # 3. Token / substring match inside slug (allow >= 4 chars if separated by hyphens in raw slug)
    for k_raw in sorted(model_variants, key=lambda x: len(norm_alnum(x)), reverse=True):
        k = norm_alnum(k_raw)
        if len(k) < 4:
            continue
        raw_parts = [p for p in norm_tokens(k_raw) if p]
        candidates = []
        for slug, url in indexed:
            if k in slug:
                if len(k) >= 6:
                    candidates.append((0 if "/tr/" in url else 1, len(slug), url))
                elif raw_parts:
                    raw_slug = norm_tokens(slug_from_url(url))
                    # Check contiguous token subsequence inside URL slug tokens
                    n = len(raw_parts)
                    if any(raw_slug[i : i + n] == raw_parts for i in range(max(0, len(raw_slug) - n + 1))):
                        candidates.append((0 if "/tr/" in url else 1, len(slug), url))
        if candidates:
            candidates.sort()
            return candidates[0][2]
    return None


def extract_model_variants(name: str, brand: str) -> list[str]:
    clean = re.sub(r"\[[^\]]+\]", "", name).strip()
    variants = [clean]
    # Remove trailing Turkish descriptions after dash or inch/quotations if model prefix present
    m = re.match(r"^([A-Za-z]{1,5}[- ]?\d[A-Za-z0-9./-]{2,})", clean)
    if m:
        variants.append(m.group(1))
    # Split slash alternatives (e.g., "DS-2CD1023G2-LIUF/SL")
    if "/" in clean:
        variants.append(clean.split("/", 1)[0].strip())
    # Strip trailing lens/package parentheses like "(6 mt)" or "(2.8mm)"
    no_paren = re.sub(r"\([^)]*\)", "", clean).strip()
    if no_paren and no_paren != clean:
        variants.append(no_paren)
    # Remove common suffix words for Makim/Tekniksat
    for suffix in ("— TERR AKTİF", "— TERR PASİF", "OTOPARK BARİYER SET", "OTOPARK BARİYERİ"):
        if suffix in clean:
            variants.append(clean.split(suffix)[0].strip())
    # Voltage/Amp power supplies (e.g. "12 V 10 Amp Güç Kaynağı")
    amp_m = re.search(r"(\d+\s*V\s*\d+(?:[.,]\d+)?\s*A(?:mp)?)", clean, re.I)
    if amp_m:
        variants.append(amp_m.group(1))
    # ITC prefix variants for Makim audio catalog URLs (e.g. "itc-t-319")
    if "itc" in brand.lower():
        base_variants = list(variants)
        for bv in base_variants:
            variants.append(f"itc {bv}")
    return list(dict.fromkeys(v for v in variants if v))


def extract_page_image_urls(vendor_family: str, page_url: str, page_html: str, idx: VendorIndex) -> list[str]:
    candidates: list[str] = []

    if vendor_family == "hikvision":
        candidates.extend(
            re.findall(r"https://assets\.hikvision\.com/prd/normal/[^\s\"'<>]+?\.(?:png|jpe?g|webp)", page_html, re.I)
        )
        candidates.extend(
            urllib.parse.urljoin(page_url, p)
            for p in re.findall(r"(/content/dam/hikvision/products/[^\s\"'<>]+?\.(?:png|jpe?g|webp))", page_html, re.I)
        )
        og = re.findall(r'<meta[^>]+property=["\']og:image["\'][^>]+content=["\']([^"\']+)', page_html, re.I)
        candidates.extend(og)

    elif vendor_family in ("tplink", "mercusys"):
        og = re.findall(r'<meta[^>]+property=["\']og:image["\'][^>]+content=["\']([^"\']+)', page_html, re.I)
        candidates.extend(og)
        candidates.extend(
            re.findall(r"https://static\.(?:tp-link|mercusys)\.com/[^\s\"'<>]+?\.(?:png|jpe?g|webp)", page_html, re.I)
        )

    elif vendor_family == "makim":
        imgs = re.findall(r"https://framerusercontent\.com/images/[^\s\"'<>?]+", page_html)
        uniq = [u for u in dict.fromkeys(imgs) if u not in idx.makim_chrome]
        candidates.extend(uniq)

    elif vendor_family == "zkteco":
        og = re.findall(r'<meta[^>]+property=["\']og:image["\'][^>]+content=["\']([^"\']+)', page_html, re.I)
        candidates.extend(og)
        candidates.extend(
            urllib.parse.urljoin(page_url, p)
            for p in re.findall(r'(?:src|data-src)=["\']([^"\']+\.(?:png|jpe?g|webp))["\']', page_html, re.I)
        )

    elif vendor_family == "teknoline":
        candidates.extend(
            re.findall(r"https://www\.teknoline\.net/uploads/images/urun-[^\s\"'<>]+?\.(?:png|jpe?g|webp)", page_html, re.I)
        )
        candidates.extend(
            re.findall(r"https://www\.teknoline\.net/uploads/images/[^\s\"'<>]+?\.(?:png|jpe?g|webp)", page_html, re.I)
        )

    elif vendor_family == "hepsiuydu":
        candidates.extend(
            urllib.parse.urljoin(page_url, p)
            for p in re.findall(r'(?:src|href)=["\']([^"\']+/resim/[^"\']+\.(?:png|jpe?g|webp))["\']', page_html, re.I)
        )
        og = re.findall(r'<meta[^>]+property=["\']og:image["\'][^>]+content=["\']([^"\']+)', page_html, re.I)
        candidates.extend(og)

    dedup: list[str] = []
    seen = set()
    for c in candidates:
        c = html_lib.unescape(c).strip()
        if c not in seen and is_valid_image_candidate(c):
            seen.add(c)
            dedup.append(c)
    return dedup


def resolve_candidate_sources(item: dict[str, Any], idx: VendorIndex) -> list[tuple[str, str]]:
    """Return ordered list of (vendor_family, product_page_or_direct_image_url)."""
    brand = (item.get("brand") or "").strip()
    name = (item.get("name") or "").strip()
    variants = extract_model_variants(name, brand)
    results: list[tuple[str, str]] = []

    if brand in ("Hikvision", "Makim / Hikvision"):
        u = match_best_url(variants, idx.hikvision_urls)
        if u:
            results.append(("hikvision", u))

    if brand == "TP-Link":
        u = match_best_url(variants, idx.tplink_urls)
        if u:
            results.append(("tplink", u))

    if brand == "Mercusys":
        u = match_best_url(variants, idx.mercusys_urls)
        if u:
            results.append(("mercusys", u))

    if brand == "TEKNOLINE":
        u = match_best_url(variants, idx.teknoline_urls)
        if u:
            results.append(("teknoline", u))

    if brand == "TEKNİKSAT":
        # Direct map lookup against tekniksatgroup.com.tr
        for v in variants:
            nv = norm_alnum(v)
            if not nv:
                continue
            for key, img_url in idx.tekniksat_map.items():
                if nv == key or (len(nv) >= 5 and nv in key) or (len(key) >= 5 and key in nv):
                    results.append(("direct_img", img_url))
                    break
        # Special GMS 10xN K / S naming like "10_24_k"
        m_gms = re.search(r"gms\s*10\s*/\s*(\d+)\s*([ks])", name, re.I)
        if m_gms:
            pat = f"10{m_gms.group(1)}{m_gms.group(2).lower()}"
            for key, img_url in idx.tekniksat_map.items():
                if pat in key:
                    results.append(("direct_img", img_url))
                    break
        u = match_best_url(variants, idx.hepsiuydu_urls)
        if u:
            results.append(("hepsiuydu", u))

    if brand in ("Makim", "Makim / ZKTeco", "Makim / ITC", "Makim / Hikvision"):
        u = match_best_url(variants, idx.makim_urls)
        if u:
            results.append(("makim", u))
        if brand == "Makim / ZKTeco":
            zu = match_best_url(variants, idx.zkteco_urls)
            if zu:
                results.append(("zkteco", zu))

    return results


def make_noref_rel_path(brand: str, name: str, ext: str = ".jpg") -> str:
    slug = re.sub(r"[^a-z0-9]+", "_", f"{brand}_{name}".translate(TURKISH_MAP).lower()).strip("_")
    slug = slug[:90] or "product"
    digest = hashlib.sha1(f"{brand}|{name}".encode("utf-8")).hexdigest()[:6]
    return f"assets/product_images/{slug}_{digest}{ext}"


def is_abstract_placeholder(item: dict[str, Any]) -> bool:
    brand = (item.get("brand") or "").strip()
    name = (item.get("name") or "").strip()
    if brand == "Model Seçilecek":
        return True
    if brand == "Genel" and any(
        k in name.upper()
        for k in ("CCA-M", "CU-M", "KABLO", "RJ45", "KANAL", "SARF", "MONTAJ", "İŞÇİLİK", "PANO", "KLEMENS")
    ):
        return True
    return False


# Vendor landing pages reuse the parent product photo for accessories.
# Keep these paths under manual review even after local asset cleanup.
REVIEW_ONLY = frozenset({
    "Bariyer_CMP_200_SERISI_BARIYERLER_ICIN_KIRILAN_KOL_APARATI_1_0_9.png",
    "Bariyer_CMP200_BARIYER_ICIN_KUCUK_TIP_UZAKTAN_KUM_VERICI_3_0_11.png",
    "Bariyer_CMP200_BARIYER_ICIN_ORJ_TIP_UZAKTAN_KUM_VERICI_3_0_10.png",
    "Kart_Okuyucu_CMR100_P_WIegand_Proximity_Kart_Okuyucu_IP_68_4_1_7.png",
    "Kilit_CMR_1000_LI_ION_Akulu_Guc_Kaynag_3_1_7.png",
    "Kilit_K280P_Montaj_Kasas_ve_U_Aparat_Cam_Kap_Icin_1_0_19.png",
    "Kayar_Kap_Motoru_SL_550W_KAYAR_KAPI_ICIN_KREMAYER_DISLI_100CM_1_0_19.png",
    "Kayar_Kap_Motoru_SL_550W_UZAKTAN_KUMANDA_VERICI_1_0_7.png",
})

def main() -> int:
    manifest = json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))
    print("Building official vendor sitemap indexes...")
    t0 = time.time()
    idx = VendorIndex()
    idx.build()
    print(
        f"Indexes ready in {time.time() - t0:.1f}s: "
        f"hik={len(idx.hikvision_urls)}, tp={len(idx.tplink_urls)}, mercusys={len(idx.mercusys_urls)}, "
        f"makim={len(idx.makim_urls)}, zkteco={len(idx.zkteco_urls)}, "
        f"teknoline={len(idx.teknoline_urls)}, tekniksat={len(idx.tekniksat_map)}, hepsiuydu={len(idx.hepsiuydu_urls)}"
    )
    if idx.blocked_domains:
        print("Domain probe warnings:", idx.blocked_domains)

    # Deduplicate matched items by target image path
    matched_by_path: dict[str, list[dict[str, Any]]] = defaultdict(list)
    for m in manifest["matched"]:
        matched_by_path[m["image"]].append(m)

    # Ensure DS-2CE10DF0T-PF & DS-2CE70DF0T-PF go first
    priority_keys = [
        "assets/product_images_v075/Hikvision_DS-2CE10DF0T-PF_p4_r6.png",
        "assets/product_images_v075/Hikvision_DS-2CE70DF0T-PF_p4_r7.png",
    ]
    ordered_matched = [k for k in priority_keys if k in matched_by_path] + [
        k for k in sorted(matched_by_path.keys()) if k not in priority_keys
    ]

    page_cache: dict[str, str] = {}
    img_url_cache: dict[str, bytes] = {}
    stats = Counter()
    unresolved_matched: list[dict[str, Any]] = []
    priority_details: dict[str, dict[str, Any]] = {}

    def process_matched(rel_path: str) -> tuple[str, str, dict[str, Any] | None]:
        dest = REPO_ROOT / rel_path
        if dest.is_file() and dest.stat().st_size >= 1200:
            try:
                p = Image.open(dest)
                p.verify()
                return rel_path, "already_present", None
            except Exception:
                pass

        if dest.name in REVIEW_ONLY:
            return rel_path, "manual_review", None
        aliases = matched_by_path[rel_path]
        sources: list[tuple[str, str]] = []
        seen_src = set()
        for al in aliases:
            for fam, u in resolve_candidate_sources(al, idx):
                if (fam, u) not in seen_src:
                    seen_src.add((fam, u))
                    sources.append((fam, u))

        if not sources:
            return rel_path, "no_vendor_url", {"aliases": [f"{a['brand']} | {a['name']}" for a in aliases]}

        for fam, u in sources:
            try:
                if fam == "direct_img":
                    img_candidates = [u]
                else:
                    with _LOCK:
                        cached_html = page_cache.get(u)
                    if cached_html is None:
                        _, cached_html = fetch_text(u, timeout=15)
                        with _LOCK:
                            page_cache[u] = cached_html
                    img_candidates = extract_page_image_urls(fam, u, cached_html, idx)

                for img_u in img_candidates[:4]:
                    with _LOCK:
                        raw = img_url_cache.get(img_u)
                    if raw is None:
                        _, raw, _ = fetch_bytes(img_u, timeout=18)
                        with _LOCK:
                            img_url_cache[img_u] = raw
                    ok, reason, dims, sha = save_validated_image(raw, dest)
                    if ok:
                        if rel_path in priority_keys:
                            priority_details[rel_path] = {
                                "source_page": u,
                                "image_url": img_u,
                                "size_bytes": dest.stat().st_size,
                                "dims": dims,
                                "sha256": sha,
                            }
                        return rel_path, "fetched", None
            except urllib.error.HTTPError as he:
                if he.code in (403, 429):
                    return rel_path, f"blocked_http_{he.code}", {"url": u}
            except Exception:
                continue

        return rel_path, "image_fetch_failed", {"aliases": [f"{a['brand']} | {a['name']}" for a in aliases], "sources": sources[:2]}

    print(f"Processing {len(ordered_matched)} unique matched image paths...")
    with ThreadPoolExecutor(max_workers=10) as ex:
        futs = [ex.submit(process_matched, rp) for rp in ordered_matched]
        for i, fut in enumerate(as_completed(futs), 1):
            rp, status, info = fut.result()
            stats[f"matched_{status}"] += 1
            if info:
                unresolved_matched.append({"image": rp, "status": status, **info})
            if i % 100 == 0:
                print(f"  matched progress: {i}/{len(ordered_matched)} | fetched={stats['matched_fetched']}")

    # Now process `no_reference` items
    backfill_entries: list[dict[str, Any]] = []
    skipped_placeholders: list[dict[str, Any]] = []
    unresolved_noref: list[dict[str, Any]] = []

    def process_noref(item: dict[str, Any]) -> tuple[dict[str, Any], str, str | None]:
        if item.get("name") == "UHF Sticker X":
            return item, "manual_review", None
        if is_abstract_placeholder(item):
            return item, "skipped_placeholder", None
        sources = resolve_candidate_sources(item, idx)
        if not sources:
            return item, "no_vendor_url", None
        rel_path = make_noref_rel_path(item.get("brand", ""), item.get("name", ""), ".jpg")
        assert ASSET_PATH_RE.match(rel_path), rel_path
        dest = REPO_ROOT / rel_path
        if dest.is_file() and dest.stat().st_size >= 1200:
            try:
                p = Image.open(dest)
                p.verify()
                return item, "fetched", rel_path
            except Exception:
                pass
        for fam, u in sources:
            try:
                if fam == "direct_img":
                    img_candidates = [u]
                else:
                    with _LOCK:
                        cached_html = page_cache.get(u)
                    if cached_html is None:
                        _, cached_html = fetch_text(u, timeout=15)
                        with _LOCK:
                            page_cache[u] = cached_html
                    img_candidates = extract_page_image_urls(fam, u, cached_html, idx)
                for img_u in img_candidates[:4]:
                    with _LOCK:
                        raw = img_url_cache.get(img_u)
                    if raw is None:
                        _, raw, _ = fetch_bytes(img_u, timeout=18)
                        with _LOCK:
                            img_url_cache[img_u] = raw
                    ok, _, _, sha = save_validated_image(raw, dest)
                    if ok:
                        return item, "fetched", rel_path
            except Exception:
                continue
        return item, "image_fetch_failed", None

    print(f"Processing {len(manifest['no_reference'])} no_reference products...")
    with ThreadPoolExecutor(max_workers=8) as ex:
        futs = [ex.submit(process_noref, it) for it in manifest["no_reference"]]
        for fut in as_completed(futs):
            it, status, rel_path = fut.result()
            stats[f"noref_{status}"] += 1
            if status == "skipped_placeholder":
                skipped_placeholders.append(it)
            elif status == "fetched" and rel_path:
                backfill_entries.append(
                    {
                        "brand": it.get("brand", ""),
                        "name": it.get("name", ""),
                        "category": it.get("category", ""),
                        "source_image_path": rel_path,
                    }
                )
            else:
                unresolved_noref.append({"brand": it.get("brand", ""), "name": it.get("name", ""), "status": status})

    backfill_entries.sort(key=lambda x: (x["brand"], x["name"]))
    # Never replace the reviewed backfill with fuzzy matches.
    BACKFILL_JSON_PATH.write_text(
        json.dumps({"items": backfill_entries}, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )

    # Generate coverage report
    lines = [
        "# Teklif Pro Katalog Görsel Tamamlama Raporu",
        "",
        "## Öncelikli Ürün Doğrulaması (`DS-2CE10DF0T-PF` / `DS-2CE70DF0T-PF`)",
        "",
    ]
    for pk in priority_keys:
        pfile = REPO_ROOT / pk
        if pk in priority_details:
            d = priority_details[pk]
            lines.append(
                f"- `{pk}`: **DOĞRULANDI** ({d['dims'][0]}x{d['dims'][1]}, {d['size_bytes']} byte, SHA-256 `{d['sha256'][:16]}...`, kaynak: {d['image_url']})"
            )
        elif pfile.is_file():
            lines.append(f"- `{pk}`: **MEVCUT** ({pfile.stat().st_size} byte)")
        else:
            lines.append(f"- `{pk}`: **EKSİK**")

    lines.extend(
        [
            "",
            "## Genel İstatistikler",
            "",
            f"- Manifest toplam tekil `matched` hedefi: **{len(ordered_matched)}**",
            f"- İndirilen / doğrulanan `matched` görsel: **{stats['matched_fetched']}** (önceden mevcut: {stats['matched_already_present']})",
            f"- Çözülemeyen `matched` görsel: **{len(unresolved_matched)}**",
            f"- Manifest `no_reference` ürün sayısı: **{len(manifest['no_reference'])}**",
            f"- İnceleme bekleyen aday (`product_images_candidates.json`): **{len(backfill_entries)}**",
            f"- Genel/soyut yer tutucu olduğu için atlanan: **{len(skipped_placeholders)}**",
            f"- Resmi katalog eşleşmesi bulunamayan `no_reference`: **{len(unresolved_noref)}**",
            "",
            "## Çözülemeyen `matched` Ürünler (İlk 60)",
            "",
        ]
    )
    for row in unresolved_matched[:60]:
        lines.append(f"- `{row['image']}` ({row['status']}): {', '.join(row.get('aliases', [])[:2])}")
    if len(unresolved_matched) > 60:
        lines.append(f"- ... ve {len(unresolved_matched) - 60} kayıt daha.")

    lines.extend(["", "## Eşleşmeyen `no_reference` Ürünler", ""])
    for row in sorted(unresolved_noref, key=lambda x: (x["brand"], x["name"]))[:60]:
        lines.append(f"- {row['brand']} | {row['name']} ({row['status']})")
    if len(unresolved_noref) > 60:
        lines.append(f"- ... ve {len(unresolved_noref) - 60} kayıt daha.")

    REPORT_PATH.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print("\nDONE! Summary:", dict(stats))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
