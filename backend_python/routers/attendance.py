from fastapi import APIRouter, Depends, HTTPException, status, Query
from sqlalchemy.orm import Session
from sqlalchemy import cast, String, func
from typing import List, Dict, Any, Optional
from datetime import datetime, date, time, timedelta, timezone
import calendar
import zoneinfo

import models
import schemas
from database import get_db
from security import get_current_user, require_admin, require_employee

router = APIRouter(
    prefix="/attendance",
    tags=["attendance"],
)

def get_active_office_settings(db: Session) -> models.OfficeSetting:
    setting = db.query(models.OfficeSetting).first()
    if not setting:
        setting = models.OfficeSetting(
            work_day_start="09:00",
            work_day_end="18:00",
            late_grace_minutes=15,
            half_day_minimum_hours=4.0,
            weekly_off_days="Sunday",
            overtime_enabled=True,
            weekoff_overtime_enabled=True,
            timezone="Asia/Kolkata"
        )
        db.add(setting)
        db.commit()
        db.refresh(setting)
    return setting

def _get_tz(settings: models.OfficeSetting):
    try:
        return zoneinfo.ZoneInfo(settings.timezone or "Asia/Kolkata")
    except Exception:
        return zoneinfo.ZoneInfo("Asia/Kolkata")

def _get_local_now(settings: models.OfficeSetting):
    return datetime.now(_get_tz(settings))

def _format_duration(duration) -> str:
    total_seconds = int(duration.total_seconds())
    hours = total_seconds // 3600
    minutes = (total_seconds % 3600) // 60
    return f"{hours}h {minutes:02d}m"

def _format_duration_hms(duration) -> str:
    total_seconds = max(0, int(duration.total_seconds()))
    hours = total_seconds // 3600
    minutes = (total_seconds % 3600) // 60
    seconds = total_seconds % 60
    return f"{hours:02d}h {minutes:02d}m {seconds:02d}s"

def _parse_hh_mm(time_str: str) -> tuple[int, int]:
    try:
        parts = time_str.strip().split(":")
        return int(parts[0]), int(parts[1])
    except Exception:
        return 9, 0

def _to_naive_dt(dt: Optional[datetime]) -> Optional[datetime]:
    if dt is None:
        return None
    if dt.tzinfo is not None:
        try:
            return dt.astimezone(zoneinfo.ZoneInfo("Asia/Kolkata")).replace(tzinfo=None)
        except Exception:
            return dt.replace(tzinfo=None)
    return dt

def _diff_seconds(t_end: Optional[datetime], t_start: Optional[datetime]) -> int:
    d_end = _to_naive_dt(t_end)
    d_start = _to_naive_dt(t_start)
    if d_end is None or d_start is None:
        return 0
    return max(0, int((d_end - d_start).total_seconds()))

def _compute_multi_session_working_seconds(
    db: Session,
    log_id: Optional[int],
    employee_id: str,
    target_date: date,
    current_now: datetime
) -> tuple[int, int, bool, Optional[models.AttendanceBreak]]:
    """
    Safely computes from immutable AttendancePunchLog and AttendanceBreak:
    - net_worked_seconds (sum of completed/active sessions minus breaks)
    - total_break_seconds
    - is_currently_clocked_in
    - active_open_break (if currently on break)
    """
    start_of_day = datetime(target_date.year, target_date.month, target_date.day, 0, 0, 0)
    end_of_day = datetime(target_date.year, target_date.month, target_date.day, 23, 59, 59)

    punches = db.query(models.AttendancePunchLog).filter(
        models.AttendancePunchLog.employee_id == employee_id,
        models.AttendancePunchLog.punch_time >= start_of_day,
        models.AttendancePunchLog.punch_time <= end_of_day
    ).order_by(models.AttendancePunchLog.punch_time.asc()).all()

    breaks = []
    open_break = None
    if log_id:
        breaks = db.query(models.AttendanceBreak).filter(
            models.AttendanceBreak.attendance_log_id == log_id
        ).all()
        for b in breaks:
            if b.end_time is None:
                open_break = b

    total_break_sec = 0
    for b in breaks:
        if b.end_time:
            dur = (b.duration_minutes or 0) * 60
            if dur <= 0 and b.start_time:
                dur = _diff_seconds(b.end_time, b.start_time)
            total_break_sec += dur
        elif open_break and b.id == open_break.id:
            total_break_sec += _diff_seconds(current_now, open_break.start_time)

    completed_session_sec = 0
    current_in = None
    for p in punches:
        if p.punch_type == "CLOCK_IN":
            current_in = p.punch_time
        elif p.punch_type == "CLOCK_OUT" and current_in:
            completed_session_sec += _diff_seconds(p.punch_time, current_in)
            current_in = None

    is_clocked_in = (current_in is not None)
    active_session_sec = 0
    if is_clocked_in and current_in:
        active_session_sec = _diff_seconds(current_now, current_in)

    total_gross_sec = completed_session_sec + active_session_sec
    net_worked_sec = max(0, total_gross_sec - total_break_sec)

    return net_worked_sec, total_break_sec, is_clocked_in, open_break


@router.post("/punch-in", response_model=schemas.AttendancePunchResponse)
def punch_in(
    payload: Optional[schemas.AttendancePunchInRequest] = None,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_employee)
):
    """
    Employee punches in for work.
    Supports:
    - Multiple work sessions in a day (Re-punch in without erasing previous hours).
    - Early clock-in (removed hard 400 rejection before office hours).
    - Dynamic work mode (OFFICE / WFH).
    - Dynamic employee-specific target hours (Full-Time 8h, Part-Time 4h, Custom).
    """
    if not current_user.employee_id:
        raise HTTPException(status_code=400, detail="User does not have an assigned Employee ID.")

    work_mode = (payload.work_mode.upper().strip() if payload and payload.work_mode else "OFFICE")
    if work_mode not in ("OFFICE", "WFH"):
        work_mode = "OFFICE"

    settings = get_active_office_settings(db)
    now_local = _get_local_now(settings)
    today_date = now_local.date()

    # Determine Day Name, Week-Off, and Holiday status
    day_name = calendar.day_name[today_date.weekday()]
    weekly_offs = [d.strip().lower() for d in settings.weekly_off_days.split(",") if d.strip()]
    is_weekoff = day_name.lower() in weekly_offs

    holiday_entry = db.query(models.Holiday).filter(
        func.date(models.Holiday.date) == today_date
    ).first()
    is_holiday = holiday_entry is not None

    existing = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.employee_id == current_user.employee_id,
        models.AttendanceLog.attendance_date == today_date
    ).first()

    # Prevent clock-in if an active break is currently open
    if existing:
        open_break = db.query(models.AttendanceBreak).filter(
            models.AttendanceBreak.attendance_log_id == existing.id,
            models.AttendanceBreak.end_time.is_(None)
        ).first()
        if open_break:
            raise HTTPException(status_code=400, detail="Please end your active break before starting work session.")

    # Concurrency / Duplicate active session check via latest punch
    start_of_day = datetime(today_date.year, today_date.month, today_date.day, 0, 0, 0)
    latest_punch = db.query(models.AttendancePunchLog).filter(
        models.AttendancePunchLog.employee_id == current_user.employee_id,
        models.AttendancePunchLog.punch_time >= start_of_day
    ).order_by(models.AttendancePunchLog.punch_time.desc()).first()

    if latest_punch and latest_punch.punch_type == "CLOCK_IN":
        raise HTTPException(status_code=400, detail="Already clocked in. An active session is currently running.")

    now_time_mins = now_local.hour * 60 + now_local.minute
    late_minutes = 0

    if is_holiday:
        status_val = "WORKED_ON_HOLIDAY"
    elif is_weekoff:
        status_val = "WORKED_ON_WEEKOFF"
    else:
        start_h, start_m = _parse_hh_mm(settings.work_day_start)
        start_time_mins = start_h * 60 + start_m
        grace_cutoff_mins = start_time_mins + settings.late_grace_minutes

        if now_time_mins > grace_cutoff_mins:
            late_minutes = now_time_mins - start_time_mins
            status_val = "LATE"
        else:
            late_minutes = 0
            status_val = "PRESENT"

    punch_in_naive = now_local.replace(tzinfo=None)
    emp_target_hours = float(current_user.target_hours or 8.0)
    initial_wfh_status = "PENDING" if (work_mode == "WFH" and settings.require_wfh_approval) else "APPROVED"

    if not existing:
        new_record = models.AttendanceLog(
            employee_id=current_user.employee_id,
            attendance_date=today_date,
            punch_in=punch_in_naive,
            punch_out=None,
            status=status_val,
            late_minutes=late_minutes,
            working_minutes=0,
            overtime_minutes=0,
            break_minutes=0,
            scheduled_start=settings.work_day_start,
            scheduled_end=settings.work_day_end,
            grace_minutes=settings.late_grace_minutes,
            was_weekoff=is_weekoff,
            was_holiday=is_holiday,
            work_mode=work_mode,
            wfh_status=initial_wfh_status,
            target_hours=emp_target_hours,
            is_auto_clocked_out=False,
            source="APP"
        )
        db.add(new_record)
        db.commit()
        db.refresh(new_record)
        record = new_record
    else:
        # Multi-session Re-Punch In: Keep first punch_in intact, clear punch_out for active session
        record = existing
        record.punch_out = None
        record.work_mode = work_mode
        if work_mode == "WFH" and settings.require_wfh_approval:
            record.wfh_status = record.wfh_status if (record.wfh_status == "APPROVED") else "PENDING"
        else:
            record.wfh_status = "APPROVED"
        record.is_auto_clocked_out = False
        if not record.target_hours:
            record.target_hours = emp_target_hours
        db.commit()
        db.refresh(record)

    # Save immutable audit event
    punch_log = models.AttendancePunchLog(
        attendance_id=record.id,
        employee_id=current_user.employee_id,
        punch_type="CLOCK_IN",
        punch_time=now_local,
        source="APP"
    )
    db.add(punch_log)
    db.commit()

    target_h = float(record.target_hours or emp_target_hours)
    remaining_mins = max(0, int(target_h * 60) - (record.working_minutes or 0))

    return schemas.AttendancePunchResponse(
        success=True,
        employee_id=record.employee_id,
        attendance_date=str(record.attendance_date.date()) if hasattr(record.attendance_date, 'date') else str(record.attendance_date),
        punch_in=str(record.punch_in),
        punch_out=None,
        working_hours=record.working_hours,
        working_minutes=record.working_minutes or 0,
        late_minutes=record.late_minutes or 0,
        overtime_minutes=record.overtime_minutes or 0,
        status=record.status,
        work_mode=record.work_mode or "OFFICE",
        work_summary=record.work_summary,
        wfh_status=record.wfh_status or "APPROVED",
        target_hours=target_h,
        remaining_minutes=remaining_mins,
        message="Clock-in recorded successfully."
    )


@router.post("/punch-out", response_model=schemas.AttendancePunchResponse)
def punch_out(
    payload: Optional[schemas.AttendancePunchOutRequest] = None,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_employee)
):
    """
    Employee punches out for work.
    Calculates multi-session cumulative working duration minus breaks,
    evaluates status against employee target hours (8h vs 4h), and records audit event.
    """
    if not current_user.employee_id:
        raise HTTPException(status_code=400, detail="User does not have an assigned Employee ID.")

    settings = get_active_office_settings(db)
    now_local = _get_local_now(settings)
    today_date = now_local.date()

    day_name = calendar.day_name[today_date.weekday()]
    weekly_offs = [d.strip().lower() for d in settings.weekly_off_days.split(",") if d.strip()]
    is_weekoff = day_name.lower() in weekly_offs

    record = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.employee_id == current_user.employee_id,
        models.AttendanceLog.attendance_date == today_date
    ).first()

    if not record or not record.punch_in:
        raise HTTPException(status_code=400, detail="Please clock in first.")

    # Check active break: must end break before clocking out
    open_break = db.query(models.AttendanceBreak).filter(
        models.AttendanceBreak.attendance_log_id == record.id,
        models.AttendanceBreak.end_time.is_(None)
    ).first()
    if open_break:
        raise HTTPException(status_code=400, detail="Please end your active break before clocking out.")

    # Concurrency check: must be in active session
    start_of_day = datetime(today_date.year, today_date.month, today_date.day, 0, 0, 0)
    latest_punch = db.query(models.AttendancePunchLog).filter(
        models.AttendancePunchLog.employee_id == current_user.employee_id,
        models.AttendancePunchLog.punch_time >= start_of_day
    ).order_by(models.AttendancePunchLog.punch_time.desc()).first()

    if not latest_punch or latest_punch.punch_type != "CLOCK_IN":
        raise HTTPException(status_code=400, detail="Not currently clocked in.")

    # Add CLOCK_OUT punch log first
    punch_log = models.AttendancePunchLog(
        attendance_id=record.id,
        employee_id=current_user.employee_id,
        punch_type="CLOCK_OUT",
        punch_time=now_local,
        source="APP"
    )
    db.add(punch_log)
    db.commit()

    # Recalculate working minutes across all sessions today
    net_sec, break_sec, _, _ = _compute_multi_session_working_seconds(
        db, record.id, current_user.employee_id, today_date, now_local
    )

    working_minutes = net_sec // 60
    record.punch_out = now_local.replace(tzinfo=None)
    record.working_minutes = working_minutes
    record.working_hours = _format_duration(timedelta(seconds=net_sec))
    record.break_minutes = break_sec // 60

    if payload and payload.work_summary:
        record.work_summary = payload.work_summary.strip()

    if record.work_mode == "WFH" and settings.require_wfh_approval:
        if record.wfh_status != "APPROVED":
            record.wfh_status = "PENDING"
    else:
        record.wfh_status = "APPROVED"

    # Target & Overtime calculation
    target_hours = float(record.target_hours or current_user.target_hours or 8.0)
    target_mins = int(target_hours * 60)

    overtime_minutes = 0
    if settings.overtime_enabled:
        if (is_weekoff or record.was_weekoff) and settings.weekoff_overtime_enabled:
            overtime_minutes = working_minutes
            record.status = "WORKED_ON_WEEKOFF"
        elif record.was_holiday:
            overtime_minutes = working_minutes
            record.status = "WORKED_ON_HOLIDAY"
        else:
            # Regular day: overtime is worked minutes beyond target
            overtime_minutes = max(0, working_minutes - target_mins)
            
            # Proportional half day: half of target hours or settings minimum
            half_day_hours = min(float(settings.half_day_minimum_hours or 4.0), target_hours / 2.0)
            half_day_mins = int(half_day_hours * 60)

            if working_minutes >= target_mins:
                record.status = "LATE" if (record.late_minutes and record.late_minutes > 0) else "PRESENT"
            elif working_minutes >= half_day_mins:
                record.status = "HALF_DAY"
            else:
                record.status = "UNDER_HOURS"

    record.overtime_minutes = overtime_minutes
    db.commit()
    db.refresh(record)

    remaining_mins = max(0, target_mins - working_minutes)

    return schemas.AttendancePunchResponse(
        success=True,
        employee_id=record.employee_id,
        attendance_date=str(record.attendance_date.date()) if hasattr(record.attendance_date, 'date') else str(record.attendance_date),
        punch_in=str(record.punch_in),
        punch_out=str(record.punch_out),
        working_hours=record.working_hours,
        working_minutes=record.working_minutes or 0,
        late_minutes=record.late_minutes or 0,
        overtime_minutes=record.overtime_minutes or 0,
        status=record.status,
        work_mode=record.work_mode or "OFFICE",
        work_summary=record.work_summary,
        wfh_status=record.wfh_status or "APPROVED",
        target_hours=target_hours,
        remaining_minutes=remaining_mins,
        message="Clock-out recorded successfully."
    )


@router.post("/undo-clock-out", response_model=schemas.AttendancePunchResponse)
def undo_clock_out(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_employee)
):
    """
    Reverts an accidental clock-out within the same day.
    Restores the open active work session by removing the premature punch-out log
    and resetting record.punch_out to None.
    """
    if not current_user.employee_id:
        raise HTTPException(status_code=400, detail="User does not have an assigned Employee ID.")

    settings = get_active_office_settings(db)
    now_local = _get_local_now(settings)
    today_date = now_local.date()

    record = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.employee_id == current_user.employee_id,
        models.AttendanceLog.attendance_date == today_date
    ).first()

    if not record or not record.punch_out:
        raise HTTPException(status_code=400, detail="No clock-out found to undo for today.")

    start_of_day = datetime(today_date.year, today_date.month, today_date.day, 0, 0, 0)
    latest_punch = db.query(models.AttendancePunchLog).filter(
        models.AttendancePunchLog.employee_id == current_user.employee_id,
        models.AttendancePunchLog.punch_time >= start_of_day
    ).order_by(models.AttendancePunchLog.punch_time.desc()).first()

    if not latest_punch or latest_punch.punch_type != "CLOCK_OUT":
        raise HTTPException(status_code=400, detail="Latest punch is not a clock-out.")

    # Remove the accidental clock out punch log
    db.delete(latest_punch)

    # Reopen record
    record.punch_out = None

    # Restore appropriate active status
    start_h, start_m = _parse_hh_mm(settings.work_day_start)
    start_time_mins = start_h * 60 + start_m
    grace_cutoff_mins = start_time_mins + settings.late_grace_minutes
    p_in = record.punch_in
    if p_in:
        p_in_mins = p_in.hour * 60 + p_in.minute
        if p_in_mins > grace_cutoff_mins:
            record.status = "LATE"
        else:
            record.status = "PRESENT"
    else:
        record.status = "PRESENT"

    db.commit()
    db.refresh(record)

    net_sec, break_sec, is_clocked_in, open_break = _compute_multi_session_working_seconds(
        db, record.id, current_user.employee_id, today_date, now_local
    )

    target_h = float(record.target_hours or 8.0)
    remaining_mins = max(0, int(target_h * 60) - (net_sec // 60))

    return schemas.AttendancePunchResponse(
        success=True,
        employee_id=record.employee_id,
        attendance_date=str(record.attendance_date.date()) if hasattr(record.attendance_date, 'date') else str(record.attendance_date),
        punch_in=str(record.punch_in),
        punch_out=None,
        working_hours=record.working_hours,
        working_minutes=net_sec // 60,
        late_minutes=record.late_minutes or 0,
        overtime_minutes=record.overtime_minutes or 0,
        status=record.status,
        work_mode=record.work_mode or "OFFICE",
        work_summary=record.work_summary,
        wfh_status=record.wfh_status or "APPROVED",
        target_hours=target_h,
        remaining_minutes=remaining_mins,
        message="Accidental clock-out undone successfully. Work session resumed."
    )


@router.post("/break-start", response_model=schemas.AttendanceBreakResponse)
def break_start(
    payload: Optional[schemas.AttendanceBreakStartRequest] = None,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_employee)
):
    """
    Starts an active break (LUNCH, TEA, GENERAL).
    Pauses working session and prevents multiple open breaks.
    """
    settings = get_active_office_settings(db)
    now_local = _get_local_now(settings)
    today_date = now_local.date()

    record = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.employee_id == current_user.employee_id,
        models.AttendanceLog.attendance_date == today_date
    ).first()
    if not record or not record.punch_in:
        raise HTTPException(status_code=400, detail="Cannot start break while clocked out.")

    start_of_day = datetime(today_date.year, today_date.month, today_date.day, 0, 0, 0)
    latest_punch = db.query(models.AttendancePunchLog).filter(
        models.AttendancePunchLog.employee_id == current_user.employee_id,
        models.AttendancePunchLog.punch_time >= start_of_day
    ).order_by(models.AttendancePunchLog.punch_time.desc()).first()

    if not latest_punch or latest_punch.punch_type != "CLOCK_IN":
        raise HTTPException(status_code=400, detail="Cannot start break while clocked out.")

    open_break = db.query(models.AttendanceBreak).filter(
        models.AttendanceBreak.attendance_log_id == record.id,
        models.AttendanceBreak.end_time.is_(None)
    ).first()
    if open_break:
        raise HTTPException(status_code=400, detail="Already on break. Please end the current break first.")

    b_type = (payload.break_type.upper().strip() if payload and payload.break_type else "GENERAL")
    if b_type not in ("LUNCH", "TEA", "GENERAL"):
        b_type = "GENERAL"

    new_break = models.AttendanceBreak(
        attendance_log_id=record.id,
        start_time=now_local,
        break_type=b_type
    )
    db.add(new_break)
    db.commit()
    db.refresh(new_break)
    return new_break


@router.post("/break-end", response_model=schemas.AttendanceBreakResponse)
def break_end(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_employee)
):
    """
    Ends the current active break and updates cumulative break duration.
    """
    settings = get_active_office_settings(db)
    now_local = _get_local_now(settings)
    today_date = now_local.date()

    record = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.employee_id == current_user.employee_id,
        models.AttendanceLog.attendance_date == today_date
    ).first()
    if not record:
        raise HTTPException(status_code=400, detail="No active attendance record found for today.")

    open_break = db.query(models.AttendanceBreak).filter(
        models.AttendanceBreak.attendance_log_id == record.id,
        models.AttendanceBreak.end_time.is_(None)
    ).first()
    if not open_break:
        raise HTTPException(status_code=400, detail="No active break found to end.")

    open_break.end_time = now_local
    dur_sec = max(0, int((now_local - open_break.start_time).total_seconds()))
    open_break.duration_minutes = dur_sec // 60
    db.commit()
    db.refresh(open_break)

    all_breaks = db.query(models.AttendanceBreak).filter(
        models.AttendanceBreak.attendance_log_id == record.id
    ).all()
    record.break_minutes = sum(b.duration_minutes or 0 for b in all_breaks)
    db.commit()

    return open_break


def _parse_flex_datetime(val, base_date: Optional[date] = None) -> Optional[datetime]:
    if val is None:
        return None
    if isinstance(val, datetime):
        return val
    if isinstance(val, date):
        return datetime.combine(val, time.min)
    if isinstance(val, str):
        val_str = val.strip()
        if not val_str or val_str.lower() in ("--:--", "--", "null", "none"):
            return None
        # Try ISO format
        try:
            return datetime.fromisoformat(val_str.replace("Z", "+00:00"))
        except Exception:
            pass
        b_date = base_date or date.today()
        for fmt in (
            "%I:%M %p", "%I:%M%p", "%I:%M %P", "%I:%M%P",
            "%H:%M", "%H:%M:%S",
            "%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%d"
        ):
            try:
                t = datetime.strptime(val_str, fmt)
                if fmt in ("%I:%M %p", "%I:%M%p", "%I:%M %P", "%I:%M%P", "%H:%M", "%H:%M:%S"):
                    return datetime.combine(b_date, t.time())
                return t
            except Exception:
                continue
    return None


@router.post("/corrections", response_model=schemas.AttendanceCorrectionResponse)
def create_correction(
    payload: schemas.AttendanceCorrectionCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_employee)
):
    """
    Employee submits an attendance regularization request for missed/wrong punches.
    """
    settings = get_active_office_settings(db)
    now_local = _get_local_now(settings)
    today_date = now_local.date()

    target_dt = _parse_flex_datetime(payload.attendance_date)
    if not target_dt:
        raise HTTPException(status_code=400, detail="Invalid attendance date provided.")
    target_date = target_dt.date()

    if target_date > today_date:
        raise HTTPException(status_code=400, detail="Cannot request regularization for future dates.")

    req_in = _parse_flex_datetime(payload.requested_punch_in, base_date=target_date)
    req_out = _parse_flex_datetime(payload.requested_punch_out, base_date=target_date)

    existing_pending = db.query(models.AttendanceCorrection).filter(
        models.AttendanceCorrection.employee_id == current_user.employee_id,
        func.date(models.AttendanceCorrection.attendance_date) == target_date,
        models.AttendanceCorrection.status == "PENDING"
    ).first()
    if existing_pending:
        raise HTTPException(status_code=400, detail="A pending correction request already exists for this date.")

    correction = models.AttendanceCorrection(
        employee_id=current_user.employee_id,
        attendance_date=target_dt,
        requested_punch_in=req_in,
        requested_punch_out=req_out,
        reason=payload.reason.strip(),
        status="PENDING"
    )
    db.add(correction)
    db.commit()
    db.refresh(correction)
    return correction


@router.get("/corrections", response_model=schemas.AttendanceCorrectionListResponse)
def list_corrections(
    status: Optional[str] = Query(None),
    employee_id: Optional[str] = Query(None),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    """
    List attendance regularization requests.
    Employees see only their own requests; Admins can see all or filter.
    """
    query = db.query(models.AttendanceCorrection)
    if current_user.role.upper() != "ADMIN":
        query = query.filter(models.AttendanceCorrection.employee_id == current_user.employee_id)
    else:
        if employee_id:
            query = query.filter(models.AttendanceCorrection.employee_id == employee_id)

    if status and status.upper() != "ALL":
        query = query.filter(func.upper(models.AttendanceCorrection.status) == status.upper())

    corrections = query.order_by(models.AttendanceCorrection.created_at.desc()).all()
    return schemas.AttendanceCorrectionListResponse(success=True, corrections=corrections)


@router.post("/corrections/{id}/review", response_model=schemas.AttendanceCorrectionResponse)
def review_correction(
    id: int,
    payload: schemas.AttendanceCorrectionReviewRequest,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_admin)
):
    """
    Admin reviews (APPROVE / REJECT) a regularization request.
    On approval, recalculates AttendanceLog and records audit events.
    """
    correction = db.query(models.AttendanceCorrection).filter(models.AttendanceCorrection.id == id).first()
    if not correction:
        raise HTTPException(status_code=404, detail="Correction request not found.")

    if correction.status != "PENDING":
        raise HTTPException(status_code=400, detail="This correction request has already been reviewed.")

    action = payload.action.upper().strip()
    if action not in ("APPROVE", "REJECT"):
        raise HTTPException(status_code=400, detail="Invalid action. Must be APPROVE or REJECT.")

    admin_name = current_user.name or current_user.employee_id or "Admin"

    if action == "REJECT":
        correction.status = "REJECTED"
        correction.reviewed_by = admin_name
        db.commit()
        db.refresh(correction)
        return correction

    # Action is APPROVE:
    correction.status = "APPROVED"
    correction.reviewed_by = admin_name

    corr_date = correction.attendance_date.date() if hasattr(correction.attendance_date, 'date') else correction.attendance_date
    att_log = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.employee_id == correction.employee_id,
        models.AttendanceLog.attendance_date == corr_date
    ).first()

    settings = get_active_office_settings(db)
    req_in = correction.requested_punch_in
    req_out = correction.requested_punch_out

    effective_in = req_in or (att_log.punch_in if att_log else None)
    effective_out = req_out or (att_log.punch_out if att_log else None)

    worked_mins = 0
    if effective_in and effective_out:
        in_dt = effective_in.replace(tzinfo=None) if effective_in.tzinfo else effective_in
        out_dt = effective_out.replace(tzinfo=None) if effective_out.tzinfo else effective_out
        worked_mins = max(0, int((out_dt - in_dt).total_seconds() // 60))

    emp_user = db.query(models.User).filter(models.User.employee_id == correction.employee_id).first()
    target_hours = float(emp_user.target_hours if emp_user and emp_user.target_hours else 8.0)
    target_mins = int(target_hours * 60)

    ot_mins = max(0, worked_mins - target_mins)
    half_day_mins = int(settings.half_day_minimum_hours * 60)
    new_status = "PRESENT" if worked_mins >= target_mins else ("HALF_DAY" if worked_mins >= half_day_mins else "UNDER_HOURS")

    if not att_log:
        att_log = models.AttendanceLog(
            employee_id=correction.employee_id,
            attendance_date=corr_date,
            punch_in=effective_in.replace(tzinfo=None) if effective_in and effective_in.tzinfo else effective_in,
            punch_out=effective_out.replace(tzinfo=None) if effective_out and effective_out.tzinfo else effective_out,
            working_minutes=worked_mins,
            working_hours=_format_duration(timedelta(minutes=worked_mins)),
            status=new_status,
            overtime_minutes=ot_mins,
            target_hours=target_hours,
            source="MANUAL_CORRECTION"
        )
        db.add(att_log)
    else:
        if req_in:
            att_log.punch_in = req_in.replace(tzinfo=None) if req_in.tzinfo else req_in
        if req_out:
            att_log.punch_out = req_out.replace(tzinfo=None) if req_out.tzinfo else req_out
        att_log.working_minutes = worked_mins
        att_log.working_hours = _format_duration(timedelta(minutes=worked_mins))
        att_log.status = new_status
        att_log.overtime_minutes = ot_mins
        att_log.target_hours = target_hours
        att_log.source = "MANUAL_CORRECTION"

    db.commit()
    db.refresh(att_log)

    if req_in:
        db.add(models.AttendancePunchLog(
            attendance_id=att_log.id,
            employee_id=correction.employee_id,
            punch_type="CLOCK_IN",
            punch_time=req_in,
            source="MANUAL_CORRECTION"
        ))
    if req_out:
        db.add(models.AttendancePunchLog(
            attendance_id=att_log.id,
            employee_id=correction.employee_id,
            punch_type="CLOCK_OUT",
            punch_time=req_out,
            source="MANUAL_CORRECTION"
        ))
    db.commit()
    db.refresh(correction)
    return correction


@router.delete("/corrections/{id}")
def delete_correction_request(
    id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_admin)
):
    """
    Admin deletes a regularization/correction request by ID.
    """
    correction = db.query(models.AttendanceCorrection).filter(models.AttendanceCorrection.id == id).first()
    if not correction:
        raise HTTPException(status_code=404, detail="Correction request not found.")

    db.delete(correction)
    db.commit()
    return {"success": True, "message": "Correction request deleted successfully."}


@router.get("/wfh-requests", response_model=schemas.WfhRequestListResponse)
def list_wfh_requests(
    status: Optional[str] = Query(None),
    employee_id: Optional[str] = Query(None),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    """
    List WFH attendance records for admin approval/monitoring.
    """
    query = db.query(models.AttendanceLog).filter(models.AttendanceLog.work_mode == "WFH")
    if current_user.role.upper() != "ADMIN":
        query = query.filter(models.AttendanceLog.employee_id == current_user.employee_id)
    elif employee_id:
        query = query.filter(models.AttendanceLog.employee_id == employee_id)

    if status and status.upper() != "ALL":
        query = query.filter(func.upper(models.AttendanceLog.wfh_status) == status.upper())

    logs = query.order_by(models.AttendanceLog.attendance_date.desc()).all()

    emp_ids = {l.employee_id for l in logs}
    users = db.query(models.User).filter(models.User.employee_id.in_(emp_ids)).all() if emp_ids else []
    user_map = {u.employee_id: u for u in users}

    requests = []
    for l in logs:
        u = user_map.get(l.employee_id)
        requests.append(schemas.WfhRequestResponse(
            id=l.id,
            employee_id=l.employee_id,
            employee_name=u.name if u else l.employee_id,
            department=u.department if u else "General",
            attendance_date=str(l.attendance_date.date()) if hasattr(l.attendance_date, 'date') else str(l.attendance_date),
            punch_in=l.punch_in.strftime("%I:%M %p") if l.punch_in else None,
            punch_out=l.punch_out.strftime("%I:%M %p") if l.punch_out else None,
            working_hours=l.working_hours or "0h 00m",
            working_minutes=l.working_minutes or 0,
            work_summary=l.work_summary,
            wfh_status=l.wfh_status or "APPROVED",
            status=l.status or "PRESENT",
            created_at=l.created_at
        ))
    return schemas.WfhRequestListResponse(success=True, requests=requests)


@router.post("/wfh-requests/{id}/review", response_model=schemas.WfhRequestResponse)
def review_wfh_request(
    id: int,
    payload: schemas.WfhReviewRequest,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_admin)
):
    """
    Admin reviews (APPROVE / REJECT) a WFH attendance session.
    """
    log = db.query(models.AttendanceLog).filter(models.AttendanceLog.id == id).first()
    if not log:
        raise HTTPException(status_code=404, detail="WFH attendance record not found.")

    action = payload.action.upper().strip()
    if action not in ("APPROVE", "REJECT"):
        raise HTTPException(status_code=400, detail="Invalid action. Must be APPROVE or REJECT.")

    if action == "APPROVE":
        log.wfh_status = "APPROVED"
        if log.status not in ("PRESENT", "LATE"):
            log.status = "PRESENT"
    else:
        log.wfh_status = "REJECTED"
        log.status = "REJECTED_WFH"

    db.commit()
    db.refresh(log)

    u = db.query(models.User).filter(models.User.employee_id == log.employee_id).first()
    return schemas.WfhRequestResponse(
        id=log.id,
        employee_id=log.employee_id,
        employee_name=u.name if u else log.employee_id,
        department=u.department if u else "General",
        attendance_date=str(log.attendance_date.date()) if hasattr(log.attendance_date, 'date') else str(log.attendance_date),
        punch_in=log.punch_in.strftime("%I:%M %p") if log.punch_in else None,
        punch_out=log.punch_out.strftime("%I:%M %p") if log.punch_out else None,
        working_hours=log.working_hours or "0h 00m",
        working_minutes=log.working_minutes or 0,
        work_summary=log.work_summary,
        wfh_status=log.wfh_status or "APPROVED",
        status=log.status or "PRESENT",
        created_at=log.created_at
    )


@router.delete("/wfh-requests/{id}")
def delete_wfh_request(
    id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_admin)
):
    """
    Admin deletes a WFH attendance request by ID.
    """
    log = db.query(models.AttendanceLog).filter(models.AttendanceLog.id == id).first()
    if not log:
        raise HTTPException(status_code=404, detail="WFH request record not found.")

    db.delete(log)
    db.commit()
    return {"success": True, "message": "WFH request deleted successfully."}


@router.get("/dashboard", response_model=schemas.AttendanceDashboardResponse)
def get_attendance_dashboard(
    month: Optional[str] = Query(None, description="Target month in YYYY-MM format"),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    """
    Central Attendance Dashboard API for Employee Dashboard.
    Provides ONE comprehensive source of truth for:
    - Today's attendance state & live working timer
    - Active office timings & weekly-off policies
    - Monthly summary stats with authoritative formulas
    - Calendar daily breakdown with real statuses
    - Weekly analytics (Mon-Sun breakdown)
    - Daily graph coordinates
    """
    if not current_user.employee_id:
        raise HTTPException(status_code=400, detail="User does not have an assigned Employee ID.")

    effective_emp_id = current_user.employee_id
    settings = get_active_office_settings(db)
    now_local = _get_local_now(settings)
    today_date = now_local.date()

    # 1. Parse Target Month (default = current local month)
    target_year = today_date.year
    target_month = today_date.month

    if month:
        try:
            parts = month.strip().split("-")
            if len(parts) == 2:
                target_year = int(parts[0])
                target_month = int(parts[1])
        except Exception:
            pass

    target_year = max(2000, min(2100, target_year))
    target_month = max(1, min(12, target_month))
    month_str = f"{target_year:04d}-{target_month:02d}"

    _, days_in_month = calendar.monthrange(target_year, target_month)
    start_dt = datetime(target_year, target_month, 1, 0, 0, 0)
    end_dt = datetime(target_year, target_month, days_in_month, 23, 59, 59)

    # 2. Fetch Attendance Records for the target month
    logs = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.employee_id == effective_emp_id,
        models.AttendanceLog.attendance_date >= start_dt,
        models.AttendanceLog.attendance_date <= end_dt
    ).all()

    logs_by_date: Dict[date, models.AttendanceLog] = {}
    for l in logs:
        if l.attendance_date:
            d_key = l.attendance_date.date() if hasattr(l.attendance_date, 'date') else l.attendance_date
            logs_by_date[d_key] = l

    # 3. Fetch Approved Leaves for the target month
    approved_leaves = db.query(models.LeaveRequest).filter(
        models.LeaveRequest.employee_id == effective_emp_id,
        func.lower(models.LeaveRequest.status) == "approved"
    ).all()

    leave_dates = set()
    for lr in approved_leaves:
        f_date = getattr(lr, 'from_date', None) or getattr(lr, 'start_date', None)
        t_date = getattr(lr, 'to_date', None) or getattr(lr, 'end_date', None)
        if f_date and t_date:
            curr_l = f_date.date() if hasattr(f_date, 'date') else f_date
            end_l = t_date.date() if hasattr(t_date, 'date') else t_date
            while curr_l <= end_l:
                if curr_l.year == target_year and curr_l.month == target_month:
                    leave_dates.add(curr_l)
                curr_l += timedelta(days=1)

    # 4. Fetch Holidays for the target month
    holidays = db.query(models.Holiday).filter(
        models.Holiday.date >= start_dt,
        models.Holiday.date <= end_dt
    ).all()

    holiday_by_date: Dict[date, models.Holiday] = {}
    for h in holidays:
        if h.date:
            h_key = h.date.date() if hasattr(h.date, 'date') else h.date
            holiday_by_date[h_key] = h

    # 5. Build Today Attendance State
    today_log = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.employee_id == effective_emp_id,
        models.AttendanceLog.attendance_date == today_date
    ).first()

    today_day_name = calendar.day_name[today_date.weekday()]
    weekly_offs = [d.strip().lower() for d in settings.weekly_off_days.split(",") if d.strip()]
    today_is_weekoff = today_day_name.lower() in weekly_offs
    today_holiday = db.query(models.Holiday).filter(func.date(models.Holiday.date) == today_date).first()

    # Query all punch logs for today to determine session counts and active status
    start_of_today = datetime(today_date.year, today_date.month, today_date.day, 0, 0, 0)
    end_of_today = datetime(today_date.year, today_date.month, today_date.day, 23, 59, 59)
    today_punches = db.query(models.AttendancePunchLog).filter(
        models.AttendancePunchLog.employee_id == effective_emp_id,
        models.AttendancePunchLog.punch_time >= start_of_today,
        models.AttendancePunchLog.punch_time <= end_of_today
    ).order_by(models.AttendancePunchLog.punch_time.asc()).all()

    sessions_count = sum(1 for p in today_punches if p.punch_type == "CLOCK_IN")

    net_sec, break_sec, is_clocked_in, open_break = _compute_multi_session_working_seconds(
        db, today_log.id if today_log else None, effective_emp_id, today_date, now_local
    )

    is_clocked_out = (not is_clocked_in and today_log is not None and today_log.punch_out is not None)
    is_on_break = (open_break is not None)
    current_break_id = open_break.id if open_break else None
    current_break_type = open_break.break_type if open_break else None
    break_duration_seconds = max(0, int((now_local - open_break.start_time).total_seconds())) if open_break else 0

    today_status = today_log.status if today_log else "NOT_STARTED"
    today_punch_in_str = today_log.punch_in.strftime("%I:%M %p") if (today_log and today_log.punch_in) else None
    today_punch_out_str = today_log.punch_out.strftime("%I:%M %p") if (today_log and today_log.punch_out and not is_clocked_in) else None

    # Target calculation
    emp_user = db.query(models.User).filter(models.User.employee_id == effective_emp_id).first()
    target_hours = float(today_log.target_hours if (today_log and today_log.target_hours) else ((emp_user.target_hours if emp_user else None) or 8.0))
    target_seconds = int(target_hours * 3600)
    remaining_seconds = max(0, target_seconds - net_sec)

    estimated_finish_time = None
    if is_clocked_in:
        if remaining_seconds > 0:
            finish_dt = now_local + timedelta(seconds=remaining_seconds)
            estimated_finish_time = finish_dt.strftime("%I:%M %p")
        else:
            estimated_finish_time = "Completed"

    shift_completed = (not is_clocked_in and is_clocked_out and net_sec >= target_seconds)
    session_limit_reached = (not is_clocked_in and sessions_count >= 10)
    can_resume_day = (not is_clocked_in and is_clocked_out and not session_limit_reached)

    if shift_completed:
        today_status = "COMPLETED"

    today_state = schemas.TodayAttendanceState(
        is_clocked_in=is_clocked_in,
        is_clocked_out=is_clocked_out,
        is_on_break=is_on_break,
        status=today_status,
        today_date=today_date.strftime("%Y-%m-%d"),
        punch_in=today_punch_in_str,
        punch_out=today_punch_out_str,
        working_duration_str=_format_duration_hms(timedelta(seconds=net_sec)),
        working_duration_seconds=net_sec,
        working_minutes=net_sec // 60,
        late_minutes=today_log.late_minutes if today_log else 0,
        overtime_minutes=today_log.overtime_minutes if today_log else 0,
        scheduled_start=settings.work_day_start,
        scheduled_end=settings.work_day_end,
        is_weekoff=today_is_weekoff,
        is_holiday=today_holiday is not None,
        holiday_name=today_holiday.name if today_holiday else None,
        target_hours=target_hours,
        target_seconds=target_seconds,
        remaining_seconds=remaining_seconds,
        work_mode=today_log.work_mode if today_log else "OFFICE",
        work_summary=today_log.work_summary if today_log else None,
        wfh_status=getattr(today_log, 'wfh_status', 'APPROVED') or 'APPROVED',
        can_resume_day=can_resume_day,
        current_break_id=current_break_id,
        current_break_type=current_break_type,
        break_duration_seconds=break_duration_seconds,
        total_break_minutes=break_sec // 60,
        sessions_count=sessions_count,
        estimated_finish_time=estimated_finish_time,
        is_auto_clocked_out=today_log.is_auto_clocked_out if today_log else False
    )

    # 6. Build Calendar Days and Monthly Totals
    day_names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    full_day_names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]

    calendar_days: List[schemas.CalendarDayData] = []
    daily_graph: List[schemas.DailyGraphPoint] = []

    present_count = 0
    late_count = 0
    absent_count = 0
    leave_count = 0
    overtime_count = 0
    total_overtime_mins = 0
    total_worked_mins = 0
    week_off_count = 0
    holiday_count = len(holiday_by_date)

    start_h, start_m = _parse_hh_mm(settings.work_day_start)
    end_h, end_m = _parse_hh_mm(settings.work_day_end)
    target_hours = max(0.0, (end_h * 60 + end_m - (start_h * 60 + start_m)) / 60.0)
    join_dt = _resolve_joining_date(current_user)
    pre_join_working_days = 0

    for d in range(1, days_in_month + 1):
        curr_d = date(target_year, target_month, d)
        w_day = curr_d.weekday()
        day_str = day_names[w_day]
        full_day_str = full_day_names[w_day]
        is_weekoff_day = full_day_str.lower() in weekly_offs
        holiday_item = holiday_by_date.get(curr_d)
        is_holiday_day = holiday_item is not None
        is_leave_day = curr_d in leave_dates
        is_today_day = (curr_d == today_date)
        is_future_day = (curr_d > today_date)
        is_before_join = (join_dt is not None and curr_d < join_dt)

        if is_weekoff_day:
            week_off_count += 1

        log = logs_by_date.get(curr_d)

        check_in_str = "--:--"
        check_out_str = "--:--"
        day_worked_mins = 0
        day_late_mins = 0
        day_ot_mins = 0
        cal_status = "Absent"

        if log and log.punch_in:
            check_in_str = log.punch_in.strftime("%I:%M %p")
            day_late_mins = log.late_minutes or 0

            if log.punch_out:
                check_out_str = log.punch_out.strftime("%I:%M %p")
                duration = log.punch_out - log.punch_in
                day_worked_mins = max(0, int(duration.total_seconds() // 60))
            elif is_today_day:
                now_local = datetime.now()
                punch_in_naive = log.punch_in.replace(tzinfo=None) if getattr(log.punch_in, "tzinfo", None) else log.punch_in
                day_worked_mins = max(log.working_minutes or 0, int((now_local - punch_in_naive).total_seconds() // 60))
            else:
                day_worked_mins = log.working_minutes or 0

            day_ot_mins = log.overtime_minutes or 0
            total_worked_mins += day_worked_mins

            if day_ot_mins > 0:
                overtime_count += 1
                total_overtime_mins += day_ot_mins

            # Determine Calendar Status
            if is_weekoff_day or log.was_weekoff:
                cal_status = "Worked on Week Off"
                present_count += 1
            elif is_holiday_day or log.was_holiday:
                cal_status = "Worked on Holiday"
                present_count += 1
            elif log.status == "HALF_DAY":
                cal_status = "Half Day"
                present_count += 1
            elif day_late_mins > 0:
                cal_status = "Late"
                late_count += 1
                present_count += 1
            else:
                cal_status = "Present"
                present_count += 1
        elif is_before_join:
            if is_holiday_day:
                cal_status = "Holiday"
            elif is_weekoff_day:
                cal_status = "Week Off"
            else:
                cal_status = "Not Joined"
                pre_join_working_days += 1
        elif is_today_day:
            if is_leave_day:
                cal_status = "Leave"
                leave_count += 1
            elif is_holiday_day:
                cal_status = "Holiday"
            elif is_weekoff_day:
                cal_status = "Week Off"
            else:
                cal_status = "Today"
        elif is_future_day:
            if is_leave_day:
                cal_status = "Leave"
                leave_count += 1
            elif is_holiday_day:
                cal_status = "Holiday"
            elif is_weekoff_day:
                cal_status = "Week Off"
            else:
                cal_status = "Future"
        else:
            # Past Days without punch
            if is_leave_day:
                cal_status = "Leave"
                leave_count += 1
            elif is_holiday_day:
                cal_status = "Holiday"
            elif is_weekoff_day:
                cal_status = "Week Off"
            else:
                cal_status = "Absent"
                absent_count += 1

        calendar_days.append(schemas.CalendarDayData(
            day=d,
            date=curr_d.strftime("%Y-%m-%d"),
            day_name=day_str,
            full_day_name=full_day_str,
            status=cal_status,
            check_in=check_in_str,
            check_out=check_out_str,
            working_hours_str=f"{day_worked_mins // 60}h {day_worked_mins % 60:02d}m" if day_worked_mins > 0 else "--h --m",
            working_minutes=day_worked_mins,
            late_minutes=day_late_mins,
            overtime_minutes=day_ot_mins,
            holiday_name=holiday_item.name if holiday_item else None,
            is_today=is_today_day,
            is_future=is_future_day,
            is_weekoff=is_weekoff_day,
            is_holiday=is_holiday_day
        ))

        daily_graph.append(schemas.DailyGraphPoint(
            day=d,
            date=curr_d.strftime("%Y-%m-%d"),
            day_name=day_str,
            working_hours=round(day_worked_mins / 60.0, 2),
            overtime_hours=round(day_ot_mins / 60.0, 2),
            target_hours=target_hours,
            status=cal_status.lower()
        ))

    # 7. Authoritative Business Formulas
    scheduled_working_days = max(0, days_in_month - week_off_count - holiday_count - pre_join_working_days)
    effective_working_days = max(0, scheduled_working_days - leave_count)

    if effective_working_days > 0:
        att_pct = round(min(100.0, (present_count / effective_working_days) * 100.0), 1)
    else:
        att_pct = 100.0 if present_count > 0 else 0.0

    if present_count > 0:
        avg_worked_mins = total_worked_mins // present_count
    else:
        avg_worked_mins = 0

    monthly_summary = schemas.MonthlySummaryStats(
        selected_month=month_str,
        days_in_month=days_in_month,
        scheduled_working_days=scheduled_working_days,
        effective_working_days=effective_working_days,
        present_count=present_count,
        absent_count=absent_count,
        late_count=late_count,
        leave_count=leave_count,
        overtime_count=overtime_count,
        overtime_duration_mins=total_overtime_mins,
        overtime_duration_str=f"{total_overtime_mins // 60}h {total_overtime_mins % 60:02d}m",
        attendance_percentage=att_pct,
        avg_working_hours_mins=avg_worked_mins,
        avg_working_hours_str=f"{avg_worked_mins // 60}h {avg_worked_mins % 60:02d}m"
    )

    # 8. Build Weekly Analytics for current active week
    # Find start of week (Monday)
    curr_week_start = today_date - timedelta(days=today_date.weekday())
    weekly_days_list: List[schemas.WeeklyDayData] = []
    week_worked_mins = 0
    week_ot_mins = 0
    week_lates = 0
    week_presents = 0

    for i in range(7):
        w_d = curr_week_start + timedelta(days=i)
        w_day_name = day_names[w_d.weekday()]
        w_is_weekoff = full_day_names[w_d.weekday()].lower() in weekly_offs

        w_log = logs_by_date.get(w_d)
        w_mins = 0
        w_ot = 0
        w_status = "absent"

        if w_log and w_log.punch_in:
            if w_log.punch_out:
                w_mins = max(0, int((w_log.punch_out - w_log.punch_in).total_seconds() // 60))
            else:
                w_mins = w_log.working_minutes or 0
            w_ot = w_log.overtime_minutes or 0
            w_status = "present" if w_log.late_minutes == 0 else "late"
            if w_log.late_minutes and w_log.late_minutes > 0:
                week_lates += 1
            week_presents += 1
        elif w_d in leave_dates:
            w_status = "leave"
        elif w_is_weekoff:
            w_status = "weekoff"
        elif w_d > today_date:
            w_status = "future"
        else:
            w_status = "absent"

        week_worked_mins += w_mins
        week_ot_mins += w_ot

        weekly_days_list.append(schemas.WeeklyDayData(
            day_name=w_day_name,
            date=w_d.strftime("%Y-%m-%d"),
            day_num=w_d.day,
            working_hours=round(w_mins / 60.0, 2),
            working_minutes=w_mins,
            overtime_minutes=w_ot,
            status=w_status,
            is_weekoff=w_is_weekoff
        ))

    weekly_analytics = schemas.WeeklyAnalyticsData(
        week_label=f"Week of {curr_week_start.strftime('%b %d')}",
        days=weekly_days_list,
        total_working_hours=f"{week_worked_mins // 60}h {week_worked_mins % 60:02d}m",
        total_overtime_hours=f"{week_ot_mins // 60}h {week_ot_mins % 60:02d}m",
        late_arrivals=week_lates,
        attendance_percentage=round((week_presents / 5.0) * 100.0, 1) if week_presents > 0 else 0.0
    )

    return schemas.AttendanceDashboardResponse(
        success=True,
        employee_id=effective_emp_id,
        employee_name=current_user.name,
        selected_month=month_str,
        office_settings=schemas.OfficeSettingResponse.model_validate(settings),
        today_state=today_state,
        monthly_summary=monthly_summary,
        calendar_days=calendar_days,
        weekly_analytics=weekly_analytics,
        daily_graph=daily_graph
    )


@router.get("/me", response_model=schemas.EmployeeAttendanceResponse)
def get_my_attendance(db: Session = Depends(get_db), current_user: models.User = Depends(get_current_user)):
    """
    Get attendance records for the currently authenticated employee.
    """
    if not current_user.employee_id:
        return schemas.EmployeeAttendanceResponse(
            success=False,
            employee_id="UNASSIGNED",
            employee_name=current_user.name,
            records=[]
        )
        
    records = db.query(models.AttendanceLog)\
        .filter(models.AttendanceLog.employee_id == current_user.employee_id)\
        .order_by(models.AttendanceLog.attendance_date.desc())\
        .all()
        
    return schemas.EmployeeAttendanceResponse(
        success=True,
        employee_id=current_user.employee_id,
        employee_name=current_user.name,
        records=records
    )

@router.get("", response_model=schemas.EmployeeAttendanceResponse)
def get_employee_attendance(
    employee_id: str,
    month: Optional[str] = Query(None, description="Month in YYYY-MM format"),
    status: Optional[str] = Query(None, description="Status filter"),
    search: Optional[str] = Query(None, description="Search term for date or source"),
    page: Optional[int] = Query(1, ge=1),
    limit: Optional[int] = Query(None, ge=1),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_admin)
):
    """
    Admin-only endpoint to get attendance records for a specific employee ID with optional filtering.
    """
    target_user = db.query(models.User).filter(
        (models.User.employee_id == employee_id) |
        (models.User.id == int(employee_id) if employee_id.isdigit() else False)
    ).first()
    if not target_user:
        raise HTTPException(status_code=404, detail="Employee not found with that Machine ID.")

    effective_emp_id = target_user.employee_id or f"EMP-{target_user.id}"

    query = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.employee_id == effective_emp_id
    )

    if month:
        try:
            parts = month.strip().split("-")
            if len(parts) == 2:
                y, m = int(parts[0]), int(parts[1])
                _, num_days = calendar.monthrange(y, m)
                start_dt = datetime(y, m, 1, 0, 0, 0)
                end_dt = datetime(y, m, num_days, 23, 59, 59)
                query = query.filter(
                    models.AttendanceLog.attendance_date >= start_dt,
                    models.AttendanceLog.attendance_date <= end_dt
                )
        except Exception:
            pass

    if status and status.upper() != "ALL":
        query = query.filter(func.lower(models.AttendanceLog.status) == status.lower())

    if search:
        s = search.strip()
        query = query.filter(
            cast(models.AttendanceLog.attendance_date, String).ilike(f"%{s}%") |
            models.AttendanceLog.status.ilike(f"%{s}%") |
            models.AttendanceLog.source.ilike(f"%{s}%")
        )

    query = query.order_by(models.AttendanceLog.attendance_date.desc())

    if limit is not None and limit > 0:
        offset = ((page or 1) - 1) * limit
        records = query.offset(offset).limit(limit).all()
    else:
        records = query.all()

    return schemas.EmployeeAttendanceResponse(
        success=True,
        employee_id=effective_emp_id,
        employee_name=target_user.name,
        records=records
    )


def _resolve_joining_date(emp: models.User) -> Optional[date]:
    if emp.joining_date:
        try:
            return datetime.strptime(str(emp.joining_date).split("T")[0], "%Y-%m-%d").date()
        except Exception:
            pass
    if emp.created_at:
        return emp.created_at.date() if hasattr(emp.created_at, "date") else emp.created_at
    return None


def _is_unpaid_leave_type(leave_type: Optional[str]) -> bool:
    lt = (leave_type or "").strip().lower()
    return "unpaid" in lt or lt == "lwp"


def _calculate_method_a_salary(
    monthly_salary: float,
    month_working_days: int,
    payable_days: float,
) -> tuple[float, float]:
    if month_working_days <= 0 or monthly_salary <= 0:
        return 0.0, 0.0
    daily_rate = round(monthly_salary / month_working_days, 2)
    if payable_days >= month_working_days:
        return daily_rate, round(monthly_salary, 2)
    return daily_rate, round((monthly_salary / month_working_days) * payable_days, 2)


def _compute_employee_month_data(
    emp: models.User,
    target_year: int,
    target_month: int,
    today: date,
    weekly_offs_raw: List[str],
    holiday_map: Dict[date, str],
    leaves_map: Dict[date, str],
    logs_map: Dict[date, models.AttendanceLog],
    half_day_min_mins: int,
) -> Dict[str, Any]:
    _, days_in_month = calendar.monthrange(target_year, target_month)
    join_dt = _resolve_joining_date(emp)
    monthly_salary = float(getattr(emp, "salary", 0.0) or 0.0)

    month_working_days = 0
    for d in range(1, days_in_month + 1):
        cd = date(target_year, target_month, d)
        if cd.strftime("%A").lower() not in weekly_offs_raw and cd not in holiday_map:
            month_working_days += 1

    days_dict: Dict[str, schemas.MonthlyDayAttendanceItem] = {}
    emp_present = 0.0
    emp_absent = 0
    emp_late = 0
    emp_leave = 0
    emp_paid_leave = 0
    emp_unpaid_leave = 0
    emp_half_day = 0
    emp_overtime = 0
    emp_scheduled_workdays = 0

    for d in range(1, days_in_month + 1):
        curr_date = date(target_year, target_month, d)
        day_key = str(d)
        is_future = curr_date > today
        is_pre_joining = join_dt is not None and curr_date < join_dt
        is_joining_day = join_dt is not None and curr_date == join_dt

        if is_pre_joining:
            days_dict[day_key] = schemas.MonthlyDayAttendanceItem(
                status="DOJ",
                note=f"Joins on {join_dt.strftime('%d %b %Y')}",
            )
            continue

        is_weekend = curr_date.strftime("%A").lower() in weekly_offs_raw
        is_holiday = curr_date in holiday_map
        leave_type = leaves_map.get(curr_date)
        is_leave = leave_type is not None
        att_log = logs_map.get(curr_date)

        if is_joining_day and not att_log:
            days_dict[day_key] = schemas.MonthlyDayAttendanceItem(
                status="DOJ",
                note=f"Date of Joining ({join_dt.strftime('%d %b %Y')})",
            )
            continue

        if is_future:
            days_dict[day_key] = schemas.MonthlyDayAttendanceItem(
                status="--",
                note="Upcoming day",
            )
            continue

        if not is_weekend and not is_holiday:
            emp_scheduled_workdays += 1

        if att_log:
            p_in = att_log.punch_in.strftime("%I:%M %p") if att_log.punch_in else "--"
            p_out = att_log.punch_out.strftime("%I:%M %p") if att_log.punch_out else "--"
            w_hours = att_log.working_hours or (
                _format_duration(timedelta(minutes=att_log.working_minutes))
                if att_log.working_minutes
                else "--"
            )
            late_m = att_log.late_minutes or 0
            ot_m = att_log.overtime_minutes or 0
            is_wfh = att_log.work_mode == "WFH" or att_log.wfh_status == "APPROVED"
            is_reg = att_log.source == "MANUAL_CORRECTION"

            status_str = "P"
            note_parts: List[str] = []
            if is_joining_day:
                note_parts.append("Joining Day (DOJ)")
            if is_reg:
                note_parts.append("Regularized by Admin")
            if is_wfh:
                note_parts.append("Work From Home")

            if att_log.status == "HALF_DAY" or (
                0 < (att_log.working_minutes or 0) < half_day_min_mins and curr_date != today
            ):
                status_str = "HD"
                emp_present += 0.5
                emp_half_day += 1
                note_parts.append("Half Day")
            elif late_m > 0 or att_log.status == "LATE":
                status_str = "LT"
                emp_present += 1.0
                emp_late += 1
                note_parts.append(f"Late by {late_m} mins" if late_m > 0 else "Late Arrival")
            elif ot_m > 0 and (is_weekend or is_holiday or att_log.status == "OVERTIME"):
                status_str = "O"
                emp_present += 1.0
                emp_overtime += 1
                note_parts.append(f"+{ot_m} mins Overtime")
            else:
                status_str = "P"
                emp_present += 1.0

            days_dict[day_key] = schemas.MonthlyDayAttendanceItem(
                status=status_str,
                clock_in=p_in,
                clock_out=p_out,
                working_hours=w_hours,
                working_minutes=att_log.working_minutes or 0,
                late_minutes=late_m,
                overtime_minutes=ot_m,
                is_wfh=is_wfh,
                is_regularized=is_reg,
                note=" · ".join(note_parts) if note_parts else "Present",
            )
        else:
            if is_holiday:
                days_dict[day_key] = schemas.MonthlyDayAttendanceItem(
                    status="H",
                    note=holiday_map.get(curr_date, "Holiday"),
                )
            elif is_weekend:
                days_dict[day_key] = schemas.MonthlyDayAttendanceItem(
                    status="H",
                    note="Weekly Off",
                )
            elif is_leave:
                unpaid = _is_unpaid_leave_type(leave_type)
                days_dict[day_key] = schemas.MonthlyDayAttendanceItem(
                    status="L",
                    note=f"Approved {leave_type}" if leave_type else "Approved Leave",
                )
                emp_leave += 1
                if unpaid:
                    emp_unpaid_leave += 1
                else:
                    emp_paid_leave += 1
            else:
                days_dict[day_key] = schemas.MonthlyDayAttendanceItem(
                    status="A",
                    note="Absent",
                )
                emp_absent += 1

    effective_workdays = max(1, emp_scheduled_workdays - emp_leave) if emp_scheduled_workdays > 0 else 0
    att_pct = round(min(100.0, (emp_present / effective_workdays) * 100.0)) if effective_workdays > 0 else 0

    payable_days = round(emp_present + emp_paid_leave, 2)
    daily_rate, calculated_salary = _calculate_method_a_salary(
        monthly_salary=monthly_salary,
        month_working_days=month_working_days,
        payable_days=payable_days,
    )

    return {
        "join_dt": join_dt,
        "days_dict": days_dict,
        "emp_present": emp_present,
        "emp_absent": emp_absent,
        "emp_late": emp_late,
        "emp_leave": emp_leave,
        "emp_paid_leave": emp_paid_leave,
        "emp_unpaid_leave": emp_unpaid_leave,
        "emp_half_day": emp_half_day,
        "emp_overtime": emp_overtime,
        "emp_scheduled_workdays": emp_scheduled_workdays,
        "month_working_days": month_working_days,
        "monthly_salary": monthly_salary,
        "payable_days": payable_days,
        "daily_rate": daily_rate,
        "calculated_salary": calculated_salary,
        "att_pct": att_pct,
    }


@router.get("/monthly-sheet", response_model=schemas.MonthlySheetResponse)
def get_monthly_sheet(
    month: Optional[str] = Query(None, description="Month in YYYY-MM format"),
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    """
    Admin endpoint to fetch complete company-wide monthly attendance sheet.
    Computes real statuses (P, A, HD, L, LT, H, O, DOJ, --), shift settings,
    KPI summaries, and Method A working-day prorated salary.
    """
    settings = get_active_office_settings(db)
    now_local = _get_local_now(settings)
    today = now_local.date()

    if month:
        try:
            parts = month.strip().split("-")
            target_year = int(parts[0])
            target_month = int(parts[1])
        except Exception:
            target_year = today.year
            target_month = today.month
    else:
        target_year = today.year
        target_month = today.month

    _, days_in_month = calendar.monthrange(target_year, target_month)
    month_start_dt = datetime(target_year, target_month, 1, 0, 0, 0)
    month_end_dt = datetime(target_year, target_month, days_in_month, 23, 59, 59)

    today_day = today.day if (today.year == target_year and today.month == target_month) else None

    weekly_offs_raw = [d.strip().lower() for d in (settings.weekly_off_days or "Sunday").split(",") if d.strip()]

    holidays = db.query(models.Holiday).filter(
        models.Holiday.date >= month_start_dt,
        models.Holiday.date <= month_end_dt
    ).all()
    holiday_map: Dict[date, str] = {}
    holiday_days: List[int] = []
    for h in holidays:
        if h.date:
            h_d = h.date.date() if hasattr(h.date, "date") else h.date
            holiday_map[h_d] = getattr(h, "name", None) or getattr(h, "title", None) or "Holiday"
            holiday_days.append(h_d.day)

    approved_leaves = db.query(models.LeaveRequest).filter(
        func.upper(models.LeaveRequest.status) == "APPROVED",
        models.LeaveRequest.from_date <= month_end_dt,
        models.LeaveRequest.to_date >= month_start_dt
    ).all()
    leaves_by_emp: Dict[str, Dict[date, str]] = {}
    for lr in approved_leaves:
        if lr.from_date and lr.to_date:
            curr_l = lr.from_date.date() if hasattr(lr.from_date, "date") else lr.from_date
            end_l = lr.to_date.date() if hasattr(lr.to_date, "date") else lr.to_date
            while curr_l <= end_l:
                if curr_l.year == target_year and curr_l.month == target_month:
                    leaves_by_emp.setdefault(lr.employee_id, {})[curr_l] = lr.leave_type or "Leave"
                curr_l += timedelta(days=1)

    all_logs = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.attendance_date >= month_start_dt,
        models.AttendanceLog.attendance_date <= month_end_dt
    ).all()
    logs_by_emp: Dict[str, Dict[date, models.AttendanceLog]] = {}
    for l in all_logs:
        l_date = l.attendance_date.date() if hasattr(l.attendance_date, "date") else l.attendance_date
        logs_by_emp.setdefault(l.employee_id, {})[l_date] = l

    employees = db.query(models.User).filter(models.User.role != "ADMIN").order_by(models.User.name.asc()).all()

    emp_responses = []
    total_company_present = 0.0
    total_company_absent = 0
    total_company_leave = 0
    total_company_late = 0
    total_company_half_day = 0
    total_company_overtime = 0

    half_day_min_mins = int(settings.half_day_minimum_hours * 60)

    for emp in employees:
        emp_id = emp.employee_id or f"EMP-{emp.id}"
        computed = _compute_employee_month_data(
            emp=emp,
            target_year=target_year,
            target_month=target_month,
            today=today,
            weekly_offs_raw=weekly_offs_raw,
            holiday_map=holiday_map,
            leaves_map=leaves_by_emp.get(emp_id, {}),
            logs_map=logs_by_emp.get(emp_id, {}),
            half_day_min_mins=half_day_min_mins,
        )

        total_company_present += computed["emp_present"]
        total_company_absent += computed["emp_absent"]
        total_company_leave += computed["emp_leave"]
        total_company_late += computed["emp_late"]
        total_company_half_day += computed["emp_half_day"]
        total_company_overtime += computed["emp_overtime"]

        join_dt = computed["join_dt"]
        emp_responses.append(schemas.MonthlySheetEmployee(
            employee_id=emp_id,
            user_id=emp.id,
            name=emp.name,
            department=emp.department or "General",
            joining_date=str(join_dt) if join_dt else None,
            days=computed["days_dict"],
            total_present=computed["emp_present"],
            total_absent=computed["emp_absent"],
            total_late=computed["emp_late"],
            total_leave=computed["emp_leave"],
            total_half_day=computed["emp_half_day"],
            total_overtime=computed["emp_overtime"],
            total_working_days=computed["emp_scheduled_workdays"],
            attendance_percentage=computed["att_pct"],
            monthly_salary=computed["monthly_salary"],
            month_working_days=computed["month_working_days"],
            payable_days=computed["payable_days"],
            daily_rate=computed["daily_rate"],
            calculated_salary=computed["calculated_salary"],
        ))

    summary = schemas.MonthlySheetSummary(
        total_present=total_company_present,
        total_absent=total_company_absent,
        total_leave=total_company_leave,
        total_late=total_company_late,
        total_half_day=total_company_half_day,
        total_overtime=total_company_overtime
    )

    return schemas.MonthlySheetResponse(
        success=True,
        month=f"{target_year}-{target_month:02d}",
        days_in_month=days_in_month,
        today_day=today_day,
        shift_start=settings.work_day_start or "09:00",
        shift_end=settings.work_day_end or "18:00",
        grace_minutes=settings.late_grace_minutes or 15,
        weekly_offs=[w.capitalize() for w in weekly_offs_raw],
        holiday_days=holiday_days,
        summary=summary,
        employees=emp_responses
    )


@router.get("/salary-summary", response_model=schemas.EmployeeSalarySummaryResponse)
def get_employee_salary_summary(
    months: int = Query(6, ge=1, le=12),
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    """
    Computes live Method A working-day prorated salary for the logged-in employee
    (current month + recent months since joining date).
    """
    settings = get_active_office_settings(db)
    now_local = _get_local_now(settings)
    today = now_local.date()
    emp_id = current_user.employee_id or f"EMP-{current_user.id}"
    join_dt = _resolve_joining_date(current_user)
    weekly_offs_raw = [d.strip().lower() for d in (settings.weekly_off_days or "Sunday").split(",") if d.strip()]
    half_day_min_mins = int(settings.half_day_minimum_hours * 60)

    items: List[schemas.EmployeeSalaryMonthItem] = []
    cur_y, cur_m = today.year, today.month

    for offset in range(months):
        m = cur_m - offset
        y = cur_y
        while m <= 0:
            m += 12
            y -= 1

        if join_dt and (y, m) < (join_dt.year, join_dt.month):
            break

        _, dim = calendar.monthrange(y, m)
        m_start = datetime(y, m, 1, 0, 0, 0)
        m_end = datetime(y, m, dim, 23, 59, 59)

        holidays = db.query(models.Holiday).filter(
            models.Holiday.date >= m_start,
            models.Holiday.date <= m_end,
        ).all()
        holiday_map = {
            (h.date.date() if hasattr(h.date, "date") else h.date): (getattr(h, "name", None) or "Holiday")
            for h in holidays if h.date
        }

        approved_leaves = db.query(models.LeaveRequest).filter(
            models.LeaveRequest.employee_id == emp_id,
            func.upper(models.LeaveRequest.status) == "APPROVED",
            models.LeaveRequest.from_date <= m_end,
            models.LeaveRequest.to_date >= m_start,
        ).all()
        leaves_map: Dict[date, str] = {}
        for lr in approved_leaves:
            if lr.from_date and lr.to_date:
                cl = lr.from_date.date() if hasattr(lr.from_date, "date") else lr.from_date
                el = lr.to_date.date() if hasattr(lr.to_date, "date") else lr.to_date
                while cl <= el:
                    if cl.year == y and cl.month == m:
                        leaves_map[cl] = lr.leave_type or "Leave"
                    cl += timedelta(days=1)

        logs = db.query(models.AttendanceLog).filter(
            models.AttendanceLog.employee_id == emp_id,
            models.AttendanceLog.attendance_date >= m_start,
            models.AttendanceLog.attendance_date <= m_end,
        ).all()
        logs_map = {
            (l.attendance_date.date() if hasattr(l.attendance_date, "date") else l.attendance_date): l
            for l in logs
        }

        computed = _compute_employee_month_data(
            emp=current_user,
            target_year=y,
            target_month=m,
            today=today,
            weekly_offs_raw=weekly_offs_raw,
            holiday_map=holiday_map,
            leaves_map=leaves_map,
            logs_map=logs_map,
            half_day_min_mins=half_day_min_mins,
        )

        items.append(
            schemas.EmployeeSalaryMonthItem(
                month=f"{y}-{m:02d}",
                label=date(y, m, 1).strftime("%B %Y"),
                joining_date=str(join_dt) if join_dt else None,
                monthly_salary=computed["monthly_salary"],
                month_working_days=computed["month_working_days"],
                eligible_working_days=computed["emp_scheduled_workdays"],
                present_days=computed["emp_present"],
                paid_leave_days=computed["emp_paid_leave"],
                unpaid_leave_days=computed["emp_unpaid_leave"],
                absent_days=computed["emp_absent"],
                half_days=computed["emp_half_day"],
                payable_days=computed["payable_days"],
                daily_rate=computed["daily_rate"],
                calculated_salary=computed["calculated_salary"],
                status="In Progress" if offset == 0 else "Finalized",
            )
        )

    current_item = items[0] if items else schemas.EmployeeSalaryMonthItem(
        month=f"{today.year}-{today.month:02d}",
        label=today.strftime("%B %Y"),
        joining_date=str(join_dt) if join_dt else None,
        monthly_salary=float(getattr(current_user, "salary", 0.0) or 0.0),
    )

    return schemas.EmployeeSalarySummaryResponse(
        success=True,
        employee_id=emp_id,
        employee_name=current_user.name,
        joining_date=str(join_dt) if join_dt else None,
        monthly_salary=float(getattr(current_user, "salary", 0.0) or 0.0),
        current_month=current_item,
        history=items,
    )


@router.put("/direct-edit")
def direct_admin_attendance_edit(
    payload: dict,
    db: Session = Depends(get_db),
    current_admin: models.User = Depends(require_admin)
):
    """
    Direct Admin Edit on an employee's attendance record (e.g. manually entering missing clock-out time).
    Recalculates working hours, overtime, and sets status to Present/Half-day with source='MANUAL_ADMIN'.
    """
    emp_id = payload.get("employee_id")
    date_str = payload.get("attendance_date")
    if not emp_id or not date_str:
        raise HTTPException(status_code=400, detail="employee_id and attendance_date are required.")

    target_dt = _parse_flex_datetime(date_str)
    if not target_dt:
        raise HTTPException(status_code=400, detail="Invalid date format.")
    target_date = target_dt.date()

    punch_in_raw = payload.get("punch_in")
    punch_out_raw = payload.get("punch_out")
    status_raw = payload.get("status")

    p_in = _parse_flex_datetime(punch_in_raw, base_date=target_date) if punch_in_raw else None
    p_out = _parse_flex_datetime(punch_out_raw, base_date=target_date) if punch_out_raw else None

    att_log = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.employee_id == emp_id,
        func.date(models.AttendanceLog.attendance_date) == target_date
    ).first()

    settings = get_active_office_settings(db)
    emp_user = db.query(models.User).filter(models.User.employee_id == emp_id).first()
    target_hours = float(emp_user.target_hours if emp_user and emp_user.target_hours else 8.0)
    target_mins = int(target_hours * 60)

    effective_in = p_in or (att_log.punch_in if att_log else None)
    effective_out = p_out or (att_log.punch_out if att_log else None)

    worked_mins = 0
    if effective_in and effective_out:
        in_dt = effective_in.replace(tzinfo=None) if effective_in.tzinfo else effective_in
        out_dt = effective_out.replace(tzinfo=None) if effective_out.tzinfo else effective_out
        worked_mins = max(0, int((out_dt - in_dt).total_seconds() // 60))

    ot_mins = max(0, worked_mins - target_mins)
    half_day_mins = int(settings.half_day_minimum_hours * 60)

    if status_raw:
        new_status = status_raw.upper().strip()
    else:
        new_status = "PRESENT" if worked_mins >= target_mins else ("HALF_DAY" if worked_mins >= half_day_mins else "UNDER_HOURS")

    if not att_log:
        att_log = models.AttendanceLog(
            employee_id=emp_id,
            attendance_date=target_dt,
            punch_in=effective_in.replace(tzinfo=None) if effective_in and effective_in.tzinfo else effective_in,
            punch_out=effective_out.replace(tzinfo=None) if effective_out and effective_out.tzinfo else effective_out,
            working_minutes=worked_mins,
            working_hours=_format_duration(timedelta(minutes=worked_mins)),
            status=new_status,
            overtime_minutes=ot_mins,
            target_hours=target_hours,
            source="MANUAL_ADMIN"
        )
        db.add(att_log)
    else:
        if p_in:
            att_log.punch_in = p_in.replace(tzinfo=None) if p_in.tzinfo else p_in
        if p_out:
            att_log.punch_out = p_out.replace(tzinfo=None) if p_out.tzinfo else p_out
        att_log.working_minutes = worked_mins
        att_log.working_hours = _format_duration(timedelta(minutes=worked_mins))
        att_log.status = new_status
        att_log.overtime_minutes = ot_mins
        att_log.target_hours = target_hours
        att_log.source = "MANUAL_ADMIN"

    db.commit()
    db.refresh(att_log)
    return {
        "success": True,
        "message": "Attendance updated successfully by Admin.",
        "log_id": att_log.id,
        "status": att_log.status,
        "working_hours": att_log.working_hours,
        "overtime_minutes": att_log.overtime_minutes,
    }
