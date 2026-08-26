import sys
from sqlalchemy import text
from database import engine

def migrate_lead_columns():
    print("Migrating inquiries table in PostgreSQL...")
    columns_to_add = [
        ("assigned_by", "VARCHAR"),
        ("assignment_note", "TEXT"),
        ("temperature", "VARCHAR DEFAULT 'Warm'"),
        ("requirement_type", "VARCHAR"),
        ("expected_decision_date", "TIMESTAMP WITH TIME ZONE"),
        ("preferred_contact_method", "VARCHAR"),
        ("lost_reason", "VARCHAR"),
        ("created_by", "VARCHAR"),
    ]

    with engine.connect() as conn:
        for col_name, col_type in columns_to_add:
            try:
                sql = f"ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS {col_name} {col_type};"
                conn.execute(text(sql))
                print(f"  [SUCCESS] Column '{col_name}' checked/added.")
            except Exception as e:
                print(f"  [ERROR] Adding {col_name}: {e}")
        conn.commit()

    print("Lead migration completed successfully!")

if __name__ == "__main__":
    migrate_lead_columns()
