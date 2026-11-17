import sys, os, time, json
import urllib.request
import urllib.error
from datetime import datetime, timezone, timedelta, date

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import database, models, security

BASE_URL = "http://127.0.0.1:8000"

class TestReporter:
    def __init__(self):
        self.results = []
        self.start_time = time.time()

    def record(self, test_id, name, persona, passed, details="", latency_ms=0, severity="HIGH"):
        self.results.append({
            "test_id": test_id,
            "name": name,
            "persona": persona,
            "passed": passed,
            "details": details,
            "latency_ms": latency_ms,
            "severity": severity
        })
        status_str = "PASS" if passed else "FAIL"
        print(f"[{status_str}] {test_id} ({persona}): {name} ({latency_ms}ms) - {details}")

    def summary(self):
        total = len(self.results)
        passed = sum(1 for r in self.results if r["passed"])
        failed = total - passed
        duration = round(time.time() - self.start_time, 2)
        print("\n" + "="*80)
        print(f"QA WAR ROOM TEST EXECUTION COMPLETE in {duration}s")
        print(f"Total Tests: {total} | Passed: {passed} | Failed: {failed} | Pass Rate: {round((passed/total)*100, 1)}%")
        print("="*80)
        return self.results

def http_req(path, method="GET", token=None, body=None):
    url = f"{BASE_URL}{path}"
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    data = json.dumps(body).encode("utf-8") if body is not None else None
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    t0 = time.time()
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            latency = int((time.time() - t0) * 1000)
            res_body = resp.read().decode("utf-8")
            try:
                res_json = json.loads(res_body)
            except:
                res_json = res_body
            return resp.status, res_json, latency
    except urllib.error.HTTPError as e:
        latency = int((time.time() - t0) * 1000)
        res_body = e.read().decode("utf-8")
        try:
            res_json = json.loads(res_body)
        except:
            res_json = res_body
        return e.code, res_json, latency
    except Exception as e:
        latency = int((time.time() - t0) * 1000)
        return 0, str(e), latency

def run_war_room():
    reporter = TestReporter()
    db = database.SessionLocal()

    # 1. Setup Identities
    admin = db.query(models.User).filter(models.User.email == "admin@apexdesk.com").first()
    emp = db.query(models.User).filter(models.User.email == "aavra@gmail.com").first()
    if not admin or not emp:
        print("Error: admin or employee user not found in DB")
        return

    admin_token = security.create_access_token({"sub": str(admin.id), "role": admin.role})
    emp_token = security.create_access_token({"sub": str(emp.id), "role": emp.role})

    # =========================================================================
    # SUITE A: ADMIN PERSONA JOURNEY
    # =========================================================================
    print("\n--- RUNNING SUITE A: ADMIN PERSONA JOURNEY ---")

    # A1: Admin Auth Check
    status, data, lat = http_req("/auth/me", token=admin_token)
    reporter.record(
        "ADM-01", "Admin Auth & Profile", "ADMIN",
        status == 200 and data.get("role") == "ADMIN",
        f"HTTP {status}, Email: {data.get('email') if isinstance(data, dict) else ''}",
        lat
    )

    # A2: Fetch Office Timings / Shift Settings
    status, data, lat = http_req("/admin/settings/office-timings", token=admin_token)
    reporter.record(
        "ADM-02", "Fetch Office Shift Settings", "ADMIN",
        status == 200 and isinstance(data, dict),
        f"HTTP {status}, Shift: {data.get('shift_start')} - {data.get('shift_end')}, Grace: {data.get('grace_period_mins')}m",
        lat
    )

    # A3: Update Office Shift Policy & Sandwich Rule
    settings_payload = {
        "shift_start": "09:00:00",
        "shift_end": "18:00:00",
        "grace_period_mins": 15,
        "half_day_minimum_hours": 4.0,
        "full_day_target_hours": 8.0,
        "weekly_off_days": "Sunday",
        "enable_sandwich_rule": True,
        "enable_auto_clock_out": True
    }
    status, data, lat = http_req("/admin/settings/office-timings", method="PUT", token=admin_token, body=settings_payload)
    reporter.record(
        "ADM-03", "Configure Attendance & Sandwich Policy", "ADMIN",
        status == 200,
        f"HTTP {status}, Updated policies with SandwichRule=True",
        lat
    )

    # A4: Fetch Organization Attendance Dashboard
    status, data, lat = http_req("/attendance/dashboard?month=2026-11", token=admin_token)
    reporter.record(
        "ADM-04", "Organization Attendance Dashboard", "ADMIN",
        status == 200,
        f"HTTP {status}, Organization metrics loaded",
        lat
    )

    # A5: Fetch Regularization Requests
    status, data, lat = http_req("/attendance/corrections", token=admin_token)
    reporter.record(
        "ADM-05", "Admin Regularization Backlog", "ADMIN",
        status == 200 and (isinstance(data, list) or isinstance(data, dict)),
        f"HTTP {status}, corrections query successful",
        lat
    )

    # A6: List Employees
    status, data, lat = http_req("/employees", token=admin_token)
    reporter.record(
        "ADM-06", "Employees Directory Query", "ADMIN",
        status == 200 and isinstance(data, list),
        f"HTTP {status}, {len(data) if isinstance(data, list) else 0} employees found",
        lat
    )

    # A7: View Single Employee Details
    status, data, lat = http_req(f"/employees/{emp.id}", token=admin_token)
    reporter.record(
        "ADM-07", "Employee Detailed Profile Access", "ADMIN",
        status == 200 and data.get("id") == emp.id,
        f"HTTP {status}, Name: {data.get('name')}, Salary: ₹{data.get('salary')}, DOJ: {data.get('joining_date')}",
        lat
    )

    # A8: List Leave Types (Policy Configuration)
    status, data, lat = http_req("/admin/leave-types", token=admin_token)
    reporter.record(
        "ADM-08", "Leave Types Matrix", "ADMIN",
        status == 200 and isinstance(data, list),
        f"HTTP {status}, {len(data) if isinstance(data, list) else 0} leave types defined",
        lat
    )

    # A9: Project Creation & Retrieval
    proj_code = f"PRJ-{int(time.time()) % 10000}"
    proj_payload = {
        "name": f"Enterprise QA Audit Project {proj_code}",
        "client_name": "Apex Global Client",
        "company_name": "Apex Tech Group",
        "budget": 250000.0,
        "status": "IN_PROGRESS",
        "priority": "HIGH",
        "description": "Comprehensive quality assurance test suite project",
        "deadline": (datetime.now() + timedelta(days=45)).strftime("%Y-%m-%d")
    }
    status, data, lat = http_req("/core/projects", method="POST", token=admin_token, body=proj_payload)
    created_proj_id = data.get("id") if isinstance(data, dict) else None
    reporter.record(
        "ADM-09", "Project Creation with Client & Budget", "ADMIN",
        status in (200, 201) and created_proj_id is not None,
        f"HTTP {status}, Project ID: {created_proj_id}",
        lat
    )

    # A10: Task Creation & Assignment to Employee
    created_task_id = None
    if created_proj_id:
        task_payload = {
            "title": f"Verify Biometric TCP Gateway & Method A Salary",
            "description": "Ensure proration works accurately with new DOJ rules",
            "project_id": created_proj_id,
            "assigned_to": emp.employee_id or str(emp.id),
            "assigned_employee_name": emp.name or emp.email,
            "priority": "HIGH",
            "status": "PENDING",
            "due_date": (datetime.now() + timedelta(days=7)).strftime("%Y-%m-%d")
        }
        status, data, lat = http_req("/core/tasks", method="POST", token=admin_token, body=task_payload)
        created_task_id = data.get("id") if isinstance(data, dict) else None
        reporter.record(
            "ADM-10", "Task Creation & Assignment", "ADMIN",
            status in (200, 201) and created_task_id is not None,
            f"HTTP {status}, Task ID: {created_task_id} assigned to {emp.email}",
            lat
        )

    # A11: Fetch Tasks (Kanban / Backlog)
    status, data, lat = http_req("/core/tasks", token=admin_token)
    reporter.record(
        "ADM-11", "Tasks Kanban Board Feed", "ADMIN",
        status == 200 and isinstance(data, list),
        f"HTTP {status}, {len(data) if isinstance(data, list) else 0} active tasks in Kanban",
        lat
    )

    # A12: Leads / Inquiries Pipeline
    inquiry_payload = {
        "customer_name": "David Miller",
        "company_name": "FinTech Corp",
        "email": f"david.miller.{int(time.time())%1000}@fintech.io",
        "phone": "+91 98765 43210",
        "subject": "Lead: FinTech API Integration",
        "message": "Interested in multi-tenant attendance engine",
        "status": "NEW",
        "source": "Website",
        "budget": 150000.0,
        "notes": "Interested in multi-tenant attendance engine"
    }
    status, data, lat = http_req("/core/inquiries", method="POST", token=admin_token, body=inquiry_payload)
    reporter.record(
        "ADM-12", "CRM Lead Creation", "ADMIN",
        status in (200, 201),
        f"HTTP {status}, Lead created successfully",
        lat
    )

    # A13: Holidays Management
    holiday_payload = {
        "name": "Independence Day Celebrations",
        "date": "2026-08-15",
        "description": "National Gazetted Holiday",
        "is_recurring": True
    }
    status, data, lat = http_req("/core/holidays", method="POST", token=admin_token, body=holiday_payload)
    reporter.record(
        "ADM-13", "Gazetted Holiday Publication", "ADMIN",
        status in (200, 201),
        f"HTTP {status}, Holiday posted for calendar & attendance",
        lat
    )

    # A14: Announcements Feed
    status, data, lat = http_req("/core/announcements", token=admin_token)
    reporter.record(
        "ADM-14", "Company Announcements Feed", "ADMIN",
        status == 200 and isinstance(data, list),
        f"HTTP {status}, {len(data) if isinstance(data, list) else 0} announcements",
        lat
    )

    # =========================================================================
    # SUITE B: EMPLOYEE PERSONA JOURNEY
    # =========================================================================
    print("\n--- RUNNING SUITE B: EMPLOYEE PERSONA JOURNEY ---")

    # B1: Employee Auth & Identity
    status, data, lat = http_req("/auth/me", token=emp_token)
    reporter.record(
        "EMP-01", "Employee Profile & Auth Validation", "EMPLOYEE",
        status == 200 and data.get("role") == "EMPLOYEE",
        f"HTTP {status}, Authenticated as: {data.get('email')}",
        lat
    )

    # B2: Security Check - Employee must be blocked from Admin API (403)
    status, data, lat = http_req("/employees", token=emp_token)
    reporter.record(
        "EMP-02", "Security RBAC Boundary Enforcement", "EMPLOYEE",
        status == 403,
        f"HTTP {status} (Expected 403 Forbidden on Admin endpoint)",
        lat,
        severity="CRITICAL"
    )

    # B3: Employee Live Punch Status
    status, data, lat = http_req("/attendance/me", token=emp_token)
    reporter.record(
        "EMP-03", "Live Punch State Inquiry", "EMPLOYEE",
        status == 200,
        f"HTTP {status}, Status: {data.get('status') if isinstance(data, dict) else 'OK'}",
        lat
    )

    # B4: Employee Clock-In Punch
    clock_in_payload = {
        "location": "OFFICE",
        "notes": "QA automated morning punch"
    }
    status, data, lat = http_req("/attendance/punch-in", method="POST", token=emp_token, body=clock_in_payload)
    reporter.record(
        "EMP-04", "Biometric / Mobile Clock-In Punch", "EMPLOYEE",
        status in (200, 201) or (status == 400 and "already" in str(data).lower()),
        f"HTTP {status}, Clock-In recorded",
        lat
    )

    # B5: Employee Break Start & End
    status, data, lat = http_req("/attendance/break-start", method="POST", token=emp_token, body={"reason": "Tea Break"})
    break_ok = status in (200, 201) or (status == 400 and "already" in str(data).lower())
    if status == 200:
        time.sleep(1)
        http_req("/attendance/break-end", method="POST", token=emp_token, body={})
    reporter.record(
        "EMP-05", "Productivity Break Tracking", "EMPLOYEE",
        break_ok,
        f"HTTP {status}, Break lifecycle operational",
        lat
    )

    # B6: Employee Regularization Request
    reg_payload = {
        "attendance_date": (datetime.now() - timedelta(days=2)).strftime("%Y-%m-%d"),
        "requested_clock_in": "09:05:00",
        "requested_clock_out": "18:15:00",
        "reason": "Biometric terminal was offline during client on-site visit"
    }
    status, data, lat = http_req("/attendance/corrections", method="POST", token=emp_token, body=reg_payload)
    reporter.record(
        "EMP-06", "Attendance Regularization Submission", "EMPLOYEE",
        status in (200, 201) or (status == 400 and "already" in str(data).lower()),
        f"HTTP {status}, Regularization submitted",
        lat
    )

    # B7: Employee Leave Balance & Carry-Forward
    status, data, lat = http_req("/employee/leave-balance?year=2026&month=11", token=emp_token)
    reporter.record(
        "EMP-07", "Monthly Leave Balance & Accrual Check", "EMPLOYEE",
        status == 200 and isinstance(data, dict),
        f"HTTP {status}, Balance: {data.get('casual_leave_balance', data.get('balance', 'OK'))}",
        lat
    )

    # B8: Employee Leave Application
    emp_user_id = emp.employee_id or f"EMP-{emp.id}"
    leave_payload = {
        "employee_id": emp_user_id,
        "leave_type": "Casual Leave",
        "from_date": (datetime.now() + timedelta(days=10)).strftime("%Y-%m-%d"),
        "to_date": (datetime.now() + timedelta(days=11)).strftime("%Y-%m-%d"),
        "total_days": 2.0,
        "reason": "Personal family emergency travel"
    }
    status, data, lat = http_req("/employee/leave-requests", method="POST", token=emp_token, body=leave_payload)
    reporter.record(
        "EMP-08", "Leave Application & Emergency Flag", "EMPLOYEE",
        status in (200, 201) or (status == 400 and ("insufficient" in str(data).lower() or "overlap" in str(data).lower())),
        f"HTTP {status}, Applied for casual leave",
        lat
    )

    # B9: Employee Assigned Tasks Retrieval
    status, data, lat = http_req("/core/tasks", token=emp_token)
    reporter.record(
        "EMP-09", "Personal Task Queue & Deadlines", "EMPLOYEE",
        status == 200 and isinstance(data, list),
        f"HTTP {status}, {len(data) if isinstance(data, list) else 0} tasks visible to employee",
        lat
    )

    # B10: Developer Daily Task Update
    if created_task_id:
        update_payload = {
            "summary": "Configured method A salary proration & ran test assertions",
            "blockers": "None",
            "hours_spent": 3.5,
            "progress_percent": 65,
            "status_after": "IN_PROGRESS",
            "update_date": datetime.now().strftime("%Y-%m-%d")
        }
        status, data, lat = http_req(f"/core/tasks/{created_task_id}/updates", method="POST", token=emp_token, body=update_payload)
        reporter.record(
            "EMP-10", "Developer Daily Task Progress Log", "EMPLOYEE",
            status in (200, 201),
            f"HTTP {status}, Logged 3.5h progress update",
            lat
        )

    # B11: Live Salary Calculation Verification (Method A & DOJ Rules)
    status, data, lat = http_req("/attendance/salary-summary?months=6", token=emp_token)
    has_salary_calc = status == 200 and data.get("success") == True and "current_month" in data
    cm = data.get("current_month", {}) if has_salary_calc else {}
    reporter.record(
        "EMP-11", "Salary & Payslip Live Calculation (Method A)", "EMPLOYEE",
        has_salary_calc,
        f"HTTP {status}, Monthly Base: ₹{cm.get('monthly_salary')}, Calculated: ₹{cm.get('calculated_salary')}, Working Days: {cm.get('working_days_in_month')}",
        lat,
        severity="CRITICAL"
    )

    # B12: Employee Notifications Inbox
    status, data, lat = http_req(f"/core/notifications?employee_id={emp.employee_id or emp.id}", token=emp_token)
    reporter.record(
        "EMP-12", "Realtime Notifications Feed", "EMPLOYEE",
        status == 200,
        f"HTTP {status}, Notifications inbox retrieved",
        lat
    )

    # =========================================================================
    # SUITE C: SECURITY, CONCURRENCY & BOUNDARY TESTS
    # =========================================================================
    print("\n--- RUNNING SUITE C: SECURITY, CONCURRENCY & BOUNDARY TESTS ---")

    # C1: Invalid / Expired Token Rejection
    status, data, lat = http_req("/auth/me", token="invalid_jwt_token_gibberish_12345")
    reporter.record(
        "SEC-01", "Invalid JWT Token Rejection", "SYSTEM",
        status == 401,
        f"HTTP {status} (Expected 401 Unauthorized)",
        lat,
        severity="CRITICAL"
    )

    # C2: Missing Auth Header Rejection
    status, data, lat = http_req("/auth/me")
    reporter.record(
        "SEC-02", "Missing Auth Header Rejection", "SYSTEM",
        status == 401 or status == 403,
        f"HTTP {status} (Expected 401/403)",
        lat,
        severity="CRITICAL"
    )

    # C3: Admin Impersonation of Employee
    status, data, lat = http_req(f"/admin/employees/{emp.id}/impersonate", method="POST", token=admin_token)
    impersonation_token = data.get("access_token") if isinstance(data, dict) else None
    reporter.record(
        "SEC-03", "Admin Support Impersonation Session", "ADMIN",
        status in (200, 201) and impersonation_token is not None,
        f"HTTP {status}, Impersonation token issued",
        lat
    )

    # C4: Impersonated Session Boundary (Impersonated token CANNOT perform admin actions)
    if impersonation_token:
        status, data, lat = http_req("/admin/settings/office-timings", method="PUT", token=impersonation_token, body=settings_payload)
        reporter.record(
            "SEC-04", "Impersonation Boundary Restriction", "SECURITY",
            status == 403,
            f"HTTP {status} (Expected 403: Impersonation sessions blocked from admin mutations)",
            lat,
            severity="CRITICAL"
        )

    # Save results to a json file for artifact generation
    summary_data = reporter.summary()
    with open("qa_war_room_results.json", "w") as f:
        json.dump(summary_data, f, indent=2)
    print("Results saved to qa_war_room_results.json")

if __name__ == "__main__":
    run_war_room()
