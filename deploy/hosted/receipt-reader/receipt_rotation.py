"""Use text orientation and receipt structure, never alter the archived image."""
import re


def _score(text):
    norm = text.upper().replace("İ", "I")
    return (4 * bool(re.search(r"(?m)^(?:GENEL\s*)?TOPLAM\s*[:* ]*\d", norm))
            + 3 * bool(re.search(r"(?m)^(?:TOP(?:LAM)?)?KDV\s*[:* ]*\d", norm))
            + 3 * bool(re.search(r"(?m)^\d+[.,]\d+\s*LT\s*[X×]\s*\d", norm))
            + 2 * bool(re.search(r"%\s*(?:20|10|1)\s*[* ]+\d", norm))
            + sum(1 for word in ("FIS NO", "POMPA", "UTTS", "KART", "TOPLAM", "KDV", "MOTORIN") if word in norm))


def oriented(engine, image, page_text):
    import numpy as np
    base = np.asarray(image)
    result = engine(base)
    best = page_text(result)
    score = _score(best)
    if score >= 11 or re.search(r"ETTN|E[- ]?(?:FATURA|ARŞİV)|FATURA\s*NO", best, re.I):
        return best
    boxes = getattr(result, "boxes", None)
    vertical = False
    if boxes is not None and len(boxes):
        vertical = sum(max(p[1] for p in b)-min(p[1] for p in b) >
                       max(p[0] for p in b)-min(p[0] for p in b) for b in boxes) > len(boxes)/2
    # Keep normal invoices on the single-pass path. Only retry a poor scan.
    if not vertical and score < 2 and re.search(r'fatura|invoice|irsaliye', best, re.I):
        return best
    for turns in ((1,3,2) if vertical or image.width > image.height else (2,1,3)):
        try:
            text = page_text(engine(np.ascontiguousarray(np.rot90(base, turns))))
        except (ValueError, RuntimeError):
            continue
        candidate = _score(text)
        if candidate > score and candidate >= 5:
            best, score = text, candidate
        if score >= 11:
            break
    return best
