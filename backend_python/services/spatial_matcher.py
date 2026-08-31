"""
Spatial Matcher — Layout-Independent Geometry & Spatial Matching
================================================================
Provides:
  - OcrLine reconstruction from OcrWord bounding boxes
  - Document region detection (header, body, totals, footer)
  - Label bounding box locator using exact, normalized, and fuzzy alias matching
  - Candidate generation:
      * Right of label on same visual line
      * Directly below label (next line / vertically aligned)
      * Columnar / table cell lookup below header
  - Relative spatial scoring (independent of absolute resolution / DPI)
  - Competing candidate margin calculation

100% Local. Offline. Zero paid APIs.
"""

import re
import math
import logging
from dataclasses import dataclass, field as dc_field
from typing import List, Optional, Tuple, Dict, Any

from .ocr_engine import OcrWord, OcrResult

logger = logging.getLogger(__name__)

try:
    # pyrefly: ignore [missing-import]
    from rapidfuzz import fuzz
    HAS_RAPIDFUZZ = True
except ImportError:
    HAS_RAPIDFUZZ = False


# ---------------------------------------------------------------------------
# Data Models
# ---------------------------------------------------------------------------

@dataclass
class OcrLine:
    """A reconstructed visual text line consisting of ordered OCR words."""
    line_id: int
    words: List[OcrWord]
    page: int = 1
    x: int = 0
    y: int = 0
    w: int = 0
    h: int = 0
    text: str = ""
    normalized_text: str = ""

    def __post_init__(self):
        if self.words:
            self.x = min(w.x for w in self.words)
            self.y = min(w.y for w in self.words)
            max_r = max(w.right for w in self.words)
            max_b = max(w.bottom for w in self.words)
            self.w = max_r - self.x
            self.h = max_b - self.y
            self.words.sort(key=lambda item: item.x)
            self.text = " ".join(w.text for w in self.words)
            self.normalized_text = " ".join(w.normalized_text for w in self.words if w.normalized_text)

    @property
    def cx(self) -> float:
        return self.x + self.w / 2.0

    @property
    def cy(self) -> float:
        return self.y + self.h / 2.0

    @property
    def right(self) -> int:
        return self.x + self.w

    @property
    def bottom(self) -> int:
        return self.y + self.h


@dataclass
class SpatialCandidate:
    """A candidate value extracted using spatial layout awareness."""
    value: str
    field_key: str
    matched_label: str
    direction: str             # "same_line_right", "below_label", "table_cell", "prefix_free"
    spatial_score: float       # 0.0 - 1.0
    ocr_confidence: float      # 0.0 - 1.0
    raw_words: List[OcrWord]
    line: Optional[OcrLine] = None
    distance_px: float = 0.0
    metadata: Dict[str, Any] = dc_field(default_factory=dict)


# ---------------------------------------------------------------------------
# Line Reconstructor
# ---------------------------------------------------------------------------

class LineReconstructor:
    """Groups words into unified horizontal visual lines using relative geometry."""

    @classmethod
    def reconstruct(cls, words: List[OcrWord]) -> List[OcrLine]:
        if not words:
            return []

        # Filter invalid words
        valid_words = [w for w in words if w.text and w.h > 0 and w.w > 0]
        if not valid_words:
            return []

        # Compute median word height to make tolerances resolution-independent
        heights = sorted(w.h for w in valid_words)
        median_h = heights[len(heights) // 2] if heights else 15
        y_tolerance = max(4.0, median_h * 0.55)

        # Sort words primarily by top coordinate y, secondarily by x
        sorted_words = sorted(valid_words, key=lambda w: (w.page, w.y, w.x))

        grouped_lines: List[List[OcrWord]] = []
        for word in sorted_words:
            assigned = False
            for line_group in grouped_lines:
                if line_group[0].page != word.page:
                    continue
                # Check center-y difference with existing line group
                group_cy = sum(w.cy for w in line_group) / len(line_group)
                if abs(word.cy - group_cy) <= y_tolerance:
                    line_group.append(word)
                    assigned = True
                    break
            if not assigned:
                grouped_lines.append([word])

        lines: List[OcrLine] = []
        for idx, group in enumerate(grouped_lines):
            lines.append(OcrLine(line_id=idx + 1, words=group, page=group[0].page))

        # Sort lines by (page, y)
        lines.sort(key=lambda l: (l.page, l.y))
        return lines


# ---------------------------------------------------------------------------
# Document Region Analyzer
# ---------------------------------------------------------------------------

class RegionAnalyzer:
    """Segments document lines into structural zones (Header, Body, Totals, Footer)."""

    @classmethod
    def assign_regions(cls, lines: List[OcrLine], doc_height: int) -> Dict[str, List[OcrLine]]:
        if not lines:
            return {"header": [], "body": [], "totals": [], "footer": []}

        h = float(doc_height) if doc_height > 0 else float(max(l.bottom for l in lines))
        if h <= 0:
            h = 1000.0

        header_lines: List[OcrLine] = []
        body_lines: List[OcrLine] = []
        totals_lines: List[OcrLine] = []
        footer_lines: List[OcrLine] = []

        for line in lines:
            rel_y = line.cy / h
            if rel_y <= 0.28:
                header_lines.append(line)
            elif rel_y >= 0.88:
                footer_lines.append(line)
            elif rel_y >= 0.65:
                totals_lines.append(line)
                body_lines.append(line)
            else:
                body_lines.append(line)

        return {
            "header": header_lines,
            "body": body_lines,
            "totals": totals_lines,
            "footer": footer_lines
        }


# ---------------------------------------------------------------------------
# Spatial Matcher Core
# ---------------------------------------------------------------------------

class SpatialMatcher:
    """Finds field values relative to their detected labels across varying document layouts."""

    @classmethod
    def find_label_in_lines(
        cls,
        aliases: List[str],
        lines: List[OcrLine],
        min_fuzzy_score: float = 80.0
    ) -> List[Tuple[OcrLine, List[OcrWord], str, float]]:
        """
        Locates candidate label occurrences in document lines.
        Returns: [(OcrLine, matched_label_words, matched_alias, score)]
        """
        results: List[Tuple[OcrLine, List[OcrWord], str, float]] = []

        for alias in aliases:
            norm_alias = re.sub(r'[^a-z0-9]+', ' ', alias.lower()).strip()
            if not norm_alias:
                continue

            for line in lines:
                norm_line = re.sub(r'[^a-z0-9]+', ' ', line.text.lower()).strip()

                # 1. Exact or Substring match
                if norm_alias in norm_line:
                    matched_words = cls._find_words_matching_alias(line.words, norm_alias)
                    results.append((line, matched_words, alias, 1.0))
                    continue

                # 2. Fuzzy match via RapidFuzz if available
                if HAS_RAPIDFUZZ and len(norm_alias) >= 4:
                    score = fuzz.partial_ratio(norm_alias, norm_line)
                    if score >= min_fuzzy_score:
                        matched_words = cls._find_words_matching_alias(line.words, norm_alias)
                        results.append((line, matched_words, alias, score / 100.0))

        # Sort by match score descending
        results.sort(key=lambda item: item[3], reverse=True)
        return results

    @classmethod
    def _find_words_matching_alias(cls, line_words: List[OcrWord], norm_alias: str) -> List[OcrWord]:
        alias_tokens = norm_alias.split()
        matched: List[OcrWord] = []
        for w in line_words:
            w_norm = re.sub(r'[^a-z0-9]+', '', w.text.lower())
            if any(tok in w_norm or w_norm in tok for tok in alias_tokens if len(tok) >= 2):
                matched.append(w)
        return matched if matched else line_words[:1]

    @classmethod
    def extract_candidates_for_label(
        cls,
        line: OcrLine,
        label_words: List[OcrWord],
        all_lines: List[OcrLine],
        field_key: str,
        max_dist_same_line: float = 600.0
    ) -> List[SpatialCandidate]:
        """
        Extracts candidate values associated with a found label using:
        Direction A: Same line, to the right of label
        Direction B: Below label (next 1-3 lines)
        """
        candidates: List[SpatialCandidate] = []
        if not label_words:
            return candidates

        label_right = max(w.right for w in label_words)
        label_bottom = max(w.bottom for w in label_words)
        label_left = min(w.x for w in label_words)
        label_cy = sum(w.cy for w in label_words) / len(label_words)
        median_h = max(w.h for w in label_words) if label_words else 15
        label_text = " ".join(w.text for w in label_words)

        # -------------------------------------------------------------------
        # Direction A: Same Line Right
        # -------------------------------------------------------------------
        right_words = [
            w for w in line.words
            if w.x >= (label_right - 4) and w not in label_words
        ]
        if right_words:
            # Filter out separator tokens like ":", "-", "="
            clean_right = [w for w in right_words if w.text.strip() not in [":", "-", "=", "–", "—", "."]]
            if clean_right:
                val_text = " ".join(w.text for w in clean_right)
                dist = clean_right[0].x - label_right
                avg_ocr_conf = sum(w.confidence for w in clean_right) / len(clean_right)
                # Distance penalty (relative to line height)
                dist_penalty = min(0.15, (dist / max(1.0, median_h * 15.0)) * 0.15)
                spatial_score = max(0.60, 0.95 - dist_penalty)

                candidates.append(SpatialCandidate(
                    value=val_text.strip(),
                    field_key=field_key,
                    matched_label=label_text,
                    direction="same_line_right",
                    spatial_score=round(spatial_score, 3),
                    ocr_confidence=round(avg_ocr_conf, 3),
                    raw_words=clean_right,
                    line=line,
                    distance_px=dist,
                    metadata={"layout": "horizontal"}
                ))

        # -------------------------------------------------------------------
        # Direction B: Directly Below Label (Next Line)
        # -------------------------------------------------------------------
        line_idx = -1
        for i, l in enumerate(all_lines):
            if l.line_id == line.line_id and l.page == line.page:
                line_idx = i
                break

        if line_idx >= 0 and line_idx + 1 < len(all_lines):
            for offset in range(1, min(4, len(all_lines) - line_idx)):
                next_l = all_lines[line_idx + offset]
                if next_l.page != line.page:
                    break

                # Words vertically aligned with the label or starting near label_left
                aligned_words = [
                    w for w in next_l.words
                    if (abs(w.x - label_left) <= median_h * 4.0 or
                        (w.x >= label_left - 10 and w.right <= label_right + median_h * 8.0))
                ]
                # If entire next line is relatively short, consider all of it
                if not aligned_words and len(next_l.words) <= 4:
                    aligned_words = next_l.words

                if aligned_words:
                    clean_below = [w for w in aligned_words if w.text.strip() not in [":", "-", "=", "–", "—", "."]]
                    if clean_below:
                        val_text = " ".join(w.text for w in clean_below)
                        vert_dist = next_l.y - label_bottom
                        avg_ocr_conf = sum(w.confidence for w in clean_below) / len(clean_below)
                        vert_penalty = 0.08 * (offset - 1)
                        spatial_score = max(0.55, 0.88 - vert_penalty)

                        candidates.append(SpatialCandidate(
                            value=val_text.strip(),
                            field_key=field_key,
                            matched_label=label_text,
                            direction="below_label",
                            spatial_score=round(spatial_score, 3),
                            ocr_confidence=round(avg_ocr_conf, 3),
                            raw_words=clean_below,
                            line=next_l,
                            distance_px=vert_dist,
                            metadata={"layout": "vertical", "line_offset": offset}
                        ))

        return candidates
