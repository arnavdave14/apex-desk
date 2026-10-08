import os
import sys
from sqlalchemy import text
from database import engine

def migrate_task_columns():
    print("=" * 60)
    print("Migrating tasks table for Unified Task System...")
    print("=" * 60)

    dialect_name = engine.dialect.name
    print(f"Detected database dialect: {dialect_name}")

    with engine.connect() as conn:
        if dialect_name == "sqlite":
            # SQLite does not support IF NOT EXISTS in ADD COLUMN
            result = conn.execute(text("PRAGMA table_info(tasks);"))
            existing_columns = {row[1] for row in result.fetchall()}
            print(f"Existing tasks columns in SQLite: {existing_columns}")

            columns_to_add = [
                ("created_by", "VARCHAR"),
                ("task_date", "DATE"),
                ("assigned_at", "TIMESTAMP"),
                ("completed_at", "TIMESTAMP"),
                ("is_deleted", "BOOLEAN DEFAULT 0"),
            ]

            for col_name, col_type in columns_to_add:
                if col_name not in existing_columns:
                    try:
                        sql = f"ALTER TABLE tasks ADD COLUMN {col_name} {col_type};"
                        conn.execute(text(sql))
                        print(f"  [SUCCESS] SQLite added column '{col_name}'.")
                    except Exception as e:
                        print(f"  [ERROR] SQLite adding {col_name}: {e}")
                else:
                    print(f"  [INFO] SQLite column '{col_name}' already exists.")
        else:
            # PostgreSQL path with IF NOT EXISTS
            columns_to_add = [
                ("created_by", "VARCHAR"),
                ("task_date", "DATE"),
                ("assigned_at", "TIMESTAMP WITH TIME ZONE"),
                ("completed_at", "TIMESTAMP WITH TIME ZONE"),
                ("is_deleted", "BOOLEAN DEFAULT FALSE"),
            ]

            for col_name, col_type in columns_to_add:
                try:
                    sql = f"ALTER TABLE tasks ADD COLUMN IF NOT EXISTS {col_name} {col_type};"
                    conn.execute(text(sql))
                    print(f"  [SUCCESS] Postgres checked/added column '{col_name}'.")
                except Exception as e:
                    print(f"  [ERROR] Postgres adding {col_name}: {e}")

        # Add index on task_date if not exists
        try:
            if dialect_name == "sqlite":
                conn.execute(text("CREATE INDEX IF NOT EXISTS ix_tasks_task_date ON tasks (task_date);"))
            else:
                conn.execute(text("CREATE INDEX IF NOT EXISTS ix_tasks_task_date ON tasks (task_date);"))
            print("  [SUCCESS] Index on task_date checked/created.")
        except Exception as e:
            print(f"  [INFO] Index creation notice: {e}")

        conn.commit()

    print("=" * 60)
    print("Tasks table migration completed successfully!")
    print("=" * 60)

if __name__ == "__main__":
    migrate_task_columns()
