import os
import logging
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

DATABASE_URL = os.getenv("DATABASE_URL", f"sqlite:///{os.path.join(_BASE_DIR, 'apexdesk.db')}")

engine = None

def _make_sqlite_engine(path: str):
    """Create a SQLite engine with performance optimisations (WAL mode)."""
    eng = create_engine(f"sqlite:///{path}", connect_args={"check_same_thread": False})
    # Enable WAL mode for better concurrent read performance
    @event.listens_for(eng, "connect")
    def set_sqlite_pragma(dbapi_conn, _):
        cursor = dbapi_conn.cursor()
        cursor.execute("PRAGMA journal_mode=WAL;")
        cursor.execute("PRAGMA synchronous=NORMAL;")
        cursor.execute("PRAGMA foreign_keys=ON;")
        cursor.close()
    return eng

def _resolve_sqlite_path(raw_url: str = "") -> str:
    """Resolves SQLite file path to a writable user directory (ApexDesk Documents)."""
    if raw_url and raw_url.startswith("sqlite:///"):
        path = raw_url.replace("sqlite:///", "")
        if os.path.isabs(path):
            os.makedirs(os.path.dirname(path), exist_ok=True)
            return path
    
    # Priority 1: User Documents / ApexDesk Documents (reliable write permission without admin rights)
    try:
        user_docs = os.path.join(os.path.expanduser("~"), "Documents", "ApexDesk Documents")
        os.makedirs(user_docs, exist_ok=True)
        test_file = os.path.join(user_docs, ".perm_check")
        with open(test_file, "w") as f:
            f.write("1")
        os.remove(test_file)
        return os.path.join(user_docs, "apexdesk.db")
    except Exception:
        pass

    # Priority 2: LOCALAPPDATA / APPDATA
    appdata = os.environ.get("LOCALAPPDATA") or os.environ.get("APPDATA")
    if appdata:
        try:
            folder = os.path.join(appdata, "ApexDesk Documents")
            os.makedirs(folder, exist_ok=True)
            return os.path.join(folder, "apexdesk.db")
        except Exception:
            pass

    # Priority 3: Base dir fallback
    return os.path.join(_BASE_DIR, "apexdesk.db")

if DATABASE_URL.startswith("postgresql"):
    try:
        pg_engine = create_engine(DATABASE_URL, connect_args={'connect_timeout': 3})
        with pg_engine.connect() as conn:
            pass
        engine = pg_engine
        print("[Database] Connected to PostgreSQL.")
    except Exception as e:
        print(f"[Database] PostgreSQL unavailable ({e}). Using local SQLite.")
        sqlite_path = _resolve_sqlite_path()
        engine = _make_sqlite_engine(sqlite_path)
        print(f"[Database] SQLite initialized at: {sqlite_path}")

elif DATABASE_URL.startswith("sqlite"):
    sqlite_path = _resolve_sqlite_path(DATABASE_URL)
    engine = _make_sqlite_engine(sqlite_path)
    print(f"[Database] Using SQLite: {sqlite_path}")

else:
    sqlite_path = _resolve_sqlite_path()
    engine = _make_sqlite_engine(sqlite_path)
    print(f"[Database] Defaulted to SQLite: {sqlite_path}")

SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

Base = declarative_base()

def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()

