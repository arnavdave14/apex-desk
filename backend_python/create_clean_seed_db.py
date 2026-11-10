import os
import sys
import sqlite3
from datetime import datetime, timezone

# Ensure backend_python is in sys.path
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ.setdefault("APEXDESK_SEED_MODE", "1")

from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
import models
from security import hash_password

def create_seed_db(output_path: str):
    print(f"Creating clean seed database at: {output_path}")
    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    
    if os.path.exists(output_path):
        os.remove(output_path)
        print("Removed existing file at target path.")

    db_url = f"sqlite:///{os.path.abspath(output_path)}"
    engine = create_engine(db_url, connect_args={"check_same_thread": False})
    
    # Create all schema tables cleanly
    models.Base.metadata.create_all(bind=engine)
    print("Database tables created.")

    Session = sessionmaker(bind=engine)
    session = Session()

    try:
        # 1. Seed Admin User
        admin_email = "admin@apexdesk.com"
        admin_pass = "Admin@ApexDesk2026"
        admin_user = models.User(
            employee_id="ADM-001",
            name="Admin",
            email=admin_email,
            password_hash=hash_password(admin_pass),
            role="ADMIN",
            department="Administration",
            designation="System Administrator",
            phone="+1-800-APEX",
            salary=0.0,
            status="Active",
            password_status="SET",
            password_updated_at=datetime.now(timezone.utc),
            is_active=True
        )
        session.add(admin_user)
        session.flush()

        # 2. Seed exactly 1 Document Type: 'joshi scale' (Code: 'JOSHI_SCALE')
        doc_type = models.DocumentType(
            name="joshi scale",
            code="JOSHI_SCALE",
            description="Joshi Scale Verification & Certificate Documents",
            icon="scale",
            is_active=True
        )
        session.add(doc_type)
        session.flush()

        # 3. Seed exactly 10 fields
        fields_def = [
            ("doc_date", "दिनांक", "date", "e.g. 03 Jun 2026", True, True, 1),
            ("applicant_name", "नाम प्रस्तुतकर्ता", "text", "प्रस्तुतकर्ता का नाम", True, True, 2),
            ("address", "पता", "text", "पता विवरण", False, True, 3),
            ("capacity_max", "अधिकतम (मैट्रिक टन में)", "text", "e.g. 100.00", False, True, 4),
            ("officer_name", "अधिकारी का नाम", "text", "विधिक मापविज्ञान अधिकारी", False, True, 5),
            ("next_verification_date", "अगले सत्यापन का दिनांक", "date", "e.g. 02 Jun 2027", False, True, 6),
            ("make", "कम्पनी का नाम (मेक)", "text", "e.g. JOSHI SCALES", False, True, 7),
            ("payer_name", "भुगतानकर्ता का नाम", "text", "भुगतानकर्ता का नाम", False, True, 8),
            ("application_no", "आवेदन क्रमांक", "text", "e.g. LMA-27052026-d1982", False, True, 9),
            ("kramank", "क्रमांक", "text", "e.g. 441517", False, True, 10),
        ]

        for key, label, ftype, hint, req, search, order in fields_def:
            field = models.DocumentExtractionField(
                document_type_id=doc_type.id,
                field_key=key,
                field_label=label,
                field_type=ftype,
                description_hint=hint,
                is_required=req,
                is_searchable=search,
                display_order=order
            )
            session.add(field)

        # 4. Office Settings
        settings = models.OfficeSetting(
            company_name="ApexDesk Technologies",
            company_short_name="ApexDesk",
            app_short_name="ApexDesk",
            login_tagline="Smart Document Management System",
            timezone="Asia/Kolkata",
            default_currency="INR ₹"
        )
        session.add(settings)

        session.commit()
        print("Database transaction committed successfully.")

        # Verification asserts
        type_count = session.query(models.DocumentType).count()
        field_count = session.query(models.DocumentExtractionField).count()
        doc_count = session.query(models.ProjectDocument).count()
        followup_count = session.query(models.DocumentFollowup).count()
        party_count = session.query(models.Party).count()
        user_count = session.query(models.User).count()

        print("--- VERIFICATION METRICS ---")
        print(f"Document Types: {type_count}")
        print(f"Document Extraction Fields: {field_count}")
        print(f"Project Documents: {doc_count}")
        print(f"Document Follow-ups: {followup_count}")
        print(f"Parties: {party_count}")
        print(f"Users: {user_count}")

        assert type_count == 1, f"Expected 1 DocumentType, got {type_count}"
        assert field_count == 10, f"Expected 10 DocumentExtractionFields, got {field_count}"
        assert doc_count == 0, f"Expected 0 ProjectDocuments, got {doc_count}"
        assert followup_count == 0, f"Expected 0 DocumentFollowups, got {followup_count}"
        assert party_count == 0, f"Expected 0 Parties, got {party_count}"
        assert user_count == 1, f"Expected 1 Admin User, got {user_count}"

        print("ALL VERIFICATIONS PASSED!")
    finally:
        session.close()

if __name__ == "__main__":
    target = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "backend_dist", "engine", "_internal", "apexdesk.db")
    target = os.path.abspath(target)
    create_seed_db(target)
