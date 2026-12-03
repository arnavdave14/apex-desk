# pyrefly: ignore [missing-import]
from sqlalchemy import Column, Integer, String, Boolean, DateTime, Date, Float, UniqueConstraint, ForeignKey, Text, Index
# pyrefly: ignore [missing-import]
from sqlalchemy.orm import validates
# pyrefly: ignore [missing-import]
from sqlalchemy.sql import func
from database import Base

class User(Base):
    __tablename__ = "users"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    employee_id = Column(String, unique=True, index=True, nullable=True)
    name = Column(String, nullable=False)
    email = Column(String, unique=True, index=True, nullable=False)
    password_hash = Column(String, nullable=False)
    role = Column(String, nullable=False, default="EMPLOYEE")  # ADMIN or EMPLOYEE
    department = Column(String, nullable=True, default="Engineering")
    designation = Column(String, nullable=True, default="Staff")
    phone = Column(String, nullable=True)
    salary = Column(Float, default=0.0)
    status = Column(String, default="Active")  # Active, On Leave, Inactive
    password_status = Column(String, default="SET")  # SET, NOT SET, RESET_REQUIRED
    password_updated_at = Column(DateTime(timezone=True), nullable=True)
    password_changed_by = Column(String, nullable=True, default="System")  # Employee, Admin, System
    last_login_at = Column(DateTime(timezone=True), nullable=True)
    is_active = Column(Boolean, default=True)
    avatar_id = Column(String, nullable=True)  # e.g. avatar_01 .. avatar_12
    profile_image_url = Column(String, nullable=True)
    max_concurrent_sessions = Column(Integer, default=2)
    notification_alerts = Column(Boolean, default=True)
    email_notifications = Column(Boolean, default=True)
    attendance_alerts = Column(Boolean, default=True)
    leave_alerts = Column(Boolean, default=True)
    dob = Column(String, nullable=True)
    about = Column(Text, nullable=True)
    joining_date = Column(String, nullable=True)
    education = Column(String, nullable=True)
    experience = Column(String, nullable=True)
    skills = Column(Text, nullable=True)
    require_otp_login = Column(Boolean, default=True)
    social_linkedin = Column(String, nullable=True)
    social_github = Column(String, nullable=True)
    social_instagram = Column(String, nullable=True)
    shift_type = Column(String, default="FULL_TIME")  # FULL_TIME, PART_TIME, CUSTOM
    target_hours = Column(Float, default=8.0)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

class OTP(Base):
    __tablename__ = "otps"
    
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    user_id = Column(Integer, index=True, nullable=False)
    email = Column(String, index=True, nullable=False)
    otp_hash = Column(String, nullable=False)
    otp_type = Column(String, nullable=False, default="LOGIN")  # ADMIN_LOGIN, EMPLOYEE_LOGIN, FORGOT_PASSWORD
    expires_at = Column(DateTime(timezone=True), nullable=False)
    attempts = Column(Integer, default=0)
    verified = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

# Backward compatibility alias
PasswordResetOTP = OTP

class AttendanceLog(Base):
    __tablename__ = "attendance_logs"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    employee_id = Column(String, index=True, nullable=False)
    attendance_date = Column(DateTime, nullable=False)
    punch_in = Column(DateTime, nullable=True)
    punch_out = Column(DateTime, nullable=True)
    working_hours = Column(String, nullable=True)
    working_minutes = Column(Integer, default=0, nullable=True)
    break_minutes = Column(Integer, default=0, nullable=True)
    late_minutes = Column(Integer, default=0, nullable=True)
    overtime_minutes = Column(Integer, default=0, nullable=True)
    scheduled_start = Column(String, nullable=True)
    scheduled_end = Column(String, nullable=True)
    grace_minutes = Column(Integer, nullable=True)
    was_weekoff = Column(Boolean, default=False, nullable=True)
    was_holiday = Column(Boolean, default=False, nullable=True)
    status = Column(String, default="WORKING")
    source = Column(String, default="APP")
    work_mode = Column(String, default="OFFICE")  # OFFICE, WFH
    work_summary = Column(String, nullable=True)
    wfh_status = Column(String, default="APPROVED")  # PENDING, APPROVED, REJECTED
    target_hours = Column(Float, default=8.0)
    is_auto_clocked_out = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

    __table_args__ = (
        UniqueConstraint('employee_id', 'attendance_date', name='uq_employee_date'),
    )

class AttendancePunchLog(Base):
    __tablename__ = "attendance_punch_logs"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    attendance_id = Column(Integer, index=True, nullable=True)
    employee_id = Column(String, index=True, nullable=False)
    punch_type = Column(String, nullable=False)  # CLOCK_IN, CLOCK_OUT
    punch_time = Column(DateTime(timezone=True), nullable=False)
    source = Column(String, default="APP")
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class OfficeSetting(Base):
    __tablename__ = "office_settings"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    work_day_start = Column(String, nullable=False, default="09:00")
    work_day_end = Column(String, nullable=False, default="18:00")
    late_grace_minutes = Column(Integer, nullable=False, default=15)
    half_day_minimum_hours = Column(Float, nullable=False, default=4.0)
    weekly_off_days = Column(String, nullable=False, default="Sunday")
    department_weekly_offs = Column(Text, nullable=True, default="{}")
    overtime_enabled = Column(Boolean, nullable=False, default=True)
    weekoff_overtime_enabled = Column(Boolean, nullable=False, default=True)
    timezone = Column(String, nullable=False, default="Asia/Kolkata")
    
    # Company Branding & System Info
    company_name = Column(String, nullable=True, default="ApexDesk Technologies")
    company_short_name = Column(String, nullable=True, default="ApexDesk")
    app_short_name = Column(String, nullable=True, default="ApexDesk")
    company_tagline = Column(String, nullable=True, default="Smart Office Solution")
    login_tagline = Column(String, nullable=True, default="Smart Enterprise Desktop Operating System.")
    company_logo_url = Column(Text, nullable=True)
    login_image_url = Column(Text, nullable=True)
    contact_email = Column(String, nullable=True)
    support_phone = Column(String, nullable=True)
    office_address = Column(String, nullable=True)
    gstin_tax_id = Column(String, nullable=True)
    default_currency = Column(String, nullable=True, default="INR ₹")
    default_paid_leaves = Column(Float, nullable=False, default=2.0)
    carry_forward_leaves = Column(Boolean, nullable=False, default=True)
    sandwich_leave_enabled = Column(Boolean, nullable=False, default=True)
    auto_approve_leave_requests = Column(Boolean, nullable=False, default=False)
    date_format = Column(String, nullable=False, default="DD-MM-YYYY")
    primary_accent_color = Column(String, nullable=False, default="0xFF4F46E5")
    app_theme_mode = Column(String, nullable=False, default="light")
    enable_animations = Column(Boolean, nullable=False, default=True)
    compact_layout = Column(Boolean, nullable=False, default=False)
    
    # Office Network & Wi-Fi Geofence
    office_wifi_ssid = Column(String, nullable=True)
    office_wifi_bssid = Column(String, nullable=True)
    office_ip_range = Column(String, nullable=True)
    allow_wfh = Column(Boolean, nullable=False, default=True)
    require_wfh_approval = Column(Boolean, nullable=False, default=False)
    enforce_attendance_lock = Column(Boolean, nullable=False, default=False)

    updated_by = Column(String, nullable=True)
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

class Department(Base):
    __tablename__ = "departments"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    name = Column(String, unique=True, index=True, nullable=False)
    description = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class AttendanceBreak(Base):
    __tablename__ = "attendance_breaks"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    attendance_log_id = Column(Integer, index=True, nullable=False)
    start_time = Column(DateTime(timezone=True), nullable=False)
    end_time = Column(DateTime(timezone=True), nullable=True)
    duration_minutes = Column(Integer, nullable=True)
    break_type = Column(String, default="GENERAL")  # LUNCH, TEA, GENERAL

class AttendanceCorrection(Base):
    __tablename__ = "attendance_corrections"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    employee_id = Column(String, index=True, nullable=False)
    attendance_date = Column(DateTime(timezone=True), nullable=False)
    requested_punch_in = Column(DateTime(timezone=True), nullable=True)
    requested_punch_out = Column(DateTime(timezone=True), nullable=True)
    reason = Column(String, nullable=False)
    status = Column(String, default="PENDING") # PENDING, APPROVED, REJECTED
    reviewed_by = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class Project(Base):
    __tablename__ = "projects"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    name = Column(String, index=True, nullable=False)
    client_name = Column(String, nullable=True)
    company_name = Column(String, nullable=True)
    lead_id = Column(Integer, index=True, nullable=True)
    manager_id = Column(String, nullable=True) # employee_id
    manager_name = Column(String, nullable=True)
    budget = Column(Float, default=0.0)
    deadline = Column(DateTime(timezone=True), nullable=True)
    status = Column(String, default="Pending") # Pending, Running, Done
    priority = Column(String, default="Medium") # Low, Medium, High, Urgent
    description = Column(String, nullable=True)
    progress = Column(Float, default=0.0)
    project_type = Column(String, default="PROJECT") # PROJECT, CHANNEL, DM
    linked_project_id = Column(Integer, nullable=True)
    archived_at = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

class ProjectMember(Base):
    __tablename__ = "project_members"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    project_id = Column(Integer, ForeignKey("projects.id", ondelete="CASCADE"), index=True, nullable=False)
    employee_id = Column(String, nullable=False)
    employee_name = Column(String, nullable=True)
    role = Column(String, default="Member")
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class ProjectActivityLog(Base):
    __tablename__ = "project_activity_logs"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    project_id = Column(Integer, ForeignKey("projects.id", ondelete="CASCADE"), index=True, nullable=False)
    action = Column(String, nullable=False)
    performed_by = Column(String, nullable=True)
    meta_data = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class Task(Base):
    __tablename__ = "tasks"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    title = Column(String, index=True, nullable=False)
    description = Column(String, nullable=True)
    status = Column(String, default="Pending") # Pending, Running, Done
    priority = Column(String, default="Medium") # Low, Medium, High, Urgent
    project_id = Column(Integer, ForeignKey("projects.id", ondelete="CASCADE"), nullable=True, index=True)
    assigned_to = Column(String, nullable=True) # employee_id
    assigned_employee_name = Column(String, nullable=True)
    due_date = Column(DateTime(timezone=True), nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())
    created_by = Column(String, nullable=True) # employee_id who created this task
    task_date = Column(Date, nullable=True, index=True) # Intended work date (YYYY-MM-DD)
    assigned_at = Column(DateTime(timezone=True), nullable=True) # Timestamp when assigned/reassigned
    started_at = Column(DateTime(timezone=True), nullable=True) # Timestamp when work started
    completed_at = Column(DateTime(timezone=True), nullable=True) # Timestamp of latest completion
    progress_percent = Column(Integer, default=0, nullable=False)
    is_deleted = Column(Boolean, default=False, nullable=False) # Soft-delete flag


class TaskDailyUpdate(Base):
    __tablename__ = "task_daily_updates"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    task_id = Column(Integer, ForeignKey("tasks.id", ondelete="CASCADE"), nullable=False, index=True)
    employee_id = Column(String, index=True, nullable=False)
    employee_name = Column(String, nullable=True)
    update_date = Column(Date, nullable=False, index=True)
    summary = Column(Text, nullable=False)
    blockers = Column(Text, nullable=True)
    hours_spent = Column(Float, default=0.0, nullable=False)
    progress_percent = Column(Integer, default=0, nullable=False)
    status_after = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())


class Inquiry(Base):
    __tablename__ = "inquiries"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    customer_name = Column(String, nullable=False)
    company_name = Column(String, nullable=True)
    email = Column(String, nullable=True)
    phone = Column(String, nullable=True)
    project_id = Column(Integer, index=True, nullable=True)
    subject = Column(String, nullable=False)
    message = Column(String, nullable=True)
    status = Column(String, default="New")  # New, Contacted, Requirement, Follow-up, Confirmed, Converted, Lost
    priority = Column(String, default="Medium")  # Low, Medium, High, Urgent
    handler_type = Column(String, default="ADMIN")  # ADMIN or EMPLOYEE
    requirements = Column(String, nullable=True)
    budget = Column(Float, nullable=True, default=0.0)
    expected_delivery = Column(DateTime(timezone=True), nullable=True)
    next_followup = Column(DateTime(timezone=True), nullable=True)
    notes = Column(Text, nullable=True)
    assigned_employee_id = Column(String, nullable=True)  # FK to users.employee_id
    assigned_employee_name = Column(String, nullable=True)
    assigned_by = Column(String, nullable=True)
    assignment_note = Column(Text, nullable=True)
    avatar_id = Column(String, nullable=True)  # e.g. avatar_01 .. avatar_12
    source = Column(String, nullable=True)  # Website, WhatsApp, Instagram, Facebook, Referral, Phone Call, Walk-in, Other
    temperature = Column(String, default="Warm")  # Hot, Warm, Cold
    requirement_type = Column(String, nullable=True)  # New Project, Existing Project, Maintenance / Support, Upgrade / Modification, Consultation, Other
    expected_decision_date = Column(DateTime(timezone=True), nullable=True)
    preferred_contact_method = Column(String, nullable=True)  # WhatsApp, Phone, Email
    lost_reason = Column(String, nullable=True)
    is_visible_to_employee = Column(Boolean, default=True)
    created_by = Column(String, nullable=True)
    archived_at = Column(DateTime(timezone=True), nullable=True)
    conversion_status = Column(String, nullable=True)  # PENDING, APPROVED, REJECTED
    conversion_notes = Column(Text, nullable=True)
    conversion_requested_by = Column(String, nullable=True)
    conversion_requested_at = Column(DateTime(timezone=True), nullable=True)
    conversion_rejection_reason = Column(Text, nullable=True)
    quoted_budget = Column(Float, nullable=True, default=0.0)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

class LeadAssignmentHistory(Base):
    __tablename__ = "lead_assignment_history"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    lead_id = Column(Integer, ForeignKey("inquiries.id", ondelete="CASCADE"), index=True, nullable=False)
    previous_employee_id = Column(String, nullable=True)
    previous_employee_name = Column(String, nullable=True)
    new_employee_id = Column(String, nullable=True)
    new_employee_name = Column(String, nullable=True)
    assigned_by = Column(String, nullable=True)
    assignment_note = Column(Text, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class LeadActivityLog(Base):
    __tablename__ = "lead_activity_logs"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    lead_id = Column(Integer, ForeignKey("inquiries.id", ondelete="CASCADE"), index=True, nullable=False)
    action = Column(String, nullable=False) # e.g. CREATED, STATUS_CHANGED, ASSIGNED, REASSIGNED, VISIBILITY_CHANGED, CONVERTED
    performed_by = Column(String, nullable=True)
    details = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class LeadFollowup(Base):
    __tablename__ = "lead_followups"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    inquiry_id = Column(Integer, index=True, nullable=False)
    note = Column(String, nullable=False)
    followup_date = Column(DateTime(timezone=True), nullable=True)  # scheduled date
    followup_type = Column(String, default="Call")  # Call, WhatsApp, Email, Meeting, Other
    is_completed = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class LeadContact(Base):
    __tablename__ = "lead_contacts"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    lead_id = Column(Integer, ForeignKey("inquiries.id", ondelete="CASCADE"), index=True, nullable=False)
    contact_name = Column(String, nullable=True)
    phone_number = Column(String, nullable=False)
    contact_type = Column(String, default="Phone")
    is_primary = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class LeadPayment(Base):
    __tablename__ = "lead_payments"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    inquiry_id = Column(Integer, index=True, nullable=False)
    amount = Column(Float, nullable=False)
    method = Column(String, nullable=True)  # UPI, NEFT, RTGS, Cash, etc.
    reference = Column(String, nullable=True)
    payment_status = Column(String, default="Received")  # Received, Pending, Refunded
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class LeadWhatsAppMessage(Base):
    __tablename__ = "lead_whatsapp_messages"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    inquiry_id = Column(Integer, index=True, nullable=False, unique=True)  # one active message per lead
    message_template = Column(String, nullable=False)
    attachment_url = Column(String, nullable=True)
    attachment_name = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

class Document(Base):
    __tablename__ = "documents"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    title = Column(String, nullable=False)
    file_path = Column(String, nullable=False)
    file_type = Column(String, nullable=True)
    uploaded_by = Column(String, nullable=True)
    lead_id = Column(Integer, index=True, nullable=True)
    project_id = Column(Integer, index=True, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class ActivityLog(Base):
    __tablename__ = "activity_logs"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    action = Column(String, nullable=False)
    employee_id = Column(String, nullable=True)
    details = Column(String, nullable=True)
    ip_address = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class AppSetting(Base):
    __tablename__ = "app_settings"
    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    key = Column(String, unique=True, index=True, nullable=False)
    value = Column(String, nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

class LeaveRequest(Base):
    __tablename__ = "leave_requests"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    employee_id = Column(String, index=True, nullable=False)
    employee_name = Column(String, nullable=True)
    leave_type = Column(String, nullable=False)
    from_date = Column(DateTime(timezone=True), nullable=False)
    to_date = Column(DateTime(timezone=True), nullable=False)
    total_days = Column(Float, default=1.0)
    reason = Column(String, nullable=False)
    status = Column(String, default="Pending")  # Pending, Approved, Rejected
    applied_on = Column(DateTime(timezone=True), server_default=func.now())
    reviewed_by = Column(String, nullable=True)
    reviewed_at = Column(DateTime(timezone=True), nullable=True)
    rejection_reason = Column(String, nullable=True)


class LeaveAdjustment(Base):
    __tablename__ = "leave_adjustments"

    id = Column(String, primary_key=True, index=True)
    employee_id = Column(String, index=True, nullable=False)
    year = Column(Integer, nullable=False, index=True)
    month = Column(Integer, nullable=False, index=True)
    days = Column(Float, nullable=False)  # positive = added, negative = removed
    reason = Column(String, nullable=False)
    adjusted_by = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class Notification(Base):
    __tablename__ = "notifications"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    user_id = Column(Integer, nullable=True)
    employee_id = Column(String, index=True, nullable=True)
    title = Column(String, nullable=False)
    message = Column(String, nullable=False)
    type = Column(String, default="LEAD")  # LEAD, PROJECT, LEAVE, ATTENDANCE, SYSTEM
    entity_type = Column(String, nullable=True)  # lead, project, leave, attendance, system
    entity_id = Column(String, nullable=True)  # ID of related entity
    is_read = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class AdminSession(Base):
    __tablename__ = "admin_sessions"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    user_id = Column(Integer, index=True, nullable=False)
    session_id = Column(String, unique=True, index=True, nullable=False)
    device_id = Column(String, nullable=True)
    device_name = Column(String, nullable=True)
    ip_address = Column(String, nullable=True)
    user_agent = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    last_seen_at = Column(DateTime(timezone=True), server_default=func.now())
    expires_at = Column(DateTime(timezone=True), nullable=True)
    revoked_at = Column(DateTime(timezone=True), nullable=True)
    is_active = Column(Boolean, default=True, index=True)

class SecurityAuditLog(Base):
    __tablename__ = "security_audit_logs"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    admin_user_id = Column(Integer, index=True, nullable=False)
    target_employee_id = Column(String, index=True, nullable=True)
    action = Column(String, nullable=False)  # EMPLOYEE_IMPERSONATION_STARTED, EMPLOYEE_IMPERSONATION_ENDED, ADMIN_FORCED_RESET, ADMIN_SECURITY_VERIFIED
    details = Column(String, nullable=True)
    ip_address = Column(String, nullable=True)
    device_id = Column(String, nullable=True)
    user_agent = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class PasswordAuditLog(Base):
    __tablename__ = "password_audit_logs"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    user_id = Column(Integer, index=True, nullable=False)
    role = Column(String, nullable=False)  # ADMIN or EMPLOYEE
    action = Column(String, nullable=False)  # PASSWORD_CREATED, PASSWORD_CHANGED, PASSWORD_RESET, ADMIN_FORCED_RESET
    changed_by = Column(String, nullable=False)  # Employee, Admin, System
    method = Column(String, nullable=False)  # EMPLOYEE_SELF_SERVICE, ADMIN_FORCED_RESET, INITIAL_SETUP
    status = Column(String, default="SUCCESS")
    ip_address = Column(String, nullable=True)
    device_id = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class ImpersonationSession(Base):
    __tablename__ = "impersonation_sessions"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    original_admin_id = Column(Integer, index=True, nullable=False)
    target_user_id = Column(Integer, index=True, nullable=False)
    target_employee_id = Column(String, index=True, nullable=False)
    session_id = Column(String, unique=True, index=True, nullable=False)
    is_active = Column(Boolean, default=True, index=True)
    started_at = Column(DateTime(timezone=True), server_default=func.now())
    ended_at = Column(DateTime(timezone=True), nullable=True)
    expires_at = Column(DateTime(timezone=True), nullable=True)

class Holiday(Base):
    __tablename__ = "holidays"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    name = Column(String, nullable=False)
    date = Column(DateTime, nullable=False, index=True)
    holiday_type = Column(String, default="Public Holiday")
    description = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class Announcement(Base):
    __tablename__ = "announcements"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    title = Column(String, nullable=False)
    description = Column(String, nullable=True)
    priority = Column(String, default="NORMAL")
    published_date = Column(DateTime, nullable=False, server_default=func.now())
    expires_at = Column(DateTime, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())

class UserSocialProfile(Base):
    __tablename__ = "user_social_profiles"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    user_id = Column(Integer, ForeignKey("users.id"), index=True, nullable=False)
    platform = Column(String, nullable=False)
    profile_url = Column(String, nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

class ProjectMessage(Base):
    __tablename__ = "project_messages"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    project_id = Column(Integer, ForeignKey("projects.id", ondelete="CASCADE"), index=True, nullable=False)
    sender_id = Column(Integer, ForeignKey("users.id", ondelete="SET NULL"), index=True, nullable=True)
    sender_name = Column(String, nullable=False)
    sender_employee_id = Column(String, nullable=True)
    sender_role = Column(String, nullable=False, default="EMPLOYEE")  # ADMIN, EMPLOYEE, SYSTEM
    message = Column(Text, nullable=False)
    message_type = Column(String, nullable=False, default="TEXT")  # TEXT, IMAGE, FILE, SYSTEM_UPDATE
    attachment_url = Column(String, nullable=True)
    attachment_name = Column(String, nullable=True)
    attachment_size = Column(String, nullable=True)
    reply_to_id = Column(Integer, ForeignKey("project_messages.id", ondelete="SET NULL"), nullable=True)
    reply_to_text = Column(String, nullable=True)
    reply_to_sender = Column(String, nullable=True)
    is_edited = Column(Boolean, default=False, nullable=False)
    is_deleted = Column(Boolean, default=False, nullable=False)
    is_pinned = Column(Boolean, default=False, nullable=False)
    pinned_at = Column(DateTime(timezone=True), nullable=True)
    pinned_by_id = Column(Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True)
    pinned_by_name = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

    __table_args__ = (
        Index('ix_project_messages_proj_created', 'project_id', 'created_at'),
        Index('ix_project_messages_proj_id', 'project_id', 'id'),
        Index('ix_project_messages_proj_pinned', 'project_id', 'is_pinned'),
    )

class ProjectChatRead(Base):
    __tablename__ = "project_chat_reads"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    project_id = Column(Integer, ForeignKey("projects.id", ondelete="CASCADE"), index=True, nullable=False)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    last_read_message_id = Column(Integer, ForeignKey("project_messages.id", ondelete="CASCADE"), nullable=True)
    last_read_at = Column(DateTime(timezone=True), server_default=func.now(), onupdate=func.now(), nullable=False)

    __table_args__ = (
        UniqueConstraint('project_id', 'user_id', name='uq_project_user_read'),
    )

class ProjectMessageReaction(Base):
    __tablename__ = "project_message_reactions"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    message_id = Column(Integer, ForeignKey("project_messages.id", ondelete="CASCADE"), index=True, nullable=False)
    project_id = Column(Integer, ForeignKey("projects.id", ondelete="CASCADE"), index=True, nullable=False)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), index=True, nullable=False)
    user_name = Column(String, nullable=False)
    employee_id = Column(String, nullable=True)
    reaction = Column(String(16), nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)

    __table_args__ = (
        UniqueConstraint('message_id', 'user_id', 'reaction', name='uq_message_user_reaction'),
        Index('ix_proj_msg_reaction_msg', 'message_id'),
        Index('ix_proj_msg_reaction_proj', 'project_id'),
    )

# =============================================================
# Document Management System (AI-Powered DMS)
# =============================================================
# Dialect-aware JSON type:
# - PostgreSQL → JSONB (binary JSON, faster querying)
# - SQLite → JSON (standard text-based JSON)
from sqlalchemy import JSON
try:
    from sqlalchemy.dialects.postgresql import JSONB
    PortableJSON = JSON().with_variant(JSONB, "postgresql")
except ImportError:
    PortableJSON = JSON


class DocumentType(Base):
    __tablename__ = "document_types"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    name = Column(String, nullable=False)
    code = Column(String, unique=True, index=True, nullable=False)
    description = Column(Text, nullable=True)
    icon = Column(String, nullable=True, default="fileText")
    is_active = Column(Boolean, default=True, nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

class DocumentExtractionField(Base):
    __tablename__ = "document_extraction_fields"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    document_type_id = Column(Integer, ForeignKey("document_types.id", ondelete="CASCADE"), index=True, nullable=False)
    field_key = Column(String, nullable=False)
    field_label = Column(String, nullable=False)
    field_type = Column(String, nullable=False, default="text")  # text, number, date, currency, boolean, list
    description_hint = Column(Text, nullable=True)
    is_required = Column(Boolean, default=False, nullable=False)
    is_searchable = Column(Boolean, default=True, nullable=False)
    display_order = Column(Integer, default=0, nullable=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

    __table_args__ = (
        UniqueConstraint('document_type_id', 'field_key', name='uq_doc_type_field_key'),
    )

class ProjectDocument(Base):
    __tablename__ = "project_documents"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    doc_unique_id = Column(String, unique=True, index=True, nullable=False)
    project_id = Column(Integer, ForeignKey("projects.id", ondelete="CASCADE"), index=True, nullable=True)
    document_type_id = Column(Integer, ForeignKey("document_types.id", ondelete="SET NULL"), index=True, nullable=True)
    title = Column(String, nullable=False)
    original_filename = Column(String, nullable=False)
    file_path = Column(String, nullable=False)
    file_size_bytes = Column(Integer, nullable=False, default=0)
    mime_type = Column(String, nullable=False)
    thumbnail_path = Column(String, nullable=True)
    extracted_data = Column(PortableJSON, nullable=True, default=dict)
    raw_ocr_text = Column(Text, nullable=True)
    document_date = Column(Date, nullable=True)
    expiry_date = Column(Date, nullable=True)
    status = Column(String, nullable=False, default="Processing")  # Processing, Completed, Needs Review, Failed
    is_pending = Column(Boolean, nullable=False, default=False, server_default='0')
    error_message = Column(Text, nullable=True)
    uploaded_by_id = Column(Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True)
    uploaded_by_name = Column(String, nullable=False, default="Admin")
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

    __table_args__ = (
        Index('ix_project_documents_created_at', 'created_at'),
        Index('ix_project_documents_document_date', 'document_date'),
        Index('ix_project_documents_expiry_date', 'expiry_date'),
        Index('ix_project_documents_doc_type_id', 'document_type_id'),
        Index('ix_project_documents_status', 'status'),
        Index('ix_project_documents_is_pending', 'is_pending'),
    )

    @validates("document_date", "expiry_date")
    def validate_date_fields(self, key, value):
        from services.canonical_date_resolver import to_python_date
        return to_python_date(value)

class Party(Base):
    __tablename__ = "parties"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    name = Column(String, index=True, nullable=False)
    phone = Column(String, nullable=True)
    company_name = Column(String, nullable=True)
    email = Column(String, nullable=True)
    party_type = Column(String, default="CUSTOMER")  # "CUSTOMER" or "SUPPLIER"
    project_id = Column(Integer, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

class LedgerTransaction(Base):
    __tablename__ = "ledger_transactions"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    party_id = Column(Integer, ForeignKey("parties.id", ondelete="CASCADE"), index=True, nullable=False)
    type = Column(String, nullable=False)  # 'GAVE' or 'GOT'
    amount = Column(Float, nullable=False, default=0.0)
    description = Column(String, nullable=True)
    attachment_url = Column(String, nullable=True)
    transaction_date = Column(DateTime(timezone=True), nullable=False)
    project_id = Column(Integer, ForeignKey("projects.id", ondelete="SET NULL"), nullable=True, index=True)
    invoice_reference = Column(String, nullable=True, index=True)
    payment_mode = Column(String, nullable=True)  # 'Cash', 'Bank Transfer', 'UPI', 'Cheque', 'Card'
    reference_no = Column(String, nullable=True, index=True)  # UTR / Reference ID
    created_by_id = Column(Integer, nullable=True)
    created_by_name = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

class DocumentFollowup(Base):
    __tablename__ = "document_followups"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    document_id = Column(Integer, ForeignKey("project_documents.id", ondelete="CASCADE"), index=True, nullable=False)
    client_response = Column(Text, nullable=False)
    followup_date = Column(DateTime(timezone=True), nullable=False)
    created_by_id = Column(Integer, ForeignKey("users.id", ondelete="SET NULL"), nullable=True)
    created_by_name = Column(String, nullable=False, default="Admin")
    created_at = Column(DateTime(timezone=True), server_default=func.now(), nullable=False)
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())

    __table_args__ = (
        Index('ix_document_followups_doc_id', 'document_id'),
        Index('ix_document_followups_date', 'followup_date'),
    )


class UsedEmployeeId(Base):
    """Permanent registry of all issued Employee IDs so IDs are never reused even after deletion."""
    __tablename__ = "used_employee_ids"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    employee_id = Column(String, nullable=False)
    normalized_id = Column(String, unique=True, index=True, nullable=False)
    employee_name = Column(String, nullable=True)
    created_at = Column(DateTime(timezone=True), server_default=func.now())


class PersonalNote(Base):
    """Personal notes, code snippets, tasks and alarms/reminders for employees and admin."""
    __tablename__ = "personal_notes"

    id = Column(Integer, primary_key=True, index=True, autoincrement=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True)
    employee_id = Column(String, nullable=True, index=True)
    title = Column(String, nullable=False, default="Untitled Note")
    content = Column(Text, nullable=False, default="")
    category = Column(String, default="General")  # General, Code, Rock Task, Meeting, Personal, Alarm
    tags = Column(String, default="")
    color_hex = Column(String, default="#6366F1")
    is_pinned = Column(Boolean, default=False)
    is_code = Column(Boolean, default=False)
    code_language = Column(String, default="dart")
    has_reminder = Column(Boolean, default=False, index=True)
    reminder_time = Column(DateTime(timezone=True), nullable=True)
    reminder_title = Column(String, nullable=True)
    reminder_priority = Column(String, default="Normal")  # High, Normal, Low
    is_reminder_dismissed = Column(Boolean, default=False)
    created_at = Column(DateTime(timezone=True), server_default=func.now())
    updated_at = Column(DateTime(timezone=True), onupdate=func.now(), server_default=func.now())






