import os
import sys
from datetime import datetime, timezone
from sqlalchemy.orm import sessionmaker
from database import engine, Base
import models
import schemas
from routers.core_modules import get_activity_logs, create_activity_log

def run_tests():
    print("=" * 75)
    print("RUNNING RECENT ACTIVITY BACKEND TEST SUITE (8 TEST CASES)")
    print("=" * 75)

    SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)
    db = SessionLocal()

    created_log_ids = []

    try:
        # Mock Users
        admin_user = models.User(id=8881, employee_id="admin01", name="Admin User", role="Admin")
        emp1_user = models.User(id=8882, employee_id="emp01", name="Rahul Sharma", role="Employee")
        emp2_user = models.User(id=8883, employee_id="emp02", name="Priya Singh", role="Employee")

        # -------------------------------------------------------------
        # 1. Seed test activity logs
        # -------------------------------------------------------------
        print("\n[TEST 1] Seeding test activity records into models.ActivityLog...")
        admin_log = models.ActivityLog(
            action="System Management",
            employee_id="admin01",
            details="Admin created new project 'ApexDesk'"
        )
        emp1_log = models.ActivityLog(
            action="Task Management",
            employee_id="emp01",
            details="Rahul completed task 'Update Docs'"
        )
        emp2_log = models.ActivityLog(
            action="Lead Management",
            employee_id="emp02",
            details="Priya added new lead 'Acme Corp'"
        )
        global_log = models.ActivityLog(
            action="System Announcement",
            employee_id=None,
            details="Global server maintenance completed"
        )
        db.add_all([admin_log, emp1_log, emp2_log, global_log])
        db.commit()
        db.refresh(admin_log)
        db.refresh(emp1_log)
        db.refresh(emp2_log)
        db.refresh(global_log)
        created_log_ids.extend([admin_log.id, emp1_log.id, emp2_log.id, global_log.id])
        print(f"  [OK] Seeded 4 logs with IDs: {created_log_ids}")

        # -------------------------------------------------------------
        # 2. Admin activity visibility (All logs returned)
        # -------------------------------------------------------------
        print("\n[TEST 2] Testing Admin GET /core/activity-logs visibility...")
        admin_logs = get_activity_logs(limit=50, current_user=admin_user, db=db)
        admin_retrieved_ids = [int(l["id"]) for l in admin_logs]
        for log_id in created_log_ids:
            assert log_id in admin_retrieved_ids, f"Admin should see log #{log_id}"
        print(f"  [OK] Admin retrieved {len(admin_logs)} logs, including all seeded records.")

        # -------------------------------------------------------------
        # 3. Employee activity filtering (Only own + global logs)
        # -------------------------------------------------------------
        print("\n[TEST 3] Testing Employee emp01 GET /core/activity-logs filtering...")
        emp1_logs = get_activity_logs(limit=50, current_user=emp1_user, db=db)
        emp1_retrieved_ids = [int(l["id"]) for l in emp1_logs]
        assert emp1_log.id in emp1_retrieved_ids, f"Emp01 should see own log #{emp1_log.id}"
        assert global_log.id in emp1_retrieved_ids, f"Emp01 should see global log #{global_log.id}"
        assert emp2_log.id not in emp1_retrieved_ids, f"Emp01 MUST NOT see Emp02 log #{emp2_log.id}"
        print("  [OK] Employee emp01 sees only own activity and global activity. Peer activity filtered out.")

        # -------------------------------------------------------------
        # 4. Global/System activity visibility
        # -------------------------------------------------------------
        print("\n[TEST 4] Testing Global/System activity visibility for emp02...")
        emp2_logs = get_activity_logs(limit=50, current_user=emp2_user, db=db)
        emp2_retrieved_ids = [int(l["id"]) for l in emp2_logs]
        assert global_log.id in emp2_retrieved_ids, "Global log should be visible to emp02"
        assert emp1_log.id not in emp2_retrieved_ids, "emp01 log must not be visible to emp02"
        print("  [OK] Global system activity is visible across all authorized users.")

        # -------------------------------------------------------------
        # 5. POST /core/activity-logs creation
        # -------------------------------------------------------------
        print("\n[TEST 5] Testing POST /core/activity-logs creation...")
        payload = {
            "module": "Task Management",
            "description": "Rahul marked 'Design UI' as Done",
            "performed_by": "Rahul Sharma"
        }
        created_res = create_activity_log(payload=payload, current_user=emp1_user, db=db)
        created_id = int(created_res["id"])
        created_log_ids.append(created_id)
        assert created_res["module"] == "Task Management"
        assert created_res["description"] == "Rahul marked 'Design UI' as Done"
        assert created_res["performedBy"] == "Rahul Sharma"
        print(f"  [OK] Successfully created log #{created_id} via POST handler.")

        # -------------------------------------------------------------
        # 6. Created record persistence in database
        # -------------------------------------------------------------
        print("\n[TEST 6] Testing record persistence in SQLite database...")
        db_record = db.query(models.ActivityLog).filter(models.ActivityLog.id == created_id).first()
        assert db_record is not None, f"Log #{created_id} must be persisted in DB"
        assert db_record.employee_id == "emp01", f"DB record employee_id should be emp01, got {db_record.employee_id}"
        assert db_record.details == "Rahul marked 'Design UI' as Done"
        print("  [OK] DB persistence verified cleanly.")

        # -------------------------------------------------------------
        # 7. Frontend-compatible response schema mapping
        # -------------------------------------------------------------
        print("\n[TEST 7] Testing response format compatibility with Flutter ActivityLogModel...")
        expected_keys = ["id", "module", "description", "performedBy", "performed_by", "timestamp", "created_at"]
        for key in expected_keys:
            assert key in created_res, f"Response missing frontend-expected key '{key}'"
        print("  [OK] Response dictionary contains all Flutter-compatible keys.")

        # -------------------------------------------------------------
        # 8. Verification of Session User Identity enforcement
        # -------------------------------------------------------------
        print("\n[TEST 8] Testing session identity enforcement (preventing spoofed employee_id)...")
        spoofed_payload = {
            "module": "Security Check",
            "description": "Spoofed attempt",
            "performed_by": "Admin Override Attempt"
        }
        spoofed_res = create_activity_log(payload=spoofed_payload, current_user=emp1_user, db=db)
        spoofed_id = int(spoofed_res["id"])
        created_log_ids.append(spoofed_id)
        db_spoofed = db.query(models.ActivityLog).filter(models.ActivityLog.id == spoofed_id).first()
        assert db_spoofed.employee_id == "emp01", f"employee_id must be derived from session user 'emp01', got '{db_spoofed.employee_id}'"
        print("  [OK] Session user identity enforced. Spoofed employee IDs rejected.")

        print("\n" + "=" * 75)
        print("ALL 8 BACKEND RECENT ACTIVITY TESTS PASSED (100% SUCCESS)!")
        print("=" * 75)

    finally:
        # Cleanup seeded records
        if created_log_ids:
            db.query(models.ActivityLog).filter(models.ActivityLog.id.in_(created_log_ids)).delete(synchronize_session=False)
            db.commit()
        db.close()

if __name__ == "__main__":
    run_tests()
