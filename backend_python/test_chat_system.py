import sys
import os
from database import SessionLocal
import models
from security import is_user_authorized_for_project

def test_chat_backend():
    print("Testing Project Chat Database & Authorization...")
    db = SessionLocal()
    try:
        # 1. Fetch first project
        project = db.query(models.Project).first()
        if not project:
            print("  [WARN] No project found in database. Skipping DB message test.")
            return

        print(f"  [OK] Found Project ID={project.id}, Name='{project.name}'")

        # 2. Fetch admin user
        admin = db.query(models.User).filter(models.User.role == "ADMIN").first()
        if admin:
            assert is_user_authorized_for_project(db, project.id, admin) == True, "Admin must have access"
            print(f"  [OK] Admin authorization verified: User {admin.id} ({admin.name})")

        # 3. Create a test message
        test_msg = models.ProjectMessage(
            project_id=project.id,
            sender_id=admin.id if admin else None,
            sender_name=admin.name if admin else "System Test",
            sender_role="ADMIN",
            message="Initial project communication channel initialized.",
            message_type="SYSTEM_UPDATE"
        )
        db.add(test_msg)
        db.commit()
        db.refresh(test_msg)
        print(f"  [OK] Created ProjectMessage ID={test_msg.id}")

        # 4. Query messages
        messages = db.query(models.ProjectMessage).filter(models.ProjectMessage.project_id == project.id).all()
        assert len(messages) >= 1, "Should find at least 1 message"
        print(f"  [OK] Total messages in project {project.id}: {len(messages)}")

        # 5. Test Chat Read record
        if admin:
            read_rec = db.query(models.ProjectChatRead).filter(
                models.ProjectChatRead.project_id == project.id,
                models.ProjectChatRead.user_id == admin.id
            ).first()
            if not read_rec:
                read_rec = models.ProjectChatRead(
                    project_id=project.id,
                    user_id=admin.id,
                    last_read_message_id=test_msg.id
                )
                db.add(read_rec)
            else:
                read_rec.last_read_message_id = test_msg.id
            db.commit()
            print(f"  [OK] Updated ProjectChatRead for Admin (last_read_message_id={test_msg.id})")

        print("ALL BACKEND CHAT TESTS PASSED SUCCESSFULLY!")
    except Exception as e:
        print(f"  [ERROR] Chat test error: {e}", file=sys.stderr)
        sys.exit(1)
    finally:
        db.close()

if __name__ == "__main__":
    test_chat_backend()
