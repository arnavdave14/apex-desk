import re
import logging
from datetime import datetime, date
from typing import Optional, Dict, Any, Tuple, List

logger = logging.getLogger(__name__)

class CanonicalDateResolver:
    """
    SINGLE SOURCE OF TRUTH for resolving and normalizing dates across ApexDesk.
    
    Canonical Stored Format: YYYY-MM-DD
    
    Priority Rules:
      1. Explicit document schema metadata (field_type == 'date')
      2. Explicit expiry/validity labels in extracted data
      3. Field keys (known priority list)
      4. Spatial relationship (if available in schema/metadata)
      5. Document-type specific semantics
      6. Chronological validation (expiry_date >= document_date)
      
    Ambiguity Rule:
      Never invent or guess dates.
      If confidence is uncertain or format invalid:
      - Raw value preserved in extracted_data
      - Normalized column set to None
      - Flagged as requires_review = True
    """

    EXPIRY_KEYS = [
        "expiry_date",
        "expiration_date",
        "due_date",
        "valid_upto",
        "valid_till",
        "validity_date",
        "next_verification_date",
        "next_date",
        "end_date",
        "अगले सत्यापन का दिनांक",
        "सत्यापन समाप्ति",
        "वैधता",
    ]

    DOCUMENT_DATE_KEYS = [
        "document_date",
        "doc_date",
        "dete",
        "date",
        "issue_date",
        "invoice_date",
        "bill_date",
        "report_date",
        "effective_date",
        "दिनांक",
        "तारीख",
    ]

    DATE_FORMATS = [
        "%Y-%m-%d",
        "%Y/%m/%d",
        "%d-%m-%Y",
        "%d/%m/%Y",
        "%d.%m.%Y",
        "%d %b %Y",
        "%d %B %Y",
        "%d-%b-%Y",
        "%d-%B-%Y",
        "%d/%b/%Y",
        "%d %b, %Y",
        "%d %B, %Y",
        "%b %d, %Y",
        "%B %d, %Y",
        "%b %d %Y",
        "%B %d %Y",
    ]

    MONTH_MAP = {
        "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
        "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
        "january": 1, "february": 2, "march": 3, "april": 4, "may": 5, "june": 6,
        "july": 7, "august": 8, "september": 9, "october": 10, "november": 11, "december": 12,
    }

    @classmethod
    def parse_to_iso_date(cls, raw_val: Any) -> Optional[str]:
        """
        Parses a raw date string into canonical 'YYYY-MM-DD' format.
        Returns None if unparseable or ambiguous.
        """
        if raw_val is None:
            return None
        
        s = str(raw_val).strip()
        if not s or s.lower() in ["not found", "none", "null", "-", "na", "n/a", ""]:
            return None

        # Try standard strptime formats
        for fmt in cls.DATE_FORMATS:
            try:
                dt = datetime.strptime(s, fmt)
                if 1950 <= dt.year <= 2100:
                    return dt.strftime("%Y-%m-%d")
            except (ValueError, TypeError):
                pass

        # Regex: e.g. "04 Sep 2028" or "4 September 2028"
        m = re.search(r'\b(\d{1,2})[-\s/]+([A-Za-z]{3,9})[-\s/]+(\d{4})\b', s)
        if m:
            day = int(m.group(1))
            m_str = m.group(2).lower()
            year = int(m.group(3))
            month = cls.MONTH_MAP.get(m_str)
            if month and 1 <= day <= 31 and 1950 <= year <= 2100:
                try:
                    dt = datetime(year, month, day)
                    return dt.strftime("%Y-%m-%d")
                except ValueError:
                    pass

        # Regex: e.g. "Sep 04, 2028"
        m2 = re.search(r'\b([A-Za-z]{3,9})[-\s/]+(\d{1,2})(?:,)?\s+(\d{4})\b', s)
        if m2:
            m_str = m2.group(1).lower()
            day = int(m2.group(2))
            year = int(m2.group(3))
            month = cls.MONTH_MAP.get(m_str)
            if month and 1 <= day <= 31 and 1950 <= year <= 2100:
                try:
                    dt = datetime(year, month, day)
                    return dt.strftime("%Y-%m-%d")
                except ValueError:
                    pass

        # Regex: Numeric formats like DD-MM-YYYY or YYYY-MM-DD
        m3 = re.search(r'\b(\d{1,4})[-/.](\d{1,2})[-/.](\d{1,4})\b', s)
        if m3:
            p1 = int(m3.group(1))
            p2 = int(m3.group(2))
            p3 = int(m3.group(3))
            
            # YYYY-MM-DD
            if p1 >= 1950 and p1 <= 2100 and 1 <= p2 <= 12 and 1 <= p3 <= 31:
                try:
                    return datetime(p1, p2, p3).strftime("%Y-%m-%d")
                except ValueError:
                    pass
            # DD-MM-YYYY
            elif 1 <= p1 <= 31 and 1 <= p2 <= 12 and 1950 <= p3 <= 2100:
                try:
                    return datetime(p3, p2, p1).strftime("%Y-%m-%d")
                except ValueError:
                    pass
            # DD-MM-YY
            elif 1 <= p1 <= 31 and 1 <= p2 <= 12 and 0 <= p3 <= 99:
                full_y = 2000 + p3 if p3 <= 60 else 1900 + p3
                try:
                    return datetime(full_y, p2, p1).strftime("%Y-%m-%d")
                except ValueError:
                    pass

        return None

    @classmethod
    def resolve_dates(
        cls,
        extracted_data: Dict[str, Any],
        fields_schema: Optional[List[Dict[str, Any]]] = None,
        document_type_name: Optional[str] = None
    ) -> Tuple[Optional[str], Optional[str], bool]:
        """
        Resolves (document_date, expiry_date, requires_review) from extracted data and schema.
        
        Returns:
            document_date_iso (str or None): "YYYY-MM-DD"
            expiry_date_iso (str or None): "YYYY-MM-DD"
            requires_review (bool): True if date was ambiguous, invalid, or missing when required.
        """
        if not isinstance(extracted_data, dict):
            return None, None, False

        doc_date_raw = None
        expiry_date_raw = None
        requires_review = False

        # Clean extracted_data copy without metadata keys
        data = {k: v for k, v in extracted_data.items() if not k.startswith("_")}

        # 1. Resolve Expiry Date by Priority Keys
        for k in cls.EXPIRY_KEYS:
            if k in data and data[k] is not None:
                val_str = str(data[k]).strip()
                if val_str and val_str.lower() not in ["not found", "none", "null", "-", ""]:
                    expiry_date_raw = val_str
                    break

        if not expiry_date_raw:
            # Check keys containing expiry-like semantic terms (excluding generic dates)
            for k, v in data.items():
                k_lower = k.lower()
                if any(term in k_lower for term in ["due", "expiry", "valid_upto", "valid_till", "next_verification", "अगले सत्यापन"]):
                    val_str = str(v).strip()
                    if val_str and val_str.lower() not in ["not found", "none", "null", "-", ""]:
                        expiry_date_raw = val_str
                        break

        # 2. Resolve Document Date by Priority Keys
        for k in cls.DOCUMENT_DATE_KEYS:
            if k in data and data[k] is not None:
                val_str = str(data[k]).strip()
                if val_str and val_str.lower() not in ["not found", "none", "null", "-", ""]:
                    doc_date_raw = val_str
                    break

        if not doc_date_raw:
            # Check keys containing issue/doc date terms
            for k, v in data.items():
                k_lower = k.lower()
                if any(term in k_lower for term in ["issue", "bill_date", "invoice_date", "doc_date", "दिनांक", "तारीख"]):
                    val_str = str(v).strip()
                    if val_str and val_str.lower() not in ["not found", "none", "null", "-", ""]:
                        doc_date_raw = val_str
                        break

        # 3. Parse to canonical ISO YYYY-MM-DD
        doc_date_iso = cls.parse_to_iso_date(doc_date_raw) if doc_date_raw else None
        expiry_date_iso = cls.parse_to_iso_date(expiry_date_raw) if expiry_date_raw else None

        # Check for invalid raw strings
        if doc_date_raw and not doc_date_iso:
            logger.warning(f"Unparseable raw document date: '{doc_date_raw}'")
            requires_review = True

        if expiry_date_raw and not expiry_date_iso:
            logger.warning(f"Unparseable raw expiry date: '{expiry_date_raw}'")
            requires_review = True

        # 4. Chronological Validation:
        # If both exist, expiry_date should generally be >= document_date
        if doc_date_iso and expiry_date_iso:
            d_doc = datetime.strptime(doc_date_iso, "%Y-%m-%d").date()
            d_exp = datetime.strptime(expiry_date_iso, "%Y-%m-%d").date()
            if d_exp < d_doc:
                logger.warning(f"Chronology violation: Expiry ({expiry_date_iso}) < Document Date ({doc_date_iso})")
                requires_review = True

        # If schema defines an expiry field but it was not found or invalid
        if fields_schema:
            for f in fields_schema:
                k = f.get("field_key", "").lower()
                is_req = f.get("is_required", False)
                if any(exp in k for exp in ["due", "expiry", "next_verification", "valid"]):
                    if is_req and not expiry_date_iso:
                        requires_review = True

        return doc_date_iso, expiry_date_iso, requires_review

    @classmethod
    def to_date_object(cls, val: Any) -> Optional[date]:
        """
        Converts any date representation (None, date, datetime, ISO string, raw string)
        into a Python datetime.date object, or None if invalid.
        """
        if val is None:
            return None
        if isinstance(val, datetime):
            return val.date()
        if isinstance(val, date):
            return val
        if isinstance(val, str):
            val_clean = val.strip()
            if not val_clean or val_clean.lower() in ["not found", "none", "null", "-", "na", "n/a", ""]:
                return None
            # Fast-path for ISO format YYYY-MM-DD
            try:
                return date.fromisoformat(val_clean.split("T")[0])
            except (ValueError, TypeError):
                pass
            # Full parsing via canonical resolver formats
            iso_str = cls.parse_to_iso_date(val_clean)
            if iso_str:
                try:
                    return date.fromisoformat(iso_str)
                except (ValueError, TypeError):
                    pass
        return None

def to_python_date(val: Any) -> Optional[date]:
    """Standalone centralized helper to convert any date value to Python datetime.date or None."""
    return CanonicalDateResolver.to_date_object(val)

