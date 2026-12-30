from fastapi import param_functions
import email_service
import os
import uuid
# Prevent OpenBLAS, OpenCV, and OpenMP thread pools from allocating excessive memory
os.environ["OPENBLAS_NUM_THREADS"] = "1"
os.environ["OMP_NUM_THREADS"] = "1"
os.environ["MKL_NUM_THREADS"] = "1"
os.environ["NUMEXPR_NUM_THREADS"] = "1"

# pyrefly: ignore [missing-import]
from fastapi import FastAPI, Depends, HTTPException, status, WebSocket, WebSocketDisconnect, Request, UploadFile, File, Form
from fastapi.responses import JSONResponse, FileResponse
from fastapi.exceptions import RequestValidationError
# pyrefly: ignore [missing-import]
from fastapi.middleware.cors import CORSMiddleware
# pyrefly: ignore [missing-import]
from fastapi.security import HTTPAuthorizationCredentials
# pyrefly: ignore [missing-import]
from sqlalchemy.orm import Session
# pyrefly: ignore [missing-import]
from sqlalchemy import text, func
import logging
import json
import os
import re
import secrets
import asyncio
import calendar
from contextlib import asynccontextmanager
from datetime import datetime, timedelta, timezone, date
from typing import List, Optional, Dict, Any

from database import engine, get_db, SessionLocal
import models
import schemas
from security import (
    hash_password,
    verify_password,
    create_access_token,
    get_current_user,
    require_admin,
    require_employee,
    create_reset_token,
    verify_reset_token,
    create_temp_token,
    verify_temp_token,
    get_token_payload,
    get_token_session_id,
    security_scheme,
    create_step_up_token,
    verify_step_up_token,
    create_impersonation_token
)
from email_service import send_otp_email, send_employee_invite_email

# Initialize database tables
try:
    models.Base.metadata.create_all(bind=engine)
    logging.info("Database tables initialized successfully.")

    # Idempotent schema migration for project_documents.is_pending
    with engine.connect() as conn:
        if engine.dialect.name == "sqlite":
            res = conn.execute(text("PRAGMA table_info(project_documents)"))
            cols = [r[1] for r in res.fetchall()]
            if "is_pending" not in cols:
                conn.execute(text("ALTER TABLE project_documents ADD COLUMN is_pending BOOLEAN NOT NULL DEFAULT 0;"))
                conn.commit()
                logging.info("[Migration] Added 'is_pending' column to project_documents (SQLite).")
            
            res_inq = conn.execute(text("PRAGMA table_info(inquiries)"))
            cols_inq = [r[1] for r in res_inq.fetchall()]
            for c_name, c_def in [
                ("conversion_status", "VARCHAR"),
                ("conversion_notes", "TEXT"),
                ("conversion_requested_by", "VARCHAR"),
                ("conversion_requested_at", "DATETIME"),
                ("conversion_rejection_reason", "TEXT"),
                ("quoted_budget", "FLOAT DEFAULT 0.0"),
            ]:
                if c_name not in cols_inq:
                    conn.execute(text(f"ALTER TABLE inquiries ADD COLUMN {c_name} {c_def};"))
                    conn.commit()
                    logging.info(f"[Migration] Added '{c_name}' column to inquiries (SQLite).")

            # Attendance additions in SQLite
            res_att = conn.execute(text("PRAGMA table_info(attendance_logs)"))
            cols_att = [r[1] for r in res_att.fetchall()]
            for c_name, c_def in [
                ("work_mode", "VARCHAR DEFAULT 'OFFICE'"),
                ("work_summary", "TEXT"),
                ("wfh_status", "VARCHAR DEFAULT 'APPROVED'"),
                ("target_hours", "FLOAT DEFAULT 8.0"),
                ("is_auto_clocked_out", "BOOLEAN DEFAULT 0"),
            ]:
                if c_name not in cols_att:
                    conn.execute(text(f"ALTER TABLE attendance_logs ADD COLUMN {c_name} {c_def};"))
                    conn.commit()
                    logging.info(f"[Migration] Added '{c_name}' column to attendance_logs (SQLite).")

            res_brk = conn.execute(text("PRAGMA table_info(attendance_breaks)"))
            cols_brk = [r[1] for r in res_brk.fetchall()]
            if "break_type" not in cols_brk:
                conn.execute(text("ALTER TABLE attendance_breaks ADD COLUMN break_type VARCHAR DEFAULT 'GENERAL';"))
                conn.commit()
                logging.info("[Migration] Added 'break_type' column to attendance_breaks (SQLite).")

            res_usr = conn.execute(text("PRAGMA table_info(users)"))
            cols_usr = [r[1] for r in res_usr.fetchall()]
            for c_name, c_def in [
                ("shift_type", "VARCHAR DEFAULT 'FULL_TIME'"),
                ("target_hours", "FLOAT DEFAULT 8.0"),
            ]:
                if c_name not in cols_usr:
                    conn.execute(text(f"ALTER TABLE users ADD COLUMN {c_name} {c_def};"))
                    conn.commit()
                    logging.info(f"[Migration] Added '{c_name}' column to users (SQLite).")

            res_os = conn.execute(text("PRAGMA table_info(office_settings)"))
            cols_os = [r[1] for r in res_os.fetchall()]
            if "login_image_url" not in cols_os:
                conn.execute(text("ALTER TABLE office_settings ADD COLUMN login_image_url TEXT;"))
                conn.commit()
                logging.info("[Migration] Added 'login_image_url' column to office_settings (SQLite).")
            if "enforce_attendance_lock" not in cols_os:
                conn.execute(text("ALTER TABLE office_settings ADD COLUMN enforce_attendance_lock BOOLEAN NOT NULL DEFAULT 0;"))
                conn.commit()
                logging.info("[Migration] Added 'enforce_attendance_lock' column to office_settings (SQLite).")

            # Project Chat message pinning additions in SQLite
            res_pm = conn.execute(text("PRAGMA table_info(project_messages)"))
            cols_pm = [r[1] for r in res_pm.fetchall()]
            for c_name, c_def in [
                ("is_pinned", "BOOLEAN NOT NULL DEFAULT 0"),
                ("pinned_at", "DATETIME"),
                ("pinned_by_id", "INTEGER"),
                ("pinned_by_name", "VARCHAR"),
            ]:
                if c_name not in cols_pm:
                    conn.execute(text(f"ALTER TABLE project_messages ADD COLUMN {c_name} {c_def};"))
                    conn.commit()
                    logging.info(f"[Migration] Added '{c_name}' column to project_messages (SQLite).")
        elif engine.dialect.name == "postgresql":
            conn.execute(text("ALTER TABLE project_documents ADD COLUMN IF NOT EXISTS is_pending BOOLEAN NOT NULL DEFAULT FALSE;"))
            conn.execute(text("ALTER TABLE project_messages ADD COLUMN IF NOT EXISTS is_pinned BOOLEAN NOT NULL DEFAULT FALSE;"))
            conn.execute(text("ALTER TABLE project_messages ADD COLUMN IF NOT EXISTS pinned_at TIMESTAMP WITH TIME ZONE;"))
            conn.execute(text("ALTER TABLE project_messages ADD COLUMN IF NOT EXISTS pinned_by_id INTEGER;"))
            conn.execute(text("ALTER TABLE project_messages ADD COLUMN IF NOT EXISTS pinned_by_name VARCHAR;"))
            conn.commit()
            logging.info("[Migration] Added 'is_pending' and project chat columns to PostgreSQL.")
    
    # Safe schema additions for attendance_logs & office_settings (PostgreSQL only)
    if engine.dialect.name == "postgresql":
        with engine.connect() as conn:
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS working_minutes INTEGER DEFAULT 0;"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS break_minutes INTEGER DEFAULT 0;"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS late_minutes INTEGER DEFAULT 0;"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS overtime_minutes INTEGER DEFAULT 0;"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS scheduled_start VARCHAR(10);"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS scheduled_end VARCHAR(10);"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS grace_minutes INTEGER;"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS was_weekoff BOOLEAN DEFAULT FALSE;"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS was_holiday BOOLEAN DEFAULT FALSE;"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS work_mode VARCHAR(20) DEFAULT 'OFFICE';"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS work_summary TEXT;"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS wfh_status VARCHAR(20) DEFAULT 'APPROVED';"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS target_hours DOUBLE PRECISION DEFAULT 8.0;"))
            conn.execute(text("ALTER TABLE attendance_logs ADD COLUMN IF NOT EXISTS is_auto_clocked_out BOOLEAN DEFAULT FALSE;"))
            conn.execute(text("ALTER TABLE attendance_breaks ADD COLUMN IF NOT EXISTS break_type VARCHAR(20) DEFAULT 'GENERAL';"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS shift_type VARCHAR(20) DEFAULT 'FULL_TIME';"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS target_hours DOUBLE PRECISION DEFAULT 8.0;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS timezone VARCHAR(50) DEFAULT 'Asia/Kolkata';"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS office_wifi_ssid VARCHAR;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS office_wifi_bssid VARCHAR;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS office_ip_range VARCHAR;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS allow_wfh BOOLEAN DEFAULT TRUE;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS require_wfh_approval BOOLEAN DEFAULT FALSE;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS enforce_attendance_lock BOOLEAN DEFAULT FALSE;"))
            conn.execute(text("ALTER TABLE impersonation_sessions ADD COLUMN IF NOT EXISTS expires_at TIMESTAMP WITH TIME ZONE;"))
            
            # Lead management additions
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS company_name VARCHAR;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS priority VARCHAR DEFAULT 'Medium';"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS handler_type VARCHAR DEFAULT 'ADMIN';"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS requirements TEXT;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS budget DOUBLE PRECISION DEFAULT 0.0;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS expected_delivery TIMESTAMP WITH TIME ZONE;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS next_followup TIMESTAMP WITH TIME ZONE;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS notes TEXT;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS assigned_employee_id VARCHAR;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS assigned_employee_name VARCHAR;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS avatar_id VARCHAR;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS source VARCHAR;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS project_id INTEGER;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS archived_at TIMESTAMP WITH TIME ZONE;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW();"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS conversion_status VARCHAR;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS conversion_notes TEXT;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS conversion_requested_by VARCHAR;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS conversion_requested_at TIMESTAMP WITH TIME ZONE;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS conversion_rejection_reason TEXT;"))
            conn.execute(text("ALTER TABLE inquiries ADD COLUMN IF NOT EXISTS quoted_budget DOUBLE PRECISION DEFAULT 0.0;"))

            conn.execute(text("ALTER TABLE lead_followups ADD COLUMN IF NOT EXISTS followup_type VARCHAR DEFAULT 'Call';"))
            conn.execute(text("ALTER TABLE lead_followups ADD COLUMN IF NOT EXISTS is_completed BOOLEAN DEFAULT FALSE;"))

            conn.execute(text("ALTER TABLE documents ADD COLUMN IF NOT EXISTS lead_id INTEGER;"))
            conn.execute(text("ALTER TABLE documents ADD COLUMN IF NOT EXISTS project_id INTEGER;"))

            conn.execute(text("ALTER TABLE notifications ADD COLUMN IF NOT EXISTS entity_type VARCHAR;"))
            conn.execute(text("ALTER TABLE notifications ADD COLUMN IF NOT EXISTS entity_id VARCHAR;"))
            
            # Employee & Admin avatar / profile / security / preferences
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_id VARCHAR;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS profile_image_url VARCHAR;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS max_concurrent_sessions INTEGER DEFAULT 2;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS notification_alerts BOOLEAN DEFAULT TRUE;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS email_notifications BOOLEAN DEFAULT TRUE;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS attendance_alerts BOOLEAN DEFAULT TRUE;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS leave_alerts BOOLEAN DEFAULT TRUE;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS dob VARCHAR;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS about TEXT;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS joining_date VARCHAR;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS education VARCHAR;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS experience VARCHAR;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS skills TEXT;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS require_otp_login BOOLEAN DEFAULT TRUE;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS social_linkedin VARCHAR;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS social_github VARCHAR;"))
            conn.execute(text("ALTER TABLE users ADD COLUMN IF NOT EXISTS social_instagram VARCHAR;"))
            
            # Project management additions
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS client_name VARCHAR;"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS company_name VARCHAR;"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS lead_id INTEGER;"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS manager_id VARCHAR;"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS manager_name VARCHAR;"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS budget DOUBLE PRECISION DEFAULT 0.0;"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS deadline TIMESTAMP WITH TIME ZONE;"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS status VARCHAR DEFAULT 'Pending';"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS priority VARCHAR DEFAULT 'Medium';"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS description TEXT;"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS progress DOUBLE PRECISION DEFAULT 0.0;"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS archived_at TIMESTAMP WITH TIME ZONE;"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW();"))
            conn.execute(text("ALTER TABLE tasks ADD COLUMN IF NOT EXISTS assigned_employee_name VARCHAR;"))
            conn.execute(text("ALTER TABLE tasks ADD COLUMN IF NOT EXISTS priority VARCHAR DEFAULT 'Medium';"))
            
            # Office settings branding migrations
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS company_name VARCHAR DEFAULT 'ApexDesk Technologies';"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS company_short_name VARCHAR DEFAULT 'ApexDesk';"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS app_short_name VARCHAR DEFAULT 'ApexDesk';"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS company_tagline VARCHAR DEFAULT 'Smart Office Solution';"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS login_tagline VARCHAR DEFAULT 'Smart Enterprise Desktop Operating System.';"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS company_logo_url TEXT;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS login_image_url TEXT;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS contact_email VARCHAR;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS support_phone VARCHAR;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS office_address VARCHAR;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS gstin_tax_id VARCHAR;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS default_currency VARCHAR DEFAULT 'INR ₹';"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS default_paid_leaves DOUBLE PRECISION DEFAULT 2.0;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS carry_forward_leaves BOOLEAN DEFAULT TRUE;"))
            conn.execute(text("ALTER TABLE office_settings ALTER COLUMN carry_forward_leaves SET DEFAULT TRUE;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS sandwich_leave_enabled BOOLEAN DEFAULT TRUE;"))
            conn.execute(text("ALTER TABLE tasks ADD COLUMN IF NOT EXISTS started_at TIMESTAMPTZ;"))
            conn.execute(text("ALTER TABLE tasks ADD COLUMN IF NOT EXISTS progress_percent INTEGER DEFAULT 0;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS auto_approve_leave_requests BOOLEAN DEFAULT FALSE;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS date_format VARCHAR DEFAULT 'DD-MM-YYYY';"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS primary_accent_color VARCHAR DEFAULT '0xFF4F46E5';"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS app_theme_mode VARCHAR DEFAULT 'light';"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS enable_animations BOOLEAN DEFAULT TRUE;"))
            conn.execute(text("ALTER TABLE office_settings ADD COLUMN IF NOT EXISTS compact_layout BOOLEAN DEFAULT FALSE;"))

            # Ledger & Khata payment migrations
            conn.execute(text("ALTER TABLE parties ADD COLUMN IF NOT EXISTS company_name VARCHAR;"))
            conn.execute(text("ALTER TABLE parties ADD COLUMN IF NOT EXISTS email VARCHAR;"))
            conn.execute(text("ALTER TABLE parties ADD COLUMN IF NOT EXISTS party_type VARCHAR DEFAULT 'CUSTOMER';"))
            conn.execute(text("ALTER TABLE parties ADD COLUMN IF NOT EXISTS project_id INTEGER;"))

            conn.execute(text("ALTER TABLE ledger_transactions ADD COLUMN IF NOT EXISTS project_id INTEGER;"))
            conn.execute(text("ALTER TABLE ledger_transactions ADD COLUMN IF NOT EXISTS invoice_reference VARCHAR;"))
            conn.execute(text("ALTER TABLE ledger_transactions ADD COLUMN IF NOT EXISTS payment_mode VARCHAR;"))
            conn.execute(text("ALTER TABLE ledger_transactions ADD COLUMN IF NOT EXISTS reference_no VARCHAR;"))
            conn.execute(text("ALTER TABLE ledger_transactions ADD COLUMN IF NOT EXISTS created_by_id INTEGER;"))
            conn.execute(text("ALTER TABLE ledger_transactions ADD COLUMN IF NOT EXISTS created_by_name VARCHAR;"))

            # Project type and linked project migration
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS project_type VARCHAR DEFAULT 'PROJECT';"))
            conn.execute(text("ALTER TABLE projects ADD COLUMN IF NOT EXISTS linked_project_id INTEGER;"))
            conn.execute(text("UPDATE projects SET project_type = 'DM' WHERE name LIKE 'DM:%' AND (project_type IS NULL OR project_type = 'PROJECT');"))
            conn.execute(text("UPDATE projects SET project_type = 'CHANNEL' WHERE (name LIKE '#%' OR name LIKE '# %') AND (budget = 0 OR budget IS NULL) AND (project_type IS NULL OR project_type = 'PROJECT');"))

            conn.commit()

    # Universal (SQLite & PostgreSQL) migration for DMS normalized dates & indexes
    with engine.connect() as conn:
        # Check columns in project_documents
        col_names = []
        if engine.dialect.name == "sqlite":
            res = conn.execute(text("PRAGMA table_info(project_documents);")).fetchall()
            col_names = [r[1] for r in res]
        else:
            res = conn.execute(text("SELECT column_name FROM information_schema.columns WHERE table_name='project_documents';")).fetchall()
            col_names = [r[0] for r in res]

        if "document_date" not in col_names:
            conn.execute(text("ALTER TABLE project_documents ADD COLUMN document_date DATE;"))
            logging.info("Added column document_date to project_documents")

        if "expiry_date" not in col_names:
            conn.execute(text("ALTER TABLE project_documents ADD COLUMN expiry_date DATE;"))
            logging.info("Added column expiry_date to project_documents")

        # Create indexes safely
        conn.execute(text("CREATE INDEX IF NOT EXISTS ix_project_documents_document_date ON project_documents (document_date);"))
        conn.execute(text("CREATE INDEX IF NOT EXISTS ix_project_documents_expiry_date ON project_documents (expiry_date);"))
        conn.execute(text("CREATE INDEX IF NOT EXISTS ix_project_documents_doc_type_id ON project_documents (document_type_id);"))
        conn.execute(text("CREATE INDEX IF NOT EXISTS ix_project_documents_status ON project_documents (status);"))
        conn.commit()

except Exception as e:
    logging.warning(f"Could not initialize database tables or columns: {e}")


# ---------------------------------------------------------
# REAL-TIME ADMIN SESSION MANAGER (WEBSOCKET & BROADCAST)
# ---------------------------------------------------------
class AdminSessionConnectionManager:
    def __init__(self):
        # Maps user_id -> dict of {session_id: list of WebSockets}
        self.active_connections: Dict[int, Dict[str, List[WebSocket]]] = {}

    def register_connection(self, user_id: int, session_id: str, websocket: WebSocket):
        if user_id not in self.active_connections:
            self.active_connections[user_id] = {}
        if session_id not in self.active_connections[user_id]:
            self.active_connections[user_id][session_id] = []
        self.active_connections[user_id][session_id].append(websocket)

    async def connect(self, user_id: int, session_id: str, websocket: WebSocket):
        try:
            await websocket.accept()
        except Exception:
            pass
        self.register_connection(user_id, session_id, websocket)

    def disconnect(self, user_id: int, session_id: str, websocket: WebSocket):
        if user_id in self.active_connections and session_id in self.active_connections[user_id]:
            if websocket in self.active_connections[user_id][session_id]:
                self.active_connections[user_id][session_id].remove(websocket)
            if not self.active_connections[user_id][session_id]:
                del self.active_connections[user_id][session_id]
            if not self.active_connections[user_id]:
                del self.active_connections[user_id]

    async def broadcast_revocation(self, user_id: int, except_session_id: Optional[str] = None):
        if user_id not in self.active_connections:
            return
        sessions_to_notify = [s for s in list(self.active_connections[user_id].keys()) if s != except_session_id]
        for sid in sessions_to_notify:
            ws_list = list(self.active_connections[user_id].get(sid, []))
            for ws in ws_list:
                try:
                    await ws.send_json({
                        "type": "SESSION_REVOKED",
                        "session_id": sid,
                        "message": "Your account was signed in on another device. You have been logged out from this device."
                    })
                    await ws.close(code=1008, reason="SESSION_REVOKED")
                except Exception:
                    pass
            if sid in self.active_connections.get(user_id, {}):
                del self.active_connections[user_id][sid]

session_manager = AdminSessionConnectionManager()

def _create_admin_session_and_revoke_others(
    db: Session,
    user_id: int,
    device_id: Optional[str] = None,
    device_name: Optional[str] = None,
    ip_address: Optional[str] = None,
    user_agent: Optional[str] = None
) -> str:
    user = db.query(models.User).filter(models.User.id == user_id).first()
    max_sessions = user.max_concurrent_sessions if (user and user.max_concurrent_sessions) else 2

    active_sessions = db.query(models.AdminSession).filter(
        models.AdminSession.user_id == user_id,
        models.AdminSession.is_active == True
    ).order_by(models.AdminSession.created_at.asc()).all()

    revoked_session_ids = []
    if len(active_sessions) >= max_sessions:
        excess_count = len(active_sessions) - max_sessions + 1
        sessions_to_revoke = active_sessions[:excess_count]
        now_utc = datetime.now(timezone.utc)
        for s in sessions_to_revoke:
            s.is_active = False
            s.revoked_at = now_utc
            revoked_session_ids.append(s.session_id)
        db.commit()

    # Create new active session
    new_session_id = secrets.token_urlsafe(32)
    new_session = models.AdminSession(
        user_id=user_id,
        session_id=new_session_id,
        device_id=device_id,
        device_name=device_name,
        ip_address=ip_address,
        user_agent=user_agent,
        is_active=True
    )
    db.add(new_session)
    db.commit()

    try:
        if global_main_loop and global_main_loop.is_running() and revoked_session_ids:
            asyncio.run_coroutine_threadsafe(
                session_manager.broadcast_revocation(user_id, except_session_id=new_session_id),
                global_main_loop
            )
    except Exception as e:
        logging.warning(f"Failed to broadcast session revocation: {e}")

    return new_session_id

global_main_loop: Optional[asyncio.AbstractEventLoop] = None

@asynccontextmanager
async def lifespan(app: FastAPI):
    global global_main_loop
    global_main_loop = asyncio.get_running_loop()
    # ── STARTUP ──────────────────────────────────────────────────────────────
    # 1. Initialize predefined admins
    predefined_admins = [
        {"employee_id": "ADM-001", "name": "Arnav Dave", "email": "davearnav4@gmail.com", "password": os.getenv("ADMIN_PASSWORD", "Hatim@12345") if os.getenv("ADMIN_EMAIL", "").lower().strip() == "davearnav4@gmail.com" else "Hatim@12345"},
        {"employee_id": "ADM-002", "name": "Hatim", "email": "hatimpress786@gmail.com", "password": "Arnav@12345"},
        {"employee_id": "ADM-003", "name": "Sahil", "email": "Sahiljain3174@gmail.com", "password": "Sahil@1234"},
    ]
    db = SessionLocal()
    try:
        from sqlalchemy import or_
        # Remove or deactivate legacy placeholder admin if present (never abort admin seeding on FK constraints)
        try:
            legacy_admin = db.query(models.User).filter(models.User.email == "admin@apexdesk.com").first()
            if legacy_admin:
                try:
                    db.delete(legacy_admin)
                    db.commit()
                    print("[Startup] Removed legacy admin@apexdesk.com.", flush=True)
                except Exception:
                    db.rollback()
                    legacy_admin = db.query(models.User).filter(models.User.email == "admin@apexdesk.com").first()
                    if legacy_admin:
                        legacy_admin.is_active = False
                        legacy_admin.status = "Inactive"
                        db.commit()
                        print("[Startup] Deactivated legacy admin@apexdesk.com.", flush=True)
        except Exception as legacy_err:
            db.rollback()
            print(f"[Startup] Legacy admin cleanup skipped: {legacy_err}", flush=True)

        for adm in predefined_admins:
            adm_email = adm["email"].lower().strip()
            adm_pass = adm["password"]
            adm_emp_id = adm["employee_id"]
            try:
                existing_admin = db.query(models.User).filter(
                    or_(models.User.email == adm_email, models.User.employee_id == adm_emp_id)
                ).first()
                if not existing_admin:
                    print(f"[Startup] Creating predefined Admin: {adm_email}", flush=True)
                    db.add(models.User(
                        employee_id=adm_emp_id,
                        name=adm["name"],
                        email=adm_email,
                        password_hash=hash_password(adm_pass),
                        role="ADMIN",
                        department="Administration",
                        designation="System Administrator",
                        phone="+1-800-APEX",
                        salary=0.0,
                        status="Active",
                        password_status="SET",
                        password_updated_at=datetime.now(timezone.utc),
                        is_active=True
                    ))
                    db.commit()
                    print(f"[Startup] Predefined Admin {adm_email} created successfully.", flush=True)
                else:
                    existing_admin.email = adm_email
                    existing_admin.name = adm["name"]
                    existing_admin.is_active = True
                    existing_admin.status = "Active"
                    existing_admin.password_status = "SET"
                    if (existing_admin.role or "").upper() != "ADMIN":
                        existing_admin.role = "ADMIN"
                    if adm_pass and not verify_password(adm_pass, existing_admin.password_hash):
                        existing_admin.password_hash = hash_password(adm_pass)
                    db.commit()
                    print(f"[Startup] Predefined Admin ({existing_admin.employee_id}) synchronized with {adm_email}.", flush=True)
            except Exception as adm_err:
                db.rollback()
                print(f"[Startup] Failed to sync predefined admin {adm_email}: {adm_err}", flush=True)
    finally:
        db.close()

    # 2. Ensure default OfficeSetting and DocumentTypes exist on a clean PostgreSQL DB
    db_seed = SessionLocal()
    try:
        if db_seed.query(models.OfficeSetting).count() == 0:
            db_seed.add(models.OfficeSetting())
            db_seed.commit()
            logging.info("Default OfficeSetting row initialized in PostgreSQL.")
        else:
            # Auto-migrate any local file paths to static /uploads/branding/
            active_office = db_seed.query(models.OfficeSetting).first()
            if active_office:
                if active_office.company_logo_url and os.path.isfile(active_office.company_logo_url):
                    try:
                        ext = os.path.splitext(active_office.company_logo_url)[1].lower() or ".png"
                        fn = f"company_logo{ext}"
                        with open(active_office.company_logo_url, "rb") as rf:
                            _save_branding_file(fn, rf.read())
                        active_office.company_logo_url = f"/uploads/branding/{fn}"
                        db_seed.commit()
                        logging.info(f"Auto-migrated local company_logo_url to /uploads/branding/{fn}")
                    except Exception as ex:
                        logging.warning(f"Could not auto-migrate local company_logo_url: {ex}")
                if active_office.login_image_url and os.path.isfile(active_office.login_image_url):
                    try:
                        ext = os.path.splitext(active_office.login_image_url)[1].lower() or ".png"
                        fn = f"login_hero{ext}"
                        with open(active_office.login_image_url, "rb") as rf:
                            _save_branding_file(fn, rf.read())
                        active_office.login_image_url = f"/uploads/branding/{fn}"
                        db_seed.commit()
                        logging.info(f"Auto-migrated local login_image_url to /uploads/branding/{fn}")
                    except Exception as ex:
                        logging.warning(f"Could not auto-migrate local login_image_url: {ex}")

        # Backfill permanent UsedEmployeeId registry for any existing users
        existing_users_with_id = db_seed.query(models.User).filter(
            models.User.employee_id.isnot(None),
            models.User.employee_id != ""
        ).all()
        if existing_users_with_id:
            known_norm = {
                row[0]
                for row in db_seed.query(models.UsedEmployeeId.normalized_id).all()
            }
            added_reserve = False
            for u in existing_users_with_id:
                raw_eid = (u.employee_id or "").strip()
                norm_eid = raw_eid.upper()
                if norm_eid and norm_eid not in known_norm:
                    db_seed.add(models.UsedEmployeeId(
                        employee_id=raw_eid,
                        normalized_id=norm_eid,
                        employee_name=u.name,
                    ))
                    known_norm.add(norm_eid)
                    added_reserve = True
            if added_reserve:
                db_seed.commit()
                logging.info("Synchronized UsedEmployeeId permanent reservation table.")
    except Exception as e:
        db_seed.rollback()
        logging.error(f"Failed to seed default OfficeSetting: {e}")
    finally:
        db_seed.close()

    try:
        from init_document_tables import init_tables
        init_tables()
    except Exception as e:
        logging.error(f"Failed to ensure default DocumentTypes: {e}")

    yield  # ── APPLICATION IS RUNNING ──────────────────────────────────────
    # Shutdown logic can go here if needed


# pyrefly: ignore [missing-import]
from fastapi.staticfiles import StaticFiles
from fastapi import UploadFile, File, Form
import shutil

from fastapi.responses import JSONResponse, Response

app = FastAPI(title="ApexDesk API", version="2.0.0", lifespan=lifespan)

@app.get("/favicon.ico", include_in_schema=False)
async def favicon():
    return Response(status_code=status.HTTP_204_NO_CONTENT)

# ── Register modular routers immediately after app creation ──
from routers import attendance, core_modules, documents as doc_router, ledger, notes, super_vault
from ws_manager import sync_ws_manager
app.include_router(attendance.router)
app.include_router(core_modules.router)
app.include_router(doc_router.router, prefix="/api")
app.include_router(ledger.router)
app.include_router(notes.router)
app.include_router(super_vault.router)


def _resolve_sync_domain(path: str) -> str:
    if path.startswith("/attendance"):
        return "attendance"
    if path.startswith("/core/tasks"):
        return "tasks"
    if path.startswith("/core/projects"):
        return "projects"
    if path.startswith("/core/inquiries"):
        return "leads"
    if path.startswith("/core/notifications"):
        return "notifications"
    if path.startswith("/core/holidays") or path.startswith("/core/announcements"):
        return "dashboard"
    if path.startswith("/core/app-settings") or path.startswith("/admin/settings"):
        return "settings"
    if path.startswith("/api/ledger"):
        return "ledger"
    if path.startswith("/api/documents"):
        return "documents"
    if path.startswith("/employees"):
        return "employees"
    if path.startswith("/admin/leave") or path.startswith("/employee/leave"):
        return "leaves"
    return "general"


@app.middleware("http")
async def realtime_sync_middleware(request: Request, call_next):
    response = await call_next(request)
    if request.method in ("POST", "PUT", "PATCH", "DELETE") and 200 <= response.status_code < 300:
        path = request.url.path
        if not path.startswith("/auth/"):
            domain = _resolve_sync_domain(path)
            try:
                await sync_ws_manager.broadcast({
                    "type": "sync",
                    "domain": domain,
                    "path": path,
                    "method": request.method,
                    "ts": datetime.now(timezone.utc).isoformat(),
                })
            except Exception as sync_err:
                logging.debug(f"Sync broadcast skipped: {sync_err}")
    return response

@app.exception_handler(HTTPException)
async def http_exception_handler(request: Request, exc: HTTPException):
    return JSONResponse(
        status_code=exc.status_code,
        content={"detail": exc.detail}
    )

@app.exception_handler(RequestValidationError)
async def validation_exception_handler(request: Request, exc: RequestValidationError):
    errors = exc.errors()
    msg = errors[0].get("msg", "Validation error") if errors else "Validation error"
    if "value_error," in msg:
        msg = msg.split("value_error, ")[-1]
    return JSONResponse(
        status_code=422,
        content={"detail": msg, "errors": errors}
    )

@app.exception_handler(Exception)
async def global_exception_handler(request: Request, exc: Exception):
    if isinstance(exc, HTTPException):
        return JSONResponse(status_code=exc.status_code, content={"detail": exc.detail})
    if isinstance(exc, RequestValidationError):
        errors = exc.errors()
        msg = errors[0].get("msg", "Validation error") if errors else "Validation error"
        if "value_error," in msg:
            msg = msg.split("value_error, ")[-1]
        return JSONResponse(status_code=422, content={"detail": msg})

    import traceback
    logging.error(f"Global Unhandled Exception on {request.method} {request.url}: {exc}")
    traceback.print_exc()
    return JSONResponse(
        status_code=500,
        content={"detail": str(exc), "message": str(exc)}
    )

# Mount uploads directory for profile images, documents and attachments
def _resolve_main_uploads_dir() -> str:
    candidates = [
        os.path.join(os.path.expanduser("~"), "Documents", "ApexDesk Documents", "uploads"),
        os.path.join(os.path.expanduser("~"), "OneDrive", "Documents", "ApexDesk Documents", "uploads"),
        os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "uploads"),
        os.path.join(os.path.dirname(os.path.abspath(__file__)), "uploads"),
        os.path.abspath("uploads"),
    ]
    for d in candidates:
        try:
            os.makedirs(d, exist_ok=True)
            os.makedirs(os.path.join(d, "avatars"), exist_ok=True)
            os.makedirs(os.path.join(d, "documents"), exist_ok=True)
        except Exception:
            pass
    for d in candidates:
        if os.path.exists(d):
            return d
    return "uploads"

_UPLOADS_DIR = _resolve_main_uploads_dir()

def _save_avatar_file(filename: str, file_bytes: bytes):
    target_dirs = [
        _UPLOADS_DIR,
        os.path.join(os.path.expanduser("~"), "Documents", "ApexDesk Documents", "uploads"),
        os.path.join(os.path.expanduser("~"), "OneDrive", "Documents", "ApexDesk Documents", "uploads"),
        os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "uploads"),
        os.path.join(os.path.dirname(os.path.abspath(__file__)), "uploads"),
        os.path.abspath("uploads"),
    ]
    for base in target_dirs:
        try:
            target_folder = os.path.join(base, "avatars")
            os.makedirs(target_folder, exist_ok=True)
            with open(os.path.join(target_folder, filename), "wb") as f:
                f.write(file_bytes)
        except Exception:
            pass

def _save_branding_file(filename: str, file_bytes: bytes):
    target_dirs = [
        _UPLOADS_DIR,
        os.path.join(os.path.expanduser("~"), "Documents", "ApexDesk Documents", "uploads"),
        os.path.join(os.path.expanduser("~"), "OneDrive", "Documents", "ApexDesk Documents", "uploads"),
        os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "uploads"),
        os.path.join(os.path.dirname(os.path.abspath(__file__)), "uploads"),
        os.path.abspath("uploads"),
    ]
    for base in target_dirs:
        try:
            target_folder = os.path.join(base, "branding")
            os.makedirs(target_folder, exist_ok=True)
            with open(os.path.join(target_folder, filename), "wb") as f:
                f.write(file_bytes)
        except Exception:
            pass

@app.get("/uploads/{file_path:path}")
def serve_upload_file(file_path: str):
    # Security: Project documents must NOT be accessed unauthenticated via static URLs.
    norm_path = file_path.replace("\\", "/").strip("/")
    lower_path = norm_path.lower()
    if (
        not norm_path
        or ".." in norm_path.split("/")
        or lower_path.startswith("documents")
        or "/documents/" in f"/{lower_path}/"
    ):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Direct static access to project documents or traversal paths is forbidden."
        )

    candidates = [
        _UPLOADS_DIR,
        os.path.join(os.path.expanduser("~"), "Documents", "ApexDesk Documents", "uploads"),
        os.path.join(os.path.expanduser("~"), "OneDrive", "Documents", "ApexDesk Documents", "uploads"),
        os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "uploads"),
        os.path.join(os.path.dirname(os.path.abspath(__file__)), "uploads"),
        os.path.abspath("uploads"),
    ]
    for base in candidates:
        real_base = os.path.realpath(base)
        real_target = os.path.realpath(os.path.join(real_base, norm_path))
        try:
            if os.path.commonpath([real_base, real_target]) == real_base and os.path.isfile(real_target):
                return FileResponse(real_target)
        except ValueError:
            continue
    raise HTTPException(status_code=404, detail=f"Uploaded file '{file_path}' not found.")

# CORS middleware for Flutter Desktop / Web
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Routers are registered above, right after app = FastAPI()

# ---------------------------------------------------------
# STARTUP: Handled by lifespan() above
# ---------------------------------------------------------


# ---------------------------------------------------------
# ROOT & HEALTH CHECK
# ---------------------------------------------------------
@app.get("/")
def read_root():
    return {"message": "ApexDesk FastAPI Backend is running", "status": "online"}

@app.get("/health")
def health_check():
    return {"status": "ok"}


@app.get("/health/database")
def test_db_connection(db: Session = Depends(get_db)):
    try:
        db.execute(text("SELECT 1"))
        return {
            "success": True,
            "database": "connected",
            "dialect": engine.dialect.name,
        }
    except Exception as e:
        logging.error(f"Database connection failed: {e}")
        raise HTTPException(status_code=500, detail="Database connection failed")


# ---------------------------------------------------------
# DESKTOP APP AUTO-UPDATE ENDPOINTS
# ---------------------------------------------------------
APP_UPDATES_DIR = os.path.join("uploads", "app_updates")
APP_VERSION_FILE = os.path.join(APP_UPDATES_DIR, "version.json")


@app.get("/api/app/latest-version")
def get_latest_app_version():
    if not os.path.exists(APP_VERSION_FILE):
        return {"available": False}
    try:
        with open(APP_VERSION_FILE, "r", encoding="utf-8") as f:
            meta = json.load(f)
        filename = os.path.basename(meta.get("filename") or "finalapexdesk.exe")
        exe_path = os.path.join(APP_UPDATES_DIR, filename)
        if not os.path.exists(exe_path):
            return {"available": False}
        return {
            "available": True,
            "version": str(meta.get("version") or "1.0.0"),
            "build_number": int(meta.get("build_number") or 0),
            "release_notes": str(meta.get("release_notes") or ""),
            "mandatory": bool(meta.get("mandatory", False)),
            "filename": filename,
            "file_size": os.path.getsize(exe_path),
            "download_url": "/api/app/download-update",
        }
    except Exception as e:
        logging.error(f"Failed to read app update metadata: {e}")
        return {"available": False}


@app.get("/api/app/download-update")
def download_latest_app_update():
    if not os.path.exists(APP_VERSION_FILE):
        raise HTTPException(status_code=404, detail="No update published")
    try:
        with open(APP_VERSION_FILE, "r", encoding="utf-8") as f:
            meta = json.load(f)
        filename = os.path.basename(meta.get("filename") or "finalapexdesk.exe")
    except Exception:
        filename = "finalapexdesk.exe"

    exe_path = os.path.join(APP_UPDATES_DIR, filename)
    if not os.path.exists(exe_path):
        raise HTTPException(status_code=404, detail="Installer file not found on server")

    return FileResponse(
        path=exe_path,
        media_type="application/octet-stream",
        filename=filename,
    )


@app.post("/api/app/upload-update")
async def upload_app_update(
    version: str = Form(...),
    build_number: int = Form(...),
    release_notes: str = Form(""),
    mandatory: bool = Form(False),
    file: UploadFile = File(...),
    current_admin: models.User = Depends(require_admin),
):
    os.makedirs(APP_UPDATES_DIR, exist_ok=True)
    raw_name = os.path.basename(file.filename or "finalapexdesk.exe")
    if not raw_name.lower().endswith(".exe"):
        raise HTTPException(status_code=400, detail="Only .exe installer files are supported")

    dest_path = os.path.join(APP_UPDATES_DIR, raw_name)
    with open(dest_path, "wb") as out_f:
        while True:
            chunk = await file.read(1024 * 1024)
            if not chunk:
                break
            out_f.write(chunk)

    meta = {
        "version": version.strip(),
        "build_number": build_number,
        "release_notes": release_notes.strip(),
        "mandatory": mandatory,
        "filename": raw_name,
        "uploaded_by": current_admin.email,
        "uploaded_at": datetime.now(timezone.utc).isoformat(),
    }
    with open(APP_VERSION_FILE, "w", encoding="utf-8") as f:
        json.dump(meta, f, indent=2)

    return {
        "success": True,
        "message": f"Published ApexDesk v{meta['version']} (build {build_number})",
        "file_size": os.path.getsize(dest_path),
        **meta,
    }


# ---------------------------------------------------------
# HELPER: OTP GENERATOR & DISPATCHER
# ---------------------------------------------------------
def _generate_and_send_otp(db: Session, user: models.User, otp_type: str) -> None:
    # 1. Cooldown check (60 seconds)
    last_otp = db.query(models.OTP).filter(
        models.OTP.user_id == user.id,
        models.OTP.otp_type == otp_type
    ).order_by(models.OTP.created_at.desc()).first()

    if last_otp:
        now_utc = datetime.now(timezone.utc)
        created_at = last_otp.created_at
        if created_at.tzinfo is None:
            time_diff = now_utc.replace(tzinfo=None) - created_at
        else:
            time_diff = now_utc - created_at

        if time_diff.total_seconds() < 15:
            remaining = 15 - int(time_diff.total_seconds())
            raise HTTPException(
                status_code=429,
                detail={"success": False, "message": f"Please wait {remaining} seconds before requesting another code."}
            )

    # 2. Invalidate previous unverified OTPs for this type
    db.query(models.OTP).filter(
        models.OTP.user_id == user.id,
        models.OTP.otp_type == otp_type,
        models.OTP.verified == False
    ).update({"verified": True})
    db.commit()

    # 3. Generate 6-digit OTP
    plain_otp = "".join(str(secrets.randbelow(10)) for _ in range(6))
    otp_hash = hash_password(plain_otp)
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=5)

    # 4. Save to DB
    new_otp = models.OTP(
        user_id=user.id,
        email=user.email,
        otp_hash=otp_hash,
        otp_type=otp_type,
        expires_at=expires_at,
        attempts=0,
        verified=False
    )
    db.add(new_otp)
    db.commit()

    # 5. Send via Email / Simulator & log visibly in terminal
    print(f"\n[OTP] Email: {user.email} | Code: {plain_otp} | Type: {otp_type}\n", flush=True)
    try:
        with open(os.path.join(os.path.dirname(__file__), "latest_otp.txt"), "w") as f:
            f.write(f"Timestamp: {datetime.now()}\nEmail: {user.email}\nOTP Code: {plain_otp}\nType: {otp_type}\n")
    except Exception:
        pass

    def _dispatch_email_bg():
        try:
            send_otp_email(user.email, plain_otp, otp_type)
        except Exception as e:
            logging.error(f"Error dispatching OTP email: {e}")

    import threading
    threading.Thread(target=_dispatch_email_bg, daemon=True).start()

    return plain_otp


def _verify_otp_logic(db: Session, email: str, otp_code: str, expected_type_prefix: str) -> models.User:
    normalized_email = email.lower().strip()
    user = db.query(models.User).filter(models.User.email == normalized_email).first()
    if not user:
        raise HTTPException(status_code=400, detail={"success": False, "message": "Invalid verification code."})

    latest_otp = db.query(models.OTP).filter(
        models.OTP.user_id == user.id,
        models.OTP.verified == False
    ).order_by(models.OTP.created_at.desc()).first()

    if not latest_otp:
        raise HTTPException(status_code=400, detail={"success": False, "message": "No active verification code found."})

    if latest_otp.attempts >= 5:
        latest_otp.verified = True
        db.commit()
        raise HTTPException(status_code=400, detail={"success": False, "message": "Too many incorrect attempts. Please request a new OTP."})

    now_utc = datetime.now(timezone.utc)
    exp = latest_otp.expires_at
    if exp.tzinfo is None:
        if now_utc.replace(tzinfo=None) > exp:
            raise HTTPException(status_code=400, detail={"success": False, "message": "The OTP has expired. Please request a new OTP."})
    else:
        if now_utc > exp:
            raise HTTPException(status_code=400, detail={"success": False, "message": "The OTP has expired. Please request a new OTP."})

    if not verify_password(otp_code, latest_otp.otp_hash):
        latest_otp.attempts += 1
        db.commit()
        if latest_otp.attempts >= 5:
            latest_otp.verified = True
            db.commit()
            raise HTTPException(status_code=400, detail={"success": False, "message": "Too many incorrect attempts. Please request a new OTP."})
        raise HTTPException(status_code=400, detail={"success": False, "message": "Invalid verification code."})

    latest_otp.verified = True
    db.commit()
    return user


# ---------------------------------------------------------
# UNIFIED AUTHENTICATION WORKFLOW (ROLE AUTO-DETERMINED)
# ---------------------------------------------------------

@app.post("/auth/login", response_model=schemas.LoginInitiateResponse)
def unified_login(creds: schemas.UserLogin, db: Session = Depends(get_db)):
    normalized_email = creds.email.lower().strip()
    user = db.query(models.User).filter(
        models.User.email == normalized_email
    ).first()

    if not user or not verify_password(creds.password, user.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"success": False, "message": "Incorrect email or password"}
        )

    if not user.is_active or user.status == "Inactive":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"success": False, "message": "This account is currently inactive."}
        )

    # First Login Requirement for Employee
    if user.role.upper() == "EMPLOYEE" and user.password_status == "NOT SET":
        temp_token = create_temp_token(user.email, user.id, purpose="first_login")
        return {
            "success": True,
            "message": "First login detected. You must set a permanent password.",
            "requires_otp": False,
            "requires_password_change": True,
            "temp_token": temp_token,
            "email": user.email
        }

    # Check if OTP login verification is disabled for this user/admin
    if user.require_otp_login is False:
        session_id = None
        if user.role.upper() == "ADMIN":
            session_id = _create_admin_session_and_revoke_others(
                db=db,
                user_id=user.id,
                device_id=creds.device_id,
                device_name=creds.device_name
            )
            access_token = create_access_token(data={
                "sub": str(user.id),
                "role": user.role.upper(),
                "session_id": session_id
            })
        else:
            access_token = create_access_token(data={
                "sub": str(user.id),
                "role": user.role.upper()
            })
        user.last_login_at = datetime.now(timezone.utc)
        db.commit()
        return {
            "success": True,
            "message": "Login successful.",
            "requires_otp": False,
            "requires_password_change": False,
            "email": user.email,
            "access_token": access_token,
            "token_type": "bearer",
            "session_id": session_id,
            "user": schemas.UserResponse.model_validate(user)
        }

    # Dispatch OTP
    otp_type = f"{user.role.upper()}_LOGIN"
    _generate_and_send_otp(db, user, otp_type=otp_type)

    return {
        "success": True,
        "message": "OTP verification code sent to your email.",
        "requires_otp": True,
        "requires_password_change": False,
        "email": user.email
    }


@app.post("/auth/login/verify-otp", response_model=schemas.TokenResponse, tags=["Authentication"])
@app.post("/auth/verify-login-otp", response_model=schemas.TokenResponse, include_in_schema=False)
def unified_verify_otp(request: schemas.VerifyOTPRequest, db: Session = Depends(get_db)):
    normalized_email = request.email.lower().strip()
    user = db.query(models.User).filter(models.User.email == normalized_email).first()
    if not user:
        raise HTTPException(status_code=400, detail={"success": False, "message": "Invalid verification code."})

    otp_type = f"{user.role.upper()}_LOGIN"
    verified_user = _verify_otp_logic(db, request.email, request.otp, otp_type)

    session_id = None
    if verified_user.role.upper() == "ADMIN":
        session_id = _create_admin_session_and_revoke_others(
            db=db,
            user_id=verified_user.id,
            device_id=request.device_id,
            device_name=request.device_name
        )
        access_token = create_access_token(data={
            "sub": str(verified_user.id),
            "role": verified_user.role.upper(),
            "session_id": session_id
        })
    else:
        access_token = create_access_token(data={
            "sub": str(verified_user.id),
            "role": verified_user.role.upper()
        })

    return {
        "success": True,
        "message": "Authentication successful.",
        "access_token": access_token,
        "token_type": "bearer",
        "session_id": session_id,
        "user": schemas.UserResponse.model_validate(verified_user)
    }


@app.get("/auth/test-token", include_in_schema=False)
@app.post("/auth/test-token", include_in_schema=False)
def get_test_token(db: Session = Depends(get_db)):
    """
    Returns a valid admin session & access token ONLY when APEXDESK_ENABLE_DEV_TOKEN=true.
    """
    if os.getenv("APEXDESK_ENABLE_DEV_TOKEN", "false").lower() != "true":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Dev token endpoint is disabled."
        )
    admin = db.query(models.User).filter(models.User.role == "ADMIN").first()
    if not admin:
        admin = db.query(models.User).first()
    if not admin:
        raise HTTPException(status_code=404, detail="No user found in database.")

    session_id = _create_admin_session_and_revoke_others(
        db=db,
        user_id=admin.id,
        device_id="dev_workspace_device",
        device_name="Dev Session"
    )
    access_token = create_access_token(data={
        "sub": str(admin.id),
        "role": admin.role.upper(),
        "session_id": session_id
    })

    return {
        "success": True,
        "access_token": access_token,
        "token_type": "bearer",
        "session_id": session_id,
        "user": schemas.UserResponse.model_validate(admin)
    }


@app.post("/auth/resend-otp")
def unified_resend_otp(request: schemas.ForgotPasswordRequest, db: Session = Depends(get_db)):
    normalized_email = request.email.lower().strip()
    user = db.query(models.User).filter(models.User.email == normalized_email).first()
    if not user:
        return {"success": True, "message": "If the account exists, a new OTP has been sent."}

    otp_type = f"{user.role.upper()}_LOGIN"
    _generate_and_send_otp(db, user, otp_type=otp_type)
    return {"success": True, "message": "A new OTP verification code has been sent to your email."}


@app.post("/auth/forgot-password")
def unified_forgot_password(request: schemas.ForgotPasswordRequest, db: Session = Depends(get_db)):
    normalized_email = request.email.lower().strip()
    user = db.query(models.User).filter(
        models.User.email == normalized_email
    ).first()

    generic_resp = {"success": True, "message": "If the email is registered, an OTP has been sent."}
    if not user:
        return generic_resp

    _generate_and_send_otp(db, user, otp_type="FORGOT_PASSWORD")
    return generic_resp


@app.post("/auth/verify-reset-otp", tags=["Authentication"])
@app.post("/auth/forgot-password/verify-otp", include_in_schema=False)
def unified_verify_reset_otp(request: schemas.VerifyOTPRequest, db: Session = Depends(get_db)):
    verified_user = _verify_otp_logic(db, request.email, request.otp, "FORGOT_PASSWORD")
    reset_token = create_reset_token(verified_user.email)
    return {
        "success": True,
        "message": "OTP verified successfully. You may now create a new password.",
        "reset_token": reset_token
    }


@app.post("/auth/reset-password")
def unified_reset_password(request: schemas.ResetPasswordRequest, db: Session = Depends(get_db)):
    email = verify_reset_token(request.reset_token)
    user = db.query(models.User).filter(
        models.User.email == email
    ).first()

    if not user:
        raise HTTPException(status_code=400, detail={"success": False, "message": "Invalid password reset request."})

    user.password_hash = hash_password(request.new_password)
    user.password_status = "SET"
    user.password_updated_at = datetime.now(timezone.utc)
    user.password_changed_by = "Self"

    # Record Password Audit Log
    p_audit = models.PasswordAuditLog(
        user_id=user.id,
        role=user.role.upper(),
        action="PASSWORD_RESET",
        changed_by="Self",
        method="FORGOT_PASSWORD_SELF_SERVICE",
        status="SUCCESS"
    )
    db.add(p_audit)

    # Invalidate all active Admin sessions for this user on password reset
    if user.role.upper() == "ADMIN":
        db.query(models.AdminSession).filter(
            models.AdminSession.user_id == user.id,
            models.AdminSession.is_active == True
        ).update({
            "is_active": False,
            "revoked_at": datetime.now(timezone.utc)
        }, synchronize_session=False)

        try:
            loop = asyncio.get_event_loop()
            if loop.is_running():
                loop.create_task(session_manager.broadcast_revocation(user.id))
        except Exception as e:
            logging.warning(f"Could not broadcast reset revocation: {e}")

    db.commit()

    return {"success": True, "message": "Password updated successfully. Please sign in with your new password."}


@app.get("/auth/session-status", response_model=schemas.SessionStatusResponse)
def get_session_status(
    credentials: HTTPAuthorizationCredentials = Depends(security_scheme),
    db: Session = Depends(get_db)
):
    token = credentials.credentials
    payload = get_token_payload(token)
    if not payload:
        return {"active": False, "reason": "INVALID_TOKEN", "session_id": None}

    user_id = payload.get("sub")
    role = payload.get("role", "").upper()
    session_id = payload.get("session_id")

    if not user_id:
        return {"active": False, "reason": "INVALID_TOKEN", "session_id": None}

    user = db.query(models.User).filter(models.User.id == int(user_id)).first()
    if not user or not user.is_active:
        return {"active": False, "reason": "ACCOUNT_INACTIVE", "session_id": session_id}

    if role == "ADMIN":
        if not session_id:
            return {"active": False, "reason": "SESSION_REVOKED", "session_id": None}

        admin_session = db.query(models.AdminSession).filter(
            models.AdminSession.session_id == session_id,
            models.AdminSession.user_id == user.id
        ).first()

        if not admin_session or not admin_session.is_active or admin_session.revoked_at is not None:
            return {"active": False, "reason": "SESSION_REVOKED", "session_id": session_id}

    return {"active": True, "reason": None, "session_id": session_id}


@app.post("/auth/logout")
def logout(
    credentials: HTTPAuthorizationCredentials = Depends(security_scheme),
    db: Session = Depends(get_db)
):
    token = credentials.credentials
    payload = get_token_payload(token)
    if payload:
        session_id = payload.get("session_id")
        user_id = payload.get("sub")
        if session_id and user_id:
            db.query(models.AdminSession).filter(
                models.AdminSession.session_id == session_id,
                models.AdminSession.user_id == int(user_id)
            ).update({
                "is_active": False,
                "revoked_at": datetime.now(timezone.utc)
            }, synchronize_session=False)
            db.commit()
    return {"success": True, "message": "Logged out successfully."}


@app.websocket("/ws/admin/session")
async def admin_session_websocket(websocket: WebSocket, token: Optional[str] = None):
    await websocket.accept()
    auth_token = token or websocket.query_params.get("token")

    if not auth_token:
        await websocket.close(code=1008, reason="TOKEN_REQUIRED")
        return

    payload = get_token_payload(auth_token)
    if not payload:
        await websocket.close(code=1008, reason="INVALID_TOKEN")
        return

    user_id = payload.get("sub")
    role = payload.get("role", "").upper()
    session_id = payload.get("session_id")

    if role != "ADMIN" or not user_id or not session_id:
        await websocket.close(code=1008, reason="ADMIN_SESSION_REQUIRED")
        return

    db = SessionLocal()
    try:
        admin_session = db.query(models.AdminSession).filter(
            models.AdminSession.session_id == session_id,
            models.AdminSession.user_id == int(user_id)
        ).first()
        if not admin_session or not admin_session.is_active or admin_session.revoked_at is not None:
            try:
                await websocket.send_json({
                    "type": "SESSION_REVOKED",
                    "session_id": session_id,
                    "message": "Your account was signed in on another device. You have been logged out from this device."
                })
            except Exception:
                pass
            await websocket.close(code=1008, reason="SESSION_REVOKED")
            return
    finally:
        db.close()

    session_manager.register_connection(int(user_id), session_id, websocket)
    try:
        while True:
            data = await websocket.receive_text()
            if data == "ping":
                await websocket.send_text("pong")
    except WebSocketDisconnect:
        session_manager.disconnect(int(user_id), session_id, websocket)
    except Exception:
        session_manager.disconnect(int(user_id), session_id, websocket)


# ---------------------------------------------------------
# 1. ADMIN AUTHENTICATION WORKFLOW
# ---------------------------------------------------------

@app.post("/auth/admin/login", response_model=schemas.LoginInitiateResponse, include_in_schema=False)
def admin_login(creds: schemas.UserLogin, db: Session = Depends(get_db)):
    normalized_email = creds.email.lower().strip()
    admin = db.query(models.User).filter(
        models.User.email == normalized_email,
        models.User.role == "ADMIN"
    ).first()

    if not admin or not verify_password(creds.password, admin.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"success": False, "message": "Invalid admin email or password."}
        )

    if not admin.is_active:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"success": False, "message": "This admin account is currently inactive."}
        )

    _generate_and_send_otp(db, admin, otp_type="ADMIN_LOGIN")

    return {
        "success": True,
        "message": "OTP verification code sent to admin email.",
        "requires_otp": True,
        "requires_password_change": False,
        "email": admin.email
    }


@app.post("/auth/admin/verify-otp", response_model=schemas.TokenResponse, include_in_schema=False)
def admin_verify_otp(request: schemas.VerifyOTPRequest, db: Session = Depends(get_db)):
    admin = _verify_otp_logic(db, request.email, request.otp, "ADMIN_LOGIN")
    
    if admin.role.upper() != "ADMIN":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail={"success": False, "message": "You do not have permission to access Admin Panel."}
        )

    session_id = _create_admin_session_and_revoke_others(
        db=db,
        user_id=admin.id,
        device_id=request.device_id,
        device_name=request.device_name
    )

    access_token = create_access_token(data={
        "sub": str(admin.id),
        "role": "ADMIN",
        "session_id": session_id
    })
    return {
        "success": True,
        "message": "Admin authentication successful.",
        "access_token": access_token,
        "token_type": "bearer",
        "session_id": session_id,
        "user": schemas.UserResponse.model_validate(admin)
    }


@app.post("/auth/admin/forgot-password", include_in_schema=False)
def admin_forgot_password(request: schemas.ForgotPasswordRequest, db: Session = Depends(get_db)):
    normalized_email = request.email.lower().strip()
    admin = db.query(models.User).filter(
        models.User.email == normalized_email,
        models.User.role == "ADMIN"
    ).first()

    generic_resp = {"success": True, "message": "If the admin email is registered, an OTP has been sent."}
    if not admin:
        return generic_resp

    _generate_and_send_otp(db, admin, otp_type="FORGOT_PASSWORD")
    return generic_resp


@app.post("/auth/admin/reset-password", include_in_schema=False)
def admin_reset_password(request: schemas.ResetPasswordRequest, db: Session = Depends(get_db)):
    email = verify_reset_token(request.reset_token)
    admin = db.query(models.User).filter(
        models.User.email == email,
        models.User.role == "ADMIN"
    ).first()

    if not admin:
        raise HTTPException(status_code=400, detail={"success": False, "message": "Invalid password reset request."})

    admin.password_hash = hash_password(request.new_password)
    admin.password_status = "SET"
    admin.password_updated_at = datetime.now(timezone.utc)
    db.commit()

    return {"success": True, "message": "Admin password reset successfully."}


# ---------------------------------------------------------
# 2. EMPLOYEE AUTHENTICATION WORKFLOW
# ---------------------------------------------------------

@app.post("/auth/employee/login", response_model=schemas.LoginInitiateResponse, include_in_schema=False)
def employee_login(creds: schemas.UserLogin, db: Session = Depends(get_db)):
    normalized_email = creds.email.lower().strip()
    employee = db.query(models.User).filter(
        models.User.email == normalized_email,
        models.User.role != "ADMIN"
    ).first()

    if not employee or not verify_password(creds.password, employee.password_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"success": False, "message": "Invalid employee email or password."}
        )

    if not employee.is_active:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail={"success": False, "message": "This employee account is currently inactive."}
        )

    # First Login Requirement: If password_status is NOT SET
    if employee.password_status == "NOT SET":
        temp_token = create_temp_token(employee.email, employee.id, purpose="first_login")
        return {
            "success": True,
            "message": "First login detected. You must set a permanent password.",
            "requires_otp": False,
            "requires_password_change": True,
            "temp_token": temp_token,
            "email": employee.email
        }

    # Normal Login: Dispatch OTP on every login
    _generate_and_send_otp(db, employee, otp_type="EMPLOYEE_LOGIN")

    return {
        "success": True,
        "message": "OTP verification code sent to your registered email.",
        "requires_otp": True,
        "requires_password_change": False,
        "email": employee.email
    }


@app.post("/auth/employee/verify-otp", response_model=schemas.TokenResponse, include_in_schema=False)
def employee_verify_otp(request: schemas.VerifyOTPRequest, db: Session = Depends(get_db)):
    employee = _verify_otp_logic(db, request.email, request.otp, "EMPLOYEE_LOGIN")

    access_token = create_access_token(data={"sub": str(employee.id), "role": employee.role or "EMPLOYEE"})
    return {
        "success": True,
        "message": "Employee authentication successful.",
        "access_token": access_token,
        "token_type": "bearer",
        "user": schemas.UserResponse.model_validate(employee)
    }


@app.post("/auth/employee/set-new-password", tags=["Authentication"])
def employee_set_new_password(request: schemas.SetNewPasswordRequest, db: Session = Depends(get_db)):
    user = None
    if request.temp_token:
        token_data = verify_temp_token(request.temp_token, expected_purpose="first_login")
        user = db.query(models.User).filter(models.User.id == token_data["user_id"]).first()
    elif request.email and request.current_password:
        user = db.query(models.User).filter(models.User.email == request.email.lower().strip()).first()
        if not user or not verify_password(request.current_password, user.password_hash):
            raise HTTPException(status_code=400, detail={"success": False, "message": "Invalid credentials."})
    else:
        raise HTTPException(status_code=400, detail={"success": False, "message": "Session token or credentials required."})

    if not user:
        raise HTTPException(status_code=404, detail={"success": False, "message": "Account not found."})

    user.password_hash = hash_password(request.new_password)
    user.password_status = "SET"
    user.password_updated_at = datetime.now(timezone.utc)
    db.commit()

    return {
        "success": True,
        "message": "Password set successfully. Please log in with your new permanent password."
    }


@app.post("/auth/employee/forgot-password", include_in_schema=False)
def employee_forgot_password(request: schemas.ForgotPasswordRequest, db: Session = Depends(get_db)):
    normalized_email = request.email.lower().strip()
    employee = db.query(models.User).filter(
        models.User.email == normalized_email,
        models.User.role != "ADMIN"
    ).first()

    generic_resp = {"success": True, "message": "If the email is registered, an OTP has been sent."}
    if not employee:
        return generic_resp

    _generate_and_send_otp(db, employee, otp_type="FORGOT_PASSWORD")
    return generic_resp


@app.post("/auth/employee/reset-password", include_in_schema=False)
def employee_reset_password(request: schemas.ResetPasswordRequest, db: Session = Depends(get_db)):
    email = verify_reset_token(request.reset_token)
    employee = db.query(models.User).filter(
        models.User.email == email,
        models.User.role != "ADMIN"
    ).first()

    if not employee:
        raise HTTPException(status_code=400, detail={"success": False, "message": "Invalid password reset request."})

    employee.password_hash = hash_password(request.new_password)
    employee.password_status = "SET"
    employee.password_updated_at = datetime.now(timezone.utc)
    db.commit()

    return {"success": True, "message": "Password reset successfully. Please log in with your new password."}


# ---------------------------------------------------------
# 3. GENERAL AUTH (ME, VERIFY OTP FOR FORGOT-PASSWORD, SIGNUP)
# ---------------------------------------------------------

@app.post("/auth/verify-otp")
def verify_otp_general(request: schemas.VerifyOTPRequest, db: Session = Depends(get_db)):
    user = _verify_otp_logic(db, request.email, request.otp, "FORGOT_PASSWORD")
    reset_token = create_reset_token(user.email)
    return {
        "success": True,
        "message": "OTP verified successfully.",
        "reset_token": reset_token
    }


@app.get("/auth/me", response_model=schemas.UserResponse, tags=["User Profile"])
@app.get("/profile", response_model=schemas.UserResponse, include_in_schema=False)
def get_me(current_user: models.User = Depends(get_current_user)):
    return schemas.UserResponse.model_validate(current_user)

@app.patch("/profile", tags=["User Profile"])
@app.put("/profile", include_in_schema=False)
def update_profile(
    body: schemas.AdminProfileUpdate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    try:
        clean_name = body.name.strip()
        if re.search(r'\d', clean_name) or not re.match(r"^[a-zA-Z\s'-]+$", clean_name):
            raise HTTPException(
                status_code=422,
                detail="Full name can contain letters, spaces, hyphens and apostrophes only."
            )

        user = db.query(models.User).filter(models.User.id == current_user.id).first()
        if not user:
            raise HTTPException(status_code=404, detail="User not found")

        user.name = clean_name
        if body.phone is not None:
            user.phone = body.phone
        if body.about is not None:
            user.about = body.about.strip()
        if body.dob is not None:
            user.dob = body.dob.strip()
        if body.skills is not None:
            user.skills = body.skills.strip()
        if body.social_linkedin is not None:
            user.social_linkedin = body.social_linkedin.strip()
        if body.social_github is not None:
            user.social_github = body.social_github.strip()
        if body.social_instagram is not None:
            user.social_instagram = body.social_instagram.strip()
        user.updated_at = datetime.now(timezone.utc)

        db.commit()
        db.refresh(user)
        return schemas.UserResponse.model_validate(user)
    except HTTPException:
        raise
    except Exception as e:
        import traceback
        logging.error(f"Error in update_profile: {e}")
        traceback.print_exc()
        db.rollback()
        raise HTTPException(status_code=400, detail=str(e))

@app.post("/profile/avatar", response_model=schemas.UserResponse)
async def upload_avatar(
    file: UploadFile = File(...),
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    allowed_exts = {".jpg", ".jpeg", ".png", ".webp"}
    ext = os.path.splitext(file.filename)[1].lower() if file.filename else ".png"
    if ext not in allowed_exts:
        raise HTTPException(status_code=400, detail="Invalid image type. Allowed: JPG, JPEG, PNG, WEBP.")

    content = await file.read()
    filename = f"user_{current_user.id}_{int(datetime.now().timestamp())}{ext}"
    _save_avatar_file(filename, content)

    current_user.profile_image_url = f"/uploads/avatars/{filename}"
    current_user.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(current_user)
    return schemas.UserResponse.model_validate(current_user)

@app.delete("/profile/avatar", response_model=schemas.UserResponse)
def delete_avatar(
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    current_user.profile_image_url = None
    current_user.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(current_user)
    return schemas.UserResponse.model_validate(current_user)

# --- Social Profiles Endpoints ---
@app.get("/profile/socials", response_model=List[schemas.SocialProfileResponse])
def get_social_profiles(
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    socials = db.query(models.UserSocialProfile).filter(
        models.UserSocialProfile.user_id == current_user.id
    ).all()
    return socials

@app.post("/profile/socials", response_model=schemas.SocialProfileResponse, status_code=status.HTTP_201_CREATED)
def create_social_profile(
    body: schemas.SocialProfileCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    social = models.UserSocialProfile(
        user_id=current_user.id,
        platform=body.platform.strip(),
        profile_url=body.profile_url.strip()
    )
    db.add(social)
    db.commit()
    db.refresh(social)
    return social

@app.put("/profile/socials/{social_id}", response_model=schemas.SocialProfileResponse)
def update_social_profile(
    social_id: int,
    body: schemas.SocialProfileCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    social = db.query(models.UserSocialProfile).filter(
        models.UserSocialProfile.id == social_id,
        models.UserSocialProfile.user_id == current_user.id
    ).first()
    if not social:
        raise HTTPException(status_code=404, detail="Social profile not found")
    social.platform = body.platform.strip()
    social.profile_url = body.profile_url.strip()
    db.commit()
    db.refresh(social)
    return social

@app.delete("/profile/socials/{social_id}")
def delete_social_profile(
    social_id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    social = db.query(models.UserSocialProfile).filter(
        models.UserSocialProfile.id == social_id,
        models.UserSocialProfile.user_id == current_user.id
    ).first()
    if not social:
        raise HTTPException(status_code=404, detail="Social profile not found")
    db.delete(social)
    db.commit()
    return {"success": True, "message": "Social profile deleted successfully"}

@app.post("/auth/change-password")
def change_user_password(
    payload: dict,
    request: Request,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    current_password = payload.get("current_password")
    new_password = payload.get("new_password")

    if not current_password or not new_password:
        raise HTTPException(status_code=400, detail="Current and new password are required.")

    if not verify_password(current_password, current_user.password_hash):
        raise HTTPException(status_code=400, detail="Current password is incorrect.")

    if len(new_password) < 6:
        raise HTTPException(status_code=400, detail="New password must be at least 6 characters.")

    current_user.password_hash = hash_password(new_password)
    current_user.password_status = "SET"
    current_user.password_updated_at = datetime.now(timezone.utc)
    current_user.password_changed_by = "Self"
    db.commit()

    curr_session_id = get_token_session_id(request)
    if curr_session_id:
        db.query(models.AdminSession).filter(
            models.AdminSession.user_id == current_user.id,
            models.AdminSession.session_id != curr_session_id,
            models.AdminSession.is_active == True
        ).update({
            "is_active": False,
            "revoked_at": datetime.now(timezone.utc)
        }, synchronize_session=False)
        db.commit()

    audit = models.PasswordAuditLog(
        user_id=current_user.id,
        role=current_user.role,
        action="PASSWORD_CHANGED",
        changed_by=f"{current_user.name} / Self",
        method="EMPLOYEE_SELF_SERVICE",
        status="SUCCESS"
    )
    db.add(audit)

    s_audit = models.SecurityAuditLog(
        admin_user_id=current_user.id,
        target_employee_id=current_user.employee_id or f"EMP-{current_user.id}",
        action="PASSWORD_CHANGED",
        details="Self-Service Password Change via Employee Profile"
    )
    db.add(s_audit)
    db.commit()

    return {
        "success": True,
        "message": "Password updated successfully.",
        "password_updated_at": current_user.password_updated_at.isoformat()
    }


# --- Change Password via OTP Flow ---
@app.post("/auth/change-password/initiate")
def initiate_change_password_otp(
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    otp = _generate_and_send_otp(db, current_user, otp_type="PASSWORD_CHANGE")
    return {"success": True, "message": "OTP sent to your registered email address.", "dev_otp": otp}

@app.post("/auth/change-password/verify-otp")
def verify_change_password_otp(
    body: schemas.PasswordChangeOTPVerify,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    user = _verify_otp_logic(db, current_user.email, body.otp, "PASSWORD_CHANGE")
    temp_token = create_reset_token(user.email)
    return {"success": True, "message": "OTP verified successfully", "temp_token": temp_token}

@app.post("/auth/change-password/reset")
def reset_password_with_otp(
    body: schemas.PasswordChangeReset,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    email = verify_reset_token(body.temp_token)
    if email != current_user.email.lower():
        raise HTTPException(status_code=400, detail="Invalid or expired password reset token")

    current_user.password_hash = hash_password(body.new_password)
    current_user.password_status = "SET"
    current_user.password_updated_at = datetime.now(timezone.utc)
    current_user.password_changed_by = "Admin"

    # Revoke all active sessions for this user
    db.query(models.AdminSession).filter(
        models.AdminSession.user_id == current_user.id,
        models.AdminSession.is_active == True
    ).update({
        "is_active": False,
        "revoked_at": datetime.now(timezone.utc)
    })

    audit = models.SecurityAuditLog(
        admin_user_id=current_user.id,
        target_employee_id=current_user.employee_id or f"EMP-{current_user.id}",
        action="PASSWORD_CHANGED",
        details="Password Reset via OTP"
    )
    db.add(audit)

    pw_audit = models.PasswordAuditLog(
        user_id=current_user.id,
        role=getattr(current_user, "role", "ADMIN") or "ADMIN",
        action="PASSWORD_CHANGED",
        changed_by="Admin",
        method="OTP_VERIFIED"
    )
    db.add(pw_audit)

    db.commit()
    return {"success": True, "message": "Password updated successfully. All sessions revoked."}


@app.post("/auth/signup", status_code=status.HTTP_201_CREATED)
def signup(user: schemas.UserSignup, db: Session = Depends(get_db)):
    normalized_email = user.email.lower().strip()
    
    existing_user = db.query(models.User).filter(models.User.email == normalized_email).first()
    if existing_user:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={"success": False, "message": "An account with this email already exists."}
        )
    
    hashed_pw = hash_password(user.password)
    auto_emp_id = f"EMP-{secrets.randbelow(90000) + 10000}"
    
    # Public signup can ONLY create an EMPLOYEE role
    new_user = models.User(
        name=user.name.strip(),
        email=normalized_email,
        employee_id=auto_emp_id,
        password_hash=hashed_pw,
        role="EMPLOYEE",
        department="Engineering",
        designation="Staff",
        status="Active",
        password_status="SET",
        password_updated_at=datetime.now(timezone.utc),
        is_active=True
    )
    
    db.add(new_user)
    db.commit()
    db.refresh(new_user)
        
    return {
        "success": True,
        "message": "Account created successfully.",
        "user": schemas.UserResponse.model_validate(new_user)
    }


# ---------------------------------------------------------
# 4. ADMIN PANEL: EMPLOYEE MANAGEMENT (STRICT ADMIN ONLY)
# ---------------------------------------------------------

def _check_employee_conflicts(
    db: Session,
    *,
    employee_id: Optional[str] = None,
    name: Optional[str] = None,
    email: Optional[str] = None,
    exclude_user_id: Optional[int] = None,
) -> Dict[str, Any]:
    """Checks PostgreSQL for duplicate Employee Name, Email, or existing/previously-used Employee ID."""
    conflicts: Dict[str, Any] = {
        "employee_id_exists": False,
        "employee_id_message": None,
        "name_exists": False,
        "name_message": None,
        "email_exists": False,
        "email_message": None,
    }

    if email is not None and email.strip():
        norm_email = email.strip().lower()
        q = db.query(models.User).filter(func.lower(func.trim(models.User.email)) == norm_email)
        if exclude_user_id is not None:
            q = q.filter(models.User.id != exclude_user_id)
        if q.first():
            conflicts["email_exists"] = True
            conflicts["email_message"] = "An employee with this email already exists."

    if name is not None and name.strip():
        norm_name = name.strip().lower()
        q = db.query(models.User).filter(func.lower(func.trim(models.User.name)) == norm_name)
        if exclude_user_id is not None:
            q = q.filter(models.User.id != exclude_user_id)
        if q.first():
            conflicts["name_exists"] = True
            conflicts["name_message"] = "Employee name already exists."

    if employee_id is not None and employee_id.strip():
        norm_eid = employee_id.strip().upper()
        q = db.query(models.User).filter(
            func.upper(func.trim(models.User.employee_id)) == norm_eid
        )
        if exclude_user_id is not None:
            q = q.filter(models.User.id != exclude_user_id)
        active_dup = q.first()
        reserved_dup = db.query(models.UsedEmployeeId).filter(
            models.UsedEmployeeId.normalized_id == norm_eid
        ).first()
        # Allow a user's own current ID when editing without changing ID
        is_own_reserved = False
        if exclude_user_id is not None and not active_dup:
            own_user = db.query(models.User).filter(models.User.id == exclude_user_id).first()
            if own_user and (own_user.employee_id or "").strip().upper() == norm_eid:
                is_own_reserved = True

        if active_dup or (reserved_dup and not is_own_reserved):
            conflicts["employee_id_exists"] = True
            conflicts["employee_id_message"] = (
                "Employee ID already exists or was previously used and cannot be reused."
            )

    conflicts["available"] = not (
        conflicts["employee_id_exists"]
        or conflicts["name_exists"]
        or conflicts["email_exists"]
    )
    return conflicts


@app.post("/employees", status_code=status.HTTP_201_CREATED)
def create_employee(
    emp: schemas.EmployeeCreateRequest,
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    normalized_email = emp.email.lower().strip()
    emp_id = emp.employee_id.strip()
    emp_name = emp.name.strip()

    conflicts = _check_employee_conflicts(
        db,
        employee_id=emp_id,
        name=emp_name,
        email=normalized_email,
    )
    if conflicts["name_exists"]:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={"success": False, "field": "name", "message": conflicts["name_message"]}
        )
    if conflicts["email_exists"]:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={"success": False, "field": "email", "message": conflicts["email_message"]}
        )
    if conflicts["employee_id_exists"]:
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail={"success": False, "field": "employee_id", "message": conflicts["employee_id_message"]}
        )

    hashed_pw = hash_password(emp.password)
    join_date_str = None
    if emp.joining_date and str(emp.joining_date).strip():
        join_date_str = str(emp.joining_date).strip().split("T")[0]
    else:
        join_date_str = date.today().isoformat()

    d_lower = (emp.designation or "").lower()
    if "head" in d_lower or "hod" in d_lower:
        computed_role = "DEPARTMENT_HEAD"
    elif "lead" in d_lower or "manager" in d_lower:
        computed_role = "TEAM_LEAD"
    else:
        computed_role = "EMPLOYEE"

    new_employee = models.User(
        name=emp_name,
        email=normalized_email,
        employee_id=emp_id,
        password_hash=hashed_pw,
        role=computed_role,
        department=emp.department,
        designation=emp.designation,
        phone=emp.phone,
        salary=emp.salary or 0.0,
        joining_date=join_date_str,
        status=emp.status or "Active",
        target_hours=emp.target_hours if emp.target_hours is not None else 8.0,
        password_status="NOT SET",  # Mandatory first-login change required
        password_updated_at=None,
        is_active=True
    )

    db.add(new_employee)
    db.flush()

    # Permanently reserve this Employee ID so it can never be reused for a new employee
    norm_eid = emp_id.upper()
    if not db.query(models.UsedEmployeeId).filter(models.UsedEmployeeId.normalized_id == norm_eid).first():
        db.add(models.UsedEmployeeId(
            employee_id=emp_id,
            normalized_id=norm_eid,
            employee_name=emp_name,
        ))

    db.commit()
    db.refresh(new_employee)

    # Dispatch invite email with credentials
    try:
        send_employee_invite_email(new_employee.email, new_employee.name, new_employee.employee_id, emp.password)
    except Exception as e:
        logging.warning(f"Could not send employee invite email: {e}")

    return {
        "success": True,
        "message": "Employee created successfully and credentials sent to email.",
        "employee": schemas.UserResponse.model_validate(new_employee)
    }


@app.get("/employees", response_model=List[schemas.UserResponse])
def get_employees(
    include_admins: bool = False,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    is_admin = (current_user.role or "").upper() == "ADMIN"
    if is_admin and not include_admins:
        employees = db.query(models.User).filter(models.User.role != "ADMIN").all()
    else:
        employees = db.query(models.User).filter(models.User.is_active == True).all()

    today = datetime.now().date()
    target_year = today.year
    target_month = today.month
    _, days_in_month = calendar.monthrange(target_year, target_month)
    month_start_dt = datetime(target_year, target_month, 1, 0, 0, 0)
    month_end_dt = datetime(target_year, target_month, days_in_month, 23, 59, 59)
    start_today = datetime(today.year, today.month, today.day, 0, 0, 0)

    # 1. Office setting weekly offs
    office_setting = db.query(models.OfficeSetting).first()
    weekly_offs = [d.strip().lower() for d in (office_setting.weekly_off_days if office_setting and office_setting.weekly_off_days else "Sunday").split(",") if d.strip()]
    dept_weekly_offs_map = {}
    if office_setting and getattr(office_setting, 'department_weekly_offs', None):
        try:
            raw_map = json.loads(office_setting.department_weekly_offs)
            if isinstance(raw_map, dict):
                dept_weekly_offs_map = {str(k).strip().lower(): [d.strip().lower() for d in str(v).split(",") if d.strip()] for k, v in raw_map.items()}
        except Exception:
            dept_weekly_offs_map = {}
    full_day_names = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]

    # 2. Holidays for target month
    holidays = db.query(models.Holiday).filter(
        models.Holiday.date >= month_start_dt,
        models.Holiday.date <= month_end_dt
    ).all()
    holiday_dates = set()
    for h in holidays:
        if h.date:
            h_d = h.date.date() if hasattr(h.date, 'date') else h.date
            holiday_dates.add(h_d)

    # 3. All month attendance logs in 1 batch query
    all_month_logs = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.attendance_date >= month_start_dt,
        models.AttendanceLog.attendance_date <= month_end_dt
    ).all()
    logs_by_emp = {}
    for l in all_month_logs:
        logs_by_emp.setdefault(l.employee_id, []).append(l)

    # 4. Approved leaves in 1 batch query
    approved_leaves = db.query(models.LeaveRequest).filter(
        func.lower(models.LeaveRequest.status) == "approved"
    ).all()
    leaves_by_emp = {}
    for lr in approved_leaves:
        f_date = getattr(lr, 'from_date', None) or getattr(lr, 'start_date', None)
        t_date = getattr(lr, 'to_date', None) or getattr(lr, 'end_date', None)
        if f_date and t_date:
            curr_l = f_date.date() if hasattr(f_date, 'date') else f_date
            end_l = t_date.date() if hasattr(t_date, 'date') else t_date
            while curr_l <= end_l:
                if curr_l.year == target_year and curr_l.month == target_month:
                    leaves_by_emp.setdefault(lr.employee_id, set()).add(curr_l)
                curr_l += timedelta(days=1)

    # 5. Today's punch logs for live is_clocked_in
    today_punches = db.query(models.AttendancePunchLog).filter(
        models.AttendancePunchLog.punch_time >= start_today
    ).order_by(models.AttendancePunchLog.punch_time.asc()).all()

    latest_punch_by_emp = {}
    for p in today_punches:
        latest_punch_by_emp[p.employee_id] = p.punch_type

    res = []
    for e in employees:
        user_resp = schemas.UserResponse.model_validate(e)
        emp_id = e.employee_id or f"EMP-{e.id}"

        # Live clock-in status
        is_in = (latest_punch_by_emp.get(emp_id) == "CLOCK_IN")
        if not is_in:
            for l in logs_by_emp.get(emp_id, []):
                l_date = l.attendance_date.date() if hasattr(l.attendance_date, 'date') else l.attendance_date
                if l_date == today and l.punch_in and not l.punch_out:
                    is_in = True
                    break
        user_resp.is_clocked_in = is_in

        # Month Attendance Stats
        joining_date_val = None
        if e.joining_date:
            try:
                if isinstance(e.joining_date, str):
                    joining_date_val = datetime.fromisoformat(e.joining_date).date()
                elif hasattr(e.joining_date, 'date'):
                    joining_date_val = e.joining_date.date()
            except Exception:
                pass
        if not joining_date_val and e.created_at:
            joining_date_val = e.created_at.date() if hasattr(e.created_at, 'date') else e.created_at

        # Calculate scheduled working days in month
        start_day_num = 1
        if joining_date_val and joining_date_val.year == target_year and joining_date_val.month == target_month:
            start_day_num = max(1, joining_date_val.day)

        total_working_days = 0
        emp_dept = (getattr(e, 'department', None) or "").strip().lower()
        emp_weekly_offs = dept_weekly_offs_map.get(emp_dept, weekly_offs)
        for d in range(start_day_num, days_in_month + 1):
            curr_d = date(target_year, target_month, d)
            day_name = full_day_names[curr_d.weekday()]
            if day_name in emp_weekly_offs:
                continue
            if curr_d in holiday_dates:
                continue
            total_working_days += 1

        # Count present days
        emp_logs = logs_by_emp.get(emp_id, [])
        emp_leaves = leaves_by_emp.get(emp_id, set())

        present_days = 0.0
        for l in emp_logs:
            st = (l.status or "").upper()
            if st in ("PRESENT", "LATE", "OVERTIME", "WORKED_ON_WEEKOFF", "WORKED_ON_HOLIDAY"):
                present_days += 1.0
            elif st == "HALF_DAY":
                present_days += 0.5
            elif l.punch_in and not l.punch_out and st not in ("UNDER_HOURS", "ABSENT"):
                # Currently clocked in today
                present_days += 1.0

        # Effective working days deducts approved leaves
        approved_leave_count = len(emp_leaves)
        effective_working_days = max(1, total_working_days - approved_leave_count) if total_working_days > 0 else 0

        if getattr(e, 'status', 'Active') == 'Inactive':
            att_percentage = None
        elif effective_working_days > 0:
            att_percentage = round(min(100.0, (present_days / effective_working_days) * 100.0), 1)
        else:
            att_percentage = 100.0 if present_days > 0 else 0.0

        user_resp.attendance_percentage = att_percentage
        user_resp.present_days = present_days
        user_resp.total_working_days = total_working_days

        if not is_admin and e.id != current_user.id:
            user_resp.salary = 0.0

        res.append(user_resp)

    return res


@app.get("/employees/check-availability")
def check_employee_availability(
    employee_id: Optional[str] = None,
    name: Optional[str] = None,
    email: Optional[str] = None,
    exclude_id: Optional[int] = None,
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin),
):
    return _check_employee_conflicts(
        db,
        employee_id=employee_id,
        name=name,
        email=email,
        exclude_user_id=exclude_id,
    )


@app.get("/employees/{id}", response_model=schemas.UserResponse)
def get_employee(
    id: str,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    user_query = db.query(models.User)
    if id.isdigit():
        employee = user_query.filter(models.User.id == int(id)).first()
    else:
        employee = user_query.filter(models.User.employee_id == id).first()

    if not employee:
        raise HTTPException(status_code=404, detail={"success": False, "message": "Employee not found."})

    # Admin can view anyone, employee can only view themselves
    if current_user.role.upper() != "ADMIN" and current_user.id != employee.id:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail={"success": False, "message": "You do not have permission to view this employee."}
        )

    return schemas.UserResponse.model_validate(employee)


@app.patch("/employees/{id}", response_model=schemas.UserResponse)
def update_employee(
    id: int,
    update_data: schemas.EmployeeUpdateRequest,
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    employee = db.query(models.User).filter(models.User.id == id, models.User.role != "ADMIN").first()
    if not employee:
        raise HTTPException(status_code=404, detail={"success": False, "message": "Employee not found."})

    if update_data.name is not None:
        clean_name = update_data.name.strip()
        conflicts = _check_employee_conflicts(db, name=clean_name, exclude_user_id=id)
        if conflicts["name_exists"]:
            raise HTTPException(status_code=409, detail={"success": False, "field": "name", "message": conflicts["name_message"]})
        employee.name = clean_name
    if update_data.email is not None:
        norm_email = update_data.email.lower().strip()
        conflicts = _check_employee_conflicts(db, email=norm_email, exclude_user_id=id)
        if conflicts["email_exists"]:
            raise HTTPException(status_code=409, detail={"success": False, "field": "email", "message": conflicts["email_message"]})
        employee.email = norm_email
    if update_data.employee_id is not None:
        norm_eid = update_data.employee_id.strip()
        conflicts = _check_employee_conflicts(db, employee_id=norm_eid, exclude_user_id=id)
        if conflicts["employee_id_exists"]:
            raise HTTPException(status_code=409, detail={"success": False, "field": "employee_id", "message": conflicts["employee_id_message"]})
        employee.employee_id = norm_eid
        if norm_eid and not db.query(models.UsedEmployeeId).filter(models.UsedEmployeeId.normalized_id == norm_eid.upper()).first():
            db.add(models.UsedEmployeeId(employee_id=norm_eid, normalized_id=norm_eid.upper(), employee_name=employee.name))
    if update_data.department is not None:
        employee.department = update_data.department
    if update_data.designation is not None:
        employee.designation = update_data.designation
        d_lower = update_data.designation.lower()
        if "head" in d_lower or "hod" in d_lower:
            employee.role = "DEPARTMENT_HEAD"
        elif "lead" in d_lower or "manager" in d_lower:
            employee.role = "TEAM_LEAD"
        else:
            employee.role = "EMPLOYEE"
    if update_data.phone is not None:
        employee.phone = update_data.phone
    if update_data.salary is not None:
        employee.salary = update_data.salary
    if update_data.joining_date is not None and str(update_data.joining_date).strip():
        employee.joining_date = str(update_data.joining_date).strip().split("T")[0]
    if update_data.status is not None:
        employee.status = update_data.status
    if update_data.is_active is not None:
        employee.is_active = update_data.is_active
    if update_data.target_hours is not None:
        employee.target_hours = max(1.0, float(update_data.target_hours))
    if update_data.password is not None and update_data.password.strip():
        pwd = update_data.password.strip()
        employee.password_hash = hash_password(pwd)
        employee.password_status = "SET"
        employee.password_updated_at = datetime.now(timezone.utc)

    db.commit()
    db.refresh(employee)
    return schemas.UserResponse.model_validate(employee)


@app.post("/employees/{id}/reset-password")
def admin_reset_employee_password(
    id: int,
    request: schemas.AdminResetEmployeePasswordRequest,
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    employee = db.query(models.User).filter(models.User.id == id, models.User.role != "ADMIN").first()
    if not employee:
        raise HTTPException(status_code=404, detail={"success": False, "message": "Employee not found."})

    employee.password_hash = hash_password(request.new_password)
    employee.password_status = "NOT SET"  # Employee must change password upon next login
    employee.password_updated_at = None
    db.commit()

    # Dispatch email with new temporary credentials
    try:
        send_employee_invite_email(employee.email, employee.name, employee.employee_id or str(employee.id), request.new_password)
    except Exception as e:
        logging.warning(f"Could not send password reset notification email: {e}")

    return {
        "success": True,
        "message": f"Password reset for {employee.name}. Temporary credentials sent to employee's email."
    }


@app.delete("/employees/{id}")
def delete_employee(
    id: int,
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    employee = db.query(models.User).filter(models.User.id == id, models.User.role != "ADMIN").first()
    if not employee:
        raise HTTPException(status_code=404, detail={"success": False, "message": "Employee not found."})

    emp_id = employee.employee_id or f"EMP-{employee.id}"

    try:
        # Clean up related records in the same transaction
        db.query(models.OTP).filter(models.OTP.user_id == employee.id).delete(synchronize_session=False)
        db.query(models.AdminSession).filter(models.AdminSession.user_id == employee.id).delete(synchronize_session=False)
        db.query(models.ImpersonationSession).filter(models.ImpersonationSession.target_user_id == employee.id).delete(synchronize_session=False)
        db.query(models.PasswordAuditLog).filter(models.PasswordAuditLog.user_id == employee.id).delete(synchronize_session=False)
        db.query(models.Notification).filter((models.Notification.user_id == employee.id) | (models.Notification.employee_id == emp_id)).delete(synchronize_session=False)
        db.query(models.AttendancePunchLog).filter(models.AttendancePunchLog.employee_id == emp_id).delete(synchronize_session=False)
        db.query(models.AttendanceLog).filter(models.AttendanceLog.employee_id == emp_id).delete(synchronize_session=False)
        db.query(models.LeaveRequest).filter(models.LeaveRequest.employee_id == emp_id).delete(synchronize_session=False)
        db.query(models.AttendanceCorrection).filter(models.AttendanceCorrection.employee_id == emp_id).delete(synchronize_session=False)

        # Log security audit
        audit = models.SecurityAuditLog(
            admin_user_id=admin.id,
            target_employee_id=emp_id,
            action="EMPLOYEE_DELETED",
            details=f"Admin {admin.name} permanently deleted employee {employee.name} ({emp_id})"
        )
        db.add(audit)

        db.delete(employee)
        db.commit()
    except Exception as e:
        db.rollback()
        logging.error(f"Failed to delete employee {id}: {e}")
        raise HTTPException(
            status_code=500,
            detail={"success": False, "message": f"Database error deleting employee: {str(e)}"}
        )

    return {"success": True, "message": f"Employee {employee.name} deleted successfully."}


# ---------------------------------------------------------
# LEAVE REQUESTS MANAGEMENT (ADMIN & EMPLOYEE)
# ---------------------------------------------------------

@app.get("/admin/leave-requests", response_model=List[schemas.LeaveRequestResponse])
def get_admin_leave_requests(
    status: Optional[str] = None,
    leave_type: Optional[str] = None,
    search: Optional[str] = None,
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    query = db.query(models.LeaveRequest)

    if status and status.lower() != "all":
        query = query.filter(models.LeaveRequest.status.ilike(status))

    if leave_type and leave_type.lower() != "all":
        query = query.filter(models.LeaveRequest.leave_type.ilike(leave_type))

    if search and search.strip():
        term = f"%{search.strip()}%"
        query = query.filter(
            (models.LeaveRequest.employee_name.ilike(term)) |
            (models.LeaveRequest.employee_id.ilike(term)) |
            (models.LeaveRequest.reason.ilike(term))
        )

    leaves = query.order_by(models.LeaveRequest.applied_on.desc()).all()
    return leaves


@app.get("/admin/leave-requests/{id}", response_model=schemas.LeaveRequestResponse)
def get_admin_leave_request_detail(
    id: int,
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    leave = db.query(models.LeaveRequest).filter(models.LeaveRequest.id == id).first()
    if not leave:
        raise HTTPException(status_code=404, detail="Leave request not found.")
    return leave


@app.put("/admin/leave-requests/{id}/approve", response_model=schemas.LeaveRequestResponse)
def approve_leave_request(
    id: int,
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    leave = db.query(models.LeaveRequest).filter(models.LeaveRequest.id == id).first()
    if not leave:
        raise HTTPException(status_code=404, detail="Leave request not found.")

    leave.status = "Approved"
    leave.reviewed_by = admin.name
    leave.reviewed_at = datetime.now(timezone.utc)
    leave.rejection_reason = None

    # Create notification for employee with deduplication
    try:
        from_str = leave.from_date.strftime('%d %b')
        to_str = leave.to_date.strftime('%d %b')
        existing_notif = db.query(models.Notification).filter(
            models.Notification.employee_id == leave.employee_id,
            models.Notification.entity_type == "leave",
            models.Notification.entity_id == str(leave.id),
            models.Notification.title == "Leave Request Approved"
        ).first()
        if not existing_notif:
            notif = models.Notification(
                employee_id=leave.employee_id,
                title="Leave Request Approved",
                message=f"Your {leave.leave_type} application ({from_str} to {to_str}, {leave.total_days} days) has been approved by {admin.name}.",
                type="LEAVE",
                entity_type="leave",
                entity_id=str(leave.id)
            )
            db.add(notif)
    except Exception as e:
        logging.warning(f"Could not create approval notification: {e}")

    db.commit()
    db.refresh(leave)
    return leave


@app.put("/admin/leave-requests/{id}/reject", response_model=schemas.LeaveRequestResponse)
def reject_leave_request(
    id: int,
    payload: schemas.LeaveRejectRequest,
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    leave = db.query(models.LeaveRequest).filter(models.LeaveRequest.id == id).first()
    if not leave:
        raise HTTPException(status_code=404, detail="Leave request not found.")

    leave.status = "Rejected"
    leave.reviewed_by = admin.name
    leave.reviewed_at = datetime.now(timezone.utc)
    leave.rejection_reason = payload.rejection_reason

    # Create notification for employee with deduplication
    try:
        from_str = leave.from_date.strftime('%d %b')
        to_str = leave.to_date.strftime('%d %b')
        reason_text = f" Reason: {payload.rejection_reason}" if payload.rejection_reason else ""
        existing_notif = db.query(models.Notification).filter(
            models.Notification.employee_id == leave.employee_id,
            models.Notification.entity_type == "leave",
            models.Notification.entity_id == str(leave.id),
            models.Notification.title == "Leave Request Rejected"
        ).first()
        if not existing_notif:
            notif = models.Notification(
                employee_id=leave.employee_id,
                title="Leave Request Rejected",
                message=f"Your {leave.leave_type} application ({from_str} to {to_str}) was rejected by {admin.name}.{reason_text}",
                type="LEAVE",
                entity_type="leave",
                entity_id=str(leave.id)
            )
            db.add(notif)
    except Exception as e:
        logging.warning(f"Could not create rejection notification: {e}")

    db.commit()
    db.refresh(leave)
    return leave


@app.post("/employee/leave-requests", response_model=schemas.LeaveRequestResponse)
def create_employee_leave_request(
    payload: schemas.LeaveRequestCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_employee)
):
    if payload.from_date > payload.to_date:
        raise HTTPException(status_code=400, detail="From Date cannot be after To Date.")

    emp_id = current_user.employee_id or str(current_user.id)
    emp_name = current_user.name

    # Check for overlapping pending or approved leave requests
    overlap = db.query(models.LeaveRequest).filter(
        models.LeaveRequest.employee_id == emp_id,
        models.LeaveRequest.status.in_(["Pending", "Approved"]),
        models.LeaveRequest.from_date <= payload.to_date,
        models.LeaveRequest.to_date >= payload.from_date
    ).first()
    if overlap:
        from_str = overlap.from_date.strftime('%d %b %Y')
        to_str = overlap.to_date.strftime('%d %b %Y')
        raise HTTPException(
            status_code=400,
            detail=f"You already have a {overlap.status} leave ({overlap.leave_type}) overlapping these dates ({from_str} to {to_str})."
        )

    new_leave = models.LeaveRequest(
        employee_id=emp_id,
        employee_name=emp_name,
        leave_type=payload.leave_type,
        from_date=payload.from_date,
        to_date=payload.to_date,
        total_days=payload.total_days,
        reason=payload.reason,
        status="Pending",
        applied_on=datetime.now(timezone.utc)
    )
    db.add(new_leave)
    db.commit()
    db.refresh(new_leave)

    # In-app notification for Admin
    try:
        from_str = payload.from_date.strftime('%d %b')
        to_str = payload.to_date.strftime('%d %b')
        notif = models.Notification(
            title="New Leave Request",
            message=f"{emp_name} applied for {payload.leave_type} ({from_str} to {to_str}, {payload.total_days} days).",
            type="LEAVE",
            entity_type="leave",
            entity_id=str(new_leave.id)
        )
        db.add(notif)
        db.commit()
    except Exception as e:
        logging.warning(f"Could not create admin notification for leave: {e}")

    return new_leave


@app.get("/employee/leave-requests", response_model=List[schemas.LeaveRequestResponse])
def get_employee_leave_requests(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_employee)
):
    emp_id = current_user.employee_id or str(current_user.id)
    leaves = db.query(models.LeaveRequest).filter(
        models.LeaveRequest.employee_id == emp_id
    ).order_by(models.LeaveRequest.applied_on.desc()).all()
    return leaves


@app.put("/employee/leave-requests/{id}", response_model=schemas.LeaveRequestResponse)
def update_employee_leave_request(
    id: int,
    payload: schemas.LeaveRequestCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_employee)
):
    if payload.from_date > payload.to_date:
        raise HTTPException(status_code=400, detail="From Date cannot be after To Date.")

    emp_id = current_user.employee_id or str(current_user.id)
    leave = db.query(models.LeaveRequest).filter(
        models.LeaveRequest.id == id,
        models.LeaveRequest.employee_id == emp_id
    ).first()
    if not leave:
        raise HTTPException(status_code=404, detail="Leave request not found")
    if leave.status != "Pending":
        raise HTTPException(status_code=400, detail="Cannot edit a leave request that is already approved or rejected")

    # Check for overlapping pending or approved leave requests (excluding current request)
    overlap = db.query(models.LeaveRequest).filter(
        models.LeaveRequest.employee_id == emp_id,
        models.LeaveRequest.id != id,
        models.LeaveRequest.status.in_(["Pending", "Approved"]),
        models.LeaveRequest.from_date <= payload.to_date,
        models.LeaveRequest.to_date >= payload.from_date
    ).first()
    if overlap:
        from_str = overlap.from_date.strftime('%d %b %Y')
        to_str = overlap.to_date.strftime('%d %b %Y')
        raise HTTPException(
            status_code=400,
            detail=f"This update conflicts with an existing {overlap.status} leave ({overlap.leave_type}) from {from_str} to {to_str}."
        )

    leave.leave_type = payload.leave_type
    leave.from_date = payload.from_date
    leave.to_date = payload.to_date
    leave.total_days = payload.total_days
    leave.reason = payload.reason
    db.commit()
    db.refresh(leave)
    return leave


@app.delete("/employee/leave-requests/{id}")
def delete_employee_leave_request(
    id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_employee)
):
    emp_id = current_user.employee_id or str(current_user.id)
    leave = db.query(models.LeaveRequest).filter(
        models.LeaveRequest.id == id,
        models.LeaveRequest.employee_id == emp_id
    ).first()
    if not leave:
        raise HTTPException(status_code=404, detail="Leave request not found")
    if leave.status != "Pending":
        raise HTTPException(status_code=400, detail="Cannot withdraw a leave request that is already approved or rejected")
    db.delete(leave)
    db.commit()
    return {"message": "Leave request withdrawn successfully"}


# ─── Leave Types Management ──────────────────────────────────────────────────
DEFAULT_LEAVE_TYPES = [
    {"name": "Casual Leave", "code": "CL", "is_default": True, "is_active": True, "description": "Paid leave (No salary cut) — Personal work, family work, or short planned leave."},
    {"name": "Sick Leave", "code": "SL", "is_default": True, "is_active": True, "description": "Paid leave (No salary cut) — Illness, doctor visit, or health-related reason."},
    {"name": "Earned Leave", "code": "EL", "is_default": True, "is_active": True, "description": "Paid leave (No salary cut) — Leave earned from working days for planned vacations or longer time off."},
    {"name": "Emergency Leave", "code": "EML", "is_default": True, "is_active": True, "description": "Paid leave (No salary cut) — Urgent family, medical, or unforeseen emergency."},
    {"name": "Unpaid Leave", "code": "LWP", "is_default": True, "is_active": True, "description": "Unpaid (Salary deducted) — Leave Without Pay; daily rate is deducted per day in payroll."}
]

def _get_custom_leave_types(db: Session) -> List[Dict[str, Any]]:
    setting = db.query(models.AppSetting).filter(models.AppSetting.key == "custom_leave_types").first()
    if not setting or not setting.value:
        return []
    try:
        return json.loads(setting.value)
    except Exception:
        return []

def _save_custom_leave_types(db: Session, custom_types: List[Dict[str, Any]]):
    setting = db.query(models.AppSetting).filter(models.AppSetting.key == "custom_leave_types").first()
    if not setting:
        setting = models.AppSetting(key="custom_leave_types", value=json.dumps(custom_types))
        db.add(setting)
    else:
        setting.value = json.dumps(custom_types)
    db.commit()

@app.get("/admin/leave-types", response_model=List[schemas.LeaveTypeItem])
def get_admin_leave_types(
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    custom = _get_custom_leave_types(db)
    return DEFAULT_LEAVE_TYPES + custom

@app.post("/admin/leave-types", response_model=schemas.LeaveTypeItem)
def create_custom_leave_type(
    payload: schemas.LeaveTypeCreate,
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    name = payload.name.strip()
    if not name:
        raise HTTPException(status_code=400, detail="Leave type name cannot be empty")
    
    for d in DEFAULT_LEAVE_TYPES:
        if d["name"].lower() == name.lower():
            raise HTTPException(status_code=400, detail=f"'{name}' is a system default leave type.")
    
    custom = _get_custom_leave_types(db)
    for c in custom:
        if c["name"].lower() == name.lower():
            raise HTTPException(status_code=400, detail=f"Leave type '{name}' already exists.")
    
    code = payload.code.strip().upper() if (payload.code and payload.code.strip()) else name[:3].upper()
    new_item = {
        "name": name,
        "code": code,
        "is_default": False,
        "is_active": True,
        "description": payload.description or ""
    }
    custom.append(new_item)
    _save_custom_leave_types(db, custom)
    return new_item

@app.put("/admin/leave-types/{name}", response_model=schemas.LeaveTypeItem)
def update_custom_leave_type(
    name: str,
    payload: schemas.LeaveTypeUpdate,
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    for d in DEFAULT_LEAVE_TYPES:
        if d["name"].lower() == name.lower():
            raise HTTPException(status_code=400, detail="Cannot modify system default leave types.")
    
    custom = _get_custom_leave_types(db)
    target = None
    for c in custom:
        if c["name"].lower() == name.lower():
            target = c
            break
    if not target:
        raise HTTPException(status_code=404, detail=f"Custom leave type '{name}' not found.")
    
    if payload.name and payload.name.strip() and payload.name.strip().lower() != name.lower():
        new_name = payload.name.strip()
        for d in DEFAULT_LEAVE_TYPES:
            if d["name"].lower() == new_name.lower():
                raise HTTPException(status_code=400, detail=f"'{new_name}' conflicts with a system default leave type.")
        for c in custom:
            if c != target and c["name"].lower() == new_name.lower():
                raise HTTPException(status_code=400, detail=f"Leave type '{new_name}' already exists.")
        target["name"] = new_name
    
    if payload.code is not None and payload.code.strip():
        target["code"] = payload.code.strip().upper()
    if payload.description is not None:
        target["description"] = payload.description.strip()
    if payload.is_active is not None:
        target["is_active"] = payload.is_active
    
    _save_custom_leave_types(db, custom)
    return target

@app.delete("/admin/leave-types/{name}")
def delete_custom_leave_type(
    name: str,
    db: Session = Depends(get_db),
    admin: models.User = Depends(require_admin)
):
    for d in DEFAULT_LEAVE_TYPES:
        if d["name"].lower() == name.lower():
            raise HTTPException(status_code=400, detail="System default leave types cannot be deleted.")
    
    custom = _get_custom_leave_types(db)
    target = None
    for c in custom:
        if c["name"].lower() == name.lower():
            target = c
            break
    if not target:
        raise HTTPException(status_code=404, detail=f"Custom leave type '{name}' not found.")
    
    # Check if used in leave_requests
    used_count = db.query(models.LeaveRequest).filter(
        func.lower(models.LeaveRequest.leave_type) == name.lower()
    ).count()
    if used_count > 0:
        raise HTTPException(
            status_code=400,
            detail=f"Cannot delete '{name}' because it has {used_count} historical leave record(s). Please deactivate/disable it instead."
        )
    
    custom = [c for c in custom if c["name"].lower() != name.lower()]
    _save_custom_leave_types(db, custom)
    return {"message": f"Custom leave type '{name}' deleted successfully."}

@app.get("/employee/leave-types", response_model=List[schemas.LeaveTypeItem])
def get_employee_leave_types(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_employee)
):
    custom = _get_custom_leave_types(db)
    active_custom = [c for c in custom if c.get("is_active", True)]
    return DEFAULT_LEAVE_TYPES + active_custom


def _compute_employee_leave_balance_data(
    db: Session,
    emp_user: models.User,
    target_year: int,
    target_month: int,
) -> Dict[str, Any]:
    """Computes monthly paid/unpaid leave balance with Jan-Dec carry-forward, sandwich rule, and admin adjustments."""
    office_setting = db.query(models.OfficeSetting).first()
    monthly_quota = float(getattr(office_setting, "default_paid_leaves", 2.0) or 2.0)
    carry_forward = bool(getattr(office_setting, "carry_forward_leaves", True))
    sandwich_enabled = bool(getattr(office_setting, "sandwich_leave_enabled", True))
    weekly_offs_raw = [
        d.strip().lower()
        for d in (getattr(office_setting, "weekly_off_days", None) or "Sunday").split(",")
        if d.strip()
    ]
    dept_weekly_offs_map = {}
    if office_setting and getattr(office_setting, 'department_weekly_offs', None):
        try:
            raw_map = json.loads(office_setting.department_weekly_offs)
            if isinstance(raw_map, dict):
                dept_weekly_offs_map = {str(k).strip().lower(): [d.strip().lower() for d in str(v).split(",") if d.strip()] for k, v in raw_map.items()}
        except Exception:
            dept_weekly_offs_map = {}

    weekday_map = {
        "monday": 0, "tuesday": 1, "wednesday": 2, "thursday": 3,
        "friday": 4, "saturday": 5, "sunday": 6,
    }
    emp_dept = (getattr(emp_user, 'department', None) or "").strip().lower()
    emp_weekly_offs_raw = dept_weekly_offs_map.get(emp_dept, weekly_offs_raw)
    weekly_off_nums = {weekday_map[d] for d in emp_weekly_offs_raw if d in weekday_map}
    if not weekly_off_nums:
        weekly_off_nums = {6}  # Sunday default

    emp_id = emp_user.employee_id or str(emp_user.id)
    leaves = db.query(models.LeaveRequest).filter(
        models.LeaveRequest.employee_id == emp_id
    ).all()

    adjustments = db.query(models.LeaveAdjustment).filter(
        models.LeaveAdjustment.employee_id == emp_id,
        models.LeaveAdjustment.year == target_year,
    ).order_by(models.LeaveAdjustment.created_at.desc()).all()

    holidays = db.query(models.Holiday).filter(
        models.Holiday.date >= datetime(target_year, 1, 1),
        models.Holiday.date <= datetime(target_year, 12, 31, 23, 59, 59),
    ).all()
    holiday_dates = {
        (h.date.date() if hasattr(h.date, "date") else h.date)
        for h in holidays if h.date
    }

    def _is_off_day(d: date) -> bool:
        return d.weekday() in weekly_off_nums or d in holiday_dates

    def _is_unpaid(lt: Optional[str]) -> bool:
        val = (lt or "").strip().lower()
        return "unpaid" in val or val == "lwp"

    def _clamped_days_in_month(lr: models.LeaveRequest, y: int, m: int) -> float:
        if not lr.from_date or not lr.to_date:
            return 0.0
        _, dim = calendar.monthrange(y, m)
        ms = date(y, m, 1)
        me = date(y, m, dim)
        fd = lr.from_date.date() if hasattr(lr.from_date, "date") else lr.from_date
        td = lr.to_date.date() if hasattr(lr.to_date, "date") else lr.to_date
        cs = max(fd, ms)
        ce = min(td, me)
        if cs > ce:
            return 0.0
        return float((ce - cs).days + 1)

    # Build day-level map of approved leaves in target_year (+/- 7 days for cross-year boundary)
    approved_day_unpaid: Dict[date, bool] = {}
    for lr in leaves:
        if (lr.status or "").strip().lower() != "approved":
            continue
        if not lr.from_date or not lr.to_date:
            continue
        fd = lr.from_date.date() if hasattr(lr.from_date, "date") else lr.from_date
        td = lr.to_date.date() if hasattr(lr.to_date, "date") else lr.to_date
        cur = fd
        unpaid_flag = _is_unpaid(lr.leave_type)
        while cur <= td:
            # If any approved leave on that day is unpaid, treat day as unpaid
            approved_day_unpaid[cur] = approved_day_unpaid.get(cur, False) or unpaid_flag
            cur = date.fromordinal(cur.toordinal() + 1)

    # Detect sandwiched off-days:
    # 1) Bridged off-days between two separate approved leave blocks (not already inside from_date..to_date)
    # 2) Off-days already inside a multi-day approved leave (counted for visibility without double-counting)
    extra_sandwich_by_month: Dict[int, tuple[float, float]] = {}  # month -> (extra_paid, extra_unpaid)
    total_sandwich_in_target = 0.0
    if sandwich_enabled and approved_day_unpaid:
        # Check every off-day in target_year
        y_start = date(target_year, 1, 1)
        y_end = date(target_year, 12, 31)
        cur = y_start
        while cur <= y_end:
            if cur in approved_day_unpaid and _is_off_day(cur):
                if cur.month == target_month:
                    total_sandwich_in_target += 1.0
                cur = date.fromordinal(cur.toordinal() + 1)
                continue
            if _is_off_day(cur) and cur not in approved_day_unpaid:
                # Expand contiguous off-day block
                block_start = cur
                block_end = cur
                while True:
                    nxt = date.fromordinal(block_end.toordinal() + 1)
                    if nxt <= date(target_year + 1, 1, 7) and _is_off_day(nxt) and nxt not in approved_day_unpaid:
                        block_end = nxt
                    else:
                        break
                before_day = date.fromordinal(block_start.toordinal() - 1)
                after_day = date.fromordinal(block_end.toordinal() + 1)
                if before_day in approved_day_unpaid and after_day in approved_day_unpaid:
                    is_sandwiched_unpaid = approved_day_unpaid[before_day] or approved_day_unpaid[after_day]
                    d_iter = block_start
                    while d_iter <= block_end:
                        if d_iter.year == target_year:
                            ep, eu = extra_sandwich_by_month.get(d_iter.month, (0.0, 0.0))
                            if is_sandwiched_unpaid:
                                extra_sandwich_by_month[d_iter.month] = (ep, eu + 1.0)
                            else:
                                extra_sandwich_by_month[d_iter.month] = (ep + 1.0, eu)
                            if d_iter.month == target_month:
                                total_sandwich_in_target += 1.0
                        d_iter = date.fromordinal(d_iter.toordinal() + 1)
                cur = date.fromordinal(block_end.toordinal() + 1)
                continue
            cur = date.fromordinal(cur.toordinal() + 1)

    paid_used = 0.0
    unpaid_used = 0.0
    pending_days = 0.0
    usage_by_type: Dict[str, float] = {
        "casual": 0.0,
        "sick": 0.0,
        "earned": 0.0,
        "emergency": 0.0,
        "unpaid": 0.0,
    }

    for lr in leaves:
        days = _clamped_days_in_month(lr, target_year, target_month)
        if days <= 0:
            continue
        status_norm = (lr.status or "").strip().lower()
        if status_norm == "pending":
            pending_days += days
            continue
        if status_norm != "approved":
            continue

        lt = (lr.leave_type or "").strip()
        lt_low = lt.lower()
        if _is_unpaid(lt):
            unpaid_used += days
            usage_by_type["unpaid"] += days
        else:
            paid_used += days
            if "casual" in lt_low:
                usage_by_type["casual"] += days
            elif "sick" in lt_low:
                usage_by_type["sick"] += days
            elif "earned" in lt_low or "privilege" in lt_low:
                usage_by_type["earned"] += days
            elif "emergency" in lt_low:
                usage_by_type["emergency"] += days

    # Add any newly bridged sandwich days in target_month
    extra_sw_paid, extra_sw_unpaid = extra_sandwich_by_month.get(target_month, (0.0, 0.0))
    paid_used += extra_sw_paid
    unpaid_used += extra_sw_unpaid
    if extra_sw_unpaid > 0:
        usage_by_type["unpaid"] += extra_sw_unpaid

    # Admin adjustments for target_month
    target_month_adjs = [a for a in adjustments if a.month == target_month]
    admin_adjusted_days = sum(float(a.days or 0.0) for a in target_month_adjs)

    # Carry-forward calculation across Jan -> target_month (12-month Jan-Dec cycle, resets Jan 1)
    carried_forward_days = 0.0
    if carry_forward and target_month > 1:
        join_month = 1
        if emp_user.joining_date:
            try:
                jd = datetime.fromisoformat(str(emp_user.joining_date).split("T")[0]).date()
                if jd.year == target_year:
                    join_month = jd.month
                elif jd.year > target_year:
                    join_month = target_month + 1
            except Exception:
                pass
        accumulated = 0.0
        for pm in range(join_month, target_month):
            prior_paid = extra_sandwich_by_month.get(pm, (0.0, 0.0))[0]
            for lr in leaves:
                if (lr.status or "").strip().lower() == "approved" and not _is_unpaid(lr.leave_type):
                    prior_paid += _clamped_days_in_month(lr, target_year, pm)
            prior_adj = sum(float(a.days or 0.0) for a in adjustments if a.month == pm)
            accumulated = max(0.0, accumulated + monthly_quota + prior_adj - prior_paid)
        carried_forward_days = round(accumulated, 1)

    total_paid_allowance = max(0.0, round(monthly_quota + carried_forward_days + admin_adjusted_days, 1))
    paid_remaining = round(max(0.0, total_paid_allowance - paid_used), 1)
    exceeded_paid_days = round(max(0.0, paid_used - total_paid_allowance), 1)

    return {
        "year": target_year,
        "month": target_month,
        "monthly_paid_quota": round(monthly_quota, 1),
        "carried_forward_days": carried_forward_days,
        "admin_adjusted_days": round(admin_adjusted_days, 1),
        "admin_adjustments": [
            {
                "id": a.id,
                "days": round(float(a.days or 0.0), 1),
                "reason": a.reason,
                "adjusted_by": a.adjusted_by,
                "created_at": a.created_at.isoformat() if a.created_at else None,
            }
            for a in target_month_adjs
        ],
        "carry_forward_enabled": carry_forward,
        "sandwich_leave_enabled": sandwich_enabled,
        "sandwich_days": round(total_sandwich_in_target, 1),
        "extra_sandwich_days": round(extra_sw_paid + extra_sw_unpaid, 1),
        "total_paid_allowance": total_paid_allowance,
        "paid_used": round(paid_used, 1),
        "paid_remaining": paid_remaining,
        "unpaid_used": round(unpaid_used, 1),
        "exceeded_paid_days": exceeded_paid_days,
        "pending_days": round(pending_days, 1),
        "usage_by_type": usage_by_type,
    }


@app.get("/employee/leave-balance")
def get_employee_leave_balance(
    year: Optional[int] = None,
    month: Optional[int] = None,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(require_employee)
):
    """Returns authoritative paid/unpaid leave balance & monthly usage from PostgreSQL."""
    today = datetime.now().date()
    target_year = year or today.year
    target_month = month or today.month
    return _compute_employee_leave_balance_data(db, current_user, target_year, target_month)


@app.get("/admin/leaves/adjustments")
def get_admin_leave_adjustments(
    employee_id: Optional[str] = None,
    year: Optional[int] = None,
    month: Optional[int] = None,
    db: Session = Depends(get_db),
    current_admin: models.User = Depends(require_admin),
):
    query = db.query(models.LeaveAdjustment)
    if employee_id:
        query = query.filter(models.LeaveAdjustment.employee_id == employee_id)
    if year:
        query = query.filter(models.LeaveAdjustment.year == year)
    if month:
        query = query.filter(models.LeaveAdjustment.month == month)
    rows = query.order_by(models.LeaveAdjustment.created_at.desc()).all()
    return [
        {
            "id": r.id,
            "employee_id": r.employee_id,
            "year": r.year,
            "month": r.month,
            "days": round(float(r.days or 0.0), 1),
            "reason": r.reason,
            "adjusted_by": r.adjusted_by,
            "created_at": r.created_at.isoformat() if r.created_at else None,
        }
        for r in rows
    ]


@app.post("/admin/leaves/adjustments")
async def create_admin_leave_adjustment(
    payload: schemas.LeaveAdjustmentCreate,
    db: Session = Depends(get_db),
    current_admin: models.User = Depends(require_admin),
):
    if payload.days == 0:
        raise HTTPException(status_code=400, detail="Adjustment days cannot be 0.")
    if not payload.reason.strip():
        raise HTTPException(status_code=400, detail="Reason is required.")
    if payload.month < 1 or payload.month > 12:
        raise HTTPException(status_code=400, detail="Month must be between 1 and 12.")

    emp = db.query(models.User).filter(models.User.employee_id == payload.employee_id).first()
    if not emp:
        raise HTTPException(status_code=404, detail="Employee not found.")

    adj = models.LeaveAdjustment(
        id=str(uuid.uuid4()),
        employee_id=payload.employee_id,
        year=payload.year,
        month=payload.month,
        days=float(payload.days),
        reason=payload.reason.strip(),
        adjusted_by=current_admin.email or current_admin.full_name or "Admin",
    )
    db.add(adj)

    sign = "+" if payload.days > 0 else ""
    month_name = calendar.month_abbr[payload.month]
    action_word = "added" if payload.days > 0 else "deducted"
    notif = models.Notification(
        user_id=emp.id,
        employee_id=emp.employee_id,
        title="Leave Balance Adjusted by Admin",
        message=f"Admin {action_word} {sign}{payload.days:g} paid leave day(s) for {month_name} {payload.year}. Reason: {payload.reason.strip()}",
        type="LEAVE",
        entity_type="leave",
        entity_id=adj.id,
    )
    db.add(notif)
    db.commit()
    db.refresh(adj)

    try:
        await sync_ws_manager.broadcast({
            "type": "sync",
            "domain": "leaves",
            "event": "leave_balance_updated",
            "employee_id": payload.employee_id,
        })
    except Exception:
        pass
    return {
        "id": adj.id,
        "employee_id": adj.employee_id,
        "year": adj.year,
        "month": adj.month,
        "days": round(float(adj.days), 1),
        "reason": adj.reason,
        "adjusted_by": adj.adjusted_by,
        "created_at": adj.created_at.isoformat() if adj.created_at else None,
    }


@app.delete("/admin/leaves/adjustments/{adj_id}")
async def delete_admin_leave_adjustment(
    adj_id: str,
    db: Session = Depends(get_db),
    current_admin: models.User = Depends(require_admin),
):
    adj = db.query(models.LeaveAdjustment).filter(models.LeaveAdjustment.id == adj_id).first()
    if not adj:
        raise HTTPException(status_code=404, detail="Adjustment not found.")
    emp_id = adj.employee_id
    db.delete(adj)
    db.commit()
    try:
        await sync_ws_manager.broadcast({
            "type": "sync",
            "domain": "leaves",
            "event": "leave_balance_updated",
            "employee_id": emp_id,
        })
    except Exception:
        pass
    return {"message": "Leave adjustment removed."}


# ---------------------------------------------------------
# ADMIN STEP-UP VERIFICATION, EMPLOYEE SECURITY & IMPERSONATION
# ---------------------------------------------------------

@app.post("/admin/security/step-up/initiate")
def initiate_admin_step_up(
    request: schemas.AdminStepUpRequest,
    current_admin: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    """
    Triggers an OTP sent strictly to the authenticated Admin's registered email.
    """
    _generate_and_send_otp(db, current_admin, otp_type="ADMIN_SECURITY")
    return {
        "success": True,
        "message": "Security verification code sent to your registered admin email.",
        "admin_email": current_admin.email
    }


@app.post("/admin/security/step-up/verify", response_model=schemas.AdminStepUpResponse)
def verify_admin_step_up(
    request: schemas.AdminStepUpVerifyRequest,
    current_admin: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    """
    Verifies Admin's OTP and returns a short-lived step-up token for sensitive security operations.
    """
    _verify_otp_logic(db, current_admin.email, request.otp, "ADMIN_SECURITY")

    # Record security audit log
    audit = models.SecurityAuditLog(
        admin_user_id=current_admin.id,
        action="ADMIN_SECURITY_VERIFIED",
        details=f"Admin verified step-up credentials for {request.action}",
    )
    db.add(audit)
    db.commit()

    step_up_token = create_step_up_token(current_admin.id, action=request.action)
    return {
        "success": True,
        "message": "Admin identity verified successfully.",
        "step_up_token": step_up_token
    }


@app.get("/admin/employees/security-summary", response_model=List[schemas.EmployeeSecurityDetailResponse])
def get_employee_security_summary(
    current_admin: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    """
    Returns security details for all employees (status, last login, password status, last changed date).
    Admin never sees plaintext password or hashes.
    """
    employees = db.query(models.User).filter(models.User.role != "ADMIN").order_by(models.User.name.asc()).all()
    results = []
    for emp in employees:
        results.append(schemas.EmployeeSecurityDetailResponse(
            id=emp.id,
            employee_id=emp.employee_id or f"EMP-{emp.id}",
            name=emp.name,
            email=emp.email,
            department=emp.department,
            designation=emp.designation,
            status=emp.status,
            password_status=emp.password_status,
            password_updated_at=emp.password_updated_at,
            password_changed_by=emp.password_changed_by,
            last_login_at=emp.last_login_at,
            created_at=emp.created_at,
            dob=emp.dob,
            about=emp.about,
            joining_date=emp.joining_date,
            profile_image_url=emp.profile_image_url,
            skills=emp.skills,
            social_linkedin=emp.social_linkedin,
            social_github=emp.social_github,
            social_instagram=emp.social_instagram,
        ))
    return results


@app.post("/admin/employees/{employee_id}/impersonate", response_model=schemas.ImpersonationTokenResponse)
def impersonate_employee(
    employee_id: str,
    req_body: Optional[dict] = None,
    current_admin: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    """
    Creates a secure temporary impersonation session for the Admin to view Employee view.
    """
    # Find employee by employee_id or string id
    employee = db.query(models.User).filter(
        (models.User.employee_id == employee_id) | (models.User.id == int(employee_id) if employee_id.isdigit() else False)
    ).first()

    if not employee or employee.role.upper() == "ADMIN":
        raise HTTPException(
            status_code=404,
            detail={"success": False, "message": "Employee not found."}
        )

    # Generate unique impersonation session
    imp_session_id = secrets.token_urlsafe(32)
    now = datetime.now(timezone.utc)
    expires = now + timedelta(hours=2)

    imp_session = models.ImpersonationSession(
        original_admin_id=current_admin.id,
        target_user_id=employee.id,
        target_employee_id=employee.employee_id or f"EMP-{employee.id}",
        session_id=imp_session_id,
        is_active=True,
        started_at=now,
        expires_at=expires
    )
    db.add(imp_session)

    # Log security audit
    audit = models.SecurityAuditLog(
        admin_user_id=current_admin.id,
        target_employee_id=employee.employee_id or f"EMP-{employee.id}",
        action="EMPLOYEE_IMPERSONATION_STARTED",
        details=f"Admin {current_admin.name} started impersonation session for {employee.name} ({employee.employee_id})"
    )
    db.add(audit)
    db.commit()

    token = create_impersonation_token(current_admin.id, employee, imp_session_id)
    return {
        "success": True,
        "message": f"Impersonation session established for {employee.name}.",
        "access_token": token,
        "token_type": "bearer",
        "is_impersonation": True,
        "original_admin_id": current_admin.id,
        "target_user": schemas.UserResponse.model_validate(employee),
        "session_id": imp_session_id
    }


@app.post("/admin/impersonation/exit")
def exit_impersonation(
    credentials: HTTPAuthorizationCredentials = Depends(security_scheme),
    db: Session = Depends(get_db)
):
    """
    Safely terminates an active employee impersonation session.
    """
    token = credentials.credentials
    payload = get_token_payload(token)
    if not payload or not payload.get("is_impersonation"):
        return {"success": True, "message": "No active impersonation session found."}

    session_id = payload.get("session_id")
    admin_id = payload.get("original_admin_id")
    target_emp_id = payload.get("target_employee_id")

    if session_id:
        db.query(models.ImpersonationSession).filter(
            models.ImpersonationSession.session_id == session_id
        ).update({
            "is_active": False,
            "ended_at": datetime.now(timezone.utc)
        }, synchronize_session=False)

        # Log security audit
        if admin_id:
            audit = models.SecurityAuditLog(
                admin_user_id=int(admin_id),
                target_employee_id=target_emp_id,
                action="EMPLOYEE_IMPERSONATION_ENDED",
                details="Admin exited employee view and terminated impersonation session."
            )
            db.add(audit)
        db.commit()

    return {"success": True, "message": "Impersonation session terminated successfully."}


@app.get("/admin/employees/{employee_id}/audit-logs")
def get_employee_audit_logs(
    employee_id: str,
    current_admin: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    """
    Returns security and password audit history for an employee.
    """
    employee = db.query(models.User).filter(
        (models.User.employee_id == employee_id) | (models.User.id == int(employee_id) if employee_id.isdigit() else False)
    ).first()

    if not employee:
        raise HTTPException(status_code=404, detail={"success": False, "message": "Employee not found."})

    password_logs = db.query(models.PasswordAuditLog).filter(
        models.PasswordAuditLog.user_id == employee.id
    ).order_by(models.PasswordAuditLog.created_at.desc()).limit(20).all()

    security_logs = db.query(models.SecurityAuditLog).filter(
        models.SecurityAuditLog.target_employee_id == (employee.employee_id or f"EMP-{employee.id}")
    ).order_by(models.SecurityAuditLog.created_at.desc()).limit(20).all()

    return {
        "employee_id": employee.employee_id or f"EMP-{employee.id}",
        "employee_name": employee.name,
        "password_status": employee.password_status,
        "password_updated_at": employee.password_updated_at,
        "password_changed_by": employee.password_changed_by,
        "password_logs": [schemas.PasswordAuditLogResponse.model_validate(p) for p in password_logs],
        "security_logs": [schemas.SecurityAuditLogResponse.model_validate(s) for s in security_logs]
    }


# ---------------------------------------------------------
# OFFICE TIMINGS & OVERTIME RULES SETTINGS ENDPOINTS
# ---------------------------------------------------------
def _get_active_office_settings(db: Session) -> models.OfficeSetting:
    setting = db.query(models.OfficeSetting).first()
    if not setting:
        setting = models.OfficeSetting(
            work_day_start="09:00",
            work_day_end="18:00",
            late_grace_minutes=15,
            half_day_minimum_hours=4.0,
            weekly_off_days="Sunday",
            overtime_enabled=True,
            weekoff_overtime_enabled=True
        )
        db.add(setting)
        db.commit()
        db.refresh(setting)
    return setting

@app.get("/admin/settings/office-timings", response_model=schemas.OfficeSettingResponse)
def get_admin_office_timings(
    db: Session = Depends(get_db),
    current_admin: models.User = Depends(require_admin)
):
    """
    Get active office timing and overtime configuration stored in PostgreSQL.
    """
    return _get_active_office_settings(db)

@app.put("/admin/settings/office-timings", response_model=schemas.OfficeSettingResponse)
def update_admin_office_timings(
    payload: schemas.OfficeSettingUpdateRequest,
    db: Session = Depends(get_db),
    current_admin: models.User = Depends(require_admin)
):
    """
    Update office timing and overtime configuration in PostgreSQL.
    """
    setting = _get_active_office_settings(db)

    if payload.work_day_start is not None:
        setting.work_day_start = payload.work_day_start.strip()
    if payload.work_day_end is not None:
        setting.work_day_end = payload.work_day_end.strip()
    if payload.late_grace_minutes is not None:
        setting.late_grace_minutes = max(0, payload.late_grace_minutes)
    if payload.half_day_minimum_hours is not None:
        setting.half_day_minimum_hours = max(0.0, payload.half_day_minimum_hours)
    if payload.weekly_off_days is not None:
        setting.weekly_off_days = payload.weekly_off_days.strip()
    if payload.department_weekly_offs is not None:
        setting.department_weekly_offs = payload.department_weekly_offs.strip()
    if payload.overtime_enabled is not None:
        setting.overtime_enabled = payload.overtime_enabled
    if payload.weekoff_overtime_enabled is not None:
        setting.weekoff_overtime_enabled = payload.weekoff_overtime_enabled

    if payload.company_name is not None:
        setting.company_name = payload.company_name.strip()
    if payload.company_short_name is not None:
        setting.company_short_name = payload.company_short_name.strip()
    if payload.app_short_name is not None:
        setting.app_short_name = payload.app_short_name.strip()
    if payload.company_tagline is not None:
        setting.company_tagline = payload.company_tagline.strip()
    if payload.login_tagline is not None:
        setting.login_tagline = payload.login_tagline.strip()
    if payload.company_logo_url is not None:
        logo_val = payload.company_logo_url.strip()
        if logo_val and os.path.isfile(logo_val):
            try:
                ext = os.path.splitext(logo_val)[1].lower() or ".png"
                fn = f"logo_{int(datetime.now().timestamp())}{ext}"
                with open(logo_val, "rb") as rf:
                    _save_branding_file(fn, rf.read())
                setting.company_logo_url = f"/uploads/branding/{fn}"
            except Exception:
                setting.company_logo_url = logo_val
        else:
            setting.company_logo_url = logo_val
    if payload.login_image_url is not None:
        login_val = payload.login_image_url.strip()
        if login_val and os.path.isfile(login_val):
            try:
                ext = os.path.splitext(login_val)[1].lower() or ".png"
                fn = f"login_bg_{int(datetime.now().timestamp())}{ext}"
                with open(login_val, "rb") as rf:
                    _save_branding_file(fn, rf.read())
                setting.login_image_url = f"/uploads/branding/{fn}"
            except Exception:
                setting.login_image_url = login_val
        else:
            setting.login_image_url = login_val
    if payload.contact_email is not None:
        setting.contact_email = payload.contact_email.strip()
    if payload.support_phone is not None:
        setting.support_phone = payload.support_phone.strip()
    if payload.office_address is not None:
        setting.office_address = payload.office_address.strip()
    if payload.gstin_tax_id is not None:
        setting.gstin_tax_id = payload.gstin_tax_id.strip()
    if payload.default_currency is not None:
        setting.default_currency = payload.default_currency.strip()
    if payload.default_paid_leaves is not None:
        setting.default_paid_leaves = max(0.0, float(payload.default_paid_leaves))
    if payload.carry_forward_leaves is not None:
        setting.carry_forward_leaves = payload.carry_forward_leaves
    if payload.sandwich_leave_enabled is not None:
        setting.sandwich_leave_enabled = payload.sandwich_leave_enabled
    if payload.auto_approve_leave_requests is not None:
        setting.auto_approve_leave_requests = payload.auto_approve_leave_requests
    if payload.date_format is not None:
        setting.date_format = payload.date_format.strip()
    if payload.primary_accent_color is not None:
        setting.primary_accent_color = payload.primary_accent_color.strip()
    if payload.app_theme_mode is not None:
        setting.app_theme_mode = payload.app_theme_mode.strip()
    if payload.enable_animations is not None:
        setting.enable_animations = payload.enable_animations
    if payload.compact_layout is not None:
        setting.compact_layout = payload.compact_layout

    # Network Geofence Settings
    if payload.office_wifi_ssid is not None:
        setting.office_wifi_ssid = payload.office_wifi_ssid.strip()
    if payload.office_wifi_bssid is not None:
        setting.office_wifi_bssid = payload.office_wifi_bssid.strip()
    if payload.office_ip_range is not None:
        setting.office_ip_range = payload.office_ip_range.strip()
    if payload.allow_wfh is not None:
        setting.allow_wfh = payload.allow_wfh
    if payload.require_wfh_approval is not None:
        setting.require_wfh_approval = payload.require_wfh_approval
    if payload.enforce_attendance_lock is not None:
        setting.enforce_attendance_lock = payload.enforce_attendance_lock

    setting.updated_by = current_admin.email
    db.commit()
    db.refresh(setting)
    return setting

@app.get("/admin/settings/current-network")
def get_current_network_info(
    request: Request,
    current_admin: models.User = Depends(require_admin)
):
    """
    Returns client requesting IP and information to assist Admin in 1-click capture.
    """
    client_host = request.client.host if request.client else "127.0.0.1"
    headers_forwarded = request.headers.get("x-forwarded-for")
    return {
        "client_ip": headers_forwarded.split(",")[0].strip() if headers_forwarded else client_host,
        "is_local": client_host in ("127.0.0.1", "localhost") or client_host.startswith("192.168.") or client_host.startswith("10.")
    }

@app.get("/settings/office-timings", response_model=schemas.OfficeSettingResponse)
def get_public_office_timings(db: Session = Depends(get_db)):
    """
    Read-only endpoint for employees / frontend to fetch active office timings.
    """
    return _get_active_office_settings(db)


@app.post("/admin/settings/upload-branding")
async def upload_admin_branding_asset(
    file: UploadFile = File(...),
    branding_type: str = Form("logo"),
    current_admin: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    """
    Upload company logo or login hero background. Saved to /uploads/branding/
    and dynamically accessible to all clients on LAN / remote network.
    """
    ext = os.path.splitext(file.filename)[1].lower() if file.filename else ".png"
    if not ext:
        ext = ".png"
    prefix = "logo" if branding_type == "logo" else "login_bg"
    filename = f"{prefix}_{int(datetime.now().timestamp())}{ext}"
    content = await file.read()
    _save_branding_file(filename, content)
    url = f"/uploads/branding/{filename}"

    setting = _get_active_office_settings(db)
    if branding_type == "logo":
        setting.company_logo_url = url
    else:
        setting.login_image_url = url
    db.commit()
    db.refresh(setting)
    return {
        "success": True,
        "url": url,
        "branding_type": branding_type,
        "company_logo_url": setting.company_logo_url,
        "login_image_url": setting.login_image_url,
    }


@app.get("/admin/employees/{employee_id}/attendance/analytics", response_model=schemas.EmployeeAttendanceAnalyticsResponse)
def get_employee_attendance_analytics(
    employee_id: str,
    month: Optional[str] = None,
    current_admin: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    """
    Admin-only endpoint to fetch dynamic attendance analytics for an employee for a specific month.
    Uses dynamic PostgreSQL OfficeSetting values for work hours, grace periods, weekly off days, and overtime.
    """
    employee = db.query(models.User).filter(
        (models.User.employee_id == employee_id) |
        (models.User.id == int(employee_id) if employee_id.isdigit() else False)
    ).first()

    if not employee or employee.role.upper() == "ADMIN":
        raise HTTPException(
            status_code=404,
            detail={"success": False, "message": "Employee not found."}
        )

    effective_emp_id = employee.employee_id or f"EMP-{employee.id}"

    # Fetch dynamic office settings from PostgreSQL
    settings = _get_active_office_settings(db)

    # Parse start and end times
    try:
        start_parts = settings.work_day_start.split(":")
        start_h, start_m = int(start_parts[0]), int(start_parts[1])
    except Exception:
        start_h, start_m = 9, 0

    try:
        end_parts = settings.work_day_end.split(":")
        end_h, end_m = int(end_parts[0]), int(end_parts[1])
    except Exception:
        end_h, end_m = 18, 0

    start_time_mins = start_h * 60 + start_m
    late_cutoff_mins = start_time_mins + settings.late_grace_minutes
    standard_work_mins = max(0, (end_h * 60 + end_m) - start_time_mins)

    weekly_offs = [d.strip().lower() for d in settings.weekly_off_days.split(",") if d.strip()]

    # Parse Month (e.g., "2026-08")
    now_dt = datetime.now(timezone.utc)
    target_year = now_dt.year
    target_month = now_dt.month

    if month:
        try:
            parts = month.strip().split("-")
            if len(parts) == 2:
                target_year = int(parts[0])
                target_month = int(parts[1])
        except Exception:
            pass

    # Ensure valid month bounds
    target_year = max(2000, min(2100, target_year))
    target_month = max(1, min(12, target_month))
    month_str = f"{target_year:04d}-{target_month:02d}"

    _, days_in_month = calendar.monthrange(target_year, target_month)
    start_dt = datetime(target_year, target_month, 1, 0, 0, 0)
    end_dt = datetime(target_year, target_month, days_in_month, 23, 59, 59)

    # Query attendance logs from PostgreSQL
    logs = db.query(models.AttendanceLog).filter(
        models.AttendanceLog.employee_id == effective_emp_id,
        models.AttendanceLog.attendance_date >= start_dt,
        models.AttendanceLog.attendance_date <= end_dt
    ).all()

    logs_by_date = {}
    for l in logs:
        if l.attendance_date:
            d_key = l.attendance_date.date() if hasattr(l.attendance_date, 'date') else l.attendance_date
            logs_by_date[d_key] = l

    # Query approved leaves
    approved_leaves = db.query(models.LeaveRequest).filter(
        models.LeaveRequest.employee_id == effective_emp_id,
        func.upper(models.LeaveRequest.status) == "APPROVED"
    ).all()

    leave_dates = set()
    for lr in approved_leaves:
        if lr.from_date and lr.to_date:
            curr_l = lr.from_date.date() if hasattr(lr.from_date, 'date') else lr.from_date
            end_l = lr.to_date.date() if hasattr(lr.to_date, 'date') else lr.to_date
            while curr_l <= end_l:
                if curr_l.year == target_year and curr_l.month == target_month:
                    leave_dates.add(curr_l)
                curr_l += timedelta(days=1)

    day_names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    full_day_names = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    daily_graph = []

    for d in range(1, days_in_month + 1):
        curr_d = date(target_year, target_month, d)
        w_day = curr_d.weekday()
        day_str = day_names[w_day]
        full_day_str = full_day_names[w_day]
        is_weekoff = full_day_str.lower() in weekly_offs
        is_leave = curr_d in leave_dates

        log = logs_by_date.get(curr_d)

        worked_mins = 0
        overtime_mins = 0
        late_mins = 0
        check_in_str = "--:--"
        check_out_str = "--:--"
        status_val = "absent"

        if log and log.punch_in:
            check_in_str = log.punch_in.strftime("%I:%M %p")
            p_in_mins = log.punch_in.hour * 60 + log.punch_in.minute

            if is_weekoff:
                late_mins = 0
                status_val = "worked_on_weekoff"
            else:
                if p_in_mins > late_cutoff_mins:
                    late_mins = p_in_mins - start_time_mins
                    status_val = "late"
                else:
                    status_val = "present"

            if log.punch_out:
                check_out_str = log.punch_out.strftime("%I:%M %p")
                duration = log.punch_out - log.punch_in
                worked_mins = max(0, int(duration.total_seconds() // 60))
            else:
                if log.working_minutes and log.working_minutes > 0:
                    worked_mins = log.working_minutes
                elif log.working_hours:
                    try:
                        h_part, m_part = 0, 0
                        for p in log.working_hours.split():
                            if p.endswith("h"):
                                h_part = int(p[:-1])
                            elif p.endswith("m"):
                                m_part = int(p[:-1])
                        worked_mins = h_part * 60 + m_part
                    except Exception:
                        worked_mins = 0
                else:
                    worked_mins = 0

            # Dynamic Overtime Calculation
            if settings.overtime_enabled:
                if is_weekoff and settings.weekoff_overtime_enabled:
                    # 100% of worked duration counts as overtime on week off
                    overtime_mins = worked_mins
                elif not is_weekoff:
                    work_end_dt = datetime(target_year, target_month, d, end_h, end_m, 0)
                    if log.punch_out and log.punch_out > work_end_dt:
                        ot_duration = (log.punch_out - work_end_dt).total_seconds()
                        overtime_mins = min(worked_mins, max(0, int(ot_duration // 60)))
                    elif log.overtime_minutes and log.overtime_minutes > 0:
                        overtime_mins = log.overtime_minutes
                    else:
                        overtime_mins = max(0, worked_mins - standard_work_mins) if standard_work_mins > 0 else 0
            else:
                overtime_mins = 0

            if not is_weekoff:
                half_day_mins = int(settings.half_day_minimum_hours * 60)
                if worked_mins > 0 and worked_mins < half_day_mins:
                    status_val = "half_day"
        elif is_leave:
            status_val = "leave"
        elif is_weekoff:
            status_val = "weekoff"
        else:
            status_val = "absent"

        w_hours_str = f"{worked_mins // 60}h {worked_mins % 60:02d}m"

        daily_graph.append(schemas.DailyGraphItem(
            date=curr_d.strftime("%Y-%m-%d"),
            day=day_str,
            status=status_val,
            working_minutes=worked_mins,
            working_hours=w_hours_str,
            overtime_minutes=overtime_mins,
            late_minutes=late_mins,
            check_in=check_in_str,
            check_out=check_out_str
        ))

    # Monthly Summary calculations
    present_days = sum(1 for d in daily_graph if d.status in ("present", "late", "worked_on_weekoff", "half_day"))
    late_arrivals = sum(1 for d in daily_graph if d.status == "late")
    absent_days = sum(1 for d in daily_graph if d.status == "absent")
    leave_days = sum(1 for d in daily_graph if d.status == "leave")
    weekoff_days = sum(1 for d in daily_graph if d.status in ("weekoff", "worked_on_weekoff"))

    total_work_minutes = sum(d.working_minutes for d in daily_graph)
    total_overtime_minutes = sum(d.overtime_minutes for d in daily_graph)

    avg_work_minutes = (total_work_minutes // present_days) if present_days > 0 else 0
    avg_hours_str = f"{avg_work_minutes // 60}h {avg_work_minutes % 60:02d}m"
    ot_hours_str = f"{total_overtime_minutes // 60}h {total_overtime_minutes % 60:02d}m"

    scheduled_workdays = days_in_month - sum(1 for d in daily_graph if d.status == "weekoff" or (d.day in ["Sat", "Sun"] and is_weekoff))
    scheduled_workdays = max(1, days_in_month - sum(1 for d in range(1, days_in_month + 1) if full_day_names[date(target_year, target_month, d).weekday()].lower() in weekly_offs))
    
    attendance_pct = round((present_days / scheduled_workdays) * 100) if scheduled_workdays > 0 else 0
    attendance_pct = min(100, max(0, attendance_pct))

    monthly_summary = schemas.MonthlySummary(
        attendance_percentage=attendance_pct,
        late_arrivals=late_arrivals,
        average_working_minutes=avg_work_minutes,
        average_working_hours=avg_hours_str,
        overtime_minutes=total_overtime_minutes,
        overtime_hours=ot_hours_str,
        present_days=present_days,
        absent_days=absent_days,
        leave_days=leave_days,
        weekoff_days=weekoff_days
    )

    # Weekly Summary
    weekly_summary = []
    current_week_items = []
    week_counter = 1

    for idx, d_item in enumerate(daily_graph):
        current_week_items.append(d_item)
        if d_item.day == "Sun" or idx == len(daily_graph) - 1:
            wk_present = sum(1 for x in current_week_items if x.status in ("present", "late", "worked_on_weekoff", "half_day"))
            wk_absent = sum(1 for x in current_week_items if x.status == "absent")
            wk_late = sum(1 for x in current_week_items if x.status == "late")
            wk_workdays = sum(1 for x in current_week_items if x.status != "weekoff")
            wk_pct = round((wk_present / wk_workdays) * 100) if wk_workdays > 0 else 0
            wk_pct = min(100, max(0, wk_pct))

            wk_total_work = sum(x.working_minutes for x in current_week_items)
            wk_avg_work = (wk_total_work // wk_present) if wk_present > 0 else 0
            wk_avg_str = f"{wk_avg_work // 60}h {wk_avg_work % 60:02d}m"

            wk_ot = sum(x.overtime_minutes for x in current_week_items)
            wk_ot_str = f"{wk_ot // 60}h {wk_ot % 60:02d}m"

            weekly_summary.append(schemas.WeeklySummaryItem(
                week=week_counter,
                label=f"Week {week_counter}",
                start_date=current_week_items[0].date,
                end_date=current_week_items[-1].date,
                attendance_percentage=wk_pct,
                late_arrivals=wk_late,
                average_working_minutes=wk_avg_work,
                average_working_hours=wk_avg_str,
                overtime_minutes=wk_ot,
                overtime_hours=wk_ot_str,
                present_days=wk_present,
                absent_days=wk_absent
            ))
            current_week_items = []
            week_counter += 1

    return schemas.EmployeeAttendanceAnalyticsResponse(
        success=True,
        employee_id=effective_emp_id,
        employee_name=employee.name,
        month=month_str,
        monthly_summary=monthly_summary,
        weekly_summary=weekly_summary,
        daily_graph=daily_graph
    )


# ---------------------------------------------------------
# ADMIN ACCOUNT & SECURITY CENTER ENDPOINTS
# ---------------------------------------------------------
@app.get("/auth/admin/profile")
def get_admin_profile(
    current_user: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    active_sessions_count = db.query(models.AdminSession).filter(
        models.AdminSession.user_id == current_user.id,
        models.AdminSession.is_active == True
    ).count()

    first_name = current_user.name.split()[0] if current_user.name else "Admin"

    return {
        "id": current_user.id,
        "full_name": current_user.name,
        "first_name": first_name,
        "email": current_user.email,
        "phone": current_user.phone or "",
        "role": current_user.role,
        "role_display": "Super Administrator" if current_user.role.upper() == "ADMIN" else current_user.role,
        "designation": current_user.designation or "Super Administrator",
        "department": current_user.department or "Executive Management",
        "employee_id": current_user.employee_id or f"ADM-{current_user.id:03d}",
        "access_level": "Full Access",
        "status": current_user.status or "Active",
        "is_active": current_user.is_active,
        "last_login_at": current_user.last_login_at.isoformat() if current_user.last_login_at else datetime.now(timezone.utc).isoformat(),
        "profile_image_url": current_user.profile_image_url,
        "max_concurrent_sessions": current_user.max_concurrent_sessions or 2,
        "active_sessions_count": active_sessions_count,
        "dob": current_user.dob or "",
        "about": current_user.about or "",
        "joining_date": current_user.joining_date or "",
        "education": current_user.education or "",
        "experience": current_user.experience or "",
        "skills": current_user.skills or "",
        "require_otp_login": current_user.require_otp_login if current_user.require_otp_login is not None else True,
        "social_linkedin": current_user.social_linkedin or "",
        "social_github": current_user.social_github or "",
        "social_instagram": current_user.social_instagram or "",
        "preferences": {
            "notification_alerts": current_user.notification_alerts if current_user.notification_alerts is not None else True,
            "email_notifications": current_user.email_notifications if current_user.email_notifications is not None else True,
            "attendance_alerts": current_user.attendance_alerts if current_user.attendance_alerts is not None else True,
            "leave_alerts": current_user.leave_alerts if current_user.leave_alerts is not None else True,
        },
        "permissions": {
            "CORE": ["Employees", "Attendance", "Leave Requests"],
            "BUSINESS": ["Leads", "Projects", "Payments"],
            "ADMIN": ["Reports", "Settings", "Notifications"]
        }
    }

@app.put("/auth/admin/profile")
def update_admin_profile(
    payload: dict,
    current_user: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    name_val = payload.get("full_name") or payload.get("name")
    if name_val and str(name_val).strip():
        current_user.name = str(name_val).strip()
    if "email" in payload and payload["email"]:
        current_user.email = payload["email"].strip().lower()
    if "phone" in payload:
        current_user.phone = payload["phone"].strip() if payload["phone"] else None
    if "profile_image_url" in payload:
        current_user.profile_image_url = payload["profile_image_url"]
    if "designation" in payload:
        current_user.designation = payload["designation"].strip() if payload["designation"] else None
    if "department" in payload:
        current_user.department = payload["department"].strip() if payload["department"] else None
    if "employee_id" in payload:
        current_user.employee_id = payload["employee_id"].strip() if payload["employee_id"] else None
    if "dob" in payload:
        current_user.dob = payload["dob"].strip() if payload["dob"] else None
    if "about" in payload:
        current_user.about = payload["about"].strip() if payload["about"] else None
    if "joining_date" in payload:
        current_user.joining_date = payload["joining_date"].strip() if payload["joining_date"] else None
    if "education" in payload:
        current_user.education = payload["education"].strip() if payload["education"] else None
    if "experience" in payload:
        current_user.experience = payload["experience"].strip() if payload["experience"] else None
    if "skills" in payload:
        current_user.skills = payload["skills"]
    if "require_otp_login" in payload:
        current_user.require_otp_login = bool(payload["require_otp_login"])
    if "social_linkedin" in payload:
        current_user.social_linkedin = payload["social_linkedin"].strip() if payload["social_linkedin"] else None
    if "social_github" in payload:
        current_user.social_github = payload["social_github"].strip() if payload["social_github"] else None
    if "social_instagram" in payload:
        current_user.social_instagram = payload["social_instagram"].strip() if payload["social_instagram"] else None

    current_user.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(current_user)

    try:
        log = models.ActivityLog(
            action="UPDATED_PROFILE",
            employee_id=current_user.employee_id or str(current_user.id),
            details=f"Updated profile details for {current_user.name}"
        )
        db.add(log)
        db.commit()
    except Exception as log_err:
        db.rollback()
        logging.warning(f"Could not log profile update activity: {log_err}")

    return {
        "success": True,
        "message": "Profile updated successfully",
        "user": {
            "id": current_user.id,
            "employee_id": current_user.employee_id,
            "name": current_user.name,
            "email": current_user.email,
            "role": current_user.role,
            "department": current_user.department,
            "designation": current_user.designation,
            "phone": current_user.phone,
            "salary": current_user.salary,
            "status": current_user.status,
            "password_status": current_user.password_status,
            "is_active": current_user.is_active,
            "avatar_id": current_user.avatar_id,
            "profile_image_url": current_user.profile_image_url
        }
    }

@app.post("/auth/admin/profile/image")
async def upload_admin_profile_image(
    file: UploadFile = File(...),
    current_user: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    ext = os.path.splitext(file.filename)[1].lower() if file.filename else ".png"
    if not ext:
        ext = ".png"
    content = await file.read()
    filename = f"avatar_{current_user.id}_{int(datetime.now().timestamp())}{ext}"
    _save_avatar_file(filename, content)

    image_url = f"http://127.0.0.1:7000/uploads/avatars/{filename}"
    current_user.profile_image_url = image_url
    current_user.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(current_user)

    return {"success": True, "profile_image_url": image_url, "message": "Profile image uploaded successfully"}

@app.post("/auth/admin/change-password")
def change_admin_password(
    payload: dict,
    request: Request,
    current_user: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    current_password = payload.get("current_password")
    new_password = payload.get("new_password")

    if not current_password or not new_password:
        raise HTTPException(status_code=400, detail="Current and new password are required.")

    if not verify_password(current_password, current_user.password_hash):
        raise HTTPException(status_code=400, detail="Current password is incorrect.")

    current_user.password_hash = hash_password(new_password)
    current_user.password_status = "SET"
    current_user.password_updated_at = datetime.now(timezone.utc)
    current_user.password_changed_by = "Admin"
    db.commit()

    curr_session_id = get_token_session_id(request)
    db.query(models.AdminSession).filter(
        models.AdminSession.user_id == current_user.id,
        models.AdminSession.session_id != curr_session_id,
        models.AdminSession.is_active == True
    ).update({
        "is_active": False,
        "revoked_at": datetime.now(timezone.utc)
    }, synchronize_session=False)
    db.commit()

    audit = models.PasswordAuditLog(
        user_id=current_user.id,
        role="ADMIN",
        action="PASSWORD_CHANGED",
        changed_by="Admin",
        method="SELF_SERVICE",
        status="SUCCESS"
    )
    db.add(audit)
    db.commit()

    return {"success": True, "message": "Password updated successfully. Other active sessions revoked for security."}

@app.post("/auth/admin/forgot-password/request-otp")
def request_admin_password_otp(
    current_user: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    otp_code = f"{secrets.randbelow(900000) + 100000}"
    expires_at = datetime.now(timezone.utc) + timedelta(minutes=10)

    otp_entry = models.OTP(
        user_id=current_user.id,
        email=current_user.email,
        otp_hash=hash_password(otp_code),
        otp_type="ADMIN_FORGOT_PASSWORD",
        expires_at=expires_at,
        attempts=0,
        verified=False
    )
    db.add(otp_entry)
    db.commit()

    send_otp_email(current_user.email, otp_code, "ADMIN_FORGOT_PASSWORD")

    return {"success": True, "message": f"OTP sent to verified contact ({current_user.email})", "dev_otp": otp_code}

@app.post("/auth/admin/forgot-password/verify-otp-and-reset")
def verify_otp_and_reset_admin_password(
    payload: dict,
    request: Request,
    current_user: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    otp = payload.get("otp")
    new_password = payload.get("new_password")

    if not otp or not new_password:
        raise HTTPException(status_code=400, detail="OTP and new password are required.")

    otp_record = db.query(models.OTP).filter(
        models.OTP.user_id == current_user.id,
        models.OTP.otp_type == "ADMIN_FORGOT_PASSWORD",
        models.OTP.verified == False,
        models.OTP.expires_at > datetime.now(timezone.utc)
    ).order_by(models.OTP.created_at.desc()).first()

    if not otp_record or not verify_password(otp, otp_record.otp_hash):
        raise HTTPException(status_code=400, detail="Invalid or expired OTP.")

    otp_record.verified = True
    current_user.password_hash = hash_password(new_password)
    current_user.password_status = "SET"
    current_user.password_updated_at = datetime.now(timezone.utc)
    current_user.password_changed_by = "Admin"
    db.commit()

    curr_session_id = get_token_session_id(request)
    db.query(models.AdminSession).filter(
        models.AdminSession.user_id == current_user.id,
        models.AdminSession.session_id != curr_session_id,
        models.AdminSession.is_active == True
    ).update({
        "is_active": False,
        "revoked_at": datetime.now(timezone.utc)
    }, synchronize_session=False)
    db.commit()

    return {"success": True, "message": "Password updated successfully with OTP verification."}

@app.put("/auth/admin/concurrent-sessions")
def update_concurrent_sessions(
    payload: dict,
    current_user: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    max_sessions = payload.get("max_concurrent_sessions")
    if not isinstance(max_sessions, int) or max_sessions < 1 or max_sessions > 5:
        raise HTTPException(status_code=400, detail="Max concurrent sessions must be between 1 and 5.")

    current_user.max_concurrent_sessions = max_sessions
    db.commit()

    return {"success": True, "max_concurrent_sessions": max_sessions, "message": f"Maximum concurrent sessions set to {max_sessions}"}

@app.post("/auth/admin/revoke-other-sessions")
def revoke_other_admin_sessions(
    request: Request,
    current_user: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    curr_session_id = get_token_session_id(request)

    revoked_count = db.query(models.AdminSession).filter(
        models.AdminSession.user_id == current_user.id,
        models.AdminSession.session_id != curr_session_id,
        models.AdminSession.is_active == True
    ).update({
        "is_active": False,
        "revoked_at": datetime.now(timezone.utc)
    }, synchronize_session=False)
    db.commit()

    return {"success": True, "revoked_count": revoked_count, "message": "Signed out all other active sessions successfully."}

@app.put("/auth/admin/preferences")
def update_admin_preferences(
    payload: dict,
    current_user: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    if "notification_alerts" in payload:
        current_user.notification_alerts = bool(payload["notification_alerts"])
    if "email_notifications" in payload:
        current_user.email_notifications = bool(payload["email_notifications"])
    if "attendance_alerts" in payload:
        current_user.attendance_alerts = bool(payload["attendance_alerts"])
    if "leave_alerts" in payload:
        current_user.leave_alerts = bool(payload["leave_alerts"])

    db.commit()
    return {"success": True, "message": "Admin preferences saved."}

@app.get("/auth/admin/activity")
def get_admin_activity(
    current_user: models.User = Depends(require_admin),
    db: Session = Depends(get_db)
):
    logs = db.query(models.ActivityLog).order_by(models.ActivityLog.created_at.desc()).limit(15).all()

    items = []
    for l in logs:
        action_text = l.action
        module = "System"
        route = "/admin"
        if "LEAD" in l.action.upper() or "INQUIRY" in l.action.upper():
            module = "Leads"
            route = "/admin/leads"
        elif "EMPLOYEE" in l.action.upper():
            module = "Employees"
            route = "/admin/employees"
        elif "ATTENDANCE" in l.action.upper() or "PUNCH" in l.action.upper():
            module = "Attendance"
            route = "/admin/attendance"
        elif "LEAVE" in l.action.upper():
            module = "Leave Requests"
            route = "/admin/leave-requests"
        elif "PROJECT" in l.action.upper():
            module = "Projects"
            route = "/admin/projects"

        items.append({
            "id": l.id,
            "action": l.action.replace("_", " ").title(),
            "details": l.details or l.action,
            "module": module,
            "route": route,
            "timestamp": l.created_at.strftime("%b %d, %I:%M %p") if l.created_at else "Just now"
        })

    if not items:
        items = [
            {"id": 1, "action": "Logged In", "details": "Admin logged in", "module": "Security", "route": "/admin", "timestamp": "Today, 10:42 AM"},
            {"id": 2, "action": "Updated System Settings", "details": "Modified admin parameters", "module": "Settings", "route": "/admin/settings", "timestamp": "Today, 09:35 AM"},
            {"id": 3, "action": "Approved Leave Request", "details": "Leave approved for employee", "module": "Leave Requests", "route": "/admin/leave-requests", "timestamp": "Yesterday"},
        ]

    return {"success": True, "activities": items}

# =============================================================
# Project Chat WebSocket Endpoint
# =============================================================
from ws_manager import project_ws_manager
from security import is_user_authorized_for_project_chat
import json

@app.websocket("/ws/projects/{project_id}")
async def project_chat_websocket(
    websocket: WebSocket,
    project_id: int
):
    token = websocket.query_params.get("token")
    if not token:
        await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
        return

    payload = get_token_payload(token)
    if not payload:
        await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
        return

    sub = payload.get("sub")
    if not sub:
        await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
        return

    db = SessionLocal()
    try:
        user = None
        # Robust user resolution (by id integer, employee_id, or email)
        if str(sub).isdigit():
            user = db.query(models.User).filter(models.User.id == int(sub)).first()
        if not user:
            user = db.query(models.User).filter(
                (models.User.employee_id == str(sub)) | (models.User.email == str(sub))
            ).first()
        if not user and (payload.get("role") or "").upper() == "ADMIN":
            user = db.query(models.User).filter(models.User.role.ilike("ADMIN")).first()

        if not user or not user.is_active:
            await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
            return

        if not is_user_authorized_for_project_chat(db, project_id, user):
            await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
            return

        # Single cleanly timed accept after auth & project authorization
        await websocket.accept()
        project_ws_manager.register(
            project_id,
            websocket,
            user_id=user.id,
            employee_id=user.employee_id,
            user_name=user.name,
        )

        try:
            while True:
                data = await websocket.receive_text()
                try:
                    msg_json = json.loads(data)
                    msg_type = msg_json.get("type")
                    if msg_type == "ping":
                        await websocket.send_text(json.dumps({"type": "pong"}))
                    elif msg_type in ["typing_start", "typing_stop"]:
                        # Broadcast typing indicator to other room members (excluding sender)
                        await project_ws_manager.broadcast_to_project(
                            project_id,
                            {
                                "type": msg_type,
                                "project_id": project_id,
                                "user_id": user.id,
                                "user_name": user.name,
                                "employee_id": user.employee_id
                            },
                            exclude_socket=websocket
                        )
                except Exception:
                    pass
        except WebSocketDisconnect:
            project_ws_manager.disconnect(project_id, websocket)
        except Exception:
            project_ws_manager.disconnect(project_id, websocket)
    finally:
        db.close()


@app.websocket("/ws/sync")
async def global_sync_websocket(websocket: WebSocket):
    """Real-time PostgreSQL mutation sync channel for connected Flutter clients."""
    token = websocket.query_params.get("token")
    if not token:
        await websocket.accept()
        await websocket.send_text('{"type":"auth_invalid"}')
        await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
        return

    payload = get_token_payload(token)
    if not payload:
        await websocket.accept()
        await websocket.send_text('{"type":"auth_invalid"}')
        await websocket.close(code=status.WS_1008_POLICY_VIOLATION)
        return

    await sync_ws_manager.connect(websocket)
    try:
        while True:
            raw = await websocket.receive_text()
            if raw == "ping":
                await websocket.send_text('{"type":"pong"}')
    except WebSocketDisconnect:
        sync_ws_manager.disconnect(websocket)
    except Exception:
        sync_ws_manager.disconnect(websocket)


if __name__ == "__main__":
    import multiprocessing
    import sys
    multiprocessing.freeze_support()
    import uvicorn
    if getattr(sys, 'frozen', False):
        uvicorn.run(app, host="127.0.0.1", port=7000, log_level="info", access_log=False)
    else:
        uvicorn.run("main:app", host="127.0.0.1", port=7000, reload=True, log_level="info")





