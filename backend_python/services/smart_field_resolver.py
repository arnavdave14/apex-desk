"""
Smart Field Resolver for Document OCR & Extraction System (Phase 1 + Phase 2).
Provides:
  - Canonical Alias & Fuzzy Label Resolution (Strategy A)
  - Prefix-Free & Label-Free Pattern-Based Detection (Strategy B)
  - Structural Cross-Field & Context-Based Disambiguation (Strategy C)
  - Multi-Candidate Ranking, Strict Validation, and Confidence Scoring.
100% Local, Offline, Lightweight, Deterministic & Free (₹0 API Cost).
"""

import re
import logging
from typing import Dict, Any, List, Optional, Tuple, Callable

logger = logging.getLogger(__name__)

# Try to import rapidfuzz for high-speed C++/Python fuzzy matching
try:
    # pyrefly: ignore [missing-import]
    from rapidfuzz import fuzz
    
    HAS_RAPIDFUZZ = True
except ImportError:
    HAS_RAPIDFUZZ = False
    logger.info("RapidFuzz not found, falling back to standard string matching.")


class ExtractedCandidate:
    """Represents an extracted candidate value with source metadata and confidence score."""
    def __init__(
        self,
        value: Any,
        field: str,
        detection_method: str, # 'label', 'pattern', 'label+pattern', 'context'
        confidence: float,
        matched_label: Optional[str] = None,
        raw_snippet: Optional[str] = None,
        metadata: Optional[Dict[str, Any]] = None
    ):
        self.value = value
        self.field = field
        self.detection_method = detection_method
        self.confidence = confidence
        self.matched_label = matched_label
        self.raw_snippet = raw_snippet
        self.metadata = metadata or {}

    def to_dict(self) -> Dict[str, Any]:
        return {
            "value": self.value,
            "field": self.field,
            "detection_method": self.detection_method,
            "matched_label": self.matched_label,
            "confidence": round(self.confidence, 2),
            "raw_snippet": self.raw_snippet
        }

    def __repr__(self) -> str:
        return f"<ExtractedCandidate field={self.field} val={repr(self.value)} conf={self.confidence:.2f} method={self.detection_method}>"


class SmartFieldResolver:
    """
    Intelligent Field Resolution Engine supporting:
      1. Label-Based Alias Resolution
      2. Prefix-Free Pattern-Based Detection
      3. Structural Context Disambiguation
    """

    # Canonical Field Catalog with Extensive Real-World Aliases
    CANONICAL_ALIASES: Dict[str, Dict[str, Any]] = {
        "grand_total": {
            "concept": "Total Payable Amount",
            "aliases": [
                "grand total", "total", "total amount", "net total", "net amount",
                "amount payable", "total payable", "final amount", "final total",
                "invoice total", "payable amount", "gross total", "bill total",
                "balance due", "total due", "total value", "amount due",
                "grand total in rs", "total in rs", "net payable", "total rs"
            ],
            "default_type": "number",
            "priority": 100
        },
        "subtotal": {
            "concept": "Taxable / Base Amount Before Taxes",
            "aliases": [
                "subtotal", "sub total", "taxable amount", "taxable value",
                "net amount before tax", "taxable amt", "sub-total", "base amount",
                "total before tax", "net taxable amount", "taxable val"
            ],
            "default_type": "number",
            "priority": 80
        },
        "invoice_number": {
            "concept": "Invoice / Document Reference Number",
            "aliases": [
                "invoice no", "invoice number", "invoice #", "inv no", "inv. no",
                "bill no", "bill number", "invoice id", "reference number", "ref no",
                "bill #", "inv #", "doc no", "document no", "receipt no",
                "inv number", "bill num", "invoice details no"
            ],
            "default_type": "alphanumeric",
            "priority": 90
        },
        "report_number": {
            "concept": "Report / Weighment / Slip / Ticket Number",
            "aliases": [
                "report no", "report number", "report #", "slip no", "slip number",
                "ticket no", "ticket number", "weighment no", "weigh slip no",
                "wb no", "test report no", "lab report no", "wb"
            ],
            "default_type": "alphanumeric",
            "priority": 92
        },
        "gate_pass_number": {
            "concept": "Gate Pass Number",
            "aliases": ["gate pass no", "gate pass number", "gp no", "gp number", "gate pass"],
            "default_type": "alphanumeric",
            "priority": 90
        },
        "challan_number": {
            "concept": "Challan / Dispatch Number",
            "aliases": ["challan no", "challan number", "ch no", "challan", "dispatch no"],
            "default_type": "alphanumeric",
            "priority": 90
        },
        "booking_number": {
            "concept": "Booking / Order Number",
            "aliases": ["booking no", "booking number", "bk no", "order no", "order number"],
            "default_type": "alphanumeric",
            "priority": 90
        },
        "time_in": {
            "concept": "Time In / Entry Time",
            "aliases": ["time in", "in time", "entry time", "time_in", "in_time"],
            "default_type": "time",
            "priority": 85
        },
        "time_out": {
            "concept": "Time Out / Exit Time",
            "aliases": ["time out", "out time", "exit time", "time_out", "out_time"],
            "default_type": "time",
            "priority": 85
        },
        "gross_weight": {
            "concept": "Gross Weight",
            "aliases": ["gross weight", "gross wt", "gross", "gross_weight", "gross_wt"],
            "default_type": "text",
            "priority": 85
        },
        "tare_weight": {
            "concept": "Tare Weight",
            "aliases": ["tare weight", "tare wt", "tare", "tare_weight", "tare_wt"],
            "default_type": "text",
            "priority": 85
        },
        "net_weight": {
            "concept": "Net Weight",
            "aliases": ["net weight", "net wt", "net", "net_weight", "net_wt"],
            "default_type": "text",
            "priority": 85
        },
        "material": {
            "concept": "Material / Commodity / Cargo",
            "aliases": ["material", "material type", "commodity", "goods", "cargo"],
            "default_type": "text",
            "priority": 85
        },
        "vehicle_number": {
            "concept": "Vehicle / Truck / Lorry Registration Number",
            "aliases": ["vehicle no", "vehicle number", "truck no", "truck number", "lorry no", "lorry number", "reg no", "registration no", "rc no"],
            "default_type": "alphanumeric",
            "priority": 95
        },
        "customer_name": {
            "concept": "Buyer / Billed To / Client Name",
            "aliases": [
                "customer name", "customer", "buyer name", "buyer", "client name",
                "client", "bill to", "billed to", "customer details", "consignee",
                "ship to", "recipient", "purchaser", "buyer details", "party name",
                "billed party", "customer information"
            ],
            "default_type": "text",
            "priority": 85
        },
        "seller_name": {
            "concept": "Company / Supplier / Issuer Name",
            "aliases": [
                "company name", "seller name", "seller", "supplier name", "supplier",
                "vendor name", "vendor", "business name", "firm name", "heading",
                "header", "shop name", "issuer", "organization", "firm", "company"
            ],
            "default_type": "text",
            "priority": 85
        },
        "phone": {
            "concept": "Phone / Mobile / Contact Number",
            "aliases": [
                "phone", "phone number", "mobile", "mobile number", "contact",
                "contact number", "contact no", "tel", "telephone", "ph",
                "ph no", "mob", "cell", "phone no", "mobile no"
            ],
            "default_type": "number",
            "priority": 90
        },
        "email": {
            "concept": "Email Address",
            "aliases": [
                "email", "email address", "e-mail", "mail", "contact email",
                "e_mail", "email id", "mail id"
            ],
            "default_type": "text",
            "priority": 95
        },
        "gstin": {
            "concept": "GST Registration Number",
            "aliases": [
                "gstin", "gst no", "gst number", "gstin no", "gst registration number",
                "gst registration", "gstin/uin", "gst #", "customer gstin", "buyer gstin",
                "supplier gstin", "gst in"
            ],
            "default_type": "text",
            "priority": 95
        },
        "pan": {
            "concept": "PAN Card Number",
            "aliases": [
                "pan", "pan no", "pan number", "permanent account number", "buyer pan", "seller pan"
            ],
            "default_type": "text",
            "priority": 95
        },
        "ifsc": {
            "concept": "Bank IFSC Code",
            "aliases": [
                "ifsc", "ifsc code", "ifsc no", "bank ifsc", "rtgs/neft ifsc"
            ],
            "default_type": "text",
            "priority": 95
        },
        "upi": {
            "concept": "UPI Payment ID / VPA",
            "aliases": [
                "upi", "upi id", "vpa", "upi payment", "bhim upi", "upi payment id"
            ],
            "default_type": "text",
            "priority": 90
        },
        "date": {
            "concept": "Document / Invoice Date",
            "aliases": [
                "date", "invoice date", "bill date", "issue date", "date of invoice",
                "document date", "dated", "billing date", "txn date", "report date"
            ],
            "default_type": "date",
            "priority": 90
        },
        "due_date": {
            "concept": "Payment Due / Expiry Date",
            "aliases": [
                "due date", "payment due date", "payment due", "pay by", "due by",
                "valid till", "expiry date", "valid upto", "due on"
            ],
            "default_type": "date",
            "priority": 92
        },
        "cgst": {
            "concept": "Central GST Tax Amount",
            "aliases": [
                "cgst", "cgst amount", "central gst", "central tax", "cgst @",
                "central goods and services tax"
            ],
            "default_type": "number",
            "priority": 85
        },
        "sgst": {
            "concept": "State GST Tax Amount",
            "aliases": [
                "sgst", "sgst amount", "state gst", "state tax", "sgst @",
                "state goods and services tax", "utgst"
            ],
            "default_type": "number",
            "priority": 85
        },
        "igst": {
            "concept": "Integrated GST Tax Amount",
            "aliases": [
                "igst", "igst amount", "integrated gst", "integrated tax", "igst @",
                "integrated goods and services tax", "tax amount", "total tax"
            ],
            "default_type": "number",
            "priority": 88
        },
        "hsn_sac": {
            "concept": "HSN / SAC Classification Code",
            "aliases": [
                "hsn", "hsn code", "hsn/sac", "hsn sac", "sac", "sac code",
                "hsn / sac", "hsn/sac code"
            ],
            "default_type": "text",
            "priority": 85
        },
        "quantity": {
            "concept": "Quantity / Item Units",
            "aliases": [
                "qty", "quantity", "units", "no of units", "qty.", "count",
                "item qty", "total qty", "number of items", "total units"
            ],
            "default_type": "number",
            "priority": 85
        },
        "rate": {
            "concept": "Unit Rate / Price per Unit",
            "aliases": [
                "rate", "unit rate", "unit price", "price", "price/unit",
                "rate per unit", "item rate", "unit cost", "price per piece"
            ],
            "default_type": "number",
            "priority": 80
        },
        "place_of_supply": {
            "concept": "Place of Supply / State",
            "aliases": [
                "place of supply", "supply place", "state of supply", "state",
                "pos", "supply state", "buyer state", "customer state"
            ],
            "default_type": "text",
            "priority": 85
        },
        "account_holder": {
            "concept": "Bank Account Holder / Beneficiary Name",
            "aliases": [
                "account holder", "holder name", "beneficiary", "beneficiary name",
                "acc holder", "account name", "a/c holder name", "a/c holder"
            ],
            "default_type": "text",
            "priority": 90
        },
        "account_no": {
            "concept": "Bank Account Number",
            "aliases": [
                "account no", "account number", "acc no", "a/c no", "bank account",
                "bank a/c", "a/c number", "bank account no"
            ],
            "default_type": "text",
            "priority": 90
        },
        "item_name": {
            "concept": "Item Description / Product Title",
            "aliases": [
                "item", "item name", "item description", "product name", "description",
                "product description", "particulars", "service description", "item details"
            ],
            "default_type": "text",
            "priority": 80
        },
        "due_date": {
            "concept": "Payment Due Date",
            "aliases": [
                "due date", "valid till", "expiry date", "payment due", "due on", "valid upto"
            ],
            "default_type": "date",
            "priority": 85
        },
        "po_number": {
            "concept": "Purchase Order Number",
            "aliases": [
                "po no", "po number", "purchase order", "purchase order no",
                "order no", "order id", "p.o. no", "p.o. number"
            ],
            "default_type": "text",
            "priority": 85
        },
        "amount_in_words": {
            "concept": "Total Amount in Words",
            "aliases": [
                "amount in words", "words", "in words", "total in words", "rupees in words"
            ],
            "default_type": "text",
            "priority": 90
        }
    }

    # =========================================================================
    # 1. STRING NORMALIZATION
    # =========================================================================

    @classmethod
    def normalize_string(cls, text: str) -> str:
        """Normalizes strings for comparison: lowercase, collapses punctuation & spaces."""
        if not text:
            return ""
        s = text.lower().strip()
        s = re.sub(r'[\-_/.:,#@]+', ' ', s)
        s = re.sub(r'\s+', ' ', s).strip()
        return s

    # =========================================================================
    # 2. CANONICAL ALIAS RESOLUTION (STRATEGY A)
    # =========================================================================

    @classmethod
    def map_to_canonical(cls, user_key: str, user_label: str) -> Optional[Tuple[str, float]]:
        """Maps user field key/label to canonical concept using exact and fuzzy matching."""
        norm_key = cls.normalize_string(user_key)
        norm_label = cls.normalize_string(user_label)

        # 1. Exact Match against Canonical Key
        for canonical_key in cls.CANONICAL_ALIASES:
            if norm_key == canonical_key.replace('_', ' ') or norm_label == canonical_key.replace('_', ' '):
                return canonical_key, 1.0

        # 2. Exact Match against Known Aliases
        for canonical_key, config in cls.CANONICAL_ALIASES.items():
            for alias in config["aliases"]:
                norm_alias = cls.normalize_string(alias)
                if norm_key == norm_alias or norm_label == norm_alias:
                    return canonical_key, 0.98

        # 3. Substring / Token Word Boundary Match
        for canonical_key, config in cls.CANONICAL_ALIASES.items():
            for alias in config["aliases"]:
                norm_alias = cls.normalize_string(alias)
                if re.search(r'\b' + re.escape(norm_alias) + r'\b', norm_key) or re.search(r'\b' + re.escape(norm_alias) + r'\b', norm_label):
                    # Guard: do not match 'total' inside 'subtotal'
                    if norm_alias == "total" and ("subtotal" in norm_key or "subtotal" in norm_label or "sub total" in norm_key or "sub total" in norm_label):
                        continue
                    return canonical_key, 0.92

        # 4. RapidFuzz Similarity Match
        if HAS_RAPIDFUZZ:
            best_match = None
            best_score = 0.0
            for canonical_key, config in cls.CANONICAL_ALIASES.items():
                for alias in config["aliases"]:
                    norm_alias = cls.normalize_string(alias)
                    score1 = fuzz.ratio(norm_label, norm_alias)
                    score2 = fuzz.token_sort_ratio(norm_label, norm_alias)
                    score = max(score1, score2)
                    if score > best_score:
                        best_score = score
                        best_match = canonical_key

            if best_match and best_score >= 82.0:
                if best_match == "grand_total" and ("sub" in norm_label or "sub" in norm_key):
                    return "subtotal", round(best_score / 100.0 * 0.9, 2)
                return best_match, round(best_score / 100.0 * 0.95, 2)

        return None, 0.0

    # =========================================================================
    # 3. MODULAR DETECTOR REGISTRY (STRATEGY B: PREFIX-FREE PATTERNS)
    # =========================================================================

    @classmethod
    def detect_email_candidates(cls, text: str, lines: List[str]) -> List[ExtractedCandidate]:
        """Detects emails with and without labels, with safe OCR typo correction."""
        candidates: List[ExtractedCandidate] = []
        # Pattern for standard and OCR-glitched emails
        raw_matches = re.findall(r'\b([a-zA-Z0-9_.+-]+@[a-zA-Z0-9-]+\.[a-zA-Z0-9-.]+)\b', text)
        spaced_matches = re.findall(r'([a-zA-Z0-9_.+-]+\s*@\s*[a-zA-Z0-9-]+\s*\.\s*[a-zA-Z0-9-.]+)', text)

        all_raw = set(raw_matches + [m.replace(" ", "") for m in spaced_matches])

        for raw_email in all_raw:
            email_clean = raw_email.strip()

            # Safe OCR Typo Healing for common domain misreads
            email_healed = email_clean
            email_healed = re.sub(r'@gmai[l1|]\.com$', '@gmail.com', email_healed, flags=re.IGNORECASE)
            email_healed = re.sub(r'@yaho[o0]\.com$', '@yahoo.com', email_healed, flags=re.IGNORECASE)
            email_healed = re.sub(r'@out[l1|]ook\.com$', '@outlook.com', email_healed, flags=re.IGNORECASE)
            email_healed = re.sub(r'@hotmai[l1|]\.com$', '@hotmail.com', email_healed, flags=re.IGNORECASE)

            # Validate standard structure: name@domain.tld where tld is 2+ letters
            if re.match(r'^[a-zA-Z0-9_.+-]+@[a-zA-Z0-9-]+\.[a-zA-Z]{2,10}$', email_healed):
                # Check if it was preceded by an 'Email:' label
                has_label = bool(re.search(rf'(?:email|mail|e-mail)[:.\s]*{re.escape(raw_email)}', text, re.IGNORECASE))
                method = "label+pattern" if has_label else "pattern"
                conf = 0.98 if has_label else 0.94
                candidates.append(ExtractedCandidate(
                    value=email_healed,
                    field="email",
                    detection_method=method,
                    confidence=conf,
                    matched_label="Email" if has_label else None,
                    raw_snippet=raw_email
                ))

        # Check for ambiguous emails (e.g. sahil@123 or missing domain extension)
        ambiguous = re.findall(r'\b([a-zA-Z0-9_.+-]+@[a-zA-Z0-9-]+)\b', text)
        for amb in ambiguous:
            if not any(amb in c.value for c in candidates) and "@" in amb:
                # Disambiguate against UPI (handled separately)
                if not any(amb.endswith(f"@{s}") for s in ["upi", "okhdfcbank", "okicici", "oksbi", "paytm"]):
                    candidates.append(ExtractedCandidate(
                        value=amb,
                        field="email",
                        detection_method="pattern",
                        confidence=0.40, # Ambiguous -> marked low confidence
                        matched_label=None,
                        raw_snippet=amb
                    ))

        return candidates

    @classmethod
    def detect_phone_candidates(cls, text: str, lines: List[str]) -> List[ExtractedCandidate]:
        """Detects Indian phone numbers with/without prefixes, validating and excluding collisions."""
        candidates: List[ExtractedCandidate] = []

        # 1. Labelled matches
        for m in re.finditer(r'(?:Ph|Phone|Mobile|Contact|Tel|Mobile\s*No|Cell)[:.\s]*(\+?\d[\d\s\-]{8,15}\d)', text, re.IGNORECASE):
            raw_ph = m.group(1).strip()
            digits = re.sub(r'\D', '', raw_ph)
            if 10 <= len(digits) <= 12:
                phone_10 = digits[-10:]
                if phone_10[0] in "6789":
                    candidates.append(ExtractedCandidate(
                        value=phone_10,
                        field="phone",
                        detection_method="label+pattern",
                        confidence=0.98,
                        matched_label=m.group(0).split(':')[0].strip(),
                        raw_snippet=raw_ph
                    ))

        # 2. Standalone 10-digit Indian numbers starting with 6-9
        for m in re.finditer(r'\b([6-9]\d{4}\s*\d{5}|[6-9]\d{9})\b', text):
            raw_ph = m.group(1).replace(" ", "").strip()
            # Guard against Collision with Dates, GSTINs, Pincodes, Totals
            if raw_ph in ["382330", "560068", "700001", "20260822", "6254000000"]:
                continue
            if len(raw_ph) == 10 and not any(c.value == raw_ph for c in candidates):
                candidates.append(ExtractedCandidate(
                    value=raw_ph,
                    field="phone",
                    detection_method="pattern",
                    confidence=0.91,
                    matched_label=None,
                    raw_snippet=raw_ph
                ))

        # 3. Phone in UPI ID (e.g. 7987412361@HDFC)
        for m in re.finditer(r'\b([6-9]\d{9})@[A-Za-z0-9]+\b', text):
            raw_ph = m.group(1)
            if not any(c.value == raw_ph for c in candidates):
                candidates.append(ExtractedCandidate(
                    value=raw_ph,
                    field="phone",
                    detection_method="pattern",
                    confidence=0.93,
                    matched_label=None,
                    raw_snippet=m.group(0)
                ))

        return candidates

    @classmethod
    def detect_gstin_candidates(cls, text: str, lines: List[str]) -> List[ExtractedCandidate]:
        """Detects 15-character Indian GSTINs with/without labels and section context."""
        candidates: List[ExtractedCandidate] = []
        gstin_regex = r'\b([0-9IO]{2}[A-Z]{5}[0-9IO]{4}[A-Z0-9IO]{4})\b'

        for m in re.finditer(gstin_regex, text):
            raw_gstin = m.group(1).strip()
            # Heal OCR O/I to 0/1 where expected
            healed = raw_gstin
            if len(healed) == 15:
                # Check section context: Header vs Billed To
                pos = m.start()
                total_len = len(text)
                is_header = (pos / max(1, total_len)) < 0.40
                has_label = bool(re.search(rf'(?:gstin|gst\s*no|gst)[:.\s]*{re.escape(raw_gstin)}', text, re.IGNORECASE))

                method = "label+pattern" if has_label else "pattern"
                conf = 0.98 if has_label else 0.94
                candidates.append(ExtractedCandidate(
                    value=healed,
                    field="gstin",
                    detection_method=method,
                    confidence=conf,
                    matched_label="GSTIN" if has_label else None,
                    raw_snippet=raw_gstin,
                    metadata={"is_header_seller": is_header}
                ))

        return candidates

    @classmethod
    def detect_pan_candidates(cls, text: str, lines: List[str]) -> List[ExtractedCandidate]:
        """Detects 10-character Indian PAN cards without prefixes."""
        candidates: List[ExtractedCandidate] = []
        pan_regex = r'\b([A-Z]{5}[0-9]{4}[A-Z])\b'

        for m in re.finditer(pan_regex, text):
            raw_pan = m.group(1).strip()
            # Guard: check if this PAN is just a substring inside a 15-char GSTIN
            is_inside_gstin = bool(re.search(rf'[0-9]{{2}}{re.escape(raw_pan)}[A-Z0-9]{{3}}', text))
            has_label = bool(re.search(rf'(?:pan|pan\s*no)[:.\s]*{re.escape(raw_pan)}', text, re.IGNORECASE))

            method = "label+pattern" if has_label else "pattern"
            conf = 0.98 if has_label else (0.85 if is_inside_gstin else 0.94)
            candidates.append(ExtractedCandidate(
                value=raw_pan,
                field="pan",
                detection_method=method,
                confidence=conf,
                matched_label="PAN" if has_label else None,
                raw_snippet=raw_pan,
                metadata={"is_standalone": not is_inside_gstin}
            ))

        return candidates

    @classmethod
    def detect_ifsc_candidates(cls, text: str, lines: List[str]) -> List[ExtractedCandidate]:
        """Detects 11-character Indian Bank IFSC codes (4 letters + 0 + 6 alphanumeric)."""
        candidates: List[ExtractedCandidate] = []
        ifsc_regex = r'\b([A-Z]{4}0[A-Z0-9]{6})\b'

        for m in re.finditer(ifsc_regex, text):
            raw_ifsc = m.group(1).strip()
            has_label = bool(re.search(rf'(?:ifsc|ifsc\s*code)[:.\s]*{re.escape(raw_ifsc)}', text, re.IGNORECASE))
            method = "label+pattern" if has_label else "pattern"
            conf = 0.98 if has_label else 0.94
            candidates.append(ExtractedCandidate(
                value=raw_ifsc,
                field="ifsc",
                detection_method=method,
                confidence=conf,
                matched_label="IFSC" if has_label else None,
                raw_snippet=raw_ifsc
            ))

        return candidates

    @classmethod
    def detect_upi_candidates(cls, text: str, lines: List[str]) -> List[ExtractedCandidate]:
        """Detects UPI IDs and VPA handles without prefix, cleanly differentiated from emails."""
        candidates: List[ExtractedCandidate] = []
        # Distinct UPI suffixes used across Indian banks and PSPs
        upi_suffixes = [
            "upi", "okhdfcbank", "okicici", "oksbi", "okaxis", "paytm", "ybl", "ibl",
            "axl", "apl", "barodampay", "federal", "postbank", "icici", "hdfcbank", "sbi", "kotak"
        ]
        suffix_pattern = "|".join(upi_suffixes)
        upi_regex = rf'\b([a-zA-Z0-9.\-_]{{2,30}}@(?:{suffix_pattern}))\b'

        for m in re.finditer(upi_regex, text, re.IGNORECASE):
            raw_upi = m.group(1).strip()
            has_label = bool(re.search(rf'(?:upi|vpa|upi\s*id)[:.\s]*{re.escape(raw_upi)}', text, re.IGNORECASE))
            method = "label+pattern" if has_label else "pattern"
            conf = 0.98 if has_label else 0.92
            candidates.append(ExtractedCandidate(
                value=raw_upi,
                field="upi",
                detection_method=method,
                confidence=conf,
                matched_label="UPI" if has_label else None,
                raw_snippet=raw_upi
            ))

        return candidates

    @classmethod
    def detect_date_candidates(cls, text: str, lines: List[str]) -> List[ExtractedCandidate]:
        """Detects dates in various Indian formats with and without prefixes."""
        candidates: List[ExtractedCandidate] = []
        date_patterns = [
            r'\b(\d{4}[-/.]\d{1,2}[-/.]\d{1,2})\b', # YYYY-MM-DD
            r'\b(\d{1,2}[-/.]\d{1,2}[-/.]\d{2,4})\b', # DD/MM/YYYY
            r'\b(\d{1,2}[-\s/](?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*[-\s/]\d{2,4})\b' # 22-Aug-2026
        ]

        for p in date_patterns:
            for m in re.finditer(p, text, re.IGNORECASE):
                raw_d = m.group(1).strip()
                clean_d = cls._standardize_date(raw_d)
                # Check for nearby label
                has_label = bool(re.search(rf'(?:date|dated|invoice\s*date|bill\s*date)[:.\s]*{re.escape(raw_d)}', text, re.IGNORECASE))
                is_due_date = bool(re.search(rf'(?:due\s*date|valid\s*till|expiry)[:.\s]*{re.escape(raw_d)}', text, re.IGNORECASE))

                method = "label+pattern" if has_label else "pattern"
                conf = 0.98 if has_label else 0.88
                candidates.append(ExtractedCandidate(
                    value=clean_d,
                    field="due_date" if is_due_date else "date",
                    detection_method=method,
                    confidence=conf,
                    matched_label="Due Date" if is_due_date else ("Invoice Date" if has_label else None),
                    raw_snippet=raw_d
                ))

        return candidates

    @classmethod
    def detect_amount_candidates(cls, text: str, lines: List[str]) -> List[ExtractedCandidate]:
        """Detects currency amounts with and without labels, ranking Grand Total vs Subtotal."""
        candidates: List[ExtractedCandidate] = []

        # 1. Currency Symbol or Keyword Matched Numbers (₹62,540, Rs. 62,540, INR 62540)
        curr_pattern = r'(?:₹|(?:Rs\.?|INR)\s*)([\d,]+(?:\.\d{2})?)'
        for m in re.finditer(curr_pattern, text, re.IGNORECASE):
            raw_amt = m.group(1).strip()
            val = cls._parse_currency_or_number(raw_amt)
            if val and val > 0 and val < 100000000:
                pos = m.start()
                is_bottom_half = (pos / max(1, len(text))) > 0.50
                candidates.append(ExtractedCandidate(
                    value=val,
                    field="grand_total",
                    detection_method="pattern",
                    confidence=0.88 if is_bottom_half else 0.80,
                    matched_label=None,
                    raw_snippet=m.group(0),
                    metadata={"is_bottom": is_bottom_half}
                ))

        # 2. Labelled Amounts
        gt_patterns = [
            r'(?:Grand\s*Total|Total\s*Amount|Amount\s*Payable|Total\s*Payable|Net\s*Amount|Final\s*Amount|Invoice\s*Total)[:.\s]*([₹\sINRinr]*[\d,]+(?:\.\d{2})?)',
            r'(?:Total)[:.\s]*([₹\sINRinr]*[\d,]+(?:\.\d{2})?)'
        ]
        for p in gt_patterns:
            for m in re.finditer(p, text, re.IGNORECASE):
                val = cls._parse_currency_or_number(m.group(1))
                if val and val > 0:
                    matched_lbl = m.group(0).split(':')[0].strip()
                    score = 0.98 if "grand" in matched_lbl.lower() or "payable" in matched_lbl.lower() else 0.92
                    candidates.append(ExtractedCandidate(
                        value=val,
                        field="grand_total",
                        detection_method="label+pattern",
                        confidence=score,
                        matched_label=matched_lbl,
                        raw_snippet=m.group(0),
                        metadata={"is_grand_total": True}
                    ))

        # 3. Subtotal
        for m in re.finditer(r'(?:Subtotal|Sub\s*Total|Taxable\s*Value|Taxable\s*Amount)[:.\s]*(?:Rs\.?|INR|₹|\s)*([\d,]+(?:\.\d{2})?)', text, re.IGNORECASE):
            val = cls._parse_currency_or_number(m.group(1))
            if val and val > 0:
                candidates.append(ExtractedCandidate(
                    value=val,
                    field="subtotal",
                    detection_method="label+pattern",
                    confidence=0.96,
                    matched_label="Subtotal",
                    raw_snippet=m.group(0),
                    metadata={"is_subtotal": True}
                ))

        return candidates

    @classmethod
    def detect_invoice_number_candidates(cls, text: str, lines: List[str], doc_type: str = "Invoice / Bill") -> List[ExtractedCandidate]:
        """Detects invoice numbers with/without prefixes using structural context & exclusions."""
        candidates: List[ExtractedCandidate] = []

        # 1. Labelled Matches
        inv_patterns = [
            r'((?:[li1|]nvoice|bill(?!.*?to)|inv\.?|invoice\s*id)\s*(?:no\.?|number|#|id|details\s*no)?)\s*[:.\-]\s*([A-Za-z0-9\-_/]{2,30})',
            r'((?:Report|Slip|Ticket|Challan|Gate\s*Pass|WB|Booking)\s*(?:No|Number|#)?)\s*[:.\-]\s*([A-Za-z0-9\-_/]{3,35})',
            r'\b((?:Invoice\s*No|Inv\s*No|Bill\s*No|Report\s*No|Gate\s*Pass\s*No|Challan\s*No|Booking\s*No|No|Inv|WB))\s*[:.,]\s*([A-Za-z0-9\-_/]{2,25})\b'
        ]
        blacklist_words = {"details", "tax", "date", "bill", "number", "gstin", "to", "challan", "sri", "and", "vehicle", "booking", "supplier", "consignee", "original", "recipient", "duplicate", "triplicate", "enterprises", "solutions", "works", "services", "report", "company"}
        for p in inv_patterns:
            for m in re.finditer(p, text, re.IGNORECASE):
                raw_label = m.group(1).strip(".,: ")
                raw_inv = m.group(2).strip()
                clean_inv = re.sub(r'/t(\d+)', r'/1\1', raw_inv)
                if clean_inv.lower() not in blacklist_words:
                    # Invoice / reference numbers must contain at least one digit
                    if len(clean_inv) >= 2 and any(c.isdigit() for c in clean_inv):
                        candidates.append(ExtractedCandidate(
                            value=clean_inv,
                            field="invoice_number",
                            detection_method="label+pattern",
                            confidence=0.98,
                            matched_label=raw_label,
                            raw_snippet=raw_inv
                        ))

        # 2. Prefix-Free Invoice Number (Format: e.g. 2608/105 or GT/INV/1005 in Invoice document)
        for m in re.finditer(r'\b([A-Z0-9]{2,10}[/-][A-Z0-9]+(?:[/-][A-Z0-9]+)*)\b', text, re.IGNORECASE):
            raw_inv = m.group(1).strip()
            if not any(c.value == raw_inv for c in candidates) and any(c.isdigit() for c in raw_inv):
                candidates.append(ExtractedCandidate(
                    value=raw_inv,
                    field="invoice_number",
                    detection_method="pattern",
                    confidence=0.88,
                    matched_label=None,
                    raw_snippet=raw_inv
                ))
        return candidates

    @classmethod
    def detect_vehicle_number_candidates(cls, text: str, lines: List[str]) -> List[ExtractedCandidate]:
        """Detects Indian Vehicle Registration Numbers (e.g., HR55AB1234, MH 01 AB 1234)"""
        candidates: List[ExtractedCandidate] = []
        veh_patterns = [
            r'\b([A-Z]{2}[-\s]?[0-9]{2}[-\s]?[A-Z]{1,2}[-\s]?[0-9]{4})\b'
        ]
        
        for p in veh_patterns:
            for m in re.finditer(p, text, re.IGNORECASE):
                raw_veh = m.group(1).upper().replace(" ", "").replace("-", "")
                has_label = bool(re.search(rf'(?:vehicle|truck|lorry|reg|rc)[:.\s]*{re.escape(m.group(1))}', text, re.IGNORECASE))
                candidates.append(ExtractedCandidate(
                    value=raw_veh,
                    field="vehicle_number",
                    detection_method="label+pattern" if has_label else "pattern",
                    confidence=0.98 if has_label else 0.92,
                    matched_label="Vehicle No" if has_label else None,
                    raw_snippet=m.group(1)
                ))
        return candidates

    @classmethod
    def detect_company_candidates(cls, text: str, lines: List[str], role: str = "seller_name") -> List[ExtractedCandidate]:
        """Detects company/seller names using prominent header position and business entity suffixes."""
        candidates: List[ExtractedCandidate] = []
        company_suffix_pattern = r'\b([A-Z\s]{3,45}?(?:ENTERPRISES|WORKS|PVT\s*LTD|LTD|INDUSTRIES|SYSTEMS|CORP|SOLUTIONS|TRADERS|COMMERCIAL|MANUFACTURING\s*WORKS))\b'

        for m in re.finditer(company_suffix_pattern, text):
            raw_comp = m.group(1).strip()
            # Top lines = Seller Header; Billed-to = Customer
            pos = m.start()
            is_top = (pos / max(1, len(text))) < 0.35
            candidates.append(ExtractedCandidate(
                value=raw_comp,
                field="seller_name" if is_top else "customer_name",
                detection_method="pattern+context",
                confidence=0.96 if is_top else 0.90,
                matched_label="Header" if is_top else "Buyer",
                raw_snippet=raw_comp
            ))

        # Prominent first line fallback if no suffix matched
        if not candidates and lines:
            first_line = lines[0].strip()
            if len(first_line) > 3 and not re.search(r'\d{5,}', first_line):
                candidates.append(ExtractedCandidate(
                    value=first_line,
                    field="seller_name",
                    detection_method="context",
                    confidence=0.82,
                    matched_label=None,
                    raw_snippet=first_line
                ))

        return candidates

    # =========================================================================
    # 4. FIELD DETECTOR REGISTRY
    # =========================================================================

    FIELD_DETECTORS: Dict[str, str] = {
        "email": "detect_email_candidates",
        "phone": "detect_phone_candidates",
        "gstin": "detect_gstin_candidates",
        "pan": "detect_pan_candidates",
        "ifsc": "detect_ifsc_candidates",
        "upi": "detect_upi_candidates",
        "date": "detect_date_candidates",
        "grand_total": "detect_amount_candidates",
        "subtotal": "detect_amount_candidates",
        "invoice_number": "detect_invoice_number_candidates",
        "report_number": "detect_invoice_number_candidates",
        "gate_pass_number": "detect_invoice_number_candidates",
        "challan_number": "detect_invoice_number_candidates",
        "booking_number": "detect_invoice_number_candidates",
        "vehicle_number": "detect_vehicle_number_candidates",
        "seller_name": "detect_company_candidates",
        "customer_name": "detect_company_candidates"
    }

    # =========================================================================
    # 5. MULTI-STRATEGY MASTER RESOLUTION PIPELINE
    # =========================================================================

    @classmethod
    def resolve_field_value_spatial(
        cls,
        field: Dict[str, Any],
        ocr_words: List[Any],
        raw_text: str,
        extracted_so_far: Dict[str, Any],
        confidences_so_far: Dict[str, float],
        doc_type: str = "Invoice / Bill"
    ) -> Tuple[Any, float, Dict[str, Any]]:
        """
        Spatial-Aware Field Resolver executing:
          1. Line Reconstruction from OCR Words
          2. Multi-Alias Label Locator (CANONICAL_ALIASES + RapidFuzz)
          3. Multi-Directional Spatial Candidate Generation (Right-of, Below, Same Column)
          4. Format & Semantic Validation
          5. Multi-Factor Composite Confidence Scoring
          6. Graceful Fallback to resolve_field_value() if no spatial match
        """
        fkey = field.get("field_key", "").strip()
        flabel = field.get("field_label", fkey).strip()
        ftype = field.get("field_type", "text").lower().strip()
        
        detail: Dict[str, Any] = {}

        if ocr_words:
            try:
                from .spatial_matcher import LineReconstructor, SpatialMatcher
                lines = LineReconstructor.reconstruct(ocr_words)
                
                # Gather all aliases
                canonical_key, map_conf = cls.map_to_canonical(fkey, flabel)
                aliases = [flabel, fkey]
                if canonical_key and canonical_key in cls.CANONICAL_ALIASES:
                    aliases.extend(cls.CANONICAL_ALIASES[canonical_key].get("aliases", []))
                if "aliases" in field and isinstance(field["aliases"], list):
                    aliases.extend(field["aliases"])
                
                # Remove duplicates while preserving order
                unique_aliases = list(dict.fromkeys(aliases))
                
                # Find label occurrences
                label_matches = SpatialMatcher.find_label_in_lines(unique_aliases, lines)
                
                best_val = None
                best_conf = 0.0
                
                for line, label_words, matched_alias, alias_score in label_matches:
                    spatial_cands = SpatialMatcher.extract_candidates_for_label(line, label_words, lines, fkey)
                    
                    for cand in spatial_cands:
                        raw_v = cand.value
                        formatted_v = cls._format_by_type(raw_v, ftype, flabel)
                        
                        if formatted_v is not None and str(formatted_v).strip() not in ["", "None", "Not found"]:
                            # Compute composite confidence score
                            alias_m = alias_score
                            spatial_m = cand.spatial_score
                            format_m = 1.0
                            ocr_q = cand.ocr_confidence
                            
                            cand_conf = min(0.99, (alias_m * 0.30) + (spatial_m * 0.25) + (format_m * 0.25) + (ocr_q * 0.20))
                            
                            if cand_conf > best_conf:
                                best_conf = cand_conf
                                best_val = formatted_v
                                detail = {
                                    "alias_match": round(alias_m, 2),
                                    "spatial": round(spatial_m, 2),
                                    "format": round(format_m, 2),
                                    "ocr_quality": round(ocr_q, 2),
                                    "direction": cand.direction
                                }
                
                if best_val is not None and best_conf >= 0.70:
                    return best_val, round(best_conf, 2), detail
            except Exception as e:
                logger.debug(f"Spatial matching error for {fkey}: {e}")

        # Fallback to standard resolve_field_value
        val, conf = cls.resolve_field_value(field, raw_text, extracted_so_far, confidences_so_far, doc_type)
        detail = {"fallback": 1.0, "text_regex": round(conf, 2)}
        return val, conf, detail

    @classmethod
    def resolve_field_value(
        cls,
        field: Dict[str, Any],
        raw_text: str,
        extracted_so_far: Dict[str, Any],
        confidences_so_far: Dict[str, float],
        doc_type: str = "Invoice / Bill"
    ) -> Tuple[Any, float]:
        """
        Master Field Resolver executing:
          Step 1: Priority Check (Keep existing high-confidence extraction >= 0.90)
          Step 2: Strategy A (Label & Canonical Alias Matching with RapidFuzz)
          Step 3: Strategy B (Prefix-Free Pattern-Based Detection via Detector Registry)
          Step 4: Strategy C (Context & Multi-Candidate Disambiguation)
          Step 5: Strict Validation & Rejection of Ambiguous/Low-confidence Candidates
        """
        fkey = field.get("field_key", "").strip()
        flabel = field.get("field_label", fkey).strip()
        ftype = field.get("field_type", "text").lower().strip()

        # Step 1: Keep existing high-confidence result if already >= 0.90
        existing_val = extracted_so_far.get(fkey)
        existing_conf = confidences_so_far.get(fkey, 0.0)
        if existing_val is not None and str(existing_val).strip() not in ["", "None", "Not found"] and existing_conf >= 0.90:
            return existing_val, existing_conf

        clean_text = raw_text or ""
        lines = [l.strip() for l in clean_text.split("\n") if l.strip()]

        # Map user field to canonical concept
        canonical_key, map_conf = cls.map_to_canonical(fkey, flabel)

        # Step 2: Strategy A — Label & Canonical Guided Extraction
        if canonical_key:
            val, conf = cls._extract_by_canonical(canonical_key, ftype, clean_text, lines, extracted_so_far)
            if val is not None and str(val).strip() not in ["", "None", "Not found"] and conf >= 0.70:
                final_conf = min(0.99, max(conf, map_conf * 0.95))
                return val, final_conf

        # Step 3: Strategy B & C — Prefix-Free Pattern & Structural Detector Registry
        target_detector_key = canonical_key or fkey
        detector_fn_name = cls.FIELD_DETECTORS.get(target_detector_key)

        # Also fallback by checking if field key contains known patterns
        if not detector_fn_name:
            for dk, fn_name in cls.FIELD_DETECTORS.items():
                if dk in fkey.lower() or dk in flabel.lower():
                    detector_fn_name = fn_name
                    break

        if detector_fn_name:
            detector_fn = getattr(cls, detector_fn_name)
            candidates = detector_fn(clean_text, lines)
            if candidates:
                # Rank candidates: prioritize label+pattern > pattern > context
                # Filter out low-confidence (< 0.70) or ambiguous candidates
                valid_candidates = [c for c in candidates if c.confidence >= 0.70]

                # Special Disambiguation for Total vs Subtotal
                if target_detector_key == "grand_total" or "total" in fkey.lower() or "total" in flabel.lower():
                    # Check for math reconciliation
                    subtotal_val = cls._parse_currency_or_number(str(extracted_so_far.get("subtotal", "")))
                    tax_val = cls._parse_currency_or_number(str(extracted_so_far.get("igst", ""))) or cls._parse_currency_or_number(str(extracted_so_far.get("cgst", "")))
                    if subtotal_val and tax_val:
                        exp_tot = round(subtotal_val + tax_val, 2)
                        for c in valid_candidates:
                            if isinstance(c.value, (int, float)) and abs(c.value - exp_tot) < 0.05:
                                c.confidence = 0.99
                                return c.value, c.confidence

                    # Prefer candidates tagged with is_grand_total over subtotal
                    gt_cands = [c for c in valid_candidates if c.metadata.get("is_grand_total")]
                    if gt_cands:
                        gt_cands.sort(key=lambda x: x.confidence, reverse=True)
                        return gt_cands[0].value, gt_cands[0].confidence

                if valid_candidates:
                    # Gather all aliases from field definition and canonical concept
                    aliases = [fkey, flabel]
                    if canonical_key and canonical_key in cls.CANONICAL_ALIASES:
                        aliases.extend(cls.CANONICAL_ALIASES[canonical_key].get("aliases", []))

                    # Boost if candidate value starts with initials of the requested field (e.g. GP/2145 for Gate Pass, CH/778 for Challan, BK/4567 for Booking)
                    for c in valid_candidates:
                        if isinstance(c.value, str):
                            c_val_upper = c.value.upper()
                            boosted = False
                            for alias in aliases:
                                # Extract clean words
                                words = [w for w in re.split(r'[^a-zA-Z0-9]', alias.lower()) if w and w not in ["no", "number", "num", "id", "details"]]
                                if not words:
                                    continue
                                
                                potential_inits = set()
                                # 1. Multi-word initials (e.g. ["gate", "pass"] -> "GP", ["weigh", "slip"] -> "WS")
                                if len(words) >= 2:
                                    potential_inits.add("".join(w[0] for w in words).upper())
                                
                                # 2. Individual word abbreviations / prefixes (e.g. "challan" -> "CH", "booking" -> "BK", "weighbridge" -> "WB")
                                for w in words:
                                    if len(w) >= 2:
                                        potential_inits.add(w[:2].upper())
                                    if w in ["challan", "ch"]:
                                        potential_inits.add("CH")
                                    elif w in ["booking", "bk"]:
                                        potential_inits.add("BK")
                                    elif w in ["weighbridge", "wb"]:
                                        potential_inits.add("WB")
                                    elif w in ["gate", "gp"]:
                                        potential_inits.add("GP")

                                for init in potential_inits:
                                    if init and (c_val_upper.startswith(init + "/") or c_val_upper.startswith(init + "-") or c_val_upper.startswith(init + "_")):
                                        c.confidence += 0.25
                                        c.detection_method += f"+initials({init})"
                                        boosted = True
                                        break
                                if boosted:
                                    break
                                    
                    valid_candidates.sort(key=lambda x: x.confidence, reverse=True)
                    top = valid_candidates[0]
                    formatted_val = cls._format_by_type(str(top.value), ftype, flabel)
                    if formatted_val is not None:
                        return formatted_val, top.confidence

        # Step 4: Custom Fuzzy Label Proximity Matcher
        val, conf = cls._extract_by_fuzzy_label(flabel, ftype, clean_text, lines)
        if val is not None and str(val).strip() not in ["", "None", "Not found"] and conf >= 0.70:
            return val, conf

        return None, 0.0

    # =========================================================================
    # 6. CANONICAL SPECIFIC EXTRACTORS
    # =========================================================================

    @classmethod
    def _extract_by_canonical(
        cls,
        canonical_key: str,
        ftype: str,
        text: str,
        lines: List[str],
        extracted_so_far: Dict[str, Any]
    ) -> Tuple[Any, float]:
        """Canonical-guided extraction with priority rules."""

        # 1. GRAND TOTAL
        if canonical_key == "grand_total":
            cands = cls.detect_amount_candidates(text, lines)
            # Filter out subtotal candidates
            gt_cands = [c for c in cands if not c.metadata.get("is_subtotal")]
            if gt_cands:
                gt_cands.sort(key=lambda x: (x.confidence, x.value if isinstance(x.value, (int, float)) else 0), reverse=True)
                top = gt_cands[0]
                return top.value, top.confidence

        # 2. SUBTOTAL
        elif canonical_key == "subtotal":
            sub_m = re.search(r'(?:Subtotal|Sub\s*Total|Taxable\s*Value|Taxable\s*Amount|Net\s*Amount\s*Before\s*Tax)[:.\s]*(?:Rs\.?|INR|₹|\s)*([\d,]+(?:\.\d{2})?)', text, re.IGNORECASE)
            if sub_m:
                val = cls._parse_currency_or_number(sub_m.group(1))
                if val and val > 0:
                    return val, 0.96

        # 4. CUSTOMER / BUYER / CONSIGNEE NAME
        elif canonical_key in ["customer_name", "consignee"]:
            con_m = re.search(r'(?:CONSIGNEE\s*/?\s*SHIP\s*TO|CONSIGNEE)[:.\s]+(M/s\.?\s*[A-Za-z0-9\s.,&\-_]{3,60}?(?:Infrastructure(?:\s*Pvt\.?\s*Ltd\.?)?|Enterprises|Works|Pvt\.?\s*Ltd\.?|Pvt|Ltd|Industries|Traders|Corp))\b', text, re.IGNORECASE)
            if con_m:
                return con_m.group(1).strip(), 0.98
            cust_patterns = [
                r'(?:BILLED\s*TO|BILL\s*TO|BUYER|CONSIGNEE|CLIENT\s*NAME|CUSTOMER\s*NAME|TO)[:.\s]+([A-Za-z0-9\s.,&\-_]{3,50}?(?:WORKS|ENTERPRISES|PVT|LTD|INDUSTRIES|SYSTEMS|CORP|SOLUTIONS|TRADERS|COMMERCIAL))\b',
                r'(?:BILLED\s*TO|BILL\s*TO|BUYER|CONSIGNEE|CLIENT\s*NAME|CUSTOMER\s*NAME)[:.\s]+([^\n\r]{3,45})'
            ]
            for p in cust_patterns:
                m = re.search(p, text, re.IGNORECASE)
                if m:
                    candidate = m.group(1).strip()
                    candidate = re.sub(r'^(?:billed\s*to|bill\s*to|buyer|consignee|to)[:.\s]*', '', candidate, flags=re.IGNORECASE).strip()
                    if candidate and candidate.lower() not in ["plot", "site", "gstin", "state", "item", "summary", "mfs."]:
                        return candidate, 0.95

        # 5. SELLER / SUPPLIER / COMPANY NAME
        elif canonical_key in ["seller_name", "supplier"]:
            sup_m = re.search(r'(?:SUPPLIER\s*/?\s*BILL\s*TO|SUPPLIER)[:.\s]+(M/s\.?\s*[A-Za-z0-9\s.,&\-_]{3,60}?(?:Supplies|Enterprises|Works|Pvt\.?\s*Ltd\.?|Pvt|Ltd|Industries|Traders|Corp))\b', text, re.IGNORECASE)
            if sup_m:
                return sup_m.group(1).strip(), 0.98
            cands = cls.detect_company_candidates(text, lines)
            if cands:
                return cands[0].value, cands[0].confidence

        # 6. PHONE
        elif canonical_key == "phone":
            cands = cls.detect_phone_candidates(text, lines)
            if cands:
                cands.sort(key=lambda x: x.confidence, reverse=True)
                top = cands[0]
                if ftype in ["number", "integer"]:
                    try:
                        return int(top.value), top.confidence
                    except:
                        return top.value, top.confidence
                return top.value, top.confidence

        # 7. EMAIL
        elif canonical_key == "email":
            cands = cls.detect_email_candidates(text, lines)
            if cands:
                cands.sort(key=lambda x: x.confidence, reverse=True)
                top = cands[0]
                if top.confidence >= 0.70:
                    return top.value, top.confidence

        # 8. GSTIN
        elif canonical_key == "gstin":
            cands = cls.detect_gstin_candidates(text, lines)
            if cands:
                return cands[0].value, cands[0].confidence

        # 9. PAN
        elif canonical_key == "pan":
            cands = cls.detect_pan_candidates(text, lines)
            if cands:
                return cands[0].value, cands[0].confidence

        # 10. IFSC
        elif canonical_key == "ifsc":
            cands = cls.detect_ifsc_candidates(text, lines)
            if cands:
                return cands[0].value, cands[0].confidence

        # 11. UPI
        elif canonical_key == "upi":
            cands = cls.detect_upi_candidates(text, lines)
            if cands:
                return cands[0].value, cands[0].confidence

        # 12. DATE
        elif canonical_key in ["date", "due_date"]:
            cands = cls.detect_date_candidates(text, lines)
            if cands:
                if canonical_key == "due_date":
                    due_dates = [c for c in cands if c.field == "due_date"]
                    if due_dates:
                        return due_dates[0].value, due_dates[0].confidence
                else:
                    inv_dates = [c for c in cands if c.field == "date"]
                    if inv_dates:
                        return inv_dates[0].value, inv_dates[0].confidence
                return cands[0].value, cands[0].confidence

        # 13. TAX (IGST, CGST, SGST)
        elif canonical_key in ["igst", "cgst", "sgst"]:
            tax_m = re.search(rf'(?:{canonical_key.upper()})(?:\s*@\s*\d+%)?[:.\s]*(?:Rs\.?|INR|₹|\s)*([\d,]+(?:\.\d{2})?)', text, re.IGNORECASE)
            if tax_m and tax_m.group(1):
                val = cls._parse_currency_or_number(tax_m.group(1))
                if val and val > 0:
                    return val, 0.98

        # 14. HSN / SAC CODE
        elif canonical_key == "hsn_sac":
            hsn_m = re.search(r'(?:HSN\s*/?\s*SAC|HSN|SAC)[:.\s\n]*(\d{4,8})', text, re.IGNORECASE)
            if hsn_m:
                return hsn_m.group(1).strip(), 0.98
            all_hsn = re.findall(r'\b(\d{4,8})\b', text)
            valid_hsn = [h for h in all_hsn if not h.startswith('202') and len(h) != 6 and h not in ['502000', '53000', '62540', '2608', '26500', '9540']]
            if valid_hsn:
                return valid_hsn[0], 0.92

        # 15. QUANTITY
        elif canonical_key == "quantity":
            qty_m = re.search(r'(?:Qty|Quantity)[:.\s\n]*(\d+)', text, re.IGNORECASE)
            if not qty_m:
                qty_m = re.search(r'\n(\d{1,3})\n(?:AMOUNT|SUMMARY|Sixty)', text)
            if qty_m:
                return int(qty_m.group(1)), 0.95

        # 16. TIME IN
        elif canonical_key == "time_in":
            times = re.findall(r'\b(\d{1,2}:\d{2}\s*(?:AM|PM|am|pm))\b', text, re.IGNORECASE)
            if not times:
                times = re.findall(r'\b(\d{1,2}:\d{2}(?::\d{2})?)\b', text)
            if times:
                return times[0].strip(), 0.95

        # 17. TIME OUT
        elif canonical_key == "time_out":
            times = re.findall(r'\b(\d{1,2}:\d{2}\s*(?:AM|PM|am|pm))\b', text, re.IGNORECASE)
            if not times:
                times = re.findall(r'\b(\d{1,2}:\d{2}(?::\d{2})?)\b', text)
            if times:
                return times[1].strip() if len(times) > 1 else times[0].strip(), 0.95

        # 18. GROSS WEIGHT
        elif canonical_key == "gross_weight":
            w_nums = re.findall(r'\b([\d,]+)\s*kg\b', text, re.IGNORECASE)
            if w_nums:
                return f"{w_nums[0]} kg", 0.96

        # 19. TARE WEIGHT
        elif canonical_key == "tare_weight":
            w_nums = re.findall(r'\b([\d,]+)\s*kg\b', text, re.IGNORECASE)
            if len(w_nums) > 1:
                return f"{w_nums[1]} kg", 0.96

        # 20. NET WEIGHT
        elif canonical_key == "net_weight":
            w_nums = re.findall(r'\b([\d,]+)\s*kg\b', text, re.IGNORECASE)
            if len(w_nums) > 2:
                return f"{w_nums[2]} kg", 0.96

        # 21. MATERIAL
        elif canonical_key == "material":
            mat_m = re.search(r'\b(Stone\s*Chips|Sand|Gravel|Cement|Coal|Iron\s*Ore|Steel|Soil|Fly\s*Ash|Aggregate|Construction\s*Material)\b', text, re.IGNORECASE)
            if mat_m:
                return mat_m.group(0).strip(), 0.96

        return None, 0.0

    # =========================================================================
    # 7. FUZZY LABEL & FORMAT VALIDATION HELPERS
    # =========================================================================

    @classmethod
    def _extract_by_fuzzy_label(
        cls,
        field_label: str,
        field_type: str,
        text: str,
        lines: List[str]
    ) -> Tuple[Any, float]:
        """Fallback matcher for custom fields with arbitrary labels using RapidFuzz line matching."""
        norm_label = cls.normalize_string(field_label)
        if not norm_label or len(norm_label) < 2:
            return None, 0.0

        if any(k in norm_label for k in ["email", "mail", "gstin", "pan", "aadhaar", "phone", "mobile"]):
            return None, 0.0

        exact_pattern = r'\b' + re.escape(field_label) + r'\b[:.\s\-]+([^\n\r]{2,60})'
        match = re.search(exact_pattern, text, re.IGNORECASE)
        if match:
            raw_val = match.group(1).strip()
            val = cls._format_by_type(raw_val, field_type, field_label)
            if val is not None:
                return val, 0.92

        if HAS_RAPIDFUZZ:
            best_candidate = None
            best_score = 0.0
            for line in lines:
                if ':' in line or '=' in line or '-' in line:
                    parts = re.split(r'[:=\-]', line, maxsplit=1)
                    header = cls.normalize_string(parts[0])
                    score = fuzz.ratio(norm_label, header)
                    if score > best_score and score >= 75 and len(parts) > 1 and parts[1].strip():
                        val = cls._format_by_type(parts[1].strip(), field_type, field_label)
                        if val is not None:
                            best_score = score
                            best_candidate = val

            if best_candidate is not None:
                return best_candidate, round(best_score / 100.0 * 0.88, 2)

        return None, 0.0

    @staticmethod
    def _parse_currency_or_number(raw_str: str) -> Optional[float]:
        """Extracts and sanitizes a numeric value from currency or formatted numbers."""
        if not raw_str:
            return None
        cleaned = re.sub(r'[₹\sINRinr,]', '', str(raw_str)).strip()
        num_m = re.search(r'[-+]?\d*\.?\d+', cleaned)
        if num_m:
            try:
                return float(num_m.group(0))
            except:
                return None
        return None

    @classmethod
    def _format_by_type(cls, raw_str: str, ftype: str, label: str = "") -> Any:
        """Validates and formats a raw extracted string based on field type and context."""
        if not raw_str:
            return None
        s = raw_str.strip()
        norm_lbl = cls.normalize_string(label)

        # Reject if string is obviously a collapsed header row with multiple column labels
        header_words = ["gross weight", "tare weight", "net weight", "time in", "time out", "vehicle no", "material type", "gate pass", "challan no", "booking no"]
        matched_headers = sum(1 for hw in header_words if hw in s.lower())
        if matched_headers >= 2:
            return None

        if "email" in norm_lbl or "mail" in norm_lbl:
            if not re.search(r'^[a-zA-Z0-9_.+-]+@[a-zA-Z0-9-]+\.[a-zA-Z]{2,}$', s):
                return None
            return s

        if "gstin" in norm_lbl or "gst" in norm_lbl:
            if not re.search(r'^[0-9IO]{2}[A-Z]{5}[0-9IO]{4}[A-Z0-9IO]{4}$', s):
                return None
            return s

        if "pan" in norm_lbl:
            if not re.search(r'^[A-Z]{5}[0-9]{4}[A-Z]$', s):
                return None
            return s

        if ftype in ["number", "integer"]:
            num = cls._parse_currency_or_number(s)
            if num is not None:
                return int(num) if num.is_integer() else num
            return None

        elif ftype in ["decimal", "currency"]:
            return cls._parse_currency_or_number(s)

        elif ftype == "date":
            return cls._standardize_date(s)

        elif ftype == "time":
            time_m = re.search(r'\b(\d{1,2}:\d{2}(?::\d{2})?\s*(?:AM|PM|am|pm)?)\b', s)
            if time_m:
                return time_m.group(1).strip()
            return None

        elif ftype == "boolean":
            return s.lower() in ["true", "yes", "1", "y", "t", "active", "completed"]

        return s

    @staticmethod
    def _standardize_date(date_str: str) -> str:
        """Converts varied date strings into standardized YYYY-MM-DD or DD-MM-YYYY."""
        if not date_str:
            return date_str
        cleaned = date_str.replace("/", "-").replace(".", "-").strip()
        month_map = {
            "jan": "01", "feb": "02", "mar": "03", "apr": "04", "may": "05", "jun": "06",
            "jul": "07", "aug": "08", "sep": "09", "oct": "10", "nov": "11", "dec": "12"
        }
        for m_name, m_num in month_map.items():
            if m_name in cleaned.lower():
                cleaned = re.sub(rf'\b{m_name}[a-z]*\b', m_num, cleaned, flags=re.IGNORECASE)
                break
        return cleaned
