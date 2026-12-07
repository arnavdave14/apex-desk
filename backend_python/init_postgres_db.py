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
        # 1. Seed predefined Admins
        predefined_admins = [
            {"employee_id": "ADM-001", "name": "Arnav Dave", "email": "davearnav4@gmail.com", "password": "Hatim@12345"},
            {"employee_id": "ADM-002", "name": "Hatim", "email": "hatimpress786@gmail.com", "password": "Arnav@12345"},
            {"employee_id": "ADM-003", "name": "Sahil", "email": "aaravyaenterprises1@gmail.com", "password": "Sahil@1234"},
        ]
        for adm in predefined_admins:
            adm_email = adm["email"].lower().strip()
            existing_admin = db.query(models.User).filter(
                (models.User.email == adm_email) | (models.User.employee_id == adm["employee_id"])
            ).first()
            if not existing_admin:
                db.add(
                    models.User(
                        employee_id=adm["employee_id"],
                        name=adm["name"],
                        email=adm_email,
                        password_hash=hash_password(adm["password"]),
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
                print(f"[Init] Seeded Admin account: {adm_email}")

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

