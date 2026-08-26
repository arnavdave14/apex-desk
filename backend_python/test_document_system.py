import os
import sys
import json
from database import SessionLocal
import models
from services.document_ai_service import DocumentAIService

def test_dms():
    print("==================================================")
    print("Testing AI Document Management System (DMS)...")
    print("==================================================")

    db = SessionLocal()
    try:
        # 1. Test Document Types
        types = db.query(models.DocumentType).all()
        print(f"1. Found {len(types)} Document Types:")
        for t in types:
            print(f"   - [{t.id}] {t.name} (Code: {t.code})")

        # 2. Test Extraction Fields for Diagnostic / General Report
        report_type = db.query(models.DocumentType).filter(models.DocumentType.code == "REPORT").first()
        if report_type:
            fields = db.query(models.DocumentExtractionField).filter(
                models.DocumentExtractionField.document_type_id == report_type.id
            ).all()
            print(f"\n2. Fields for '{report_type.name}' ({len(fields)} fields):")
            for f in fields:
                print(f"   * Key: {f.field_key:15} | Label: {f.field_label:25} | Type: {f.field_type}")

            # 3. Test AI / Pattern Extraction on Sample Diagnostic Report
            sample_report_text = """
            ==============================================
            METROPOLIS ADVANCED DIAGNOSTIC & PATHOLOGY LAB
            ==============================================
            Patient Name: Ramesh Kumar Sharma
            Age: 42 Yrs
            Sex / Gender: Male
            Date: 22 Aug 2026
            Referred By: Dr. A. K. Verma, MD
            
            TEST REPORT: Complete Blood Count (CBC) & Lipid Profile
            - Hemoglobin: 14.2 g/dL (Normal)
            - Total Cholesterol: 185 mg/dL (Normal)
            - Fasting Blood Sugar: 95 mg/dL (Normal)
            
            CONCLUSION / REPORT STATUS: Normal / Within Normal Reference Limits
            ==============================================
            """
            
            fields_schema = [
                {"field_key": f.field_key, "field_label": f.field_label, "field_type": f.field_type, "description_hint": f.description_hint}
                for f in fields
            ]

            extracted = DocumentAIService.extract_structured_data(
                raw_text=sample_report_text,
                fields_schema=fields_schema
            )

            print("\n3. AI Extracted Structured JSON Output:")
            print(json.dumps(extracted, indent=2))

            assert extracted.get("name") == "Ramesh Kumar Sharma", f"Expected 'Ramesh Kumar Sharma', got {extracted.get('name')}"
            assert extracted.get("age") == 42, f"Expected 42, got {extracted.get('age')}"
            assert extracted.get("gender") == "Male", f"Expected 'Male', got {extracted.get('gender')}"
            assert extracted.get("report_status") == "Normal", f"Expected 'Normal', got {extracted.get('report_status')}"
            print("\n>>> ALL EXTRACTION ASSERTIONS PASSED! <<<")

        print("\n==================================================")
        print("DMS Backend Service Test Succeeded 100%!")
        print("==================================================")
    except Exception as e:
        print(f"Test Failed: {e}")
        import traceback
        traceback.print_exc()
    finally:
        db.close()

if __name__ == "__main__":
    test_dms()
