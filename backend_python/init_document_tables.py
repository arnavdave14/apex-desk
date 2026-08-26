import sys
import os
from database import engine, SessionLocal, Base
import models

def init_tables():
    print("Creating Document Management tables in PostgreSQL...")
    models.Base.metadata.create_all(bind=engine)
    print("Tables created successfully!")

    db = SessionLocal()
    try:
        # Seed default document types if empty
        existing_types = db.query(models.DocumentType).count()
        if existing_types == 0:
            print("Seeding default Document Types and Extraction Fields...")
            
            # 1. Reports / Diagnostic & General Reports
            report_type = models.DocumentType(
                name="Diagnostic / General Report",
                code="REPORT",
                description="Medical, diagnostic, lab or inspection reports",
                icon="fileText",
                is_active=True
            )
            db.add(report_type)
            db.flush()

            # Fields for Reports
            report_fields = [
                models.DocumentExtractionField(
                    document_type_id=report_type.id,
                    field_key="name",
                    field_label="Patient / Person Name",
                    field_type="text",
                    description_hint="Full name of the patient, person, or client mentioned in the report",
                    is_required=True,
                    is_searchable=True,
                    display_order=1
                ),
                models.DocumentExtractionField(
                    document_type_id=report_type.id,
                    field_key="age",
                    field_label="Age",
                    field_type="number",
                    description_hint="Age in years if mentioned",
                    is_required=False,
                    is_searchable=True,
                    display_order=2
                ),
                models.DocumentExtractionField(
                    document_type_id=report_type.id,
                    field_key="date",
                    field_label="Report Date",
                    field_type="date",
                    description_hint="Date when the test/report was conducted (YYYY-MM-DD)",
                    is_required=True,
                    is_searchable=True,
                    display_order=3
                ),
                models.DocumentExtractionField(
                    document_type_id=report_type.id,
                    field_key="gender",
                    field_label="Gender",
                    field_type="text",
                    description_hint="Gender of the person (Male / Female / Other)",
                    is_required=False,
                    is_searchable=True,
                    display_order=4
                ),
                models.DocumentExtractionField(
                    document_type_id=report_type.id,
                    field_key="report_status",
                    field_label="Report Status / Finding",
                    field_type="text",
                    description_hint="Overall result, finding, or conclusion (e.g. Normal, Positive, Negative, High, Low)",
                    is_required=True,
                    is_searchable=True,
                    display_order=5
                ),
            ]
            db.add_all(report_fields)

            # 2. Invoices & Bills
            invoice_type = models.DocumentType(
                name="Invoice / Bill",
                code="INVOICE",
                description="Vendor bills, client invoices, and payment receipts",
                icon="receipt",
                is_active=True
            )
            db.add(invoice_type)
            db.flush()

            invoice_fields = [
                models.DocumentExtractionField(
                    document_type_id=invoice_type.id,
                    field_key="invoice_number",
                    field_label="Invoice / Bill Number",
                    field_type="text",
                    description_hint="Unique invoice or bill identifier code",
                    is_required=True,
                    is_searchable=True,
                    display_order=1
                ),
                models.DocumentExtractionField(
                    document_type_id=invoice_type.id,
                    field_key="vendor_name",
                    field_label="Vendor / Billed To",
                    field_type="text",
                    description_hint="Company or party name issuing or receiving the invoice",
                    is_required=True,
                    is_searchable=True,
                    display_order=2
                ),
                models.DocumentExtractionField(
                    document_type_id=invoice_type.id,
                    field_key="invoice_date",
                    field_label="Invoice Date",
                    field_type="date",
                    description_hint="Billing date in YYYY-MM-DD format",
                    is_required=True,
                    is_searchable=True,
                    display_order=3
                ),
                models.DocumentExtractionField(
                    document_type_id=invoice_type.id,
                    field_key="total_amount",
                    field_label="Total Amount",
                    field_type="currency",
                    description_hint="Total bill amount including taxes",
                    is_required=True,
                    is_searchable=True,
                    display_order=4
                ),
                models.DocumentExtractionField(
                    document_type_id=invoice_type.id,
                    field_key="tax_amount",
                    field_label="Tax / GST Amount",
                    field_type="currency",
                    description_hint="GST or tax amount if present",
                    is_required=False,
                    is_searchable=False,
                    display_order=5
                ),
            ]
            db.add_all(invoice_fields)

            # 3. Agreements & Contracts
            contract_type = models.DocumentType(
                name="Agreement / Contract",
                code="AGREEMENT",
                description="Client contracts, NDAs, MoUs and service agreements",
                icon="fileSignature",
                is_active=True
            )
            db.add(contract_type)
            db.flush()

            contract_fields = [
                models.DocumentExtractionField(
                    document_type_id=contract_type.id,
                    field_key="first_party",
                    field_label="First Party",
                    field_type="text",
                    description_hint="Name of the first party / organization",
                    is_required=True,
                    is_searchable=True,
                    display_order=1
                ),
                models.DocumentExtractionField(
                    document_type_id=contract_type.id,
                    field_key="second_party",
                    field_label="Second Party",
                    field_type="text",
                    description_hint="Name of the second party / client",
                    is_required=True,
                    is_searchable=True,
                    display_order=2
                ),
                models.DocumentExtractionField(
                    document_type_id=contract_type.id,
                    field_key="effective_date",
                    field_label="Effective Date",
                    field_type="date",
                    description_hint="Start date of agreement",
                    is_required=False,
                    is_searchable=True,
                    display_order=3
                ),
                models.DocumentExtractionField(
                    document_type_id=contract_type.id,
                    field_key="contract_value",
                    field_label="Contract Value",
                    field_type="currency",
                    description_hint="Total agreement monetary value if applicable",
                    is_required=False,
                    is_searchable=True,
                    display_order=4
                ),
            ]
            db.add_all(contract_fields)

            db.commit()
            print("Successfully seeded default Document Types and Fields!")
        else:
            print(f"Document Types already exist ({existing_types} found). Skipping seed.")
    except Exception as e:
        db.rollback()
        print(f"Error during initialization: {e}")
    finally:
        db.close()

if __name__ == "__main__":
    init_tables()
