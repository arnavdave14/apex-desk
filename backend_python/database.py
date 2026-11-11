import logging
import os
from urllib.parse import urlparse, urlunparse

# pyrefly: ignore [missing-import]
from dotenv import load_dotenv
# pyrefly: ignore [missing-import]
from sqlalchemy import create_engine, text
# pyrefly: ignore [missing-import]
from sqlalchemy.orm import declarative_base, sessionmaker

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


def _normalize_postgres_url(raw_url: str) -> str:
    """Ensure SQLAlchemy uses psycopg v3 driver and validates real credentials."""
    url = (raw_url or "").strip()
    if url.startswith("postgres://"):
        url = "postgresql+psycopg://" + url[len("postgres://"):]
    elif url.startswith("postgresql://") and "+psycopg" not in url:
        url = "postgresql+psycopg://" + url[len("postgresql://"):]

    if not url.startswith("postgresql"):
        raise RuntimeError(
            "[Database] PostgreSQL is required. Set a valid PostgreSQL DATABASE_URL in backend_python/.env "
            "(e.g. postgresql+psycopg://postgres:YOUR_PASSWORD@localhost:5432/apexdesk)."
        )

    parsed = urlparse(url)
    if parsed.username in (None, "", "USERNAME") or parsed.password in (None, "", "PASSWORD"):
        raise RuntimeError(
            "[Database] Placeholder PostgreSQL credentials detected in backend_python/.env. "
            "Please replace USERNAME and PASSWORD in DATABASE_URL with your real PostgreSQL credentials."
        )
    return url


def ensure_postgres_database_exists(pg_url: str) -> None:
    """Create the target PostgreSQL database automatically if it does not exist yet."""
    parsed = urlparse(pg_url)
    target_db = (parsed.path or "").lstrip("/") or "apexdesk"
    admin_url = urlunparse(parsed._replace(path="/postgres"))

    admin_engine = create_engine(
        admin_url,
        isolation_level="AUTOCOMMIT",
        connect_args={"connect_timeout": 5},
    )
    try:
        with admin_engine.connect() as conn:
            exists = conn.execute(
                text("SELECT 1 FROM pg_database WHERE datname = :db_name"),
                {"db_name": target_db},
            ).scalar()
            if not exists:
                safe_ident = target_db.replace('"', '""')
                conn.execute(text(f'CREATE DATABASE "{safe_ident}"'))
                print(f"[Database] Created new PostgreSQL database: {target_db}")
                logger.info(f"Created new PostgreSQL database: {target_db}")
    finally:
        admin_engine.dispose()


if os.environ.get("APEXDESK_SEED_MODE") == "1" or os.environ.get("APEXDESK_TEST_SQLITE_MEMORY") == "1":
    engine = create_engine("sqlite:///:memory:", connect_args={"check_same_thread": False})
else:
    pg_url = _normalize_postgres_url(
        os.getenv("DEV_POSTGRES_URL") or os.getenv("DATABASE_URL", "")
    )
    ensure_postgres_database_exists(pg_url)
    engine = create_engine(
        pg_url,
        pool_pre_ping=True,
        pool_size=10,
        max_overflow=20,
        pool_recycle=1800,
        pool_timeout=30,
        connect_args={"connect_timeout": 5},
    )
    with engine.connect() as conn:
        conn.execute(text("SELECT 1"))
    print(f"[Database] Active Database: PostgreSQL -> {_mask_db_url(pg_url)}")

SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
Base = declarative_base()


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()
