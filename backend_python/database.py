import os
import sys
import logging
from urllib.parse import urlparse
# pyrefly: ignore [missing-import]
from sqlalchemy import create_engine, event
# pyrefly: ignore [missing-import]
from sqlalchemy.orm import sessionmaker, declarative_base
# pyrefly: ignore [missing-import]
from dotenv import load_dotenv

# Always resolve paths relative to this file's directory
_BASE_DIR = os.path.dirname(os.path.abspath(__file__))

load_dotenv(os.path.join(_BASE_DIR, ".env"))

logger = logging.getLogger(__name__)

def _mask_db_url(url: str) -> str:
    """Mask credentials in database URL to prevent credential leakage in logs."""
    try:
        parsed = urlparse(url)
        host = parsed.hostname or "localhost"
        port = f":{parsed.port}" if parsed.port else ""
        database = parsed.path.lstrip("/")
        return f"{parsed.scheme}://***:***@{host}{port}/{database}"
    except Exception:
        return "postgresql://***:***@host:port/database"

import shutil
import sqlite3

def _get_windows_documents_folder() -> str:
    """Resolves the Windows user Documents folder via Shell API (handles OneDrive redirection)."""
    if sys.platform == "win32":
        try:
            import ctypes.wintypes
            buf = ctypes.create_unicode_buffer(ctypes.wintypes.MAX_PATH)
            # CSIDL_PERSONAL = 5
            ctypes.windll.shell32.SHGetFolderPathW(None, 5, None, 0, buf)
            if buf.value and os.path.exists(buf.value):
                return buf.value
        except Exception as e:
            logger.debug(f"Could not query Windows CSIDL_PERSONAL: {e}")

    user_profile = os.environ.get("USERPROFILE") or os.path.expanduser("~")
    onedrive_docs = os.path.join(user_profile, "OneDrive", "Documents")
    if os.path.exists(onedrive_docs):
        return onedrive_docs

    return os.path.join(user_profile, "Documents")

def _inspect_existing_db(db_path: str):
    """Safely inspects a SQLite database file in read-only mode."""
    if not os.path.exists(db_path) or not os.path.isfile(db_path):
        return None
    
    info = {
        "path": db_path,
        "size": os.path.getsize(db_path),
        "mtime": os.path.getmtime(db_path),
        "project_documents": 0,
        "document_followups": 0,
        "document_types": 0,
        "has_data": False,
        "is_valid": False,
    }

    conn = None
    try:
        conn = sqlite3.connect(f"file:{os.path.abspath(db_path)}?mode=ro", uri=True)
        cur = conn.cursor()
        tables = [r[0] for r in cur.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()]
        if "project_documents" in tables:
            info["project_documents"] = cur.execute("SELECT count(*) FROM project_documents").fetchone()[0]
        if "document_followups" in tables:
            info["document_followups"] = cur.execute("SELECT count(*) FROM document_followups").fetchone()[0]
        if "document_types" in tables:
            info["document_types"] = cur.execute("SELECT count(*) FROM document_types").fetchone()[0]
            
        info["has_data"] = (info["project_documents"] > 0 or info["document_followups"] > 0)
        info["is_valid"] = True
    except Exception as e:
        logger.debug(f"Could not inspect DB at {db_path}: {e}")
    finally:
        if conn:
            try:
                conn.close()
            except Exception:
                pass
        
    return info

def _validate_seed_database(seed_path: str) -> bool:
    """Verifies that the packaged seed DB contains exactly the clean Joshi Scale schema & data."""
    if not os.path.exists(seed_path) or not os.path.isfile(seed_path):
        return False
    if os.path.getsize(seed_path) < 1024:
        return False

    conn = None
    try:
        conn = sqlite3.connect(f"file:{os.path.abspath(seed_path)}?mode=ro", uri=True)
        cur = conn.cursor()

        tables = [r[0] for r in cur.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()]
        if "document_types" not in tables or "document_extraction_fields" not in tables:
            return False

        # 1. Exactly 1 Joshi Scale document type
        dt_count = cur.execute("SELECT count(*) FROM document_types").fetchone()[0]
        if dt_count != 1:
            return False
            
        dt_row = cur.execute("SELECT code, name FROM document_types LIMIT 1").fetchone()
        if not dt_row or dt_row[0] != "JOSHI_SCALE":
            return False

        # 2. Exactly 10 Hindi extraction fields
        field_count = cur.execute("SELECT count(*) FROM document_extraction_fields").fetchone()[0]
        if field_count != 10:
            return False

        # 3. Exactly 0 production records
        doc_count = cur.execute("SELECT count(*) FROM project_documents").fetchone()[0] if "project_documents" in tables else 0
        fu_count = cur.execute("SELECT count(*) FROM document_followups").fetchone()[0] if "document_followups" in tables else 0
        parties_count = cur.execute("SELECT count(*) FROM parties").fetchone()[0] if "parties" in tables else 0
        ledger_count = cur.execute("SELECT count(*) FROM ledger_transactions").fetchone()[0] if "ledger_transactions" in tables else 0

        if doc_count != 0 or fu_count != 0 or parties_count != 0 or ledger_count != 0:
            return False

        return True
    except Exception as e:
        logger.error(f"Seed DB validation exception: {e}")
        return False
    finally:
        if conn:
            try:
                conn.close()
            except Exception:
                pass

def _locate_packaged_seed_db() -> str:
    """Locates the packaged clean seed database file next to runtime or in workspace."""
    search_paths = []
    
    # 1. PyInstaller frozen runtime
    if getattr(sys, "frozen", False):
        exe_dir = os.path.dirname(sys.executable)
        search_paths.append(os.path.join(exe_dir, "_internal", "apexdesk.db"))
        search_paths.append(os.path.join(exe_dir, "apexdesk.db"))
        if hasattr(sys, "_MEIPASS"):
            search_paths.append(os.path.join(sys._MEIPASS, "apexdesk.db"))
            search_paths.append(os.path.join(sys._MEIPASS, "_internal", "apexdesk.db"))
            
    # 2. Development / Workspace paths
    search_paths.append(os.path.join(_BASE_DIR, "..", "backend_dist", "engine", "_internal", "apexdesk.db"))
    search_paths.append(os.path.join(_BASE_DIR, "dist", "engine", "_internal", "apexdesk.db"))
    search_paths.append(os.path.join(_BASE_DIR, "_internal", "apexdesk.db"))

    for p in search_paths:
        abs_p = os.path.abspath(p)
        if os.path.exists(abs_p) and os.path.isfile(abs_p):
            return abs_p

    return ""

def _resolve_production_sqlite_path() -> str:
    """
    Resolves the production SQLite database path handling Windows Documents (including OneDrive).
    Deterministically selects existing active DB if present without overwriting.
    """
    override_path = os.environ.get("APEXDESK_DB_PATH")
    if override_path:
        return os.path.abspath(override_path)

    user_profile = os.environ.get("USERPROFILE") or os.path.expanduser("~")
    candidates = []

    # 1. Official Windows Documents folder (Shell API / OneDrive)
    shell_docs = _get_windows_documents_folder()
    if shell_docs:
        candidates.append(os.path.join(shell_docs, "ApexDesk Documents", "apexdesk.db"))

    # 2. %USERPROFILE%\OneDrive\Documents\ApexDesk Documents
    onedrive_path = os.path.join(user_profile, "OneDrive", "Documents", "ApexDesk Documents", "apexdesk.db")
    if onedrive_path not in candidates:
        candidates.append(onedrive_path)

    # 3. %USERPROFILE%\Documents\ApexDesk Documents
    standard_path = os.path.join(user_profile, "Documents", "ApexDesk Documents", "apexdesk.db")
    if standard_path not in candidates:
        candidates.append(standard_path)

    # Inspect all candidate DB files that exist
    existing_infos = []
    for cp in candidates:
        info = _inspect_existing_db(cp)
        if info and info["is_valid"]:
            existing_infos.append(info)

    if existing_infos:
        # If only one exists, select it
        if len(existing_infos) == 1:
            return existing_infos[0]["path"]

        # If multiple exist, prioritize the one containing real production data
        with_data = [info for info in existing_infos if info["has_data"]]
        if len(with_data) == 1:
            return with_data[0]["path"]
        elif len(with_data) > 1:
            # Sort by project_documents desc, then modification time desc
            with_data.sort(key=lambda x: (x["project_documents"], x["document_followups"], x["mtime"]), reverse=True)
            return with_data[0]["path"]

        # Neither has data: prioritize the primary shell docs path, then most recently modified
        for info in existing_infos:
            if shell_docs and info["path"].startswith(shell_docs):
                return info["path"]
        existing_infos.sort(key=lambda x: x["mtime"], reverse=True)
        return existing_infos[0]["path"]

    # If no DB file exists yet, choose primary shell docs path
    primary_docs = shell_docs or os.path.join(user_profile, "Documents")
    return os.path.join(primary_docs, "ApexDesk Documents", "apexdesk.db")

def _ensure_production_database(target_path: str):
    """
    Guarantees first-run initialization from packaged seed DB if no database exists.
    Preserves existing databases 100% without modification.
    """
    if os.path.exists(target_path) and os.path.getsize(target_path) > 0:
        print(f"[Database] Existing production DB found: {target_path}")
        print("[Database] Preserving existing database.")
        logger.info(f"Preserving existing database at: {target_path}")
        return

    print(f"[Database] Production DB not found at: {target_path}")
    print("[Database] Initializing from packaged seed DB.")
    logger.info("Initializing from packaged seed DB.")

    seed_path = _locate_packaged_seed_db()
    if not seed_path:
        error_msg = "[Database] ERROR: Packaged seed DB not found in any search path. Cannot create empty DB."
        print(error_msg)
        logger.critical(error_msg)
        raise RuntimeError(error_msg)

    if not _validate_seed_database(seed_path):
        error_msg = f"[Database] ERROR: Packaged seed DB at {seed_path} is invalid or corrupted. Startup aborted."
        print(error_msg)
        logger.critical(error_msg)
        raise RuntimeError(error_msg)

    os.makedirs(os.path.dirname(target_path), exist_ok=True)
    shutil.copy2(seed_path, target_path)
    print(f"[Database] Seed DB copied successfully to: {target_path}")
    logger.info(f"Seed DB copied successfully from {seed_path} to {target_path}")

def _make_sqlite_engine(path: str):
    """Create a SQLite engine with performance optimisations (WAL mode)."""
    os.makedirs(os.path.dirname(path), exist_ok=True)
    eng = create_engine(f"sqlite:///{path}", connect_args={"check_same_thread": False})
    @event.listens_for(eng, "connect")
    def set_sqlite_pragma(dbapi_conn, _):
        cursor = dbapi_conn.cursor()
        cursor.execute("PRAGMA journal_mode=WAL;")
        cursor.execute("PRAGMA synchronous=NORMAL;")
        cursor.execute("PRAGMA foreign_keys=ON;")
        cursor.close()
    return eng

# Determine environment and active database
is_frozen = getattr(sys, "frozen", False)
use_postgres = os.getenv("USE_POSTGRES", "").lower() in ("true", "1", "yes")
pg_url = os.getenv("DEV_POSTGRES_URL") or os.getenv("DATABASE_URL", "")

engine = None

if os.environ.get("APEXDESK_SEED_MODE") == "1":
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})

elif is_frozen:
    # 1. Frozen / Production Windows Client:
    sqlite_path = _resolve_production_sqlite_path()
    _ensure_production_database(sqlite_path)
    engine = _make_sqlite_engine(sqlite_path)
    print(f"[Database] Production DB: {sqlite_path}")

elif use_postgres and pg_url and pg_url.startswith("postgresql"):
    # 2. Development mode with explicit USE_POSTGRES=true:
    try:
        pg_engine = create_engine(pg_url, connect_args={"connect_timeout": 3})
        with pg_engine.connect() as conn:
            pass
        engine = pg_engine
        masked_url = _mask_db_url(pg_url)
        print(f"[Database] Active Database: PostgreSQL -> {masked_url}")
    except Exception as e:
        print(f"[Database] PostgreSQL unavailable ({e}). Falling back to production SQLite.")
        sqlite_path = _resolve_production_sqlite_path()
        _ensure_production_database(sqlite_path)
        engine = _make_sqlite_engine(sqlite_path)
        print(f"[Database] Production DB: {sqlite_path}")

else:
    # 3. Development mode without USE_POSTGRES=true:
    sqlite_path = _resolve_production_sqlite_path()
    _ensure_production_database(sqlite_path)
    engine = _make_sqlite_engine(sqlite_path)
    print(f"[Database] Production DB: {sqlite_path}")

SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

Base = declarative_base()

def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()
