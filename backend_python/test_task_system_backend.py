import os
import sys
import time
import zoneinfo
from datetime import datetime, date, timedelta
from sqlalchemy import create_engine, text
from sqlalchemy.orm import sessionmaker

# Import backend modules
from database import engine, Base
import models
import schemas
from routers.core_modules import get_tasks, create_task, update_task, delete_task, restore_task

def run_tests():
    print("=" * 75)
    print("RUNNING PHASE 1-2 CORRECTION TEST SUITE (12 VALIDATION CRITERIA)")
    print("=" * 75)

    SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
    db = SessionLocal()

    kolkata_tz = zoneinfo.ZoneInfo("Asia/Kolkata")
    today = datetime.now(kolkata_tz).date()

    created_task_ids = []

    try:
        # Mock Users
        admin_user = models.User(id=9991, employee_id="admin01", name="Admin User", role="ADMIN")
        employee_user = models.User(id=9992, employee_id="emp01", name="Rahul Sharma", role="EMPLOYEE")
        peer_user = models.User(id=9993, employee_id="emp02", name="Priya Singh", role="EMPLOYEE")

        # -------------------------------------------------------------
        # 1. Employee personal task: assigned_at MUST BE NULL
        # -------------------------------------------------------------
        print("\n[TEST 1] Employee personal task creation (assigned_at MUST be None)...")
        emp_task_in = schemas.TaskCreate(
            title="Employee Personal Task",
            description="Personal daily task",
            priority="Medium",
            task_date=today
        )
        emp_task = create_task(task=emp_task_in, current_user=employee_user, db=db)
        created_task_ids.append(emp_task.id)
        assert emp_task.created_by == "emp01"
        assert emp_task.assigned_to == "emp01"
        assert emp_task.assigned_at is None, f"Expected assigned_at=None for personal task, got {emp_task.assigned_at}"
        print(f"  [OK] Task #{emp_task.id} created: created_by='emp01', assigned_to='emp01', assigned_at={emp_task.assigned_at}")

        # -------------------------------------------------------------
        # 2. Admin assigned task: assigned_at MUST BE POPULATED
        # -------------------------------------------------------------
        print("\n[TEST 2] Admin delegated task to employee (assigned_at MUST be populated)...")
        admin_task_in = schemas.TaskCreate(
            title="Admin Delegated Task",
            description="Review logs",
            assigned_to="emp01",
            assigned_employee_name="Rahul Sharma",
            priority="Urgent",
            task_date=today
        )
        admin_task = create_task(task=admin_task_in, current_user=admin_user, db=db)
        created_task_ids.append(admin_task.id)
        assert admin_task.created_by == "admin01"
        assert admin_task.assigned_to == "emp01"
        assert admin_task.assigned_at is not None, "Expected assigned_at to be populated for delegated task"
        initial_assigned_at = admin_task.assigned_at
        print(f"  [OK] Admin task #{admin_task.id} created: created_by='admin01', assigned_to='emp01', assigned_at={admin_task.assigned_at}")

        # -------------------------------------------------------------
        # 3. Reassignment updates assigned_at
        # -------------------------------------------------------------
        print("\n[TEST 3] Reassignment updates assigned_at...")
        time.sleep(0.05) # ensure timestamp difference if resolution allows
        reassign_in = schemas.TaskUpdateRequest(assigned_to="emp02")
        reassigned_task = update_task(id=admin_task.id, data=reassign_in, current_user=admin_user, db=db)
        assert reassigned_task.assigned_to == "emp02"
        assert reassigned_task.assigned_at is not None
        assert reassigned_task.assigned_at >= initial_assigned_at
        reassigned_at = reassigned_task.assigned_at
        print(f"  [OK] Task #{admin_task.id} reassigned to 'emp02': updated assigned_at={reassigned_at}")

        # -------------------------------------------------------------
        # 4. Non-assignment edit preserves assigned_at
        # -------------------------------------------------------------
        print("\n[TEST 4] Non-assignment edit preserves assigned_at...")
        edit_in = schemas.TaskUpdateRequest(title="Updated Title Without Reassignment", priority="High")
        edited_task = update_task(id=admin_task.id, data=edit_in, current_user=admin_user, db=db)
        assert edited_task.assigned_at == reassigned_at, f"assigned_at was unexpectedly altered: {edited_task.assigned_at} vs {reassigned_at}"
        print(f"  [OK] Task #{admin_task.id} updated title/priority: assigned_at strictly preserved as {edited_task.assigned_at}")

        # -------------------------------------------------------------
        # 5. Future task_date does NOT appear in today's query (Case A & Case D)
        # -------------------------------------------------------------
        print("\n[TEST 5] Future task_date does NOT appear in today's query (Case A & Case D)...")
        future_date = today + timedelta(days=5)
        future_task_in = schemas.TaskCreate(
            title="Future Scheduled Work (Case A/D)",
            task_date=future_date,
            assigned_to="emp01"
        )
        future_task = create_task(task=future_task_in, current_user=employee_user, db=db)
        created_task_ids.append(future_task.id)

        today_results = get_tasks(date=today, current_user=employee_user, db=db)
        today_ids = [t.id for t in today_results]
        assert future_task.id not in today_ids, f"Future task #{future_task.id} incorrectly leaked into today's tasks!"
        print(f"  [OK] Future task (task_date={future_date}) correctly excluded from today's query (date={today})")

        # -------------------------------------------------------------
        # 6. Today's task_date appears correctly (Case B)
        # -------------------------------------------------------------
        print("\n[TEST 6] Today's task_date appears correctly (Case B)...")
        assert emp_task.id in today_ids, f"Today's task #{emp_task.id} should appear in today's query"
        print(f"  [OK] Today's task #{emp_task.id} (task_date={today}) correctly returned in today's query")

        # -------------------------------------------------------------
        # 7. Incomplete past task carries over as overdue (Case C)
        # -------------------------------------------------------------
        print("\n[TEST 7] Incomplete past task carries over (Case C)...")
        past_date = today - timedelta(days=2)
        carry_over_task_in = schemas.TaskCreate(
            title="Past Incomplete Carry-Over (Case C)",
            task_date=past_date,
            status="Pending",
            assigned_to="emp01"
        )
        carry_task = create_task(task=carry_over_task_in, current_user=employee_user, db=db)
        created_task_ids.append(carry_task.id)

        refreshed_today_results = get_tasks(date=today, current_user=employee_user, db=db)
        refreshed_today_ids = [t.id for t in refreshed_today_results]
        assert carry_task.id in refreshed_today_ids, f"Past incomplete task #{carry_task.id} should carry over into today's list"
        print(f"  [OK] Incomplete task #{carry_task.id} (task_date={past_date}) correctly carried over into today's list")

        # -------------------------------------------------------------
        # 8. Historical date query works correctly
        # -------------------------------------------------------------
        print("\n[TEST 8] Historical date query works without leaking subsequent tasks...")
        past_query_results = get_tasks(date=past_date, current_user=employee_user, db=db)
        past_query_ids = [t.id for t in past_query_results]
        assert carry_task.id in past_query_ids, f"Task #{carry_task.id} scheduled for {past_date} should appear on that date"
        assert emp_task.id not in past_query_ids, f"Today's task #{emp_task.id} should NOT appear on historical date {past_date}"
        assert future_task.id not in past_query_ids, f"Future task #{future_task.id} should NOT appear on historical date {past_date}"
        print(f"  [OK] Query for historical date {past_date} correctly scoped: returned past work without leaking later tasks")

        # -------------------------------------------------------------
        # 9. Employee cannot see another employee's tasks
        # -------------------------------------------------------------
        print("\n[TEST 9] Employee cannot see another employee's private tasks...")
        peer_task_in = schemas.TaskCreate(
            title="Peer Private Task",
            task_date=today
        )
        peer_task = create_task(task=peer_task_in, current_user=peer_user, db=db)
        created_task_ids.append(peer_task.id)

        emp_view = get_tasks(date=today, current_user=employee_user, db=db)
        emp_view_ids = [t.id for t in emp_view]
        assert peer_task.id not in emp_view_ids, f"Employee #{employee_user.employee_id} can see peer task #{peer_task.id}!"
        print(f"  [OK] Employee 'emp01' cannot see private tasks belonging to 'emp02'")

        # -------------------------------------------------------------
        # 10. Employee cannot delete Admin task (HTTP 403)
        # -------------------------------------------------------------
        print("\n[TEST 10] Employee cannot delete Admin-assigned task (MUST be HTTP 403)...")
        try:
            delete_task(id=admin_task.id, current_user=employee_user, db=db)
            assert False, "Security failure: Employee was able to delete Admin-created task!"
        except Exception as e:
            assert getattr(e, 'status_code', None) == 403
            print(f"  [OK] Correctly rejected with 403 Forbidden: {e.detail}")

        # -------------------------------------------------------------
        # 11. Employee can delete own personal task (Soft-Delete)
        # -------------------------------------------------------------
        print("\n[TEST 11] Employee can delete own personal task (Soft-Delete)...")
        del_res = delete_task(id=emp_task.id, current_user=employee_user, db=db)
        assert del_res["success"] is True
        db_check = db.query(models.Task).filter(models.Task.id == emp_task.id).first()
        assert db_check.is_deleted is True
        print(f"  [OK] Task #{emp_task.id} soft-deleted (is_deleted=True in DB)")

        # -------------------------------------------------------------
        # 12. Soft-delete and restore work
        # -------------------------------------------------------------
        print("\n[TEST 12] Soft-delete and restore work (Undo)...")
        restored = restore_task(id=emp_task.id, current_user=employee_user, db=db)
        assert restored.is_deleted is False
        db_check2 = db.query(models.Task).filter(models.Task.id == emp_task.id).first()
        assert db_check2.is_deleted is False
        print(f"  [OK] Task #{emp_task.id} restored successfully (is_deleted=False in DB)")

        print("=" * 75)
        print("ALL 12 VALIDATION TESTS PASSED WITH 100% SUCCESS!")
        print("=" * 75)

    finally:
        # Clean up all created test records
        if created_task_ids:
            db.query(models.Task).filter(models.Task.id.in_(created_task_ids)).delete(synchronize_session=False)
            db.commit()
            print(f"[CLEANUP] Cleaned up {len(created_task_ids)} test tasks from database.")
        db.close()

if __name__ == "__main__":
    run_tests()
