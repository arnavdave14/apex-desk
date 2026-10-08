import os
import sys
import tempfile
import sqlite3

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "backend_python"))
import database

def test_database_logic():
    print("Running backend database and seed preservation tests...")
    
    # Test 1: Resolve documents directory
    docs_dir = database._get_windows_documents_folder()
    print(f"Test 1: Documents dir resolved -> {docs_dir}")
    assert docs_dir is not None and len(docs_dir) > 0
    assert os.path.isabs(docs_dir)
    
    # Test 2: Locate packaged seed DB
    packaged_seed = database._locate_packaged_seed_db()
    print(f"Test 2: Packaged seed located -> {packaged_seed}")
    assert packaged_seed is not None and os.path.exists(packaged_seed)
    
    # Test 3: Validate packaged seed DB structure
    is_valid = database._validate_seed_database(packaged_seed)
    print(f"Test 3: Seed DB validation -> {is_valid}")
    assert is_valid == True
    
    # Test 4: Inspect seed DB counts
    summary = database._inspect_existing_db(packaged_seed)
    print(f"Test 4: Seed DB summary -> {summary}")
    assert summary["document_types"] == 1
    assert summary["project_documents"] == 0
    assert summary["document_followups"] == 0
    
    # Test 5: Fresh PC simulation (no DB in target -> copies seed DB)
    with tempfile.TemporaryDirectory() as tmp_dir:
        target_fresh = os.path.join(tmp_dir, "ApexDesk Documents", "apexdesk.db")
        database._ensure_production_database(target_path=target_fresh)
        print(f"Test 5: Fresh PC ensure DB created -> {target_fresh}")
        assert os.path.exists(target_fresh)
        fresh_summary = database._inspect_existing_db(target_fresh)
        assert fresh_summary["document_types"] == 1
        assert fresh_summary["project_documents"] == 0

    # Test 6: Existing PC simulation (existing DB with custom data -> NEVER overwritten)
    with tempfile.TemporaryDirectory() as tmp_dir:
        target_existing = os.path.join(tmp_dir, "ApexDesk Documents", "apexdesk.db")
        os.makedirs(os.path.dirname(target_existing), exist_ok=True)
        conn = sqlite3.connect(target_existing)
        conn.execute("CREATE TABLE test_production (id INTEGER PRIMARY KEY, note TEXT)")
        conn.execute("INSERT INTO test_production (note) VALUES ('USER_PRODUCTION_DATA_DO_NOT_TOUCH')")
        conn.commit()
        conn.close()
        
        database._ensure_production_database(target_path=target_existing)
        print(f"Test 6: Existing PC DB preserved -> {target_existing}")
        assert os.path.exists(target_existing)
        conn = sqlite3.connect(target_existing)
        cur = conn.cursor()
        cur.execute("SELECT note FROM test_production")
        row = cur.fetchone()
        conn.close()
        assert row[0] == "USER_PRODUCTION_DATA_DO_NOT_TOUCH"
        print("Test 6: Production custom data perfectly preserved!")

    print("\n>>> ALL 6 BACKEND DATABASE TESTS PASSED SUCCESSFULLY (100%)! <<<")

if __name__ == "__main__":
    test_database_logic()
