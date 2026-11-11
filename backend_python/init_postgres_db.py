"""Initialize a brand-new clean PostgreSQL database for ApexDesk."""
import argparse
import os
import sys

# pyrefly: ignore [missing-import]
from sqlalchemy import text

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from database import Base, SessionLocal, engine
from init_document_tables import init_tables
import models
from security import hash_password


def initialize_clean_postgres(reset_clean: bool = False) -> None:
    if engine.dialect.name != "postgresql":
        raise RuntimeError(f"Expected PostgreSQL engine, got '{engine.dialect.name}'.")

    if reset_clean:
        print("[Init] Resetting schema for clean PostgreSQL database...")
        with engine.begin() as conn:
            conn.execute(text("DROP SCHEMA IF EXISTS public CASCADE;"))
            conn.execute(text("CREATE SCHEMA public;"))

    print("[Init] Creating all PostgreSQL tables...")
    models.Base.metadata.create_all(bind=engine)

    db = SessionLocal()
    try:
        # 1. Seed default Admin
        admin_email = os.getenv("ADMIN_EMAIL", "admin@apexdesk.com").lower().strip()
        admin_password = os.getenv("ADMIN_PASSWORD", "Admin@ApexDesk2026")
        existing_admin = db.query(models.User).filter(
            (models.User.email == admin_email) | (models.User.employee_id == "ADM-001")
        ).first()
        if not existing_admin:
            db.add(
                models.User(
                    employee_id="ADM-001",
                    name="Admin",
                    email=admin_email,
                    password_hash=hash_password(admin_password),
                    role="ADMIN",
                    department="Administration",
                    designation="System Administrator",
                    phone="+1-800-APEX",
                    salary=0.0,
                    status="Active",
                    password_status="SET",
                    is_active=True,
                )
            )
            db.commit()
            print(f"[Init] Seeded Admin account: {admin_email}")

        # 2. Seed default OfficeSetting row
        if db.query(models.OfficeSetting).count() == 0:
            db.add(models.OfficeSetting())
            db.commit()
            print("[Init] Seeded default OfficeSetting row.")
    finally:
        db.close()

    # 3. Seed DocumentTypes & Extraction Fields
    init_tables()
    print("[Init] Clean PostgreSQL database ready.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Initialize clean ApexDesk PostgreSQL database.")
    parser.add_argument(
        "--reset-clean",
        action="store_true",
        help="Drop and recreate public schema before creating tables and seed data.",
    )
    args = parser.parse_args()
    initialize_clean_postgres(reset_clean=args.reset_clean)

