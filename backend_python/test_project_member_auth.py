import os
import sys

# Ensure backend_python directory is in path
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from fastapi import HTTPException
from database import SessionLocal
import models
import schemas
from security import is_user_project_manager_or_admin, is_user_authorized_for_project
from routers.core_modules import add_project_member, remove_project_member

def run_tests():
    print("=" * 80)
    print("PROJECT TEAM MEMBER AUTHORIZATION & ASSIGNMENT TEST SUITE")
    print("=" * 80)

    db = SessionLocal()

    created_project_ids = []
    created_member_ids = []

    try:
        # Create 2 Test Projects:
        # Project 1: Managed by EMP_PM_1 (Pratham)
        # Project 2: Managed by EMP_PM_2 (Other Manager)
        proj1 = models.Project(
            name="Alpha Testing Platform",
            manager_id="EMP_PM_1",
            manager_name="Pratham Jain",
            status="Running",
            priority="High"
        )
        proj2 = models.Project(
            name="Beta Cloud Cluster",
            manager_id="EMP_PM_2",
            manager_name="Vikram Mehta",
            status="Running",
            priority="Medium"
        )
        db.add(proj1)
        db.add(proj2)
        db.commit()
        db.refresh(proj1)
        db.refresh(proj2)
        created_project_ids.extend([proj1.id, proj2.id])
        print(f"Created test projects: Project 1 (ID={proj1.id}, Manager=EMP_PM_1), Project 2 (ID={proj2.id}, Manager=EMP_PM_2)")

        # Create Mock User Objects:
        admin_user = models.User(id=9901, employee_id="ADM001", name="System Admin", role="ADMIN")
        pm1_user = models.User(id=9902, employee_id="EMP_PM_1", name="Pratham Jain", role="EMPLOYEE")
        pm2_user = models.User(id=9903, employee_id="EMP_PM_2", name="Vikram Mehta", role="EMPLOYEE")
        regular_user = models.User(id=9904, employee_id="EMP_REG_1", name="Rahul Dev", role="EMPLOYEE")
        candidate_emp = "EMP_DEV_100"

        # -----------------------------------------------------------------
        # TEST 1: Admin can add member to project
        # -----------------------------------------------------------------
        print("\n[TEST 1] Admin can add member to project...")
        req = schemas.ProjectMemberCreate(
            employee_id="EMP_DEV_101",
            employee_name="Alice Admin-Added",
            role="Developer"
        )
        m1 = add_project_member(id=proj1.id, data=req, current_user=admin_user, db=db)
        assert m1 is not None and m1.employee_id == "EMP_DEV_101"
        created_member_ids.append((proj1.id, "EMP_DEV_101"))
        print(f"  [OK] Admin successfully added member {m1.employee_name} ({m1.employee_id}) to Project {proj1.id}")

        # -----------------------------------------------------------------
        # TEST 2: Project Manager can add member to their own project
        # -----------------------------------------------------------------
        print("\n[TEST 2] Project Manager can add member to their own managed project...")
        req = schemas.ProjectMemberCreate(
            employee_id=candidate_emp,
            employee_name="Bob Developer",
            role="Frontend Dev"
        )
        m2 = add_project_member(id=proj1.id, data=req, current_user=pm1_user, db=db)
        assert m2 is not None and m2.employee_id == candidate_emp
        created_member_ids.append((proj1.id, candidate_emp))
        print(f"  [OK] Project Manager EMP_PM_1 successfully added {m2.employee_name} to Project {proj1.id}")

        # -----------------------------------------------------------------
        # TEST 3: Project Manager cannot add member to another manager's project (403)
        # -----------------------------------------------------------------
        print("\n[TEST 3] Project Manager cannot add member to another manager's project (403 forbidden)...")
        req_unauth = schemas.ProjectMemberCreate(
            employee_id="EMP_DEV_102",
            employee_name="Charlie Dev",
            role="Backend Dev"
        )
        try:
            add_project_member(id=proj2.id, data=req_unauth, current_user=pm1_user, db=db)
            assert False, "Should have raised HTTPException 403"
        except HTTPException as e:
            assert e.status_code == 403, f"Expected 403, got {e.status_code}"
            print(f"  [OK] Scoped PM check correctly rejected with 403: {e.detail}")

        # -----------------------------------------------------------------
        # TEST 4: Regular employee cannot add member (403)
        # -----------------------------------------------------------------
        print("\n[TEST 4] Regular employee cannot add member (403 forbidden)...")
        try:
            add_project_member(id=proj1.id, data=req_unauth, current_user=regular_user, db=db)
            assert False, "Should have raised HTTPException 403"
        except HTTPException as e:
            assert e.status_code == 403, f"Expected 403, got {e.status_code}"
            print(f"  [OK] Regular employee correctly rejected with 403: {e.detail}")

        # -----------------------------------------------------------------
        # TEST 5: Duplicate member cannot be added (400)
        # -----------------------------------------------------------------
        print("\n[TEST 5] Duplicate member cannot be added to project (400 bad request)...")
        req_dup = schemas.ProjectMemberCreate(
            employee_id=candidate_emp,
            employee_name="Bob Developer Duplicate",
            role="Frontend Dev"
        )
        try:
            add_project_member(id=proj1.id, data=req_dup, current_user=pm1_user, db=db)
            assert False, "Should have raised HTTPException 400"
        except HTTPException as e:
            assert e.status_code == 400, f"Expected 400, got {e.status_code}"
            assert "already a member" in str(e.detail).lower()
            print(f"  [OK] Duplicate member correctly rejected with 400: {e.detail}")

        # -----------------------------------------------------------------
        # TEST 6: Unauthenticated / None user is rejected
        # -----------------------------------------------------------------
        print("\n[TEST 6] Unauthenticated user check...")
        assert is_user_project_manager_or_admin(db, proj1.id, None) == False
        assert is_user_authorized_for_project(db, proj1.id, None) == False
        print("  [OK] Unauthenticated user correctly denied authorization")

        # -----------------------------------------------------------------
        # TEST 7: Remove member authorization (PM & Admin can remove, Regular cannot)
        # -----------------------------------------------------------------
        print("\n[TEST 7] Remove member authorization...")
        # 7a. Regular user tries to remove member -> 403
        try:
            remove_project_member(id=proj1.id, employee_id="EMP_DEV_101", current_user=regular_user, db=db)
            assert False, "Regular user should not be able to remove member"
        except HTTPException as e:
            assert e.status_code == 403, f"Expected 403, got {e.status_code}"
            print(f"  [OK] Regular user remove member rejected with 403: {e.detail}")

        # 7b. PM 2 tries to remove member from PM 1's project -> 403
        try:
            remove_project_member(id=proj1.id, employee_id="EMP_DEV_101", current_user=pm2_user, db=db)
            assert False, "Unrelated PM should not be able to remove member"
        except HTTPException as e:
            assert e.status_code == 403, f"Expected 403, got {e.status_code}"
            print(f"  [OK] Unrelated PM remove member rejected with 403: {e.detail}")

        # 7c. PM 1 removes candidate_emp from their own project -> 200
        res_remove_pm = remove_project_member(id=proj1.id, employee_id=candidate_emp, current_user=pm1_user, db=db)
        assert res_remove_pm.get("success") == True
        print(f"  [OK] PM 1 successfully removed member from managed project: {res_remove_pm}")

        # 7d. Admin removes EMP_DEV_101 -> 200
        res_remove_adm = remove_project_member(id=proj1.id, employee_id="EMP_DEV_101", current_user=admin_user, db=db)
        assert res_remove_adm.get("success") == True
        print(f"  [OK] Admin successfully removed member: {res_remove_adm}")

        # -----------------------------------------------------------------
        # TEST 8: Existing project isolation and viewing checks
        # -----------------------------------------------------------------
        print("\n[TEST 8] Project isolation and viewing authorization...")
        # PM 1 has viewing access to Project 1
        assert is_user_authorized_for_project(db, proj1.id, pm1_user) == True
        # PM 1 does NOT have viewing access to Project 2 (unless assigned tasks/membership)
        assert is_user_authorized_for_project(db, proj2.id, pm1_user) == False
        # Regular user does NOT have viewing access to Project 1
        assert is_user_authorized_for_project(db, proj1.id, regular_user) == False
        print("  [OK] Project isolation and viewing permissions fully intact")

        print("\n" + "=" * 80)
        print("ALL 8 AUTHORIZATION TEST CRITERIA PASSED SUCCESSFULLY!")
        print("=" * 80)

    finally:
        # Cleanup created records
        for pid in created_project_ids:
            try:
                db.query(models.ProjectMember).filter(models.ProjectMember.project_id == pid).delete()
                db.query(models.ProjectActivityLog).filter(models.ProjectActivityLog.project_id == pid).delete()
                db.query(models.Project).filter(models.Project.id == pid).delete()
                db.commit()
            except Exception as e:
                db.rollback()
                print(f"Cleanup error for project {pid}: {e}")
        db.close()

if __name__ == "__main__":
    run_tests()
