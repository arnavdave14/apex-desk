import os
import sys
import json
import requests
from dotenv import load_dotenv

load_dotenv()

from security import create_access_token

BASE_URL = "http://127.0.0.1:8000"

def test_full_dms():
    print("=" * 60)
    print("Running Full DMS Automated Verification...")
    print("=" * 60)

    token = create_access_token({"sub": "1", "role": "ADMIN"})
    headers = {"Authorization": f"Bearer {token}"}

    # 1. Test Health
    try:
        r = requests.get(f"{BASE_URL}/")
        assert r.status_code == 200, f"Health check failed: {r.text}"
        print("[OK] Backend is alive and reachable at port 8000")
    except Exception as e:
        print(f"[FAIL] Could not connect to backend: {e}")
        return False

    # 2. Get or Create Document Type 'Hospital Report' (WITHOUT passing code)
    types_res = requests.get(f"{BASE_URL}/api/documents/types", headers=headers)
    assert types_res.status_code == 200, f"Failed listing types: {types_res.text}"
    types = types_res.json()
    print(f"[OK] Found {len(types)} existing document types")

    hosp_type = next((t for t in types if t["name"] == "Hospital Report"), None)
    if not hosp_type:
        create_res = requests.post(f"{BASE_URL}/api/documents/types", headers=headers, json={
            "name": "Hospital Report",
            "description": "Medical laboratory and hospital reports"
        })
        assert create_res.status_code == 201, f"Failed creating type: {create_res.text}"
        hosp_type = create_res.json()["type"]
        print(f"[OK] Created Document Type 'Hospital Report' with auto-generated code '{hosp_type.get('code')}'")
    else:
        print(f"[OK] Using existing Document Type 'Hospital Report' (ID: {hosp_type['id']}, Code: {hosp_type['code']})")

    type_id = hosp_type["id"]

    # 3. Add 5 target fields
    target_fields = [
        {"field_key": "patient_name", "field_label": "Patient Name", "field_type": "text", "is_required": True, "is_searchable": True},
        {"field_key": "sample_id", "field_label": "Sample ID", "field_type": "text", "is_required": True, "is_searchable": True},
        {"field_key": "collected_on", "field_label": "Collected On", "field_type": "date", "is_required": True, "is_searchable": True},
        {"field_key": "age", "field_label": "Age", "field_type": "number", "is_required": False, "is_searchable": True},
        {"field_key": "gender", "field_label": "Gender", "field_type": "text", "is_required": False, "is_searchable": True},
    ]

    existing_fields_res = requests.get(f"{BASE_URL}/api/documents/types/{type_id}/fields", headers=headers)
    existing_fields = existing_fields_res.json() if existing_fields_res.status_code == 200 else []
    existing_keys = {f["field_key"] for f in existing_fields}

    for tf in target_fields:
        if tf["field_key"] not in existing_keys:
            r = requests.post(f"{BASE_URL}/api/documents/types/{type_id}/fields", headers=headers, json=tf)
            assert r.status_code == 201, f"Failed creating field {tf['field_key']}: {r.text}"
            print(f"  + Added field: {tf['field_label']} ({tf['field_key']})")

    # 4. Upload sample hospital report
    sample_report_text = """
    CITY HEALTHCARE & DIAGNOSTIC LABORATORY
    ISO 9001:2015 Certified Diagnostic Center

    PATIENT DETAILS:
    Patient Name: Rajesh Kumar
    Sample ID: S12345678
    Age: 45 Yrs / Male
    Gender: Male
    Collected On: 22-May-2025 08:30 AM
    Referred By: Dr. A. K. Sharma, MD
    Report Date: 22-May-2025

    COMPLETE BLOOD COUNT (CBC) REPORT:
    Hemoglobin (Hb): 14.8 g/dL (Normal: 13.5 - 17.5)
    Total Leukocyte Count (TLC): 7,200 /cumm (Normal: 4000 - 11000)
    RBC Count: 4.85 mill/cumm
    Platelet Count: 250,000 /cumm (Normal: 150000 - 450000)

    IMPRESSION / STATUS:
    All hematological parameters are within normal biological reference intervals.
    Status: Normal
    """

    sample_file_path = os.path.join(os.path.dirname(__file__), "temp_test_report.txt")
    with open(sample_file_path, "w", encoding="utf-8") as f:
        f.write(sample_report_text)

    with open(sample_file_path, "rb") as f:
        upload_res = requests.post(
            f"{BASE_URL}/api/documents/upload",
            headers=headers,
            files={"file": ("Rajesh_Kumar_Hospital_Report.pdf", f, "application/pdf")},
            data={
                "document_type_id": str(type_id),
                "title": "Hospital Report - Rajesh Kumar"
            }
        )

    if os.path.exists(sample_file_path):
        os.remove(sample_file_path)

    assert upload_res.status_code == 201, f"Upload failed: {upload_res.text}"
    uploaded_doc = upload_res.json()
    print(f"[OK] Uploaded document ID: {uploaded_doc['id']} (Unique ID: {uploaded_doc['doc_unique_id']})")
    print(f"  Status: {uploaded_doc['status']}")
    print(f"  Extracted Data: {json.dumps(uploaded_doc.get('extracted_data', {}), indent=2)}")
    print(f"  Confidence Scores: {json.dumps(uploaded_doc.get('confidence_scores', {}), indent=2)}")

    doc_id = uploaded_doc["id"]

    # 5. Add a 6th field "Hospital Name" and test Reprocess Extraction
    if "hospital_name" not in existing_keys:
        r = requests.post(f"{BASE_URL}/api/documents/types/{type_id}/fields", headers=headers, json={
            "field_key": "hospital_name", "field_label": "Hospital Name", "field_type": "text", "is_searchable": True
        })
        print("  + Added new field: Hospital Name")

    reprocess_res = requests.post(f"{BASE_URL}/api/documents/{doc_id}/reprocess", headers=headers)
    assert reprocess_res.status_code == 200, f"Reprocess failed: {reprocess_res.text}"
    reprocessed_doc = reprocess_res.json()["document"]
    print(f"[OK] Reprocessed document with new schema! Extracted:")
    for k, v in reprocessed_doc.get("extracted_data", {}).items():
        conf = reprocessed_doc.get("confidence_scores", {}).get(k)
        conf_str = f"({int(conf*100)}% conf)" if conf else ""
        print(f"    - {k}: {v} {conf_str}")

    # 6. Test Smart Global Search for 'Rajesh Kumar'
    search_res = requests.get(f"{BASE_URL}/api/documents", headers=headers, params={"search": "Rajesh Kumar"})
    assert search_res.status_code == 200, f"Search failed: {search_res.text}"
    search_items = search_res.json()["items"]
    assert len(search_items) >= 1, f"Expected search matches for 'Rajesh Kumar', got 0"
    print(f"[OK] Smart Search for 'Rajesh Kumar' successfully matched {len(search_items)} document(s)!")

    # 7. Test Smart Search for 'S12345678'
    sid_res = requests.get(f"{BASE_URL}/api/documents", headers=headers, params={"search": "S12345678"})
    assert sid_res.status_code == 200
    assert len(sid_res.json()["items"]) >= 1
    print(f"[OK] Smart Search for 'S12345678' successfully matched {len(sid_res.json()['items'])} document(s)!")

    print("=" * 60)
    print("ALL DMS AUTOMATED VERIFICATION TESTS PASSED 100%!")
    print("=" * 60)

if __name__ == "__main__":
    test_full_dms()
