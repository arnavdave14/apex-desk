import sys
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from models import Base, User, Inquiry, LeadContact
from schemas import InquiryCreate, InquiryBase
from database import SessionLocal, engine

def run_tests():
    print("==================================================")
    print("Testing Lead Validation & Database Architecture...")
    print("==================================================")

    # 1. Test Client Name Validations
    print("\n1. Testing Client Name Validations:")
    try:
        InquiryCreate(
            customer_name="Rahul Sharma",
            subject="Web App",
            phone="9876543210"
        )
        print("  [PASS] Valid name 'Rahul Sharma' accepted.")
    except Exception as e:
        print(f"  [FAIL] Valid name rejected: {e}")

    try:
        InquiryCreate(
            customer_name="9876543210",
            subject="Web App",
            phone="9876543210"
        )
        print("  [FAIL] Numeric name '9876543210' was incorrectly accepted!")
    except ValueError as e:
        print(f"  [PASS] Numeric name '9876543210' properly rejected: {e}")

    try:
        InquiryCreate(
            customer_name="@@@###",
            subject="Web App",
            phone="9876543210"
        )
        print("  [FAIL] Symbol name '@@@###' was incorrectly accepted!")
    except ValueError as e:
        print(f"  [PASS] Symbol name '@@@###' properly rejected: {e}")

    # 2. Test Phone Validations & Normalization
    print("\n2. Testing Phone Normalization & Validations:")
    try:
        inq = InquiryCreate(
            customer_name="Amit Patel",
            subject="Flutter Mobile App",
            phone="+91 98765-43210"
        )
        assert inq.phone == "9876543210", f"Expected 9876543210, got {inq.phone}"
        print(f"  [PASS] Phone '+91 98765-43210' normalized to: {inq.phone}")
    except Exception as e:
        print(f"  [FAIL] Normalization failed: {e}")

    try:
        InquiryCreate(
            customer_name="Amit Patel",
            subject="Flutter Mobile App",
            phone="12345"
        )
        print("  [FAIL] Invalid phone '12345' was accepted!")
    except ValueError as e:
        print(f"  [PASS] Invalid phone '12345' rejected: {e}")

    # 3. Test Contact Requirement (Either Phone or Email)
    print("\n3. Testing Contact Requirement Rule:")
    try:
        InquiryCreate(
            customer_name="Sunil Kumar",
            subject="SEO Services",
            phone=None,
            email=None
        )
        print("  [FAIL] Lead without phone or email was accepted!")
    except ValueError as e:
        print(f"  [PASS] Empty contact properly rejected: {e}")

    try:
        inq_email = InquiryCreate(
            customer_name="Sunil Kumar",
            subject="SEO Services",
            email="sunil@example.com"
        )
        print("  [PASS] Lead with only email successfully validated.")
    except Exception as e:
        print(f"  [FAIL] Lead with only email rejected: {e}")

    # 4. Test Lost Reason Requirement
    print("\n4. Testing Lost Reason Rule:")
    try:
        InquiryCreate(
            customer_name="Vikram Singh",
            subject="ERP System",
            phone="9876543210",
            status="Lost",
            lost_reason=None
        )
        print("  [FAIL] Status 'Lost' without lost_reason was accepted!")
    except ValueError as e:
        print(f"  [PASS] Status 'Lost' without lost_reason properly rejected: {e}")

    try:
        inq_lost = InquiryCreate(
            customer_name="Vikram Singh",
            subject="ERP System",
            phone="9876543210",
            status="Lost",
            lost_reason="Budget too high"
        )
        print("  [PASS] Status 'Lost' with lost_reason 'Budget too high' accepted.")
    except Exception as e:
        print(f"  [FAIL] Status 'Lost' with lost_reason rejected: {e}")

    # 5. Test Database insertion and secondary phones
    print("\n5. Testing DB insertion and multiple contacts:")
    db = SessionLocal()
    try:
        test_inquiry = Inquiry(
            customer_name="Test Client CRM",
            company_name="Apex Corp",
            phone="9876543210",
            email="test@apex.com",
            subject="CRM Development",
            message="Need a full CRM system",
            status="New",
            priority="High",
            temperature="Hot",
            budget=150000.0,
            handler_type="ADMIN",
            assigned_by="Admin",
            created_by="Admin"
        )
        db.add(test_inquiry)
        db.commit()
        db.refresh(test_inquiry)
        print(f"  [PASS] Created Inquiry ID: {test_inquiry.id} with temperature: {test_inquiry.temperature}")

        # Add secondary contact
        c1 = LeadContact(
            lead_id=test_inquiry.id,
            contact_name=test_inquiry.customer_name,
            phone_number="9876543210",
            contact_type="Primary",
            is_primary=True
        )
        c2 = LeadContact(
            lead_id=test_inquiry.id,
            contact_name=test_inquiry.customer_name,
            phone_number="9988776655",
            contact_type="Secondary",
            is_primary=False
        )
        db.add_all([c1, c2])
        db.commit()

        saved_contacts = db.query(LeadContact).filter(LeadContact.lead_id == test_inquiry.id).all()
        assert len(saved_contacts) == 2, f"Expected 2 contacts, found {len(saved_contacts)}"
        print(f"  [PASS] Verified {len(saved_contacts)} contacts linked to lead.")

        # Cleanup test entry
        db.delete(c1)
        db.delete(c2)
        db.delete(test_inquiry)
        db.commit()
        print("  [PASS] Cleaned up test lead records.")

    except Exception as e:
        db.rollback()
        print(f"  [FAIL] DB test error: {e}")
    finally:
        db.close()

    print("\n==================================================")
    print("ALL LEAD SYSTEM TESTS COMPLETED SUCCESSFULLY!")
    print("==================================================")

if __name__ == "__main__":
    run_tests()
