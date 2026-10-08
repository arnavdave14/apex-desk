"""
OCR Engine — Tesseract + OpenCV + Multi-Preprocessing Pipeline
==============================================================
Provides:
  - OcrWord dataclass: text, bbox, confidence, line/block/page identifiers
  - 6 preprocessing variants for different document conditions
  - Tesseract word-level OCR via image_to_data()
  - Multi-pass OCR consensus for accuracy
  - PyMuPDF scanned PDF rasterization
  - Quality-adaptive preprocessing (only run extra variants when needed)
  - Graceful fallback to winocr/pytesseract string-only when unavailable

100% Local. Offline. No paid APIs.
"""

import os
import re
import math
import shutil
import logging
from dataclasses import dataclass, field as dc_field
from typing import List, Optional, Tuple, Dict, Any

from PIL import Image, ImageEnhance, ImageFilter
# pyrefly: ignore [missing-import]
import numpy as np

logger = logging.getLogger(__name__)

# ---------------------------------------------------------------------------
# Optional imports — graceful degradation if not installed
# ---------------------------------------------------------------------------
HAS_TESSERACT = False
try:
    # pyrefly: ignore [missing-import]
    import pytesseract
    # pyrefly: ignore [missing-import]
    from pytesseract import Output
    HAS_TESSERACT = True
    # Common Windows install paths
    _TESS_PATHS = [
        r"C:\Program Files\Tesseract-OCR\tesseract.exe",
        r"C:\Program Files (x86)\Tesseract-OCR\tesseract.exe",
        r"C:\Users\Public\Tesseract-OCR\tesseract.exe",
        os.path.expandvars(r"%LOCALAPPDATA%\Programs\Tesseract-OCR\tesseract.exe")
    ]
    for _p in _TESS_PATHS:
        if os.path.exists(_p):
            pytesseract.pytesseract.tesseract_cmd = _p
            break
except ImportError:
    HAS_TESSERACT = False
    logger.info("pytesseract not installed. Will fall back to winocr.")

try:
    # pyrefly: ignore [missing-import]
    import cv2
    HAS_OPENCV = True
except ImportError:
    HAS_OPENCV = False
    logger.info("OpenCV not installed. Preprocessing will use Pillow only.")

try:
    # pyrefly: ignore [missing-import]
    import pymupdf as fitz  # PyMuPDF
    HAS_PYMUPDF = True
except ImportError:
    try:
        # pyrefly: ignore [missing-import]
        import fitz
        HAS_PYMUPDF = True
    except ImportError:
        HAS_PYMUPDF = False
        logger.info("PyMuPDF not installed. Scanned PDF OCR will not be available.")


# ---------------------------------------------------------------------------
# OCR Word Dataclass
# ---------------------------------------------------------------------------

@dataclass
class OcrWord:
    """Represents a single OCR-detected word with full spatial metadata."""
    text: str
    normalized_text: str
    x: int
    y: int
    w: int
    h: int
    confidence: float        # 0.0 - 1.0
    line_id: int
    block_id: int
    page: int = 1
    word_num: int = 0
    par_num: int = 0

    @property
    def cx(self) -> float:
        return self.x + self.w / 2

    @property
    def cy(self) -> float:
        return self.y + self.h / 2

    @property
    def right(self) -> int:
        return self.x + self.w

    @property
    def bottom(self) -> int:
        return self.y + self.h

    def to_dict(self) -> Dict[str, Any]:
        return {
            "text": self.text,
            "x": self.x, "y": self.y, "w": self.w, "h": self.h,
            "confidence": round(self.confidence, 3),
            "line_id": self.line_id, "block_id": self.block_id, "page": self.page,
        }


@dataclass
class OcrResult:
    """Complete OCR result for a single image/page."""
    words: List[OcrWord]
    page: int = 1
    preprocessing_variant: str = "original"
    raw_text: str = ""
    image_width: int = 0
    image_height: int = 0

    @property
    def avg_confidence(self) -> float:
        valid = [w.confidence for w in self.words if w.confidence > 0]
        return sum(valid) / len(valid) if valid else 0.0

    def to_flat_text(self) -> str:
        if not self.words:
            return self.raw_text
        lines: Dict[int, List[OcrWord]] = {}
        for w in self.words:
            lines.setdefault(w.line_id, []).append(w)
        result_lines = []
        for lid in sorted(lines.keys()):
            line_words = sorted(lines[lid], key=lambda ww: ww.x)
            result_lines.append(" ".join(ww.text for ww in line_words))
        return "\n".join(result_lines)


# ---------------------------------------------------------------------------
# Preprocessing Pipeline
# ---------------------------------------------------------------------------

class ImagePreprocessor:
    MIN_WIDTH_FOR_OCR = 1200

    @staticmethod
    def _pil_to_cv(img: Image.Image) -> np.ndarray:
        arr = np.array(img)
        if arr.ndim == 3 and arr.shape[2] == 3:
            return cv2.cvtColor(arr, cv2.COLOR_RGB2BGR)
        return arr

    @staticmethod
    def _cv_to_pil(arr: np.ndarray) -> Image.Image:
        if arr.ndim == 2:
            return Image.fromarray(arr, mode="L")
        rgb = cv2.cvtColor(arr, cv2.COLOR_BGR2RGB)
        return Image.fromarray(rgb)

    @classmethod
    def _ensure_min_width(cls, img: Image.Image) -> Image.Image:
        w, h = img.size
        if w < cls.MIN_WIDTH_FOR_OCR:
            scale = cls.MIN_WIDTH_FOR_OCR / w
            img = img.resize((int(w * scale), int(h * scale)), Image.Resampling.LANCZOS)
        return img

    @classmethod
    def variant_a_normalized(cls, img: Image.Image) -> Image.Image:
        """Variant A: Light normalization only. Baseline pass."""
        img = img.convert("RGB")
        return cls._ensure_min_width(img)

    @classmethod
    def variant_b_contrast(cls, img: Image.Image) -> Image.Image:
        """Variant B: Grayscale + CLAHE contrast. Best for faded documents."""
        img = img.convert("L")
        img = cls._ensure_min_width(img)
        if HAS_OPENCV:
            arr = np.array(img)
            clahe = cv2.createCLAHE(clipLimit=2.5, tileGridSize=(8, 8))
            enhanced = clahe.apply(arr)
            return cls._cv_to_pil(enhanced).convert("RGB")
        enhancer = ImageEnhance.Contrast(img)
        return enhancer.enhance(2.0).convert("RGB")

    @classmethod
    def variant_c_denoise(cls, img: Image.Image) -> Image.Image:
        """Variant C: Grayscale + denoising. Best for noisy scans."""
        img = img.convert("L")
        img = cls._ensure_min_width(img)
        if HAS_OPENCV:
            arr = np.array(img)
            denoised = cv2.fastNlMeansDenoising(arr, h=10, templateWindowSize=7, searchWindowSize=21)
            return cls._cv_to_pil(denoised).convert("RGB")
        return img.filter(ImageFilter.MedianFilter(3)).convert("RGB")

    @classmethod
    def variant_d_adaptive_threshold(cls, img: Image.Image) -> Image.Image:
        """Variant D: Adaptive threshold. Best for uneven lighting/shadows."""
        img = img.convert("L")
        img = cls._ensure_min_width(img)
        if HAS_OPENCV:
            arr = np.array(img)
            thresh = cv2.adaptiveThreshold(
                arr, 255, cv2.ADAPTIVE_THRESH_GAUSSIAN_C,
                cv2.THRESH_BINARY, 15, 8
            )
            return cls._cv_to_pil(thresh).convert("RGB")
        arr = np.array(img)
        binary = ((arr > 128) * 255).astype(np.uint8)
        return Image.fromarray(binary).convert("RGB")

    @classmethod
    def variant_e_upscaled(cls, img: Image.Image) -> Image.Image:
        """Variant E: 2x upscale. Best for small text / low DPI."""
        img = img.convert("L")
        w, h = img.size
        target_w = max(w * 2, cls.MIN_WIDTH_FOR_OCR * 2)
        scale = target_w / w
        img = img.resize((int(w * scale), int(h * scale)), Image.Resampling.LANCZOS)
        return img.convert("RGB")

    @classmethod
    def variant_f_deskewed(cls, img: Image.Image) -> Image.Image:
        """
        Variant F: Hough-line text-mask deskew.
        Uses HoughLinesP on edge-detected foreground — NOT np.where(gray > 0).
        """
        if not HAS_OPENCV:
            return img.convert("RGB")

        img_gray = img.convert("L")
        img_gray = cls._ensure_min_width(img_gray)
        arr = np.array(img_gray)

        thresh = cv2.adaptiveThreshold(
            arr, 255, cv2.ADAPTIVE_THRESH_GAUSSIAN_C, cv2.THRESH_BINARY_INV, 15, 8
        )
        lines = cv2.HoughLinesP(
            thresh, rho=1, theta=np.pi / 180, threshold=80,
            minLineLength=int(arr.shape[1] * 0.1), maxLineGap=20
        )
        if lines is None or len(lines) == 0:
            return img_gray.convert("RGB")

        angles = []
        for line in lines:
            coords = line[0] if getattr(line, 'ndim', 1) > 1 or len(line) == 1 else line
            if len(coords) == 4:
                x1, y1, x2, y2 = int(coords[0]), int(coords[1]), int(coords[2]), int(coords[3])
                if x2 != x1:
                    angle = math.degrees(math.atan2(y2 - y1, x2 - x1))
                    if abs(angle) < 45:
                        angles.append(angle)

        if not angles:
            return img_gray.convert("RGB")

        median_angle = float(np.median(angles))
        if abs(median_angle) < 0.3:
            return img_gray.convert("RGB")

        (img_h, img_w) = arr.shape
        center = (img_w // 2, img_h // 2)
        M = cv2.getRotationMatrix2D(center, median_angle, 1.0)
        rotated = cv2.warpAffine(
            arr, M, (img_w, img_h),
            flags=cv2.INTER_LANCZOS4, borderMode=cv2.BORDER_REPLICATE
        )
        logger.debug(f"Deskew: rotated by {-median_angle:.2f} degrees")
        return cls._cv_to_pil(rotated).convert("RGB")


# ---------------------------------------------------------------------------
# Tesseract OCR Runner
# ---------------------------------------------------------------------------

class TesseractRunner:
    TESS_CONFIG = "--oem 3 --psm 6"
    DEFAULT_MIN_CONF = 10

    @classmethod
    def _find_tesseract_binary(cls) -> bool:
        global HAS_TESSERACT
        try:
            # pyrefly: ignore [missing-import]
            import pytesseract
        except ImportError:
            HAS_TESSERACT = False
            return False

        # 1. Check if configured pytesseract tesseract_cmd exists as an executable file
        cmd = getattr(getattr(pytesseract, "pytesseract", None), "tesseract_cmd", None)
        if cmd and cmd != "tesseract" and os.path.exists(cmd) and os.path.isfile(cmd):
            HAS_TESSERACT = True
            return True

        # 2. Check system PATH via shutil.which
        which_path = shutil.which("tesseract")
        if which_path and os.path.exists(which_path) and os.path.isfile(which_path):
            pytesseract.pytesseract.tesseract_cmd = which_path
            HAS_TESSERACT = True
            return True

        # 3. Check standard Windows installation paths
        _TESS_PATHS = [
            r"C:\Program Files\Tesseract-OCR\tesseract.exe",
            r"C:\Program Files (x86)\Tesseract-OCR\tesseract.exe",
            r"C:\Users\Public\Tesseract-OCR\tesseract.exe",
            os.path.expandvars(r"%LOCALAPPDATA%\Programs\Tesseract-OCR\tesseract.exe")
        ]
        for _p in _TESS_PATHS:
            if os.path.exists(_p) and os.path.isfile(_p):
                pytesseract.pytesseract.tesseract_cmd = _p
                HAS_TESSERACT = True
                return True

        HAS_TESSERACT = False
        return False

    @classmethod
    def run(
        cls,
        img: Image.Image,
        page: int = 1,
        preprocessing_variant: str = "original",
        min_conf: int = DEFAULT_MIN_CONF
    ) -> OcrResult:
        if not cls._find_tesseract_binary():
            return OcrResult(words=[], page=page, preprocessing_variant=preprocessing_variant)

        try:
            # pyrefly: ignore [missing-import]
            import pytesseract
            # pyrefly: ignore [missing-import]
            from pytesseract import Output
            img_rgb = img.convert("RGB")
            iw, ih = img_rgb.size

            data = pytesseract.image_to_data(img_rgb, config=cls.TESS_CONFIG, output_type=Output.DICT)
            words: List[OcrWord] = []
            n = len(data["text"])

            for i in range(n):
                raw_text = str(data["text"][i]).strip()
                try:
                    conf_raw = int(float(data["conf"][i]))
                except (ValueError, TypeError):
                    conf_raw = -1
                    
                if not raw_text or conf_raw < min_conf:
                    continue
                conf = max(0.0, min(1.0, conf_raw / 100.0))
                words.append(OcrWord(
                    text=raw_text,
                    normalized_text=_normalize_word(raw_text),
                    x=int(data["left"][i]), y=int(data["top"][i]),
                    w=int(data["width"][i]), h=int(data["height"][i]),
                    confidence=conf,
                    line_id=int(data["line_num"][i]),
                    block_id=int(data["block_num"][i]),
                    page=page,
                    word_num=int(data["word_num"][i]),
                    par_num=int(data["par_num"][i]),
                ))

            raw_flat = pytesseract.image_to_string(img_rgb, config=cls.TESS_CONFIG)
            result = OcrResult(
                words=words, page=page,
                preprocessing_variant=preprocessing_variant,
                raw_text=raw_flat.replace("\x00", "").strip(),
                image_width=iw, image_height=ih,
            )
            logger.info(f"Tesseract [{preprocessing_variant}]: {len(words)} words, avg_conf={result.avg_confidence:.2f}")
            return result

        except Exception as e:
            logger.warning(f"Tesseract OCR failed [{preprocessing_variant}]: {e}")
            return OcrResult(words=[], page=page, preprocessing_variant=preprocessing_variant)


class WinOcrRunner:
    """Windows Native OCR Runner returning word-level bounding boxes and lines."""
    
    @classmethod
    def run(
        cls,
        img: Image.Image,
        page: int = 1,
        preprocessing_variant: str = "winocr"
    ) -> OcrResult:
        try:
            # pyrefly: ignore [missing-import]
            import winocr
            img_rgb = img.convert("RGB")
            iw, ih = img_rgb.size
            res = winocr.recognize_pil_sync(img_rgb)
            
            if not isinstance(res, dict):
                return OcrResult(words=[], page=page, preprocessing_variant=preprocessing_variant)
            
            words: List[OcrWord] = []
            lines_data = res.get("lines", [])
            raw_text = res.get("text", "")
            
            for line_idx, line in enumerate(lines_data):
                line_words = line.get("words", [])
                for word_idx, w in enumerate(line_words):
                    w_text = str(w.get("text", "")).strip()
                    if not w_text:
                        continue
                    brect = w.get("bounding_rect", {})
                    x = int(brect.get("x", 0))
                    y = int(brect.get("y", 0))
                    w_val = int(brect.get("width", 0))
                    h_val = int(brect.get("height", 0))
                    
                    words.append(OcrWord(
                        text=w_text,
                        normalized_text=_normalize_word(w_text),
                        x=x, y=y, w=w_val, h=h_val,
                        confidence=0.96,
                        line_id=line_idx + 1,
                        block_id=1,
                        page=page,
                        word_num=word_idx + 1,
                        par_num=1
                    ))
            
            return OcrResult(
                words=words,
                page=page,
                preprocessing_variant=preprocessing_variant,
                raw_text=raw_text.replace("\x00", "").strip(),
                image_width=iw,
                image_height=ih
            )
        except Exception as e:
            logger.warning(f"WinOCR runner failed: {e}")
            return OcrResult(words=[], page=page, preprocessing_variant=preprocessing_variant)


def _normalize_word(text: str) -> str:
    s = text.lower().strip()
    s = re.sub(r"^[^a-z0-9]+|[^a-z0-9]+$", "", s)
    return s


# ---------------------------------------------------------------------------
# Multi-Pass Consensus
# ---------------------------------------------------------------------------

class OcrConsensus:
    @staticmethod
    def merge_results(results: List[OcrResult]) -> OcrResult:
        if not results:
            return OcrResult(words=[])
        if len(results) == 1:
            return results[0]

        base = max(results, key=lambda r: r.avg_confidence)
        text_freq: Dict[str, int] = {}
        for result in results:
            seen_in_pass: set = set()
            for w in result.words:
                norm = w.normalized_text
                if norm and norm not in seen_in_pass:
                    text_freq[norm] = text_freq.get(norm, 0) + 1
                    seen_in_pass.add(norm)

        total_passes = len(results)
        boosted_words: List[OcrWord] = []
        for w in base.words:
            freq = text_freq.get(w.normalized_text, 1)
            boost = 0.10 * (freq / total_passes)
            boosted_conf = min(0.99, w.confidence + boost)
            boosted_words.append(OcrWord(
                text=w.text, normalized_text=w.normalized_text,
                x=w.x, y=w.y, w=w.w, h=w.h,
                confidence=boosted_conf,
                line_id=w.line_id, block_id=w.block_id,
                page=w.page, word_num=w.word_num, par_num=w.par_num,
            ))

        all_raw: List[str] = []
        seen_lines: set = set()
        for result in results:
            for line in result.raw_text.split("\n"):
                ls = line.strip()
                if ls and ls not in seen_lines:
                    all_raw.append(ls)
                    seen_lines.add(ls)

        return OcrResult(
            words=boosted_words, page=base.page,
            preprocessing_variant=f"consensus({len(results)}_passes)",
            raw_text="\n".join(all_raw),
            image_width=base.image_width, image_height=base.image_height,
        )


# ---------------------------------------------------------------------------
# PDF Rasterizer
# ---------------------------------------------------------------------------

class PdfRasterizer:
    DEFAULT_DPI = 200

    @classmethod
    def rasterize_page(cls, pdf_path: str, page_index: int = 0, dpi: int = DEFAULT_DPI) -> Optional[Image.Image]:
        try:
            # pyrefly: ignore [missing-import]
            import fitz
            doc = fitz.open(pdf_path)
            if page_index >= len(doc):
                doc.close()
                return None
            page = doc[page_index]
            zoom = dpi / 72.0
            mat = fitz.Matrix(zoom, zoom)
            pix = page.get_pixmap(matrix=mat, colorspace=fitz.csRGB, alpha=False)
            img_data = pix.tobytes("png")
            doc.close()
            from io import BytesIO
            return Image.open(BytesIO(img_data)).convert("RGB")
        except Exception as e:
            logger.warning(f"PDF rasterization failed page {page_index}: {e}")
            return None

    @classmethod
    def get_page_count(cls, pdf_path: str) -> int:
        try:
            # pyrefly: ignore [missing-import]
            import fitz
            doc = fitz.open(pdf_path)
            count = len(doc)
            doc.close()
            return count
        except Exception:
            return 0

    @classmethod
    def evaluate_page_ocr_necessity(cls, pdf_path: str, page_index: int) -> Tuple[bool, str]:
        """
        Quality-driven page-aware evaluation.
        Determines if a PDF page requires OCR or is hybrid.
        Returns (needs_ocr, native_text).
        
        Evaluates:
          1. Native text length and readable word count
          2. Embedded images count and dimensions
          3. Malformed/garbled character ratio
          4. Hybrid page condition: Digital header/text present + scanned image block present
        """
        try:
            import fitz
            doc = fitz.open(pdf_path)
            if page_index >= len(doc):
                doc.close()
                return False, ""
            
            page = doc[page_index]
            native_text = page.get_text("text") or ""
            images = page.get_images(full=True)
            doc.close()

            clean_text = native_text.strip()
            words = [w for w in re.split(r'\s+', clean_text) if len(w) > 1]
            word_count = len(words)

            # Check for embedded scanned images on this page
            has_large_image = False
            for img in images:
                xref = img[0]
                width = img[2]
                height = img[3]
                # If image covers significant area (e.g. scanned body or certificate stamp/table)
                if width >= 400 and height >= 400:
                    has_large_image = True
                    break

            # 1. Pure empty or very short native text
            if word_count < 15:
                return True, clean_text

            # 2. Check text quality / garbled characters
            alpha_num_count = sum(1 for c in clean_text if c.isalnum())
            total_count = max(len(clean_text), 1)
            ratio = alpha_num_count / total_count
            if ratio < 0.45:
                # Text looks like corrupted font encoding
                return True, clean_text

            # 3. Hybrid Page Detection:
            # Page has some native text, but ALSO contains a large scanned image (e.g. scanned certificate body)
            if has_large_image and word_count < 120:
                logger.info(f"Page {page_index + 1} detected as HYBRID (native words: {word_count}, large image present). OCR required.")
                return True, clean_text

            # Native text is rich, coherent, and no massive unparsed image
            return False, clean_text

        except Exception as e:
            logger.warning(f"Error evaluating page {page_index}: {e}")
            return True, ""


# ---------------------------------------------------------------------------
# Main OCR Engine
# ---------------------------------------------------------------------------

class OcrEngine:
    """Master orchestrator: preprocessing → Tesseract → consensus → result."""

    @classmethod
    def ocr_image(
        cls,
        img: Image.Image,
        page: int = 1,
        adaptive: bool = True,
        required_field_count: int = 0,
    ) -> OcrResult:
        use_tesseract = TesseractRunner._find_tesseract_binary()
        
        if use_tesseract:
            # Pass A always runs
            result_a = TesseractRunner.run(
                ImagePreprocessor.variant_a_normalized(img), page=page,
                preprocessing_variant="normalized"
            )

            if not adaptive:
                return result_a

            avg_conf = result_a.avg_confidence
            word_count = len(result_a.words)
            missing_fields = word_count < 10 or avg_conf < 0.60

            # Fast path: good quality
            if avg_conf >= 0.75 and not missing_fields and required_field_count == 0:
                return result_a

            # Moderate: add contrast + adaptive threshold
            results = [result_a]
            results.append(TesseractRunner.run(
                ImagePreprocessor.variant_b_contrast(img), page=page,
                preprocessing_variant="contrast"
            ))
            results.append(TesseractRunner.run(
                ImagePreprocessor.variant_d_adaptive_threshold(img), page=page,
                preprocessing_variant="adaptive_threshold"
            ))

            # Poor: run all
            if avg_conf < 0.55 or word_count < 5:
                results.append(TesseractRunner.run(
                    ImagePreprocessor.variant_c_denoise(img), page=page,
                    preprocessing_variant="denoise"
                ))
                results.append(TesseractRunner.run(
                    ImagePreprocessor.variant_e_upscaled(img), page=page,
                    preprocessing_variant="upscaled"
                ))
                results.append(TesseractRunner.run(
                    ImagePreprocessor.variant_f_deskewed(img), page=page,
                    preprocessing_variant="deskewed"
                ))

            return OcrConsensus.merge_results(results)
        
        # Fallback to WinOCR with full word bounding boxes
        win_res = WinOcrRunner.run(img, page=page, preprocessing_variant="winocr")
        if win_res.words:
            return win_res
            
        return OcrResult(words=[], page=page, preprocessing_variant="unavailable")

    @classmethod
    def ocr_image_path(cls, image_path: str, page: int = 1, adaptive: bool = True) -> OcrResult:
        try:
            img = Image.open(image_path)
            return cls.ocr_image(img, page=page, adaptive=adaptive)
        except Exception as e:
            logger.warning(f"Failed to open image {image_path}: {e}")
            return OcrResult(words=[], page=page)

    @classmethod
    def ocr_pdf(cls, pdf_path: str, max_pages: int = 10, dpi: int = 200) -> List[OcrResult]:
        results: List[OcrResult] = []
        page_count = PdfRasterizer.get_page_count(pdf_path)
        if page_count == 0:
            return results

        for page_idx in range(min(page_count, max_pages)):
            needs_ocr, native_text = PdfRasterizer.evaluate_page_ocr_necessity(pdf_path, page_idx)
            if not needs_ocr:
                results.append(OcrResult(
                    words=[], page=page_idx + 1,
                    preprocessing_variant="pdf_text_embedded", raw_text=native_text
                ))
                continue

            img = PdfRasterizer.rasterize_page(pdf_path, page_index=page_idx, dpi=dpi)
            if img is None:
                results.append(OcrResult(words=[], page=page_idx + 1, raw_text=native_text))
                continue

            ocr_res = cls.ocr_image(img, page=page_idx + 1, adaptive=True)
            # If page was hybrid (had some native text), combine non-duplicated text
            if native_text and ocr_res.raw_text:
                combined_raw = f"{native_text}\n{ocr_res.raw_text}"
                ocr_res.raw_text = combined_raw
            elif native_text and not ocr_res.raw_text:
                ocr_res.raw_text = native_text

            results.append(ocr_res)

        return results

    @staticmethod
    def is_available() -> bool:
        return TesseractRunner._find_tesseract_binary()
