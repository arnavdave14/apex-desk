# OCR & Document AI Extraction Rules & Protections

## 1. Tabular OCR Layout Invariance (Collapsed Columns)
* When OCR scans a table, column headers often get concatenated into one line and values into another line.
* **NEVER** use naive greedy regex `re.search(r'Label\s*([^\n]+)')` across multi-column headers without checking for header blacklists.
* **ALWAYS** utilize the Initials-Based Confidence Booster in `SmartFieldResolver`:
  - `GP/2025/2145` matches `Gate Pass No` (`GP`)
  - `CH/2025/778` matches `Challan No` (`CH`)
  - `BK/2025/4567` matches `Booking No` (`BK`)
  - `WB/24-25/05876` matches `Report No` (`WB`)

## 2. Currency & Amount Disambiguation vs Bank Accounts
* A currency amount match MUST require explicit currency symbols (`₹`, `Rs`, `Rs.`, `INR`) or explicit labels (`Grand Total`, `Total Amount`, `Net Amount`).
* Bare numeric whitespace regex must **NEVER** match 14-digit bank account numbers (e.g. `50200012345678`) as `total_amount`.

## 3. Reference & Invoice Numbers
* Document title headers (`TAX INVOICE`, `WEIGHBRIDGE REPORT`) are titles, NOT invoice numbers.
* A valid invoice/reference number MUST contain at least one digit (e.g. `2608/105`, `INV-001`, `WB/24-25/05876`). Pure alphabetic strings like `AARAVYA` or `ENTERPRISES` must be rejected.

## 4. Weight Details Sequence
* Gross, Tare, and Net weights appear in predictable sequential patterns (`25,480 kg`, `10,120 kg`, `15,360 kg`).
* Consecutive weight extractions must assign index 0 to Gross Weight, index 1 to Tare Weight, and index 2 to Net Weight.

## 5. UI Chip Rendering
* In Flutter, any chip or badge (`_FieldChip`) displaying extracted document text inside a `Row` MUST have `BoxConstraints(maxWidth: 380)` and `Flexible(child: Text.rich(..., maxLines: 1, overflow: TextOverflow.ellipsis))` to prevent horizontal `RenderFlex` overflow errors.

## 6. Regression Testing
* Always run `python tests/test_document_ai_regression.py` after modifying any extraction logic to verify 0 regressions.
