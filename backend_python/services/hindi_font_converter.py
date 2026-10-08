"""
Offline Hindi Legacy Font Converter & Spatial Label-Value Extractor.
100% Local, Offline, Lightweight, Deterministic & Free (₹0 Cost).

Converts embedded legacy glyphs (e.g. Mangal, KrutiDev, Remington fonts without ToUnicode CMaps)
directly into Devanagari Unicode and performs visual spatial matching to extract values
sitting directly in front of or below the specified labels.
"""

import re
import logging
from typing import Dict, Any, List, Optional, Tuple

logger = logging.getLogger(__name__)

# Complete glyph-to-Devanagari mapping for government legacy certificates (Rajasthan, MP, etc.)
MANGAL_GLYPH_MAP: Dict[str, str] = {
    '\\': 'अ', '\x82': 'ग', '\x9b': 'ल', 'ȯ': 'े', '\xa0': 'स', '×': '्', '\x99': 'य',
    'ȡ': 'ा', '\x94': 'प', '\x93': 'न', '\x80': 'क', 'Ǒ': 'ि', '\x91': 'द', 'Ȳ': 'ं',
    '\x1c': ':', '\x03': ' ', '’': 'ध', '€': 'क', '˜': 'म', '£': 'श', '“': 'न',
    'š': 'र', 'ȣ': 'ी', 'f': 'द्वारा', 'Ǖ': 'ु', 'Ĥ': 'प्र', 'ͨ': 'ण', 'Ž': 'ण',
    '¡': 'ह', 'Ǘ': 'ू', 'ȱ': 'ँ', 'k': 'और', 'ġ': 'द्र', '”': 'प', 'ǔ': 'जि',
    '›': 'ल', 'Đ': 'क्र', 'ì': 'वर्ष', 'Š': 'ट', '¢': 'क्ष', 'Û': 'न्यू', 'ã': 'ग',
    'Į': 'श्रे', '—': 'भु', 'ǽ': 'रु', 'à': 'म्म', 'ˆ': 'ता', '‹': 'क्षा', 'Œ': 'ड',
    '•': 'फा', 'j': 'र्म', '‘': 'द', 'ž': 'श', '[': 'ए', ']': 'उ', '‡': 'क्त',
    '–': 'ब', '`': 'उ', 'å': 'व', 'é': 'ख्या', 'g': 'ऐ', 'Ǻ': 'दृ', 'æ': 'श्य',
    'è': 'स्व', 'ͪ': 'वि', 'ͬ': 'धि', 'ͧ': 'ति', 'Ǔ': 'नि', 'ǖ': 'पु', 'ɇ': 'में',
    'Ȱ': 'है', 'Ȫ': 'मो', 'Á': 'ठ', 'Â': 'ड', 'Ã': 'ढ', 'Ä': 'ण',
    '\x8f': 'त', '\x8e': 'ण', '\x85': 'च', '\x87': 'ज', '\x8a': 'ज', '\x8c': 'ट',
    '\x90': 'थ', '\x92': 'ध', '\x95': 'फ', '\x96': 'ब', '\x97': 'भ', '\x98': 'म',
    '\x9a': 'र', '\x9d': 'व', '\x9e': 'ष', '\x9f': 'स', 'Ȣ': 'ो', 'É': 'ख्',
    'ç': 'ह', 'Ē': 'रू', 'ğ': 'द्र', 'ǐ': 'चि', 'ǒ': 'खि', 'ȧ': 'ै', 'Ȩ': 'ौ',
    'ȶ': '्', 'Ʌ': 'अ', 'ͩ': 'पि', '^': 'इ', 'ō': 'तो', 'È': 'ले', 'Ě': 'क',
    'Ę': 'ट्रॉ', 'Ŭ': 'नि', 'ď': 'त',
    'žुगक': 'शुल्क', 'ž': 'शु', 'गक': 'ल्क', 'क्र˜ांक': 'क्रमांक', 'उ ेदन': 'आवेदन',
}


class HindiFontConverter:
    """
    Decodes legacy Hindi glyphs to Unicode and provides precision spatial label-to-value extraction.
    """

    @classmethod
    def decode_glyph_text(cls, text: str) -> str:
        """
        Converts non-Unicode font glyph text into proper readable Devanagari Hindi Unicode.
        Preserves ASCII text, English dates, numbers, and standard alphanumeric tokens.
        """
        if not text:
            return ""

        # Protection: If the text is standard clean English/digits/dates (e.g. "LMA-25082026-d9bd3" or "05 Sep 2026")
        # do not corrupt ASCII characters like 'f', 'k', 'j', 'g'
        has_extended_glyphs = any(ord(c) >= 128 or c in ['\\', '`', '[', ']', '^'] for c in text)
        if not has_extended_glyphs:
            # Pure standard ASCII string: keep exactly as-is
            return text

        res = []
        i = 0
        n = len(text)
        while i < n:
            # Handle chhoti-i matra 'Ǒ' preceding consonant
            if text[i] == 'Ǒ' and i + 1 < n:
                nxt = MANGAL_GLYPH_MAP.get(text[i + 1], text[i + 1])
                res.append(nxt + 'ि')
                i += 2
                continue
            c = text[i]
            # Protect standard ASCII alphanumeric unless explicitly an extended glyph
            if ord(c) < 128 and c not in ['\\', '`', '[', ']', '^']:
                res.append(c)
            else:
                res.append(MANGAL_GLYPH_MAP.get(c, c))
            i += 1

        decoded = "".join(res)
        # Normalize double spaces and common ligatures
        decoded = re.sub(r'[ ]+', ' ', decoded)
        return decoded

    @classmethod
    def extract_spans_from_page(cls, page: Any) -> List[Dict[str, Any]]:
        """
        Extracts all spans from a PyMuPDF page, decoding legacy Hindi glyphs while retaining exact bboxes.
        """
        try:
            d = page.get_text("dict")
        except Exception as e:
            logger.debug(f"Failed to get dict from page: {e}")
            return []

        spans = []
        for b in d.get("blocks", []):
            if "lines" in b:
                for l in b.get("lines", []):
                    for s in l.get("spans", []):
                        raw_txt = s.get("text", "").strip()
                        if not raw_txt:
                            continue
                        dec_txt = cls.decode_glyph_text(raw_txt).strip()
                        spans.append({
                            "raw": raw_txt,
                            "text": dec_txt,
                            "font": s.get("font", ""),
                            "size": s.get("size", 0.0),
                            "bbox": s.get("bbox", (0, 0, 0, 0)),
                        })
        return spans

    @classmethod
    def extract_value_in_front_of_label(
        cls,
        label_query: str,
        spans: List[Dict[str, Any]],
        expected_type: str = "text",
        max_horizontal_distance: float = 350.0
    ) -> Tuple[Optional[str], float]:
        """
        Locates the label span matching `label_query` and extracts the text value
        sitting directly in front of it (to its right on the same line) or directly below it.
        """
        if not label_query or not spans:
            return None, 0.0

        query_clean = re.sub(r'[^A-Za-z0-9\u0900-\u097F]', '', label_query).lower()
        if not query_clean:
            return None, 0.0

        # Step 1: Find best matching label span
        best_span = None
        best_score = 0.0

        for s in spans:
            s_clean = re.sub(r'[^A-Za-z0-9\u0900-\u097F]', '', s["text"]).lower()
            if not s_clean:
                continue

            # Character overlap score
            overlap = sum(1 for c in s_clean if c in query_clean)
            score = overlap / max(len(s_clean), len(query_clean))

            # Bonus if one is a substring of the other
            if s_clean in query_clean or query_clean in s_clean:
                score += 0.50

            # Exact match bonus
            if s_clean == query_clean:
                score += 0.80

            if score > best_score and score >= 0.40:
                best_score = score
                best_span = s

        if not best_span:
            return None, 0.0

        lx0, ly0, lx1, ly1 = best_span["bbox"]
        l_mid_y = (ly0 + ly1) / 2

        # Step 2: Find all tokens directly to the right on the same horizontal line
        right_candidates = []
        for s in spans:
            if s is best_span:
                continue
            sx0, sy0, sx1, sy1 = s["bbox"]
            s_mid_y = (sy0 + sy1) / 2

            # Same line within ±12 vertical points, and located to the right
            if abs(s_mid_y - l_mid_y) <= 12 and sx0 >= lx1 - 6:
                dist_x = sx0 - lx1
                if 0 <= dist_x <= max_horizontal_distance:
                    right_candidates.append((dist_x, s))

        if right_candidates:
            # Sort left to right
            right_candidates.sort(key=lambda x: x[0])
            # Concatenate consecutive adjacent tokens belonging to the value (gap <= 30 points)
            val_tokens = [right_candidates[0][1]["text"]]
            prev_x1 = right_candidates[0][1]["bbox"][2]

            for _, cand in right_candidates[1:]:
                cx0 = cand["bbox"][0]
                cx1 = cand["bbox"][2]
                # Stop if hitting another field or huge gap
                if cx0 - prev_x1 <= 30.0:
                    val_tokens.append(cand["text"])
                    prev_x1 = cx1
                else:
                    break

            val_str = " ".join(val_tokens).strip()
            val_str = re.sub(r'^[:.\-\s]+|[:.\-\s]+$', '', val_str)

            # Type-specific extraction
            if expected_type == "date" or any(w in label_query for w in ["दिनांक", "तारीख", "date", "सत्यापन"]):
                d_m = re.search(r'\b(\d{1,2}\s+[A-Za-z]{3}\s+\d{4}|\d{4}[-/.]\d{1,2}[-/.]\d{1,2}|\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4})\b', val_str)
                if d_m:
                    return d_m.group(1).strip(), 0.98

            if expected_type in ["number", "currency", "decimal"] or any(w in label_query for w in ["शुल्क", "fee", "amount", "रु", "रुपये"]):
                num_m = re.search(r'[\d,]+(?:\.\d+)?', val_str)
                if num_m:
                    clean_n = num_m.group(0).replace(",", "").strip()
                    return clean_n, 0.98

            if val_str and val_str not in [":", "-", ".", ""]:
                # Check for a second line directly underneath ONLY for name or address
                if any(k in label_query.lower() for k in ["name", "address", "पता", "नाम", "फर्म"]):
                    below_candidates = []
                    first_tok_bbox = right_candidates[0][1]["bbox"]
                    vx0, vy0, vx1, vy1 = first_tok_bbox[0], first_tok_bbox[1], prev_x1, first_tok_bbox[3]

                    for s in spans:
                        if s is best_span or s["text"] in val_tokens:
                            continue
                        bx0, by0, bx1, by1 = s["bbox"]
                        if 5 <= (by0 - vy1) <= 20 and (bx0 < vx1 and bx1 > vx0):
                            below_candidates.append(s["text"])

                    if below_candidates:
                        extra = " ".join(below_candidates).strip()
                        if extra and not any(k in extra for k in ["Rawatsar", "Hanumangarh", "RJ-", "दिनांक", "क्र"]):
                            val_str = f"{val_str} {extra}".strip()

                return val_str, min(0.99, 0.85 + (best_score * 0.14))

        return None, 0.0
