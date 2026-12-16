import re
# pyrefly: ignore [missing-import]
from pydantic import BaseModel, EmailStr, Field, model_validator, field_validator
from typing import Optional, List, Dict, Any
from datetime import datetime, date

class UserBase(BaseModel):
    name: str = Field(..., min_length=1, max_length=100)
    email: EmailStr

class AdminProfileUpdate(BaseModel):
    name: str = Field(..., min_length=2, max_length=80)
    phone: Optional[str] = None
    about: Optional[str] = None
    dob: Optional[str] = None
    skills: Optional[str] = None
    social_linkedin: Optional[str] = None
    social_github: Optional[str] = None
    social_instagram: Optional[str] = None

    @field_validator('name')
    @classmethod
    def validate_name(cls, v: str) -> str:
        trimmed = v.strip()
        if not trimmed or len(trimmed) < 2 or len(trimmed) > 80:
            raise ValueError('Full name must be between 2 and 80 characters.')
        if re.search(r'\d', trimmed):
            raise ValueError('Full name can contain letters, spaces, hyphens and apostrophes only.')
        if not re.match(r"^[a-zA-Z\s'-]+$", trimmed):
            raise ValueError('Full name can contain letters, spaces, hyphens and apostrophes only.')
        # Clean up excessive spaces
        cleaned = re.sub(r'\s+', ' ', trimmed)
        return cleaned

    @field_validator('phone')
    @classmethod
    def validate_phone(cls, v: Optional[str]) -> Optional[str]:
        if v is None or not v.strip():
            return None
        cleaned = v.strip()
        if re.search(r'[a-zA-Z]', cleaned):
            raise ValueError('Phone number cannot contain alphabetic characters.')
        digits_only = re.sub(r'\D', '', cleaned)
        if len(digits_only) < 7 or len(digits_only) > 15:
            raise ValueError('Please enter a valid mobile number (7 to 15 digits).')
        return cleaned

class SocialProfileBase(BaseModel):
    platform: str
    profile_url: str

    @field_validator('profile_url')
    @classmethod
    def validate_profile_url(cls, v: str) -> str:
        if not v or not v.strip():
            raise ValueError('Profile URL cannot be empty.')
        cleaned = v.strip()
        url_pattern = re.compile(
            r'^(https?:\/\/)?'
            r'((([a-zA-Z0-9-]+\.)+[a-zA-Z]{2,})|localhost|'
            r'(\d{1,3}\.\d{1,3}\.\d{1,3}\.\d{1,3}))'
            r'(:\d+)?(\/[-a-zA-Z0-9@:%_\+.~#?&//=]*)?$',
            re.IGNORECASE
        )
        if not url_pattern.match(cleaned):
            raise ValueError('Please enter a valid social profile URL (e.g., https://linkedin.com/in/username).')
        return cleaned

class SocialProfileCreate(SocialProfileBase):
    pass

class SocialProfileResponse(SocialProfileBase):
    id: int
    user_id: int
    created_at: Optional[datetime] = None

    model_config = {
        "from_attributes": True
    }

class PasswordChangeOTPInitiate(BaseModel):
    pass

class PasswordChangeOTPVerify(BaseModel):
    otp: str = Field(..., min_length=6, max_length=6)

class PasswordChangeReset(BaseModel):
    temp_token: str
    new_password: str = Field(..., min_length=8)
    confirm_password: str

    @model_validator(mode='after')
    def check_passwords_match(self) -> 'PasswordChangeReset':
        if self.password != self.confirm_password if hasattr(self, 'password') else False:
            pass
        if self.new_password != self.confirm_password:
            raise ValueError('Passwords do not match')
        return self

class UserCreate(UserBase):
    password: str
    role: Optional[str] = "EMPLOYEE"

class UserSignup(UserBase):
    password: str = Field(..., min_length=8)
    confirm_password: str
    
    @model_validator(mode='after')
    def check_passwords_match(self) -> 'UserSignup':
        if self.password != self.confirm_password:
            raise ValueError('Passwords do not match')
        return self

class UserResponse(UserBase):
    id: int
    employee_id: Optional[str] = None
    role: str
    department: Optional[str] = None
    designation: Optional[str] = None
    phone: Optional[str] = None
    salary: Optional[float] = 0.0
    status: Optional[str] = "Active"
    password_status: Optional[str] = "SET"
    password_updated_at: Optional[datetime] = None
    is_active: bool
    is_clocked_in: Optional[bool] = False
    attendance_percentage: Optional[float] = None
    present_days: Optional[float] = 0.0
    total_working_days: Optional[int] = 0
    avatar_id: Optional[str] = None
    profile_image_url: Optional[str] = None
    max_concurrent_sessions: Optional[int] = 2
    notification_alerts: Optional[bool] = True
    email_notifications: Optional[bool] = True
    attendance_alerts: Optional[bool] = True
    leave_alerts: Optional[bool] = True
    last_login_at: Optional[datetime] = None
    dob: Optional[str] = None
    about: Optional[str] = None
    joining_date: Optional[str] = None
    education: Optional[str] = None
    experience: Optional[str] = None
    skills: Optional[str] = None
    require_otp_login: Optional[bool] = True
    social_linkedin: Optional[str] = None
    social_github: Optional[str] = None
    social_instagram: Optional[str] = None
    shift_type: Optional[str] = "FULL_TIME"
    target_hours: Optional[float] = 8.0
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None

    model_config = {
        "from_attributes": True
    }

class UserLogin(BaseModel):
    email: EmailStr
    password: str
    device_id: Optional[str] = None
    device_name: Optional[str] = None

class LoginInitiateResponse(BaseModel):
    success: bool
    message: str
    requires_otp: bool = False
    requires_password_change: bool = False
    temp_token: Optional[str] = None
    email: Optional[str] = None
    access_token: Optional[str] = None
    token_type: Optional[str] = "bearer"
    session_id: Optional[str] = None
    user: Optional[UserResponse] = None

class TokenResponse(BaseModel):
    success: bool = True
    message: str
    access_token: str
    token_type: str = "bearer"
    session_id: Optional[str] = None
    user: UserResponse

class VerifyOTPRequest(BaseModel):
    email: EmailStr
    otp: str = Field(..., min_length=6, max_length=6, pattern="^[0-9]+$")
    otp_type: Optional[str] = "LOGIN"
    device_id: Optional[str] = None
    device_name: Optional[str] = None

class SessionStatusResponse(BaseModel):
    active: bool
    reason: Optional[str] = None
    session_id: Optional[str] = None

class ForgotPasswordRequest(BaseModel):
    email: EmailStr

class ResetPasswordRequest(BaseModel):
    reset_token: str
    new_password: str = Field(..., min_length=8)
    confirm_password: str

    @model_validator(mode='after')
    def check_passwords_match(self) -> 'ResetPasswordRequest':
        if self.new_password != self.confirm_password:
            raise ValueError('Passwords do not match')
        return self

class SetNewPasswordRequest(BaseModel):
    temp_token: Optional[str] = None
    email: Optional[EmailStr] = None
    current_password: Optional[str] = None
    new_password: str = Field(..., min_length=8)
    confirm_password: str

    @model_validator(mode='after')
    def check_passwords_match(self) -> 'SetNewPasswordRequest':
        if self.new_password != self.confirm_password:
            raise ValueError('Passwords do not match')
        return self

def _validate_emp_name(v: Optional[str]) -> Optional[str]:
    if v is None:
        return v
    clean = v.strip()
    if not re.match(r"^[a-zA-Z\s.'-]{2,50}$", clean):
        raise ValueError("Full name must contain 2-50 alphabetic characters only.")
    return clean


def _validate_emp_phone(v: Optional[str]) -> Optional[str]:
    if v is None:
        return None
    clean = v.strip()
    if not clean:
        return ""
    if not re.match(r"^\d{10}$", clean):
        raise ValueError("Phone number must be exactly 10 digits only (without +91).")
    return clean


def _validate_emp_code(v: Optional[str]) -> Optional[str]:
    if v is None:
        return v
    clean = v.strip()
    if not re.match(r"^[A-Za-z0-9_-]{2,20}$", clean):
        raise ValueError("Employee ID must be 2-20 characters (letters, numbers, - or _).")
    return clean


class EmployeeCreateRequest(BaseModel):
    name: str = Field(..., min_length=2, max_length=50)
    email: EmailStr
    employee_id: str = Field(..., min_length=2, max_length=20)
    department: str = "Engineering"
    designation: str = "Staff"
    password: str = Field(..., min_length=6)
    phone: Optional[str] = None
    salary: Optional[float] = 0.0
    joining_date: Optional[str] = None
    status: Optional[str] = "Active"
    target_hours: Optional[float] = 8.0

    @field_validator("name")
    @classmethod
    def check_name(cls, v: str) -> str:
        return _validate_emp_name(v) or ""

    @field_validator("employee_id")
    @classmethod
    def check_employee_id(cls, v: str) -> str:
        return _validate_emp_code(v) or ""

    @field_validator("phone")
    @classmethod
    def check_phone(cls, v: Optional[str]) -> Optional[str]:
        return _validate_emp_phone(v)

    @field_validator("salary")
    @classmethod
    def check_salary(cls, v: Optional[float]) -> Optional[float]:
        if v is not None and v < 0:
            raise ValueError("Monthly salary cannot be negative.")
        return v


class EmployeeUpdateRequest(BaseModel):
    name: Optional[str] = None
    email: Optional[EmailStr] = None
    employee_id: Optional[str] = None
    department: Optional[str] = None
    designation: Optional[str] = None
    phone: Optional[str] = None
    salary: Optional[float] = None
    joining_date: Optional[str] = None
    status: Optional[str] = None
    is_active: Optional[bool] = None
    avatar_id: Optional[str] = None
    target_hours: Optional[float] = None
    password: Optional[str] = None

    @field_validator("password")
    @classmethod
    def check_password(cls, v: Optional[str]) -> Optional[str]:
        if v is not None and v.strip():
            if len(v.strip()) < 6:
                raise ValueError("Password must be at least 6 characters.")
            if " " in v:
                raise ValueError("Password cannot contain whitespace.")
            return v.strip()
        return None

    @field_validator("name")
    @classmethod
    def check_name(cls, v: Optional[str]) -> Optional[str]:
        return _validate_emp_name(v)

    @field_validator("employee_id")
    @classmethod
    def check_employee_id(cls, v: Optional[str]) -> Optional[str]:
        return _validate_emp_code(v)

    @field_validator("phone")
    @classmethod
    def check_phone(cls, v: Optional[str]) -> Optional[str]:
        return _validate_emp_phone(v)

    @field_validator("salary")
    @classmethod
    def check_salary(cls, v: Optional[float]) -> Optional[float]:
        if v is not None and v < 0:
            raise ValueError("Monthly salary cannot be negative.")
        return v

class AdminResetEmployeePasswordRequest(BaseModel):
    new_password: str = Field(..., min_length=6)

class OfficeSettingResponse(BaseModel):
    success: bool = True
    id: int
    work_day_start: str = "09:00"
    work_day_end: str = "18:00"
    late_grace_minutes: int = 15
    half_day_minimum_hours: float = 4.0
    weekly_off_days: str = "Sunday"
    department_weekly_offs: Optional[str] = "{}"
    overtime_enabled: bool = True
    weekoff_overtime_enabled: bool = True
    timezone: str = "Asia/Kolkata"
    
    company_name: Optional[str] = "ApexDesk Technologies"
    company_short_name: Optional[str] = "ApexDesk"
    app_short_name: Optional[str] = "ApexDesk"
    company_tagline: Optional[str] = "Smart Office Solution"
    login_tagline: Optional[str] = "Smart Enterprise Desktop Operating System."
    company_logo_url: Optional[str] = None
    login_image_url: Optional[str] = None
    contact_email: Optional[str] = None
    support_phone: Optional[str] = None
    office_address: Optional[str] = None
    gstin_tax_id: Optional[str] = None
    default_currency: Optional[str] = "INR ₹"
    default_paid_leaves: float = 2.0
    carry_forward_leaves: bool = True
    sandwich_leave_enabled: bool = True
    auto_approve_leave_requests: bool = False
    date_format: str = "DD-MM-YYYY"
    primary_accent_color: str = "0xFF4F46E5"
    app_theme_mode: str = "light"
    enable_animations: bool = True
    compact_layout: bool = False

    # Office Network & Wi-Fi Geofence
    office_wifi_ssid: Optional[str] = None
    office_wifi_bssid: Optional[str] = None
    office_ip_range: Optional[str] = None
    allow_wfh: bool = True
    require_wfh_approval: bool = False
    enforce_attendance_lock: bool = False

    updated_by: Optional[str] = None
    updated_at: Optional[datetime] = None

    model_config = {
        "from_attributes": True
    }

class OfficeSettingUpdateRequest(BaseModel):
    work_day_start: Optional[str] = None
    work_day_end: Optional[str] = None
    late_grace_minutes: Optional[int] = None
    half_day_minimum_hours: Optional[float] = None
    weekly_off_days: Optional[str] = None
    department_weekly_offs: Optional[str] = None
    overtime_enabled: Optional[bool] = None
    weekoff_overtime_enabled: Optional[bool] = None
    timezone: Optional[str] = None

    company_name: Optional[str] = None
    company_short_name: Optional[str] = None
    app_short_name: Optional[str] = None
    company_tagline: Optional[str] = None
    login_tagline: Optional[str] = None
    company_logo_url: Optional[str] = None
    login_image_url: Optional[str] = None
    contact_email: Optional[str] = None
    support_phone: Optional[str] = None
    office_address: Optional[str] = None
    gstin_tax_id: Optional[str] = None
    default_currency: Optional[str] = None
    default_paid_leaves: Optional[float] = None
    carry_forward_leaves: Optional[bool] = None
    sandwich_leave_enabled: Optional[bool] = None
    auto_approve_leave_requests: Optional[bool] = None
    date_format: Optional[str] = None
    primary_accent_color: Optional[str] = None
    app_theme_mode: Optional[str] = None
    enable_animations: Optional[bool] = None
    compact_layout: Optional[bool] = None

    # Office Network & Wi-Fi Geofence
    office_wifi_ssid: Optional[str] = None
    office_wifi_bssid: Optional[str] = None
    office_ip_range: Optional[str] = None
    allow_wfh: Optional[bool] = None
    require_wfh_approval: Optional[bool] = None
    enforce_attendance_lock: Optional[bool] = None


class LeaveAdjustmentCreate(BaseModel):
    employee_id: str
    year: int
    month: int
    days: float
    reason: str


class AttendanceRecord(BaseModel):
    id: int
    employee_id: str
    attendance_date: datetime
    punch_in: Optional[datetime] = None
    punch_out: Optional[datetime] = None
    working_hours: Optional[str] = None
    working_minutes: Optional[int] = 0
    break_minutes: Optional[int] = 0
    late_minutes: Optional[int] = 0
    overtime_minutes: Optional[int] = 0
    scheduled_start: Optional[str] = None
    scheduled_end: Optional[str] = None
    grace_minutes: Optional[int] = None
    was_weekoff: Optional[bool] = False
    was_holiday: Optional[bool] = False
    status: Optional[str] = None
    source: str
    work_mode: Optional[str] = "OFFICE"
    work_summary: Optional[str] = None
    wfh_status: Optional[str] = "APPROVED"
    target_hours: Optional[float] = 8.0
    is_auto_clocked_out: Optional[bool] = False
    
    model_config = {
        "from_attributes": True
    }

class EmployeeAttendanceResponse(BaseModel):
    success: bool = True
    employee_id: str
    employee_name: str
    records: list[AttendanceRecord]

class AttendancePunchInRequest(BaseModel):
    work_mode: Optional[str] = "OFFICE"

class AttendancePunchOutRequest(BaseModel):
    work_summary: Optional[str] = None

class AttendancePunchResponse(BaseModel):
    success: bool = True
    employee_id: str
    attendance_date: str
    punch_in: Optional[str] = None
    punch_out: Optional[str] = None
    working_hours: Optional[str] = None
    working_minutes: Optional[int] = 0
    late_minutes: Optional[int] = 0
    overtime_minutes: Optional[int] = 0
    status: str
    work_mode: Optional[str] = "OFFICE"
    work_summary: Optional[str] = None
    wfh_status: Optional[str] = "APPROVED"
    target_hours: Optional[float] = 8.0
    remaining_minutes: Optional[int] = 0
    message: Optional[str] = None

# Central Attendance Dashboard Schemas
class TodayAttendanceState(BaseModel):
    is_clocked_in: bool = False
    is_clocked_out: bool = False
    is_on_break: bool = False
    status: str = "NOT_STARTED"
    today_date: str
    punch_in: Optional[str] = None
    punch_out: Optional[str] = None
    working_duration_str: str = "00h 00m 00s"
    working_duration_seconds: int = 0
    working_minutes: int = 0
    late_minutes: int = 0
    overtime_minutes: int = 0
    scheduled_start: str = "09:00"
    scheduled_end: str = "18:00"
    is_weekoff: bool = False
    is_holiday: bool = False
    holiday_name: Optional[str] = None
    target_hours: float = 8.0
    target_seconds: int = 28800
    remaining_seconds: int = 0
    work_mode: str = "OFFICE"
    work_summary: Optional[str] = None
    wfh_status: str = "APPROVED"
    can_resume_day: bool = False
    current_break_id: Optional[int] = None
    current_break_type: Optional[str] = None
    break_duration_seconds: int = 0
    total_break_minutes: int = 0
    sessions_count: int = 0
    estimated_finish_time: Optional[str] = None
    is_auto_clocked_out: bool = False

class MonthlySummaryStats(BaseModel):
    selected_month: str
    days_in_month: int
    scheduled_working_days: int
    effective_working_days: int
    present_count: int = 0
    absent_count: int = 0
    late_count: int = 0
    leave_count: int = 0
    overtime_count: int = 0
    overtime_duration_mins: int = 0
    overtime_duration_str: str = "0h 00m"
    attendance_percentage: float = 0.0
    avg_working_hours_mins: int = 0
    avg_working_hours_str: str = "0h 00m"

class CalendarDayData(BaseModel):
    day: int
    date: str
    day_name: str
    full_day_name: str
    status: str  # Present, Late, Absent, Leave, Week Off, Worked on Week Off, Holiday, Future, Today
    check_in: str = "--:--"
    check_out: str = "--:--"
    working_hours_str: str = "--h --m"
    working_minutes: int = 0
    late_minutes: int = 0
    overtime_minutes: int = 0
    holiday_name: Optional[str] = None
    is_today: bool = False
    is_future: bool = False
    is_weekoff: bool = False
    is_holiday: bool = False

class WeeklyDayData(BaseModel):
    day_name: str
    date: str
    day_num: int
    working_hours: float = 0.0
    working_minutes: int = 0
    overtime_minutes: int = 0
    status: str = "absent"
    is_weekoff: bool = False

class WeeklyAnalyticsData(BaseModel):
    week_label: str
    days: list[WeeklyDayData]
    total_working_hours: str = "0h 00m"
    total_overtime_hours: str = "0h 00m"
    late_arrivals: int = 0
    attendance_percentage: float = 0.0

class DailyGraphPoint(BaseModel):
    day: int
    date: str
    day_name: str
    working_hours: float = 0.0
    overtime_hours: float = 0.0
    target_hours: float = 8.0
    status: str = "absent"

class AttendanceDashboardResponse(BaseModel):
    success: bool = True
    employee_id: str
    employee_name: str
    selected_month: str
    office_settings: OfficeSettingResponse
    today_state: TodayAttendanceState
    monthly_summary: MonthlySummaryStats
    calendar_days: list[CalendarDayData]
    weekly_analytics: WeeklyAnalyticsData
    daily_graph: list[DailyGraphPoint]


class MonthlySummary(BaseModel):
    attendance_percentage: int
    late_arrivals: int
    average_working_minutes: int
    average_working_hours: str
    overtime_minutes: int
    overtime_hours: str
    present_days: int
    absent_days: int
    leave_days: int
    weekoff_days: int

class WeeklySummaryItem(BaseModel):
    week: int
    label: str
    start_date: str
    end_date: str
    attendance_percentage: int
    late_arrivals: int
    average_working_minutes: int
    average_working_hours: str
    overtime_minutes: int
    overtime_hours: str
    present_days: int
    absent_days: int

class DailyGraphItem(BaseModel):
    date: str
    day: str
    status: str
    working_minutes: int
    working_hours: str
    overtime_minutes: int
    late_minutes: int
    check_in: str
    check_out: str

class EmployeeAttendanceAnalyticsResponse(BaseModel):
    success: bool = True
    employee_id: str
    employee_name: str
    month: str
    monthly_summary: MonthlySummary
    weekly_summary: list[WeeklySummaryItem]
    daily_graph: list[DailyGraphItem]
class MonthlyDayAttendanceItem(BaseModel):
    status: str  # 'P', 'A', 'HD', 'L', 'LT', 'H', 'O', '--'
    clock_in: Optional[str] = None
    clock_out: Optional[str] = None
    working_hours: Optional[str] = None
    working_minutes: Optional[int] = 0
    late_minutes: Optional[int] = 0
    overtime_minutes: Optional[int] = 0
    is_wfh: Optional[bool] = False
    is_regularized: Optional[bool] = False
    note: Optional[str] = None

class MonthlySheetEmployee(BaseModel):
    employee_id: str
    user_id: int
    name: str
    department: str
    joining_date: Optional[str] = None
    days: Dict[str, MonthlyDayAttendanceItem] = {}
    total_present: float = 0.0
    total_absent: int = 0
    total_late: int = 0
    total_leave: int = 0
    total_half_day: int = 0
    total_overtime: int = 0
    total_working_days: int = 0
    attendance_percentage: int = 0
    monthly_salary: float = 0.0
    month_working_days: int = 0
    payable_days: float = 0.0
    daily_rate: float = 0.0
    calculated_salary: float = 0.0

class EmployeeSalaryMonthItem(BaseModel):
    month: str
    label: str
    joining_date: Optional[str] = None
    monthly_salary: float = 0.0
    month_working_days: int = 0
    eligible_working_days: int = 0
    present_days: float = 0.0
    paid_leave_days: int = 0
    unpaid_leave_days: int = 0
    absent_days: int = 0
    half_days: int = 0
    payable_days: float = 0.0
    daily_rate: float = 0.0
    calculated_salary: float = 0.0
    status: str = "Projected"

class EmployeeSalarySummaryResponse(BaseModel):
    success: bool = True
    employee_id: str
    employee_name: str
    joining_date: Optional[str] = None
    monthly_salary: float = 0.0
    current_month: EmployeeSalaryMonthItem
    history: List[EmployeeSalaryMonthItem] = []

class MonthlySheetSummary(BaseModel):
    total_present: float = 0.0
    total_absent: int = 0
    total_leave: int = 0
    total_late: int = 0
    total_half_day: int = 0
    total_overtime: int = 0

class MonthlySheetResponse(BaseModel):
    success: bool = True
    month: str
    days_in_month: int
    today_day: Optional[int] = None
    shift_start: str = "09:00"
    shift_end: str = "18:00"
    grace_minutes: int = 15
    weekly_offs: List[str] = []
    holiday_days: List[int] = []
    summary: MonthlySheetSummary
    employees: List[MonthlySheetEmployee]

# ---------------------------------------------------------
# NEW SCHEMAS FOR SQLITE MIGRATION & REPORTS
# ---------------------------------------------------------

class DepartmentBase(BaseModel):
    name: str
    description: Optional[str] = None

class DepartmentCreate(DepartmentBase):
    pass

class DepartmentResponse(DepartmentBase):
    id: int
    created_at: datetime
    model_config = {"from_attributes": True}

class AttendanceBreakStartRequest(BaseModel):
    break_type: Optional[str] = "GENERAL"

class AttendanceBreakBase(BaseModel):
    attendance_log_id: int
    start_time: datetime
    end_time: Optional[datetime] = None
    duration_minutes: Optional[int] = None
    break_type: Optional[str] = "GENERAL"

class AttendanceBreakCreate(BaseModel):
    attendance_log_id: int
    start_time: datetime
    break_type: Optional[str] = "GENERAL"

class AttendanceBreakResponse(AttendanceBreakBase):
    id: int
    model_config = {"from_attributes": True}

class AttendanceCorrectionBase(BaseModel):
    employee_id: str
    attendance_date: datetime
    requested_punch_in: Optional[datetime] = None
    requested_punch_out: Optional[datetime] = None
    reason: str

class AttendanceCorrectionCreate(BaseModel):
    attendance_date: Any
    requested_punch_in: Optional[Any] = None
    requested_punch_out: Optional[Any] = None
    reason: str

class AttendanceCorrectionReviewRequest(BaseModel):
    action: str  # APPROVE or REJECT
    comment: Optional[str] = None

class AttendanceCorrectionResponse(AttendanceCorrectionBase):
    id: int
    status: str
    reviewed_by: Optional[str] = None
    created_at: datetime
    model_config = {"from_attributes": True}

class AttendanceCorrectionListResponse(BaseModel):
    success: bool = True
    corrections: list[AttendanceCorrectionResponse]

class WfhRequestResponse(BaseModel):
    id: int
    employee_id: str
    employee_name: Optional[str] = None
    department: Optional[str] = None
    attendance_date: str
    punch_in: Optional[str] = None
    punch_out: Optional[str] = None
    working_hours: Optional[str] = None
    working_minutes: Optional[int] = 0
    work_summary: Optional[str] = None
    wfh_status: str  # PENDING, APPROVED, REJECTED
    status: str
    created_at: Optional[datetime] = None

class WfhRequestListResponse(BaseModel):
    success: bool = True
    requests: list[WfhRequestResponse]

class WfhReviewRequest(BaseModel):
    action: str  # APPROVE or REJECT
    review_note: Optional[str] = None

class ProjectBase(BaseModel):
    name: str
    client_name: Optional[str] = None
    company_name: Optional[str] = None
    lead_id: Optional[int] = None
    manager_id: Optional[str] = None
    manager_name: Optional[str] = None
    budget: Optional[float] = 0.0
    deadline: Optional[datetime] = None
    status: Optional[str] = "Pending"
    priority: Optional[str] = "Medium"
    description: Optional[str] = None
    progress: Optional[float] = 0.0
    project_type: Optional[str] = "PROJECT"
    linked_project_id: Optional[int] = None
    archived_at: Optional[datetime] = None

class ProjectCreate(ProjectBase):
    team_members: Optional[List[str]] = None

class ProjectUpdateRequest(BaseModel):
    name: Optional[str] = None
    client_name: Optional[str] = None
    company_name: Optional[str] = None
    lead_id: Optional[int] = None
    manager_id: Optional[str] = None
    manager_name: Optional[str] = None
    budget: Optional[float] = None
    deadline: Optional[datetime] = None
    status: Optional[str] = None
    priority: Optional[str] = None
    description: Optional[str] = None
    project_type: Optional[str] = None
    linked_project_id: Optional[int] = None
    archived_at: Optional[datetime] = None

class ProjectMemberBase(BaseModel):
    employee_id: str
    employee_name: Optional[str] = None
    role: Optional[str] = "Member"

class ProjectMemberCreate(ProjectMemberBase):
    pass

class ProjectMemberResponse(ProjectMemberBase):
    id: int
    project_id: int
    created_at: datetime
    model_config = {"from_attributes": True}

class ProjectActivityLogResponse(BaseModel):
    id: int
    project_id: int
    action: str
    performed_by: Optional[str] = None
    meta_data: Optional[str] = None
    created_at: datetime
    model_config = {"from_attributes": True}

class TaskBase(BaseModel):
    title: str
    description: Optional[str] = None
    status: Optional[str] = "Pending"
    priority: Optional[str] = "Medium"
    project_id: Optional[int] = None
    assigned_to: Optional[str] = None
    assigned_employee_name: Optional[str] = None
    due_date: Optional[datetime] = None
    task_date: Optional[date] = None
    created_by: Optional[str] = None

class TaskCreate(TaskBase):
    pass

class TaskUpdateRequest(BaseModel):
    title: Optional[str] = None
    description: Optional[str] = None
    status: Optional[str] = None
    priority: Optional[str] = None
    assigned_to: Optional[str] = None
    assigned_employee_name: Optional[str] = None
    due_date: Optional[datetime] = None
    task_date: Optional[date] = None

class TaskResponse(TaskBase):
    id: int
    created_at: datetime
    updated_at: Optional[datetime] = None
    assigned_at: Optional[datetime] = None
    started_at: Optional[datetime] = None
    completed_at: Optional[datetime] = None
    progress_percent: int = 0
    days_taken: int = 0
    updates_count: int = 0
    is_deleted: bool = False
    model_config = {"from_attributes": True}


class TaskDailyUpdateCreate(BaseModel):
    summary: str
    blockers: Optional[str] = None
    hours_spent: float = 0.0
    progress_percent: int = 0
    status_after: Optional[str] = None
    update_date: Optional[date] = None


class TaskDailyUpdateResponse(BaseModel):
    id: int
    task_id: int
    task_title: Optional[str] = None
    employee_id: str
    employee_name: Optional[str] = None
    update_date: date
    summary: str
    blockers: Optional[str] = None
    hours_spent: float = 0.0
    progress_percent: int = 0
    status_after: Optional[str] = None
    created_at: Optional[datetime] = None
    model_config = {"from_attributes": True}

class ProjectResponse(ProjectBase):
    id: int
    created_at: datetime
    updated_at: Optional[datetime] = None
    member_count: Optional[int] = 0
    total_tasks: Optional[int] = 0
    completed_tasks: Optional[int] = 0
    members: List[ProjectMemberResponse] = []
    model_config = {"from_attributes": True}

class ProjectDetailResponse(ProjectResponse):
    tasks: List[TaskResponse] = []
    activity_logs: List[ProjectActivityLogResponse] = []


# Lead Contact Schemas
class LeadContactBase(BaseModel):
    contact_name: Optional[str] = None
    phone_number: str
    contact_type: Optional[str] = "Phone"
    is_primary: Optional[bool] = False

class LeadContactCreate(LeadContactBase):
    pass

class LeadContactResponse(LeadContactBase):
    id: int
    lead_id: int
    created_at: datetime
    model_config = {"from_attributes": True}


class InquiryBase(BaseModel):
    customer_name: str
    company_name: Optional[str] = None
    email: Optional[str] = None
    phone: Optional[str] = None
    project_id: Optional[int] = None
    subject: str
    message: Optional[str] = None
    status: Optional[str] = "New"
    priority: Optional[str] = "Medium"
    handler_type: Optional[str] = "ADMIN"
    requirements: Optional[str] = None
    budget: Optional[float] = 0.0
    expected_delivery: Optional[datetime] = None
    next_followup: Optional[datetime] = None
    notes: Optional[str] = None
    assigned_employee_id: Optional[str] = None
    assigned_employee_name: Optional[str] = None
    assigned_by: Optional[str] = None
    assignment_note: Optional[str] = None
    avatar_id: Optional[str] = None
    source: Optional[str] = None
    temperature: Optional[str] = "Warm"
    requirement_type: Optional[str] = None
    expected_decision_date: Optional[datetime] = None
    preferred_contact_method: Optional[str] = None
    lost_reason: Optional[str] = None
    is_visible_to_employee: Optional[bool] = True
    created_by: Optional[str] = None
    archived_at: Optional[datetime] = None
    conversion_status: Optional[str] = None
    conversion_notes: Optional[str] = None
    conversion_requested_by: Optional[str] = None
    conversion_requested_at: Optional[datetime] = None
    conversion_rejection_reason: Optional[str] = None
    quoted_budget: Optional[float] = 0.0

class InquiryConversionRequest(BaseModel):
    notes: Optional[str] = None
    quoted_budget: Optional[float] = 0.0

class InquiryConversionRejectRequest(BaseModel):
    reason: str

class InquiryCreate(InquiryBase):
    extra_phones: Optional[List[str]] = None

    @field_validator('customer_name')
    @classmethod
    def validate_customer_name(cls, v: str) -> str:
        trimmed = (v or '').strip()
        if not trimmed:
            raise ValueError('Client name is required.')
        if re.search(r'^\d+$', trimmed):
            raise ValueError('Client name cannot be numeric or a phone number.')
        if not re.match(r"^[A-Za-z][A-Za-z .'-]{1,49}$", trimmed):
            raise ValueError('Enter a valid client name (letters, spaces, dots, hyphens only).')
        return trimmed

    @field_validator('phone')
    @classmethod
    def validate_phone(cls, v: Optional[str]) -> Optional[str]:
        if not v or not v.strip():
            return None
        cleaned = re.sub(r'[\s\-\(\)\+]', '', v.strip())
        if cleaned.startswith('91') and len(cleaned) == 12:
            cleaned = cleaned[2:]
        if not re.match(r'^[6-9]\d{9}$', cleaned):
            raise ValueError('Enter a valid 10-digit Indian phone number starting with 6, 7, 8, or 9.')
        return cleaned

    @model_validator(mode='after')
    def validate_contact_and_lost(self):
        if not self.phone and not self.email:
            raise ValueError('Add at least one phone number or email address.')
        if (self.status or '').lower() == 'lost' and not (self.lost_reason or '').strip():
            raise ValueError('Lost reason is required when lead status is Lost.')
        return self

class InquiryUpdateRequest(BaseModel):
    customer_name: Optional[str] = None
    company_name: Optional[str] = None
    email: Optional[str] = None
    phone: Optional[str] = None
    project_id: Optional[int] = None
    subject: Optional[str] = None
    message: Optional[str] = None
    status: Optional[str] = None
    priority: Optional[str] = None
    handler_type: Optional[str] = None
    requirements: Optional[str] = None
    budget: Optional[float] = None
    expected_delivery: Optional[datetime] = None
    next_followup: Optional[datetime] = None
    notes: Optional[str] = None
    assigned_employee_id: Optional[str] = None
    assigned_employee_name: Optional[str] = None
    assigned_by: Optional[str] = None
    assignment_note: Optional[str] = None
    avatar_id: Optional[str] = None
    source: Optional[str] = None
    temperature: Optional[str] = None
    requirement_type: Optional[str] = None
    expected_decision_date: Optional[datetime] = None
    preferred_contact_method: Optional[str] = None
    lost_reason: Optional[str] = None
    is_visible_to_employee: Optional[bool] = None
    created_by: Optional[str] = None

class InquiryVisibilityUpdate(BaseModel):
    is_visible_to_employee: bool

class InquiryStatusUpdate(BaseModel):
    status: str  # New, Contacted, Requirement, Follow-up, Confirmed, Converted, Lost
    lost_reason: Optional[str] = None

class InquiryResponse(InquiryBase):
    id: int
    created_at: datetime
    updated_at: Optional[datetime] = None
    contacts: List[LeadContactResponse] = []
    model_config = {"from_attributes": True}

# Privacy-safe response schema for Employees (Excludes client phone, client email, budget, admin notes)
class EmployeeInquiryResponse(BaseModel):
    id: int
    customer_name: Optional[str] = "Client"  # Sanitized/Generic
    company_name: Optional[str] = None
    subject: str
    message: Optional[str] = None
    requirements: Optional[str] = None
    status: Optional[str] = "New"
    priority: Optional[str] = "Medium"
    handler_type: Optional[str] = "EMPLOYEE"
    requirement_type: Optional[str] = None
    expected_delivery: Optional[datetime] = None
    next_followup: Optional[datetime] = None
    assigned_employee_id: Optional[str] = None
    assigned_employee_name: Optional[str] = None
    assignment_note: Optional[str] = None
    avatar_id: Optional[str] = None
    project_id: Optional[int] = None
    conversion_status: Optional[str] = None
    conversion_notes: Optional[str] = None
    conversion_requested_by: Optional[str] = None
    conversion_requested_at: Optional[datetime] = None
    conversion_rejection_reason: Optional[str] = None
    quoted_budget: Optional[float] = 0.0
    created_at: datetime
    updated_at: Optional[datetime] = None
    model_config = {"from_attributes": True}

class LeadAssignmentHistoryResponse(BaseModel):
    id: int
    lead_id: int
    previous_employee_id: Optional[str] = None
    previous_employee_name: Optional[str] = None
    new_employee_id: Optional[str] = None
    new_employee_name: Optional[str] = None
    assigned_by: Optional[str] = None
    assignment_note: Optional[str] = None
    created_at: datetime
    model_config = {"from_attributes": True}

class LeadActivityLogResponse(BaseModel):
    id: int
    lead_id: int
    action: str
    performed_by: Optional[str] = None
    details: Optional[str] = None
    created_at: datetime
    model_config = {"from_attributes": True}

# Lead Follow-up Schemas
class LeadFollowupCreate(BaseModel):
    note: str
    followup_date: Optional[datetime] = None
    followup_type: Optional[str] = "Call"
    is_completed: Optional[bool] = False

class LeadFollowupResponse(BaseModel):
    id: int
    inquiry_id: int
    note: str
    followup_date: Optional[datetime] = None
    followup_type: Optional[str] = "Call"
    is_completed: Optional[bool] = False
    created_at: datetime
    model_config = {"from_attributes": True}

# Lead Payment Schemas
class LeadPaymentCreate(BaseModel):
    amount: float
    method: Optional[str] = None
    reference: Optional[str] = None
    payment_status: Optional[str] = "Received"

class LeadPaymentResponse(BaseModel):
    id: int
    inquiry_id: int
    amount: float
    method: Optional[str] = None
    reference: Optional[str] = None
    payment_status: str
    created_at: datetime
    model_config = {"from_attributes": True}

# Lead WhatsApp Message Schemas
class LeadWhatsAppMessageCreate(BaseModel):
    message_template: str
    attachment_url: Optional[str] = None
    attachment_name: Optional[str] = None

class LeadWhatsAppMessageResponse(BaseModel):
    id: int
    inquiry_id: int
    message_template: str
    attachment_url: Optional[str] = None
    attachment_name: Optional[str] = None
    created_at: datetime
    updated_at: Optional[datetime] = None
    model_config = {"from_attributes": True}

class DocumentBase(BaseModel):
    title: str
    file_path: str
    file_type: Optional[str] = None
    uploaded_by: Optional[str] = None
    lead_id: Optional[int] = None
    project_id: Optional[int] = None

class DocumentCreate(DocumentBase):
    pass

class DocumentResponse(DocumentBase):
    id: int
    created_at: datetime
    model_config = {"from_attributes": True}

class ActivityLogBase(BaseModel):
    action: str
    employee_id: Optional[str] = None
    details: Optional[str] = None
    ip_address: Optional[str] = None

class ActivityLogCreate(ActivityLogBase):
    pass

class ActivityLogResponse(ActivityLogBase):
    id: int
    created_at: datetime
    model_config = {"from_attributes": True}

class AppSettingBase(BaseModel):
    key: str
    value: str

class AppSettingCreate(AppSettingBase):
    pass

class AppSettingResponse(AppSettingBase):
    id: int
    created_at: datetime
    updated_at: datetime
    model_config = {"from_attributes": True}

class LeaveRequestCreate(BaseModel):
    employee_id: Optional[str] = None
    leave_type: str
    from_date: datetime
    to_date: datetime
    total_days: float
    reason: str

class LeaveRequestResponse(BaseModel):
    id: int
    employee_id: str
    employee_name: Optional[str] = None
    leave_type: str
    from_date: datetime
    to_date: datetime
    total_days: float
    reason: str
    status: str
    applied_on: Optional[datetime] = None
    reviewed_by: Optional[str] = None
    reviewed_at: Optional[datetime] = None
    rejection_reason: Optional[str] = None

    model_config = {"from_attributes": True}

class LeaveRejectRequest(BaseModel):
    rejection_reason: Optional[str] = None

class LeaveTypeItem(BaseModel):
    name: str
    code: str
    is_default: bool = False
    is_active: bool = True
    description: Optional[str] = None

class LeaveTypeCreate(BaseModel):
    name: str
    code: Optional[str] = None
    description: Optional[str] = None

class LeaveTypeUpdate(BaseModel):
    name: Optional[str] = None
    code: Optional[str] = None
    description: Optional[str] = None
    is_active: Optional[bool] = None

class NotificationResponse(BaseModel):
    id: int
    user_id: Optional[int] = None
    employee_id: Optional[str] = None
    title: str
    message: str
    type: str
    entity_type: Optional[str] = None
    entity_id: Optional[str] = None
    is_read: bool
    created_at: datetime

    model_config = {"from_attributes": True}

# ---------------------------------------------------------
# EMPLOYEE SECURITY & IMPERSONATION SCHEMAS
# ---------------------------------------------------------

class AdminStepUpRequest(BaseModel):
    action: str = "SECURITY_ACCESS" # SECURITY_ACCESS, IMPERSONATION, FORCE_RESET

class AdminStepUpVerifyRequest(BaseModel):
    otp: str = Field(..., min_length=6, max_length=6, pattern="^[0-9]+$")
    action: str = "SECURITY_ACCESS"

class AdminStepUpResponse(BaseModel):
    success: bool
    message: str
    step_up_token: Optional[str] = None

class ImpersonationTokenResponse(BaseModel):
    success: bool = True
    message: str
    access_token: str
    token_type: str = "bearer"
    is_impersonation: bool = True
    original_admin_id: int
    target_user: UserResponse
    session_id: str

class EmployeeSecurityDetailResponse(BaseModel):
    id: int
    employee_id: str
    name: str
    email: str
    department: Optional[str] = None
    designation: Optional[str] = None
    status: str
    password_status: str
    password_updated_at: Optional[datetime] = None
    password_changed_by: Optional[str] = None
    last_login_at: Optional[datetime] = None
    created_at: datetime
    dob: Optional[str] = None
    about: Optional[str] = None
    joining_date: Optional[str] = None
    profile_image_url: Optional[str] = None
    skills: Optional[str] = None
    social_linkedin: Optional[str] = None
    social_github: Optional[str] = None
    social_instagram: Optional[str] = None

    model_config = {"from_attributes": True}

class SecurityAuditLogResponse(BaseModel):
    id: int
    admin_user_id: int
    target_employee_id: Optional[str] = None
    action: str
    details: Optional[str] = None
    ip_address: Optional[str] = None
    device_id: Optional[str] = None
    created_at: datetime

    model_config = {"from_attributes": True}

class PasswordAuditLogResponse(BaseModel):
    id: int
    user_id: int
    role: str
    action: str
    changed_by: str
    method: str
    status: str
    created_at: datetime

    model_config = {"from_attributes": True}

# =============================================================
# Project Chat Schemas
# =============================================================
class ProjectMessageBase(BaseModel):
    message: str
    message_type: Optional[str] = "TEXT"  # TEXT, IMAGE, FILE, SYSTEM_UPDATE
    attachment_url: Optional[str] = None
    attachment_name: Optional[str] = None
    attachment_size: Optional[str] = None
    reply_to_id: Optional[int] = None
    reply_to_text: Optional[str] = None
    reply_to_sender: Optional[str] = None

class ProjectMessageCreate(ProjectMessageBase):
    pass

class ProjectMessageUpdate(BaseModel):
    message: str

class ProjectMessageResponse(BaseModel):
    id: int
    project_id: int
    sender_id: Optional[int] = None
    sender_name: str
    sender_employee_id: Optional[str] = None
    sender_role: str
    message: str
    message_type: str = "TEXT"
    attachment_url: Optional[str] = None
    attachment_name: Optional[str] = None
    attachment_size: Optional[str] = None
    reply_to_id: Optional[int] = None
    reply_to_text: Optional[str] = None
    reply_to_sender: Optional[str] = None
    is_edited: bool = False
    is_deleted: bool = False
    is_pinned: bool = False
    pinned_at: Optional[datetime] = None
    pinned_by_id: Optional[int] = None
    pinned_by_name: Optional[str] = None
    reactions: Dict[str, List[str]] = {}
    user_reactions: List[str] = []
    is_read: Optional[bool] = False
    created_at: datetime
    updated_at: Optional[datetime] = None

    model_config = {"from_attributes": True}


class ProjectMessageReactionRequest(BaseModel):
    reaction: str  # 👍, ❤️, 😂, 😮, 😢, 🎉


class ProjectMessagePinRequest(BaseModel):
    is_pinned: bool


class ProjectChatReadRequest(BaseModel):
    last_message_id: int

class ProjectUnreadCountResponse(BaseModel):
    project_id: int
    unread_count: int

class WorkspaceUnreadSummaryResponse(BaseModel):
    total_unread: int
    by_project: dict[int, int]
    by_sender: Optional[dict[str, int]] = {}
    latest: Optional[dict] = None

class ProjectFileUploadResponse(BaseModel):
    url: str
    filename: str
    size: str


# ---------------------------------------------------------
# ANNOUNCEMENTS & HOLIDAYS
# ---------------------------------------------------------
class AnnouncementBase(BaseModel):
    title: str
    description: Optional[str] = None
    priority: Optional[str] = "NORMAL"

class AnnouncementCreate(AnnouncementBase):
    published_date: Optional[datetime] = None

class AnnouncementResponse(AnnouncementBase):
    id: int
    published_date: datetime
    created_at: datetime
    model_config = {"from_attributes": True}

class HolidayBase(BaseModel):
    name: str
    date: datetime
    holiday_type: Optional[str] = "Public Holiday"
    description: Optional[str] = None

class HolidayCreate(HolidayBase):
    pass

class HolidayResponse(HolidayBase):
    id: int
    created_at: datetime
    model_config = {"from_attributes": True}

# ---------------- Ledger Schemas ----------------

class LedgerTransactionBase(BaseModel):
    type: str  # 'GAVE' or 'GOT'
    amount: float
    description: Optional[str] = None
    attachment_url: Optional[str] = None
    transaction_date: datetime
    project_id: Optional[int] = None
    invoice_reference: Optional[str] = None
    payment_mode: Optional[str] = None
    reference_no: Optional[str] = None

class LedgerTransactionCreate(LedgerTransactionBase):
    pass

class LedgerTransactionUpdate(BaseModel):
    type: Optional[str] = None
    amount: Optional[float] = None
    description: Optional[str] = None
    attachment_url: Optional[str] = None
    transaction_date: Optional[datetime] = None
    project_id: Optional[int] = None
    invoice_reference: Optional[str] = None
    payment_mode: Optional[str] = None
    reference_no: Optional[str] = None

class LedgerTransactionResponse(LedgerTransactionBase):
    id: int
    party_id: int
    created_by_id: Optional[int] = None
    created_by_name: Optional[str] = None
    project_name: Optional[str] = None
    party_name: Optional[str] = None
    created_at: datetime
    updated_at: datetime
    model_config = {"from_attributes": True}

class PartyBase(BaseModel):
    name: str
    phone: Optional[str] = None
    company_name: Optional[str] = None
    email: Optional[str] = None
    party_type: Optional[str] = "CUSTOMER"
    project_id: Optional[int] = None

class PartyCreate(PartyBase):
    pass

class PartyUpdate(BaseModel):
    name: Optional[str] = None
    phone: Optional[str] = None
    company_name: Optional[str] = None
    email: Optional[str] = None
    party_type: Optional[str] = None
    project_id: Optional[int] = None

class PartyResponse(PartyBase):
    id: int
    created_at: datetime
    updated_at: datetime
    total_billed: float = 0.0
    total_received: float = 0.0
    balance: float = 0.0  # Computed as (total GAVE - total GOT) for CUSTOMER
    project_name: Optional[str] = None
    model_config = {"from_attributes": True}

class FinanceSummaryResponse(BaseModel):
    total_receivable: float = 0.0
    received_this_month: float = 0.0
    outstanding: float = 0.0
    total_transactions: int = 0


# =========================================================
# PERSONAL NOTES & ALARMS SCHEMAS
# =========================================================
class NoteCreateRequest(BaseModel):
    title: str = "Untitled Note"
    content: str = ""
    category: Optional[str] = "General"
    tags: Optional[str] = ""
    color_hex: Optional[str] = "#6366F1"
    is_pinned: Optional[bool] = False
    is_code: Optional[bool] = False
    code_language: Optional[str] = "dart"
    has_reminder: Optional[bool] = False
    reminder_time: Optional[datetime] = None
    reminder_title: Optional[str] = None
    reminder_priority: Optional[str] = "Normal"

class NoteUpdateRequest(BaseModel):
    title: Optional[str] = None
    content: Optional[str] = None
    category: Optional[str] = None
    tags: Optional[str] = None
    color_hex: Optional[str] = None
    is_pinned: Optional[bool] = None
    is_code: Optional[bool] = None
    code_language: Optional[str] = None
    has_reminder: Optional[bool] = None
    reminder_time: Optional[datetime] = None
    reminder_title: Optional[str] = None
    reminder_priority: Optional[str] = None
    is_reminder_dismissed: Optional[bool] = None

class NoteResponse(BaseModel):
    id: int
    user_id: int
    employee_id: Optional[str] = None
    title: str
    content: str
    category: str
    tags: Optional[str] = ""
    color_hex: str
    is_pinned: bool
    is_code: bool
    code_language: str
    has_reminder: bool
    reminder_time: Optional[datetime] = None
    reminder_title: Optional[str] = None
    reminder_priority: str
    is_reminder_dismissed: bool
    created_at: datetime
    updated_at: datetime
    model_config = {"from_attributes": True}

