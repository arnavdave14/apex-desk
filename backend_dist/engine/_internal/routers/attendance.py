from fastapi import APIRouter, Depends, HTTPException, status, Query
from sqlalchemy.orm import Session
from sqlalchemy import cast, String, func
from typing import List, Dict, Any, Optional
from datetime import datetime, date, timedelta, timezone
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


@router.post("/punch-in", response_model=schemas.AttendancePunchResponse)
def punch_in(db: Session = Depends(get_db), current_user: models.User = Depends(require_employee)):
    """
    Employee punches in for the day.
    Enforces work_day_start, grace period, weekly-off behavior, and first clock-in preservation.
    Snapshots active policy settings on the record.
    """
    if not current_user.employee_id:
        raise HTTPException(status_code=400, detail="User does not have an assigned Employee ID.")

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

    # Check if record already exists for today
    existing = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.employee_id == current_user.employee_id,
        models.AttendanceLog.attendance_date == today_date
    ).first()

    if existing and existing.punch_in:
        raise HTTPException(status_code=400, detail="You have already clocked in today.")

    now_time_mins = now_local.hour * 60 + now_local.minute
    late_minutes = 0

    if is_holiday:
        status_val = "WORKED_ON_HOLIDAY"
    elif is_weekoff:
        # Clock in on Weekly-Off is allowed at any time
        status_val = "WORKED_ON_WEEKOFF"
    else:
        start_h, start_m = _parse_hh_mm(settings.work_day_start)
        start_time_mins = start_h * 60 + start_m

        # Rule: Do NOT allow clock-in before configured Work Day Start
        if now_time_mins < start_time_mins:
            raise HTTPException(
                status_code=400,
                detail=f"Clock-in is not allowed before office start time ({settings.work_day_start})."
            )

        # Late Arrival Rule using dynamic Late Grace Period
        grace_cutoff_mins = start_time_mins + settings.late_grace_minutes
        if now_time_mins > grace_cutoff_mins:
            late_minutes = now_time_mins - start_time_mins
            status_val = "LATE"
        else:
            late_minutes = 0
            status_val = "PRESENT"

    punch_in_naive = now_local.replace(tzinfo=None)

    if not existing:
        new_record = models.AttendanceLog(
            employee_id=current_user.employee_id,
            attendance_date=today_date,
            punch_in=punch_in_naive,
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
            source="APP"
        )
        db.add(new_record)
        db.commit()
        db.refresh(new_record)
        record = new_record
    else:
        existing.punch_in = punch_in_naive
        existing.status = status_val
        existing.late_minutes = late_minutes
        existing.scheduled_start = settings.work_day_start
        existing.scheduled_end = settings.work_day_end
        existing.grace_minutes = settings.late_grace_minutes
        existing.was_weekoff = is_weekoff
        existing.was_holiday = is_holiday
        db.commit()
        db.refresh(existing)
        record = existing

    # Preserve punch event in punch history table
    try:
        punch_log = models.AttendancePunchLog(
            attendance_id=record.id,
            employee_id=current_user.employee_id,
            punch_type="CLOCK_IN",
            punch_time=now_local,
            source="APP"
        )
        db.add(punch_log)
        db.commit()
    except Exception:
        pass

    return schemas.AttendancePunchResponse(
        success=True,
        employee_id=record.employee_id,
        attendance_date=str(record.attendance_date.date()) if hasattr(record.attendance_date, 'date') else str(record.attendance_date),
        punch_in=str(record.punch_in),
        punch_out=None,
        working_hours=None,
        working_minutes=0,
        late_minutes=record.late_minutes or 0,
        overtime_minutes=0,
        status=record.status,
        message="Clock-in recorded successfully."
    )


@router.post("/punch-out", response_model=schemas.AttendancePunchResponse)
def punch_out(db: Session = Depends(get_db), current_user: models.User = Depends(require_employee)):
    """
    Employee punches out for the day.
    Calculates final working hours, overtime, and sets the LAST Clock Out.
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

    punch_out_naive = now_local.replace(tzinfo=None)
    punch_in_naive = record.punch_in

    # Update punch_out (LAST clock out rule)
    record.punch_out = punch_out_naive

    # Calculate actual worked duration
    duration = punch_out_naive - punch_in_naive
    working_seconds = max(0, int(duration.total_seconds()))
    working_minutes = working_seconds // 60
    record.working_minutes = working_minutes
    record.working_hours = _format_duration(duration)

    # Overtime Calculation
    overtime_minutes = 0
    if settings.overtime_enabled:
        if (is_weekoff or record.was_weekoff) and settings.weekoff_overtime_enabled:
            # 100% of worked time on week-off day counts as overtime
            overtime_minutes = working_minutes
            record.status = "WORKED_ON_WEEKOFF"
        elif record.was_holiday:
            overtime_minutes = working_minutes
            record.status = "WORKED_ON_HOLIDAY"
        else:
            sched_end = record.scheduled_end or settings.work_day_end
            end_h, end_m = _parse_hh_mm(sched_end)
            work_end_dt = datetime(today_date.year, today_date.month, today_date.day, end_h, end_m, 0)
            if punch_out_naive > work_end_dt:
                ot_duration = (punch_out_naive - work_end_dt).total_seconds()
                ot_mins = max(0, int(ot_duration // 60))
                overtime_minutes = min(working_minutes, ot_mins)
    
    record.overtime_minutes = overtime_minutes

    # Determine status if not week-off / holiday
    if not (is_weekoff or record.was_weekoff or record.was_holiday):
        half_day_mins = int(settings.half_day_minimum_hours * 60)
        if working_minutes < half_day_mins:
            record.status = "HALF_DAY"
        elif record.late_minutes and record.late_minutes > 0:
            record.status = "LATE"
        else:
            record.status = "PRESENT"

    db.commit()
    db.refresh(record)

    # Preserve punch event in punch history table
    try:
        punch_log = models.AttendancePunchLog(
            attendance_id=record.id,
            employee_id=current_user.employee_id,
            punch_type="CLOCK_OUT",
            punch_time=now_local,
            source="APP"
        )
        db.add(punch_log)
        db.commit()
    except Exception:
        pass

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
        message="Clock-out recorded successfully."
    )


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
        models.LeaveRequest.status == "APPROVED"
    ).all()

    leave_dates = set()
    for lr in approved_leaves:
        if lr.start_date and lr.end_date:
            curr_l = lr.start_date.date() if hasattr(lr.start_date, 'date') else lr.start_date
            end_l = lr.end_date.date() if hasattr(lr.end_date, 'date') else lr.end_date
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

    is_clocked_in = False
    is_clocked_out = False
    working_sec = 0
    today_status = "NOT_STARTED"
    today_punch_in_str = None
    today_punch_out_str = None

    if today_log:
        today_status = today_log.status or "NOT_STARTED"
        if today_log.punch_in:
            today_punch_in_str = today_log.punch_in.strftime("%I:%M %p")
            if today_log.punch_out:
                is_clocked_out = True
                today_punch_out_str = today_log.punch_out.strftime("%I:%M %p")
                working_sec = max(0, int((today_log.punch_out - today_log.punch_in).total_seconds()))
            else:
                is_clocked_in = True
                # Live timer calculated from server punch_in timestamp
                now_naive = now_local.replace(tzinfo=None)
                working_sec = max(0, int((now_naive - today_log.punch_in).total_seconds()))

    today_state = schemas.TodayAttendanceState(
        is_clocked_in=is_clocked_in,
        is_clocked_out=is_clocked_out,
        is_on_break=False,
        status=today_status,
        today_date=today_date.strftime("%Y-%m-%d"),
        punch_in=today_punch_in_str,
        punch_out=today_punch_out_str,
        working_duration_str=_format_duration_hms(timedelta(seconds=working_sec)),
        working_duration_seconds=working_sec,
        working_minutes=working_sec // 60,
        late_minutes=today_log.late_minutes if today_log else 0,
        overtime_minutes=today_log.overtime_minutes if today_log else 0,
        scheduled_start=settings.work_day_start,
        scheduled_end=settings.work_day_end,
        is_weekoff=today_is_weekoff,
        is_holiday=today_holiday is not None,
        holiday_name=today_holiday.name if today_holiday else None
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
    scheduled_working_days = max(0, days_in_month - week_off_count - holiday_count)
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
