
import os
import sys
import re

# Ensure backend_python root is in sys.path
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from services.document_ai_service import DocumentAIService
from services.smart_field_resolver import SmartFieldResolver

# =========================================================================
# REGRESSION TEST SUITE: SMART DOCUMENT EXTRACTION & OCR EDGE CASES
# =========================================================================

def test_weighbridge_collapsed_table_regression():
    """
    Ensures collapsed OCR tabular layouts (where labels are separated from values)
    extract with 100% precision using Initials & Prefix-Free Smart Field Resolution.
    """
    raw_ocr_text = '''
    WEIGHBRIDGE SOLUTIONS Report No. Date Time In Time Out Vehicle No. Vehicle Type Material Material Type Gate Pass No. Challan No. Booking No. SRI SHYAM WEIGHBRIDGE SERVICES NH-48, Village Rampur, Rohtak Road, Panipat, Haryana - 132103 Phone: 0180-1234567 | Email: info@ssweighbridge.com Website: www.ssweighbridge.com WEIGHBRIDGE REPORT / INVOICE GSTIN 06AABCS1234MIZ5 State Code: 06 (Haryana) PAN: AABCS1234M ORIGINAL FOR RECIPIENT WB/24-25/05876 22-May-2025 08:30 AM 11:15 AM HR55AB1234 10 Wheeler Stone Chips Construction Material GP/2025/2145 CH/2025/778 BK/2025/4567 SUPPLIER / BILL TO M/s. Shree Construction Supplies Plot No. 45, Industrial Area, Panipat, Haryana - 132103 GSTIN State 06BDEPS9876FIZ3 Haryana (06) CONSIGNEE / SHIP TO M/s. Buildwell Infrastructure Pvt. Ltd. Site: Sector-88, Faridabad, Haryana - 121002 GSTIN State 06AAFCB1234KIZ7 Haryana (06)
    WEIGHT DETAILS Sr. No. 1 2 3 Particulars Gross Weight Tare Weight Net Weight VEHICLE IMAGE (AT IN TIME) Weight (kg) 25,480 kg 10,120 kg 15,360 kg Date 22-May-2025 22-May-2025 CHARGES DETAILS Weight Rate Amount CGST (2.5%) SGST (2.5%) IGST (5%) Total Amount Time 08:30 AM 11:15 AM GSTIN 06AABCS1234MIZ5 State Code: 06 (Haryana) PAN: AABCS1234M ORIGINAL FOR RECIPIENT Ramesh Kumar Ramesh Kumar 15,360 kg Rs. 2.50 per MT Rs. 38,400.00 Rs. 960.00 Rs. 960.00 Rs. 1,920.00 Rs. 42,240.00 Amount in Words: Rupees Forty Two Thousand Two Hundred Forty Only
    BANK DETAILS Sri Shyam Weighbridge Services HDFC Bank Ltd. 50200012345678 HDFC0001234 Panipat
    '''

    fields_schema = [
        {"field_key": "report_no", "field_label": "Report No", "field_type": "alphanumeric", "is_required": True},
        {"field_key": "date", "field_label": "Date", "field_type": "date", "is_required": True},
        {"field_key": "time_in", "field_label": "Time In", "field_type": "time", "is_required": True},
        {"field_key": "time_out", "field_label": "Time Out", "field_type": "time", "is_required": True},
        {"field_key": "vehicle_no", "field_label": "Vehicle No", "field_type": "alphanumeric", "is_required": True},
        {"field_key": "gate_pass_no", "field_label": "Gate Pass No", "field_type": "alphanumeric", "is_required": True},
        {"field_key": "challan_no", "field_label": "Challan No", "field_type": "alphanumeric", "is_required": True},
        {"field_key": "booking_no", "field_label": "Booking No", "field_type": "alphanumeric", "is_required": False},
        {"field_key": "material", "field_label": "Material", "field_type": "text", "is_required": False},
        {"field_key": "gross_weight", "field_label": "Gross Weight", "field_type": "text", "is_required": False},
        {"field_key": "tare_weight", "field_label": "Tare Weight", "field_type": "text", "is_required": False},
        {"field_key": "net_weight", "field_label": "Net Weight", "field_type": "text", "is_required": False},
        {"field_key": "total_amount", "field_label": "Total Amount", "field_type": "currency", "is_required": False},
        {"field_key": "supplier", "field_label": "Supplier / Bill To", "field_type": "text", "is_required": False},
        {"field_key": "consignee", "field_label": "Consignee / Ship To", "field_type": "text", "is_required": False},
    ]

    extracted = DocumentAIService.extract_structured_data(raw_ocr_text, fields_schema)

    # 1. Reference Numbers & Codes
    assert extracted["report_no"] == "WB/24-25/05876", f"Expected WB/24-25/05876, got {extracted['report_no']}"
    assert extracted["gate_pass_no"] == "GP/2025/2145", f"Expected GP/2025/2145, got {extracted['gate_pass_no']}"
    assert extracted["challan_no"] == "CH/2025/778", f"Expected CH/2025/778, got {extracted['challan_no']}"
    assert extracted["booking_no"] == "BK/2025/4567", f"Expected BK/2025/4567, got {extracted['booking_no']}"
    assert extracted["vehicle_no"] == "HR55AB1234", f"Expected HR55AB1234, got {extracted['vehicle_no']}"

    # 2. Date & Times
    assert extracted["date"] == "22-05-2025" or extracted["date"] == "2025-05-22"
    assert extracted["time_in"] == "08:30 AM"
    assert extracted["time_out"] == "11:15 AM"

    # 3. Weights
    assert extracted["gross_weight"] == "25,480 kg"
    assert extracted["tare_weight"] == "10,120 kg"
    assert extracted["net_weight"] == "15,360 kg"

    # 4. Material & Parties
    assert extracted["material"] == "Stone Chips"
    assert "Shree Construction" in extracted["supplier"]
    assert "Buildwell Infrastructure" in extracted["consignee"]

    # 5. Total Amount (MUST NOT pick bank account number 50200012345678)
    assert extracted["total_amount"] == 42240.0, f"Expected 42240.0, got {extracted['total_amount']}"


def test_standard_tax_invoice_regression():
    """
    Ensures standard GST tax invoices (like Aaravya Enterprises) extract correctly.
    """
    raw_ocr_text = '''
    TAX INVOICE
    AARAVYA ENTERPRISES
    Plot No. 12, GIDC Estate, Vatva, Ahmedabad, Gujarat - 382445
    GSTIN: 24AAWPP5396A1ZB | State: Gujarat (24)
    Invoice No: 2608/105
    Date: 22-Aug-2026
    Place of Supply: Gujarat (24)

    Billed To:
    EAGLE SCALE MANUFACTURING WORKS
    Plot No. 45, GIDC Naroda, Ahmedabad, Gujarat
    GSTIN: 24AABCE1234F1Z5

    Item Description: DMG AUTOMATION SYSTEM
    HSN/SAC: 8479
    Quantity: 2
    Rate: 26,500.00
    Subtotal: 53,000.00
    IGST @ 18%: 9,540.00
    Grand Total: ₹62,540.00

    Bank Details:
    Bank Name: HDFC Bank Ltd.
    A/C No: 50200098875677
    IFSC: HDFC0001234
    '''

    fields_schema = [
        {"field_key": "invoice_no", "field_label": "Invoice No", "field_type": "alphanumeric"},
        {"field_key": "date", "field_label": "Date", "field_type": "date"},
        {"field_key": "subtotal", "field_label": "Subtotal", "field_type": "currency"},
        {"field_key": "igst", "field_label": "IGST", "field_type": "currency"},
        {"field_key": "grand_total", "field_label": "Grand Total", "field_type": "currency"},
        {"field_key": "billed_to", "field_label": "Billed To", "field_type": "text"},
        {"field_key": "hsn", "field_label": "HSN / SAC", "field_type": "alphanumeric"},
        {"field_key": "qty", "field_label": "Quantity", "field_type": "number"},
        {"field_key": "gst_rate", "field_label": "GST %", "field_type": "text"},
    ]

    extracted = DocumentAIService.extract_structured_data(raw_ocr_text, fields_schema)

    assert extracted["invoice_no"] == "2608/105"
    assert extracted["grand_total"] == 62540.0
    assert extracted["subtotal"] == 53000.0
    assert extracted["igst"] == 9540.0
    assert extracted["qty"] == 2
    assert extracted["hsn"] == "8479"
    assert "EAGLE SCALE" in extracted["billed_to"]



# =========================================================================
# 18-POINT COMPREHENSIVE REGRESSION TEST SUITE
# =========================================================================

from services.ocr_engine import OcrWord, OcrResult, ImagePreprocessor
from services.spatial_matcher import LineReconstructor, SpatialMatcher
from PIL import Image, ImageDraw


def test_1_clean_invoice():
    """Test 1: Normal clean invoice with standard layout."""
    text = "TAX INVOICE\nInvoice No: INV-2026-901\nDate: 15-08-2026\nGSTIN: 07AAAAA0000A1Z5\nGrand Total: Rs. 15,000.00"
    schema = [
        {"field_key": "inv_no", "field_label": "Invoice No", "field_type": "alphanumeric"},
        {"field_key": "date", "field_label": "Date", "field_type": "date"},
        {"field_key": "gstin", "field_label": "GSTIN", "field_type": "alphanumeric"},
        {"field_key": "total", "field_label": "Grand Total", "field_type": "currency"},
    ]
    res = DocumentAIService.extract_structured_data(text, schema)
    assert res["inv_no"] == "INV-2026-901"
    assert res["date"] in ["15-08-2026", "2026-08-15"]
    assert res["gstin"] == "07AAAAA0000A1Z5"
    assert res["total"] == 15000.0


def test_2_rotated_invoice_deskew():
    """Test 2: Preprocessing deskew variant on an image."""
    img = Image.new("RGB", (600, 300), color="white")
    draw = ImageDraw.Draw(img)
    draw.text((50, 100), "TAX INVOICE - INV/2026/888", fill="black")
    deskewed = ImagePreprocessor.variant_f_deskewed(img)
    assert deskewed is not None
    assert deskewed.size[0] >= 600


def test_3_low_quality_contrast_scan():
    """Test 3: Low-contrast image enhancement."""
    img = Image.new("RGB", (500, 200), color="lightgray")
    draw = ImageDraw.Draw(img)
    draw.text((40, 80), "Total: Rs. 4,500.00", fill="gray")
    enhanced = ImagePreprocessor.variant_b_contrast(img)
    assert enhanced is not None


def test_4_different_invoice_layout():
    """Test 4: Layout variant where label is 'Amount Payable' instead of 'Total'."""
    text = "COMMERCIAL BILL\nRef #: BILL/9921\nAmount Payable: ₹88,400.00\nBilled Date: 2026-01-10"
    schema = [
        {"field_key": "total", "field_label": "Total Amount", "field_type": "currency"},
        {"field_key": "bill_no", "field_label": "Bill Number", "field_type": "alphanumeric"},
    ]
    res = DocumentAIService.extract_structured_data(text, schema)
    assert res["total"] == 88400.0
    assert "9921" in res["bill_no"]


def test_5_spatial_label_on_one_line_value_below():
    """Test 5: Spatial matching when label is on Line 1 and value is directly below on Line 2."""
    words = [
        OcrWord(text="Invoice", normalized_text="invoice", x=50, y=50, w=60, h=20, confidence=0.98, line_id=1, block_id=1),
        OcrWord(text="Number", normalized_text="number", x=115, y=50, w=60, h=20, confidence=0.98, line_id=1, block_id=1),
        OcrWord(text="INV-99882", normalized_text="inv-99882", x=50, y=85, w=100, h=20, confidence=0.97, line_id=2, block_id=1),
    ]
    lines = LineReconstructor.reconstruct(words)
    assert len(lines) == 2
    label_matches = SpatialMatcher.find_label_in_lines(["invoice number", "invoice no"], lines)
    assert len(label_matches) > 0
    line, label_words, alias, score = label_matches[0]
    cands = SpatialMatcher.extract_candidates_for_label(line, label_words, lines, "invoice_no")
    assert any(c.direction == "below_label" and "INV-99882" in c.value for c in cands)


def test_6_spatial_value_right_of_label():
    """Test 6: Spatial matching when value is horizontally to the right on the same line."""
    words = [
        OcrWord(text="Grand", normalized_text="grand", x=400, y=600, w=50, h=20, confidence=0.98, line_id=10, block_id=1),
        OcrWord(text="Total:", normalized_text="total", x=455, y=600, w=50, h=20, confidence=0.98, line_id=10, block_id=1),
        OcrWord(text="₹75,000", normalized_text="75000", x=520, y=600, w=70, h=20, confidence=0.99, line_id=10, block_id=1),
    ]
    lines = LineReconstructor.reconstruct(words)
    label_matches = SpatialMatcher.find_label_in_lines(["grand total", "total"], lines)
    assert len(label_matches) > 0
    line, label_words, alias, score = label_matches[0]
    cands = SpatialMatcher.extract_candidates_for_label(line, label_words, lines, "total")
    assert any(c.direction == "same_line_right" and "75,000" in c.value for c in cands)


def test_7_multi_column_table():
    """Test 7: Multi-column document line reconstruction and isolation."""
    words = [
        OcrWord(text="Item", normalized_text="item", x=50, y=100, w=40, h=15, confidence=0.95, line_id=1, block_id=1),
        OcrWord(text="HSN", normalized_text="hsn", x=200, y=100, w=35, h=15, confidence=0.95, line_id=1, block_id=1),
        OcrWord(text="Qty", normalized_text="qty", x=350, y=100, w=30, h=15, confidence=0.95, line_id=1, block_id=1),
        OcrWord(text="Amount", normalized_text="amount", x=450, y=100, w=50, h=15, confidence=0.95, line_id=1, block_id=1),
        OcrWord(text="Pipes", normalized_text="pipes", x=50, y=130, w=45, h=15, confidence=0.95, line_id=2, block_id=1),
        OcrWord(text="7304", normalized_text="7304", x=200, y=130, w=35, h=15, confidence=0.95, line_id=2, block_id=1),
        OcrWord(text="10", normalized_text="10", x=350, y=130, w=20, h=15, confidence=0.95, line_id=2, block_id=1),
        OcrWord(text="24000", normalized_text="24000", x=450, y=130, w=50, h=15, confidence=0.95, line_id=2, block_id=1),
    ]
    lines = LineReconstructor.reconstruct(words)
    assert len(lines) == 2
    assert "7304" in lines[1].text


def test_8_multiple_amounts_reconciliation():
    """Test 8: Distinguish Grand Total from Subtotal and Tax via mathematical validation."""
    text = """
    Subtotal: Rs. 100,000.00
    IGST @ 18%: Rs. 18,000.00
    Other Charges: Rs. 2,000.00
    Grand Total: Rs. 120,000.00
    """
    schema = [
        {"field_key": "subtotal", "field_label": "Subtotal", "field_type": "currency"},
        {"field_key": "igst", "field_label": "IGST", "field_type": "currency"},
        {"field_key": "grand_total", "field_label": "Grand Total", "field_type": "currency"},
    ]
    res = DocumentAIService.extract_structured_data(text, schema)
    assert res["subtotal"] == 100000.0
    assert res["igst"] == 18000.0
    assert res["grand_total"] == 120000.0


def test_9_multiple_dates_disambiguation():
    """Test 9: Distinguish Invoice Date from Due Date."""
    text = "Invoice Date: 01-09-2026\nPayment Due Date: 30-09-2026"
    schema = [
        {"field_key": "invoice_date", "field_label": "Invoice Date", "field_type": "date"},
        {"field_key": "due_date", "field_label": "Due Date", "field_type": "date"},
    ]
    res = DocumentAIService.extract_structured_data(text, schema)
    assert res["invoice_date"] in ["01-09-2026", "2026-09-01"]
    assert res["due_date"] in ["30-09-2026", "2026-09-30"]


def test_10_gstin_extraction_with_prefix_free():
    """Test 10: Strict GSTIN format matching and checksum awareness."""
    text = "Customer GSTIN: 27ABCDE1234F1Z5\nSeller: 06XYZAB5678C2Z1"
    schema = [
        {"field_key": "customer_gstin", "field_label": "Customer GSTIN", "field_type": "alphanumeric"},
    ]
    res = DocumentAIService.extract_structured_data(text, schema)
    assert "27ABCDE1234F1Z5" in str(res.values())


def test_11_bill_number_extraction_variants():
    """Test 11: Bill number resolution across 'Bill #', 'Inv No', 'Challan No'."""
    text = "Bill #: BL-2026/440"
    schema = [{"field_key": "bill_no", "field_label": "Bill Number", "field_type": "alphanumeric"}]
    res = DocumentAIService.extract_structured_data(text, schema)
    assert res["bill_no"] == "BL-2026/440"


def test_12_missing_field_safety():
    """Test 12: Missing requested field must return 'Not found' with 0.0 confidence."""
    text = "INVOICE No: 12345"
    schema = [{"field_key": "pan_card", "field_label": "PAN Card Number", "field_type": "alphanumeric", "is_required": True}]
    res = DocumentAIService.extract_structured_data(text, schema)
    assert res["pan_card"] == "Not found"
    assert res["_confidence"]["pan_card"] == 0.0


def test_13_ambiguous_candidates_margin():
    """Test 13: Competing candidate scoring."""
    cands = SmartFieldResolver.detect_amount_candidates("Amount 1: Rs. 5000\nAmount 2: Rs. 6000", [])
    assert len(cands) >= 2


def test_14_ocr_character_confusion_healing():
    """Test 14: Safe character confusion handling in GSTIN / Date / Numbers."""
    text = "GSTIN: 06AABCS1234MIZ5"  # I instead of 1
    cands = SmartFieldResolver.detect_gstin_candidates(text, [])
    assert len(cands) > 0


def test_15_pdf_rasterizer_check():
    """Test 15: PyMuPDF rasterizer capability verification."""
    from services.ocr_engine import PdfRasterizer
    # Method must exist and return 0 for non-existent dummy file safely
    count = PdfRasterizer.get_page_count("non_existent_file.pdf")
    assert count == 0


def test_16_native_pdf_text_extraction():
    """Test 16: Text extraction fallback for native PDFs."""
    # Ensure extract_text_from_file handles non-existent or text gracefully
    res = DocumentAIService.extract_text_from_file("non_existent.txt", "text/plain")
    assert res == ""


def test_17_very_small_text_upscale():
    """Test 17: Upscaling variant for small images."""
    img = Image.new("RGB", (300, 100), color="white")
    up = ImagePreprocessor.variant_e_upscaled(img)
    assert up.size[0] >= 600


def test_18_adaptive_threshold_faint():
    """Test 18: Adaptive threshold preprocessing."""
    img = Image.new("RGB", (400, 200), color="white")
    thresh = ImagePreprocessor.variant_d_adaptive_threshold(img)
    assert thresh is not None
    assert thresh.size[0] >= 400 and thresh.size[1] >= 200

