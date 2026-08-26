import sys
import os
from database import engine, Base
import models

def migrate():
    print("Connecting to PostgreSQL and creating project chat tables...")
    try:
        models.ProjectMessage.__table__.create(bind=engine, checkfirst=True)
        print("  [SUCCESS] Table 'project_messages' created/verified.")
        models.ProjectChatRead.__table__.create(bind=engine, checkfirst=True)
        print("  [SUCCESS] Table 'project_chat_reads' created/verified.")
        print("Migration complete successfully!")
    except Exception as e:
        print(f"  [ERROR] Migration error: {e}", file=sys.stderr)
        sys.exit(1)

if __name__ == "__main__":
    migrate()
