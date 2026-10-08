import sys
import os
import asyncio
from database import SessionLocal
import models
import schemas
from security import (
    is_user_authorized_for_project,
    is_user_authorized_for_project_chat,
    is_user_project_manager_or_admin,
)
from ws_manager import project_ws_manager

def test_strict_project_chat():
    print("Testing Strict Project Chat Access & Features...")
    db = SessionLocal()
    try:
        # Fetch an active project
        project = db.query(models.Project).first()
        assert project is not None, "A test project must exist"
        print(f"  Testing on Project ID={project.id} ('{project.name}')")

        # 1. Admin user
        admin_user = db.query(models.User).filter(models.User.role == "ADMIN").first()
        if admin_user:
            assert is_user_authorized_for_project_chat(db, project.id, admin_user) == True, "Admin must have chat access"
            print("  [OK] Admin has chat access")

        # 2. Setup Project Member
        # Find or create a test employee user
        test_emp = db.query(models.User).filter(models.User.role == "EMPLOYEE").first()
        assert test_emp is not None, "An employee user must exist"
        emp_id = test_emp.employee_id or "TEST_EMP_99"

        # Ensure not member initially
        db.query(models.ProjectMember).filter(
            models.ProjectMember.project_id == project.id,
            models.ProjectMember.employee_id == emp_id
        ).delete()
        db.commit()

        # Ensure no task assigned initially
        task = db.query(models.Task).filter(
            models.Task.project_id == project.id,
            models.Task.assigned_to == emp_id
        ).first()
        if task:
            task.assigned_to = None
            db.commit()

        # Test: Unrelated employee -> denied chat access
        assert is_user_authorized_for_project_chat(db, project.id, test_emp) == False, "Unrelated employee must NOT have chat access"
        print("  [OK] Unrelated employee denied chat access")

        # Test: Task Assignee who is NOT a project member
        # Assign a task to employee in this project
        test_task = db.query(models.Task).filter(models.Task.project_id == project.id).first()
        if not test_task:
            test_task = models.Task(
                project_id=project.id,
                title="Test Task for Auth",
                assigned_to=emp_id,
                status="TODO"
            )
            db.add(test_task)
        else:
            test_task.assigned_to = emp_id
        db.commit()

        # Task assignee should have project access (for task viewing)...
        assert is_user_authorized_for_project(db, project.id, test_emp) == True, "Task assignee has project access"
        # ... BUT MUST NOT have Project Chat access!
        assert is_user_authorized_for_project_chat(db, project.id, test_emp) == False, "Task assignee must NOT have chat access"
        print("  [OK] Task assignee who is NOT a project member is strictly DENIED chat access")

        # Test: Add as Project Member
        new_member = models.ProjectMember(
            project_id=project.id,
            employee_id=emp_id,
            employee_name=test_emp.name,
            role="Developer"
        )
        db.add(new_member)
        db.commit()

        # Now as project member -> GRANTED chat access
        assert is_user_authorized_for_project_chat(db, project.id, test_emp) == True, "Project Member must have chat access"
        print("  [OK] Added member is GRANTED chat access")

        # Test: Message Pinning & Reactions
        msg = models.ProjectMessage(
            project_id=project.id,
            sender_id=test_emp.id,
            sender_name=test_emp.name,
            sender_employee_id=emp_id,
            sender_role="EMPLOYEE",
            message="Testing @admin reactions and pin feature",
            message_type="TEXT",
            is_pinned=False
        )
        db.add(msg)
        db.commit()
        db.refresh(msg)

        # Pin the message
        msg.is_pinned = True
        msg.pinned_by_id = test_emp.id
        msg.pinned_by_name = test_emp.name
        db.commit()
        db.refresh(msg)
        assert msg.is_pinned == True, "Message must be pinned"
        print("  [OK] Message pinned successfully")

        # Add reaction
        rxn = models.ProjectMessageReaction(
            message_id=msg.id,
            project_id=project.id,
            user_id=test_emp.id,
            user_name=test_emp.name,
            employee_id=emp_id,
            reaction="👍"
        )
        db.add(rxn)
        db.commit()

        rxns = db.query(models.ProjectMessageReaction).filter(models.ProjectMessageReaction.message_id == msg.id).all()
        assert len(rxns) == 1, "Must have 1 reaction"
        assert rxns[0].reaction == "👍", "Reaction must match"
        print("  [OK] Message reaction added successfully")

        # Toggle reaction off
        db.delete(rxns[0])
        db.commit()
        rxns_after = db.query(models.ProjectMessageReaction).filter(models.ProjectMessageReaction.message_id == msg.id).all()
        assert len(rxns_after) == 0, "Reaction must be removed"
        print("  [OK] Message reaction toggled off successfully")

        # Test: Member Removal & WebSocket Disconnection
        # Fake websocket registration
        class DummyWebSocket:
            def __init__(self):
                self.closed = False
                self.sent_messages = []
            async def send_text(self, text):
                self.sent_messages.append(text)
            async def close(self, code=1000):
                self.closed = True

        dummy_ws = DummyWebSocket()
        project_ws_manager.register(project.id, dummy_ws, user_id=test_emp.id, employee_id=emp_id, user_name=test_emp.name)
        assert dummy_ws in project_ws_manager.active_rooms[project.id], "Dummy WS should be in active room"

        # Disconnect member
        asyncio.run(project_ws_manager.disconnect_member(project.id, employee_id=emp_id, user_id=test_emp.id))
        assert dummy_ws not in project_ws_manager.active_rooms.get(project.id, set()), "Dummy WS must be removed from active room"
        assert dummy_ws.closed == True, "WebSocket must be closed upon member removal"
        print("  [OK] WebSocket disconnected and member removed from active room")

        # Remove ProjectMember from DB
        db.query(models.ProjectMember).filter(
            models.ProjectMember.project_id == project.id,
            models.ProjectMember.employee_id == emp_id
        ).delete()
        db.commit()

        assert is_user_authorized_for_project_chat(db, project.id, test_emp) == False, "Removed member must NOT have chat access"
        print("  [OK] Removed member access revoked in database")

        # Cleanup test message
        db.delete(msg)
        db.commit()

        print("\nALL STRICT CHAT AUTH & FEATURE TESTS PASSED!")

    finally:
        db.close()

if __name__ == "__main__":
    test_strict_project_chat()
