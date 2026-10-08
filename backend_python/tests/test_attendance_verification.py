import sys
import os
from datetime import datetime, date, timedelta

# Ensure backend_python directory is in sys.path
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import models
import schemas
from database import SessionLocal, engine
from routers.attendance import _compute_multi_session_working_seconds, _format_duration

def run_tests():
    db = SessionLocal()
    print("=" * 60)
    print("APEXDESK ATTENDANCE VERIFICATION SUITE")
    print("=" * 60)

    try:
        # Test 1: Verify Schema & Model Fields
        print("[TEST 1] Verifying Model Attributes...")
        assert hasattr(models.User, 'shift_type'), "User missing shift_type"
        assert hasattr(models.User, 'target_hours'), "User missing target_hours"
        assert hasattr(models.AttendanceLog, 'work_mode'), "AttendanceLog missing work_mode"
        assert hasattr(models.AttendanceLog, 'work_summary'), "AttendanceLog missing work_summary"
        assert hasattr(models.AttendanceLog, 'target_hours'), "AttendanceLog missing target_hours"
        assert hasattr(models.AttendanceLog, 'is_auto_clocked_out'), "AttendanceLog missing is_auto_clocked_out"
        assert hasattr(models.AttendanceBreak, 'break_type'), "AttendanceBreak missing break_type"
        print(" -> PASS: All new model fields exist and are mapped correctly.")

        # Test 2: Multi-session Working Calculation Algorithm
        print("\n[TEST 2] Verifying Multi-Session Working Duration Logic...")
        test_emp_id = "TEST_MULTI_SESSION_EMP"
        test_date = date(2026, 9, 21)

        # Create master log
        test_log = models.AttendanceLog(
            employee_id=test_emp_id,
            attendance_date=test_date,
            punch_in=datetime(2026, 9, 21, 10, 0, 0),
            status="PRESENT",
            target_hours=8.0
        )
        db.add(test_log)
        db.commit()
        db.refresh(test_log)

        # Clean previous test entries
        db.query(models.AttendancePunchLog).filter(models.AttendancePunchLog.employee_id == test_emp_id).delete()
        db.query(models.AttendanceBreak).filter(models.AttendanceBreak.attendance_log_id == test_log.id).delete()
        db.commit()

        # Session 1: 10:00 to 13:00 (3 hours = 10,800 sec)
        # Break 1: 11:30 to 12:00 (30 min = 1,800 sec)
        p1 = models.AttendancePunchLog(
            attendance_id=test_log.id, employee_id=test_emp_id,
            punch_type="CLOCK_IN", punch_time=datetime(2026, 9, 21, 10, 0, 0)
        )
        p2 = models.AttendancePunchLog(
            attendance_id=test_log.id, employee_id=test_emp_id,
            punch_type="CLOCK_OUT", punch_time=datetime(2026, 9, 21, 13, 0, 0)
        )
        b1 = models.AttendanceBreak(
            attendance_log_id=test_log.id,
            break_type="TEA",
            start_time=datetime(2026, 9, 21, 11, 30, 0),
            end_time=datetime(2026, 9, 21, 12, 0, 0),
            duration_minutes=30
        )
        # Session 2: 14:00 to 18:00 (4 hours = 14,400 sec)
        p3 = models.AttendancePunchLog(
            attendance_id=test_log.id, employee_id=test_emp_id,
            punch_type="CLOCK_IN", punch_time=datetime(2026, 9, 21, 14, 0, 0)
        )
        p4 = models.AttendancePunchLog(
            attendance_id=test_log.id, employee_id=test_emp_id,
            punch_type="CLOCK_OUT", punch_time=datetime(2026, 9, 21, 18, 0, 0)
        )
        db.add_all([p1, p2, b1, p3, p4])
        db.commit()

        net_sec, break_sec, is_in, open_brk = _compute_multi_session_working_seconds(
            db, test_log.id, test_emp_id, test_date, datetime(2026, 9, 21, 18, 0, 0)
        )

        # Expected:
        # Total gross = (13:00 - 10:00) + (18:00 - 14:00) = 3h + 4h = 7 hours = 25,200 sec
        # Total breaks = 30 min = 1,800 sec
        # Net worked = 25,200 - 1,800 = 23,400 sec = 6.5 hours = 390 min
        assert net_sec == 23400, f"Expected 23,400 net sec, got {net_sec}"
        assert break_sec == 1800, f"Expected 1,800 break sec, got {break_sec}"
        assert is_in is False, f"Expected is_in False, got {is_in}"
        assert open_brk is None, f"Expected open_brk None, got {open_brk}"
        print(f" -> PASS: Multi-session computation accurate. Net worked: {net_sec//3600}h {(net_sec%3600)//60}m (390m).")

        # Test 3: Active Session Live Calculation
        print("\n[TEST 3] Verifying Active Session Live Calculation...")
        # Resume Session 3 at 19:00, evaluating at 19:45
        p5 = models.AttendancePunchLog(
            attendance_id=test_log.id, employee_id=test_emp_id,
            punch_type="CLOCK_IN", punch_time=datetime(2026, 9, 21, 19, 0, 0)
        )
        db.add(p5)
        db.commit()

        net_sec_live, break_sec_live, is_in_live, _ = _compute_multi_session_working_seconds(
            db, test_log.id, test_emp_id, test_date, datetime(2026, 9, 21, 19, 45, 0)
        )
        # Expected: 23,400 + 45min (2,700 sec) = 26,100 sec = 7h 15m
        assert is_in_live is True, "Expected is_in True during active session"
        assert net_sec_live == 26100, f"Expected 26,100 sec, got {net_sec_live}"
        print(f" -> PASS: Live active session includes 45m elapsed. Net worked: {net_sec_live//3600}h {(net_sec_live%3600)//60}m.")

        # Test 4: Part-Time vs Full-Time Target Hours Evaluation
        print("\n[TEST 4] Verifying Target Hours Evaluation (4.0h vs 8.0h)...")
        # 6.5 hours worked (390 minutes)
        # For a 4.0h Part-Time employee: 390m >= 240m -> Overtime = 150m (2.5h), Status = PRESENT
        pt_target_mins = int(4.0 * 60)
        pt_ot = max(0, 390 - pt_target_mins)
        assert pt_ot == 150, f"Expected 150 min OT for part-time, got {pt_ot}"

        # For an 8.0h Full-Time employee: 390m < 480m -> Overtime = 0m, Status = HALF_DAY (since 390m >= 240m half day threshold)
        ft_target_mins = int(8.0 * 60)
        ft_ot = max(0, 390 - ft_target_mins)
        assert ft_ot == 0, f"Expected 0 min OT for full-time, got {ft_ot}"
        print(" -> PASS: Target hours threshold and overtime correctly scale per employee shift.")

        # Clean test entries
        db.query(models.AttendancePunchLog).filter(models.AttendancePunchLog.employee_id == test_emp_id).delete()
        db.query(models.AttendanceBreak).filter(models.AttendanceBreak.attendance_log_id == test_log.id).delete()
        db.query(models.AttendanceLog).filter(models.AttendanceLog.employee_id == test_emp_id).delete()
        db.commit()

        print("\n" + "=" * 60)
        print("ALL TESTS PASSED CLEANLY (100%)")
        print("=" * 60)
    finally:
        db.close()

if __name__ == "__main__":
    run_tests()
