import sys, os
from datetime import datetime, date, timedelta, timezone
import zoneinfo

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import database, models, security

def seed():
    db = database.SessionLocal()
    kolkata_tz = zoneinfo.ZoneInfo("Asia/Kolkata")
    now_local = datetime.now(kolkata_tz)
    today = now_local.date()

    print("[Seed] Seeding realistic QA test data...")

    # 1. Ensure Admin & Employee exist
    admin = db.query(models.User).filter(models.User.email == "admin@apexdesk.com").first()
    if not admin:
        admin = models.User(
            name="Admin User",
            email="admin@apexdesk.com",
            password_hash=security.hash_password("Admin@123"),
            role="ADMIN",
            department="Management",
            designation="Super Administrator",
            is_active=True
        )
        db.add(admin)
        db.commit()
        db.refresh(admin)
    else:
        admin.password_hash = security.hash_password("Admin@123")
        db.commit()

    emp_main = db.query(models.User).filter(models.User.email == "emp1@apexdesk.com").first()
    if not emp_main:
        emp_main = models.User(
            employee_id="EMP-001",
            name="Employee One",
            email="emp1@apexdesk.com",
            password_hash=security.hash_password("Emp@123"),
            role="EMPLOYEE",
            department="Engineering",
            designation="Software Engineer",
            salary=25000.0,
            status="Active",
            password_status="SET",
            is_active=True
        )
        db.add(emp_main)
        db.commit()
    else:
        emp_main.password_hash = security.hash_password("Emp@123")
        db.commit()

    emp1 = db.query(models.User).filter(models.User.email == "aavra@gmail.com").first()
    if not emp1:
        emp1 = models.User(
            employee_id="EMP-1001",
            name="Aavra Sharma",
            email="aavra@gmail.com",
            password_hash=security.hash_password("employee123"),
            role="EMPLOYEE",
            department="Engineering",
            designation="Senior Full Stack Engineer",
            salary=20000.0,
            joining_date=date(2026, 11, 11),
            shift_type="FULL_TIME",
            target_hours=8.0,
            is_active=True
        )
        db.add(emp1)
        db.commit()
        db.refresh(emp1)
    else:
        emp1.joining_date = date(2026, 11, 11)
        emp1.salary = 20000.0
        emp1.employee_id = emp1.employee_id or "aavra_aaravya"
        emp1.designation = "Senior Full Stack Engineer"
        db.commit()

    # Create additional employees for team diversity
    emp2 = db.query(models.User).filter(models.User.email == "rohit.verma@apexdesk.com").first()
    if not emp2:
        emp2 = models.User(
            employee_id="EMP-1002",
            name="Rohit Verma",
            email="rohit.verma@apexdesk.com",
            password_hash=security.hash_password("employee123"),
            role="EMPLOYEE",
            department="Design",
            designation="UI/UX Product Designer",
            salary=22000.0,
            joining_date=date(2026, 10, 1),
            shift_type="FULL_TIME",
            target_hours=8.0,
            is_active=True
        )
        db.add(emp2)
        db.commit()
        db.refresh(emp2)

    emp3 = db.query(models.User).filter(models.User.email == "priya.nair@apexdesk.com").first()
    if not emp3:
        emp3 = models.User(
            employee_id="EMP-1003",
            name="Priya Nair",
            email="priya.nair@apexdesk.com",
            password_hash=security.hash_password("employee123"),
            role="EMPLOYEE",
            department="Quality Assurance",
            designation="Lead QA Automation Engineer",
            salary=24000.0,
            joining_date=date(2026, 9, 15),
            shift_type="FULL_TIME",
            target_hours=8.0,
            is_active=True
        )
        db.add(emp3)
        db.commit()
        db.refresh(emp3)

    # 2. Seed Projects
    proj1 = db.query(models.Project).filter(models.Project.name.ilike("%FinTech Payment Switch%")).first()
    if not proj1:
        proj1 = models.Project(
            name="FinTech Multi-Gateway Payment Switch",
            client_name="Global FinTech Solutions Inc",
            company_name="Apex Technologies",
            budget=350000.0,
            deadline=date(2026, 12, 31),
            status="IN_PROGRESS",
            priority="HIGH",
            description="Core payment switch orchestrator supporting instant settlements, failovers, and webhook listeners.",
            progress=65.0
        )
        db.add(proj1)
        db.commit()
        db.refresh(proj1)

    proj2 = db.query(models.Project).filter(models.Project.name.ilike("%Biometric Cloud Attendance%")).first()
    if not proj2:
        proj2 = models.Project(
            name="Biometric Cloud Attendance IoT Engine",
            client_name="ApexDesk Enterprise Group",
            company_name="Apex Technologies",
            budget=280000.0,
            deadline=date(2026, 12, 15),
            status="IN_PROGRESS",
            priority="HIGH",
            description="TCP socket listeners, facial recognition biometric terminals, and real-time punch streaming.",
            progress=45.0
        )
        db.add(proj2)
        db.commit()
        db.refresh(proj2)

    # 3. Seed Tasks across all 5 Kanban stages
    tasks_def = [
        # Pending
        ("Biometric TCP Gateway Heartbeat Listener", "Implement keep-alive TCP socket daemon", proj2.id, "PENDING", "HIGH", emp1.employee_id, emp1.name),
        ("Design Dark Mode Figma Tokens", "Export CSS variables for mobile & web parity", proj1.id, "PENDING", "MEDIUM", emp2.employee_id, emp2.name),
        # In Progress
        ("Method A Working-Day Salary Calculation", "Prorate joining date and deduct sandwich rule leaves", proj2.id, "IN_PROGRESS", "HIGH", emp1.employee_id, emp1.name),
        ("Automated QA Regression Suite", "Run full persona end-to-end tests across all REST endpoints", proj1.id, "IN_PROGRESS", "HIGH", emp3.employee_id, emp3.name),
        # Review
        ("Kanban Drag & Drop Reordering Controller", "Validate status persistence across column drops", proj1.id, "REVIEW", "HIGH", emp1.employee_id, emp1.name),
        ("Export Payslip PDF Generator", "Format salary slips with working days and deductions", proj2.id, "REVIEW", "MEDIUM", emp3.employee_id, emp3.name),
        # Rework
        ("Fix Grace Period Late Arrival Calculation", "Ensure 15m grace window does not falsely flag half-day", proj2.id, "REWORK", "HIGH", emp1.employee_id, emp1.name),
        # Completed
        ("PostgreSQL Schema Migration & Partitioning", "Add indexes for attendance date queries", proj2.id, "COMPLETED", "HIGH", emp1.employee_id, emp1.name),
        ("Setup JWT Token Expiration and Refresh Hooks", "Enforce 401 session revocation on logout", proj1.id, "COMPLETED", "MEDIUM", emp1.employee_id, emp1.name),
    ]

    for title, desc, pid, status, prio, assigned_id, assigned_name in tasks_def:
        existing = db.query(models.Task).filter(models.Task.title == title).first()
        if not existing:
            t = models.Task(
                title=title,
                description=desc,
                project_id=pid,
                status=status,
                priority=prio,
                assigned_to=assigned_id,
                assigned_employee_name=assigned_name,
                due_date=today + timedelta(days=10),
                progress_percent=100 if status == "COMPLETED" else (75 if status == "REVIEW" else (40 if status == "IN_PROGRESS" else 0)),
                created_by=admin.email
            )
            db.add(t)
            db.commit()
            db.refresh(t)

            # Add daily developer update
            if status in ("IN_PROGRESS", "REVIEW", "COMPLETED"):
                upd = models.TaskDailyUpdate(
                    task_id=t.id,
                    employee_id=assigned_id,
                    employee_name=assigned_name,
                    update_date=today - timedelta(days=1),
                    hours_spent=4.0,
                    progress_percent=t.progress_percent,
                    status_after=status,
                    summary=f"Daily update: Progressed on {title} with comprehensive unit test coverage.",
                    blockers="None"
                )
                db.add(upd)
                db.commit()

    # 4. Seed Attendance Logs for November 2026 for aavra (DOJ 2026-11-11)
    # Day 11: Present (DOJ)
    # Day 12: Present
    # Day 13: Present (Late Arrival with 15m grace)
    # Day 14: Half Day (4.5 hrs)
    # Day 15: Sunday (Weekly Off)
    # Day 16: Present
    # Day 17: Today (Clocked In)
    att_samples = [
        (date(2026, 11, 11), datetime(2026, 11, 11, 9, 2), datetime(2026, 11, 11, 18, 5), 9.05, "PRESENT", 2, 0),
        (date(2026, 11, 12), datetime(2026, 11, 12, 9, 0), datetime(2026, 11, 12, 18, 0), 9.0, "PRESENT", 0, 0),
        (date(2026, 11, 13), datetime(2026, 11, 13, 9, 25), datetime(2026, 11, 13, 18, 30), 9.08, "LATE", 25, 10),
        (date(2026, 11, 14), datetime(2026, 11, 14, 9, 10), datetime(2026, 11, 14, 13, 40), 4.5, "HALF_DAY", 10, 0),
        (date(2026, 11, 16), datetime(2026, 11, 16, 9, 1), datetime(2026, 11, 16, 18, 2), 9.02, "PRESENT", 1, 0),
    ]

    for att_date, cin, cout, hrs, stat, late_m, over_m in att_samples:
        existing = db.query(models.AttendanceLog).filter(
            models.AttendanceLog.employee_id == emp1.employee_id,
            models.AttendanceLog.attendance_date == datetime.combine(att_date, datetime.min.time())
        ).first()
        if not existing:
            log = models.AttendanceLog(
                employee_id=emp1.employee_id,
                attendance_date=datetime.combine(att_date, datetime.min.time()),
                punch_in=cin,
                punch_out=cout,
                working_hours=hrs,
                working_minutes=int(hrs * 60),
                break_minutes=45,
                late_minutes=late_m,
                overtime_minutes=over_m,
                status=stat,
                work_mode="OFFICE"
            )
            db.add(log)
    db.commit()

    # 5. Seed Inquiries / Leads across stages
    leads_def = [
        ("Acme Enterprise Cloud Suite", "Vikram Patel", "Acme Corp", "vikram@acme.com", "+91 98111 22334", "NEW", 180000.0),
        ("FinTech API Microservices", "Sarah Connor", "Cyberdyne Systems", "sarah@cyberdyne.io", "+91 98222 33445", "IN_DISCUSSION", 450000.0),
        ("Logistics Tracking Telematics", "Amit Malhotra", "SuperExpress Logistics", "amit@superexpress.in", "+91 98333 44556", "PROPOSAL_SENT", 320000.0),
        ("Hospital Patient Portal", "Dr. Rajesh Gupta", "Apollo Lifecare", "gupta@apollolife.org", "+91 98444 55667", "WON", 500000.0),
    ]

    for subj, cname, comp, email, phone, stat, budget in leads_def:
        existing = db.query(models.Inquiry).filter(models.Inquiry.customer_name == cname).first()
        if not existing:
            inq = models.Inquiry(
                subject=subj,
                customer_name=cname,
                company_name=comp,
                email=email,
                phone=phone,
                status=stat,
                budget=budget,
                source="Direct Website",
                notes="Inbound enterprise inquiry",
                assigned_employee_id=emp1.employee_id,
                assigned_employee_name=emp1.name
            )
            db.add(inq)
    db.commit()

    # 6. Seed Leave Requests & Types
    leave1 = db.query(models.LeaveRequest).filter(models.LeaveRequest.reason == "Attending family wedding ceremony").first()
    if not leave1:
        lr = models.LeaveRequest(
            employee_id=emp1.employee_id,
            employee_name=emp1.name,
            leave_type="Casual Leave",
            from_date=datetime(2026, 11, 20),
            to_date=datetime(2026, 11, 21),
            total_days=2.0,
            status="APPROVED",
            reason="Attending family wedding ceremony",
            applied_on=now_local - timedelta(days=2)
        )
        db.add(lr)
    db.commit()

    print("[Seed] Successfully seeded realistic QA test data for all modules!")

if __name__ == "__main__":
    seed()
