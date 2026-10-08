import os
import time
import sqlite3

def check():
    setup_path = os.path.abspath('installer_output/ApexDesk_Documents_Setup.exe')
    engine_path = os.path.abspath('backend_dist/engine/engine.exe')
    seed_path = os.path.abspath('backend_dist/engine/_internal/apexdesk.db')
    flutter_path = os.path.abspath('build/windows/x64/runner/Release/project_office.exe')

    print('=== FINAL PRODUCTION BUILD METRICS & VERIFICATION ===\n')
    
    # 1. Installer exe
    assert os.path.exists(setup_path), 'Installer missing!'
    size_mb = os.path.getsize(setup_path) / (1024 * 1024)
    mtime = time.strftime('%Y-%m-%d %H:%M:%S', time.localtime(os.path.getmtime(setup_path)))
    print(f'1. Installer EXE: {setup_path}')
    print(f'   Size: {size_mb:.2f} MB ({os.path.getsize(setup_path):,} bytes)')
    print(f'   Timestamp: {mtime}')
    print(f'   Architecture: Windows 10/11 x64\n')
    
    # 2. Engine exe
    assert os.path.exists(engine_path), 'Engine missing!'
    e_size_mb = os.path.getsize(engine_path) / (1024 * 1024)
    e_mtime = time.strftime('%Y-%m-%d %H:%M:%S', time.localtime(os.path.getmtime(engine_path)))
    print(f'2. Packaged Engine EXE: {engine_path}')
    print(f'   Size: {e_size_mb:.2f} MB ({os.path.getsize(engine_path):,} bytes)')
    print(f'   Timestamp: {e_mtime}\n')
    
    # 3. Flutter exe
    assert os.path.exists(flutter_path), 'Flutter exe missing!'
    f_size_mb = os.path.getsize(flutter_path) / (1024 * 1024)
    f_mtime = time.strftime('%Y-%m-%d %H:%M:%S', time.localtime(os.path.getmtime(flutter_path)))
    print(f'3. Flutter Release EXE: {flutter_path}')
    print(f'   Size: {f_size_mb:.2f} MB ({os.path.getsize(flutter_path):,} bytes)')
    print(f'   Timestamp: {f_mtime}\n')

    # 4. Packaged Seed DB inspection
    assert os.path.exists(seed_path), 'Seed DB missing!'
    conn = sqlite3.connect(seed_path)
    cur = conn.cursor()
    tables = [r[0] for r in cur.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()]
    
    doc_types = cur.execute('SELECT name, code, is_active FROM document_types').fetchall()
    fields_count = cur.execute('SELECT count(*) FROM document_extraction_fields').fetchone()[0]
    docs_count = cur.execute('SELECT count(*) FROM project_documents').fetchone()[0] if 'project_documents' in tables else 0
    fu_count = cur.execute('SELECT count(*) FROM document_followups').fetchone()[0] if 'document_followups' in tables else 0
    parties_count = cur.execute('SELECT count(*) FROM parties').fetchone()[0] if 'parties' in tables else 0
    ledger_count = cur.execute('SELECT count(*) FROM ledger_transactions').fetchone()[0] if 'ledger_transactions' in tables else 0
    conn.close()

    print(f'4. Packaged Seed Database: {seed_path}')
    print(f'   Document Types Count: {len(doc_types)} -> {doc_types}')
    print(f'   Extraction Fields Count: {fields_count}')
    print(f'   Project Documents Count: {docs_count}')
    print(f'   Follow-ups Count: {fu_count}')
    print(f'   Parties Count: {parties_count}')
    print(f'   Ledger Transactions Count: {ledger_count}\n')

    assert len(doc_types) == 1, 'Doc types must be exactly 1'
    assert doc_types[0][0] == 'joshi scale', 'Doc type name must be joshi scale'
    assert doc_types[0][1] == 'JOSHI_SCALE', 'Doc type code must be JOSHI_SCALE'
    assert bool(doc_types[0][2]) is True, 'Doc type must be active'
    assert fields_count == 10, 'Extraction fields must be exactly 10'
    assert docs_count == 0, 'Project documents must be 0'
    assert fu_count == 0, 'Followups must be 0'
    assert parties_count == 0, 'Parties must be 0'
    assert ledger_count == 0, 'Ledger must be 0'
    
    print('>>> ALL METRICS AND ASSERTIONS VERIFIED 100% SUCCEEDED! <<<')

if __name__ == '__main__':
    check()
