import os
import sys
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker

# Ensure paths are correct
sys.path.append(os.path.dirname(os.path.abspath(__file__)))

import models
from database import Base

def migrate():
    print("Starting migration from SQLite to PostgreSQL...")

    # SQLite configuration
    sqlite_url = "sqlite:///./apexdesk.db"
    sqlite_engine = create_engine(sqlite_url)
    SqliteSessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=sqlite_engine)
    
    # PostgreSQL configuration
    pg_url = os.getenv("DATABASE_URL", "postgresql+psycopg://postgres:postgres@localhost:5432/apexdesk")
    if not pg_url.startswith("postgresql"):
        pg_url = "postgresql+psycopg://postgres:postgres@localhost:5432/apexdesk"
    
    print(f"Connecting to PostgreSQL at {pg_url}...")
    try:
        pg_engine = create_engine(pg_url)
        PgSessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=pg_engine)
    except Exception as e:
        print(f"Failed to connect to PostgreSQL: {e}")
        print("Please ensure PostgreSQL is running and the database 'apexdesk' exists.")
        sys.exit(1)

    # Initialize PostgreSQL schema
    print("Initializing PostgreSQL tables...")
    Base.metadata.create_all(bind=pg_engine)

    sqlite_db = SqliteSessionLocal()
    pg_db = PgSessionLocal()

    # Tables to migrate
    models_to_migrate = [models.User, models.OTP]

    for model in models_to_migrate:
        table_name = model.__tablename__
        print(f"Migrating table: {table_name}")
        
        # Read from SQLite
        sqlite_records = sqlite_db.query(model).all()
        print(f"Found {len(sqlite_records)} records in SQLite for {table_name}")

        if not sqlite_records:
            continue

        # Delete existing records in PG to avoid conflict during migration testing
        pg_db.query(model).delete()
        
        # Extract dictionary representations and insert to PG
        # Expunge the objects so they can be merged or inserted
        for record in sqlite_records:
            sqlite_db.expunge(record)
            from sqlalchemy.orm import make_transient
            make_transient(record)
            pg_db.add(record)
        
        try:
            pg_db.commit()
            print(f"Successfully migrated {len(sqlite_records)} records to {table_name} in PostgreSQL.")
        except Exception as e:
            pg_db.rollback()
            print(f"Error migrating {table_name}: {e}")

    sqlite_db.close()
    pg_db.close()

    print("Migration completed.")

if __name__ == "__main__":
    migrate()
