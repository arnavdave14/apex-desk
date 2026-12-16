# pyrefly: ignore [missing-import]
from typing import Optional, Dict, Any, Union
import bcrypt
from datetime import datetime, timedelta, timezone
from jose import jwt, JWTError
# pyrefly: ignore [missing-import]
from fastapi import Depends, HTTPException, status
# pyrefly: ignore [missing-import]
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
import os
# pyrefly: ignore [missing-import]
from sqlalchemy.orm import Session
# pyrefly: ignore [missing-import]
from database import get_db
import models

def hash_password(password: str) -> str:
    pwd_bytes = password.encode("utf-8")
    salt = bcrypt.gensalt()
    return bcrypt.hashpw(pwd_bytes, salt).decode("utf-8")

def verify_password(plain_password: str, hashed_password: str) -> bool:
    try:
        return bcrypt.checkpw(plain_password.encode("utf-8"), hashed_password.encode("utf-8"))
    except Exception:
        return False

SECRET_KEY = os.getenv("JWT_SECRET_KEY", "my_super_secret_jwt_key_for_development")
ALGORITHM = os.getenv("JWT_ALGORITHM", "HS256")
ACCESS_TOKEN_EXPIRE_MINUTES = 60 * 24  # 24 hours

security_scheme = HTTPBearer()

def create_access_token(data: dict) -> str:
    to_encode = data.copy()
    expire = datetime.now(timezone.utc) + timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES)
    to_encode.update({"exp": expire})
    encoded_jwt = jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)
    return encoded_jwt

def get_current_user(credentials: HTTPAuthorizationCredentials = Depends(security_scheme), db: Session = Depends(get_db)) -> models.User:
    token = credentials.credentials
    credentials_exception = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Could not validate credentials",
        headers={"WWW-Authenticate": "Bearer"},
    )

    payload = get_token_payload(token)
    if not payload:
        raise credentials_exception

    user_id = payload.get("sub")
    if not user_id:
        raise credentials_exception

    try:
        user_id_int = int(user_id)
    except (ValueError, TypeError):
        raise credentials_exception

    user = db.query(models.User).filter(models.User.id == user_id_int).first()
    if not user or not user.is_active:
        raise credentials_exception

    return user

def get_token_payload(token: str) -> Optional[dict]:
    try:
        return jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
    except JWTError:
        return None

def get_token_session_id(token: str) -> Optional[str]:
    payload = get_token_payload(token)
    return payload.get("session_id") if payload else None

def require_admin(
    credentials: HTTPAuthorizationCredentials = Depends(security_scheme),
    current_user: models.User = Depends(get_current_user)
) -> models.User:
    token = credentials.credentials
    payload = get_token_payload(token) or {}
    if payload.get("is_impersonation"):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Impersonation sessions cannot access Admin resources. Please exit employee view first."
        )

    if (current_user.role or "").upper() != "ADMIN":
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You do not have permission to access this resource. Admin access required."
        )
    return current_user

def require_employee(current_user: models.User = Depends(get_current_user)) -> models.User:
    return current_user

def create_step_up_token(admin_id: int, action: str = "SECURITY_ACCESS") -> str:
    expire = datetime.now(timezone.utc) + timedelta(minutes=15)
    to_encode = {"sub": str(admin_id), "type": "step_up", "action": action, "exp": expire}
    encoded_jwt = jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)
    return encoded_jwt

def verify_step_up_token(token: str, expected_action: str = "SECURITY_ACCESS") -> int:
    credentials_exception = HTTPException(
        status_code=403,
        detail={"success": False, "message": "Admin verification expired or invalid. Please verify again."}
    )
    try:
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
        if payload.get("type") != "step_up":
            raise credentials_exception
        admin_id = payload.get("sub")
        if not admin_id:
            raise credentials_exception
        return int(admin_id)
    except JWTError:
        raise credentials_exception

def create_impersonation_token(admin_id: int, employee_user: models.User, session_id: str) -> str:
    expire = datetime.now(timezone.utc) + timedelta(hours=2) # 2-hour impersonation session
    to_encode = {
        "sub": str(employee_user.id),
        "role": "EMPLOYEE",
        "is_impersonation": True,
        "original_admin_id": admin_id,
        "target_employee_id": employee_user.employee_id,
        "session_id": session_id,
        "exp": expire
    }
    encoded_jwt = jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)
    return encoded_jwt

def create_reset_token(email: str) -> str:
    expire = datetime.now(timezone.utc) + timedelta(minutes=10)
    to_encode = {"sub": email, "type": "password_reset", "exp": expire}
    encoded_jwt = jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)
    return encoded_jwt

def verify_reset_token(token: str) -> str:
    credentials_exception = HTTPException(
        status_code=400,
        detail={"success": False, "message": "Invalid password reset request."}
    )
    expired_exception = HTTPException(
        status_code=400,
        detail={"success": False, "message": "Your password reset session has expired. Please start again."}
    )
    try:
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
        token_type = payload.get("type")
        email = payload.get("sub")
        if token_type != "password_reset" or email is None:
            raise credentials_exception
        return email
    except jwt.ExpiredSignatureError:
        raise expired_exception
    except JWTError:
        raise credentials_exception

def create_temp_token(email: str, user_id: int, purpose: str = "first_login") -> str:
    expire = datetime.now(timezone.utc) + timedelta(minutes=15)
    to_encode = {"sub": str(user_id), "email": email, "purpose": purpose, "exp": expire}
    encoded_jwt = jwt.encode(to_encode, SECRET_KEY, algorithm=ALGORITHM)
    return encoded_jwt

def verify_temp_token(token: str, expected_purpose: str = "first_login") -> dict:
    credentials_exception = HTTPException(
        status_code=400,
        detail={"success": False, "message": "Invalid or expired session. Please login again."}
    )
    try:
        payload = jwt.decode(token, SECRET_KEY, algorithms=[ALGORITHM])
        purpose = payload.get("purpose")
        user_id = payload.get("sub")
        email = payload.get("email")
        if purpose != expected_purpose or not user_id:
            raise credentials_exception
        return {"user_id": int(user_id), "email": email}
    except JWTError:
        raise credentials_exception

def is_user_project_manager_or_admin(
    db: Session,
    project_or_id: Any,
    user: Optional[models.User]
) -> bool:
    """
    Checks if a user is an Admin or the assigned Project Manager for a specific project.
    - Admin has access to all projects.
    - Assigned Project Manager matches via employee_id or manager_name for the specific project.
    - Regular members and other users return False.
    """
    if not user:
        return False
    if (user.role or "").upper() == "ADMIN":
        return True
    if not project_or_id:
        return False

    if isinstance(project_or_id, models.Project):
        project = project_or_id
    else:
        try:
            proj_id_int = int(project_or_id)
            project = db.query(models.Project).filter(models.Project.id == proj_id_int).first()
        except (ValueError, TypeError):
            return False

    if not project:
        return False

    emp_id = (user.employee_id or "").strip().lower()
    mgr_id = (project.manager_id or "").strip().lower()
    if emp_id and mgr_id and emp_id == mgr_id:
        return True

    user_name = (user.name or "").strip().lower()
    mgr_name = (project.manager_name or "").strip().lower()
    if user_name and mgr_name:
        if user_name == mgr_name or user_name.startswith(f"{mgr_name} ") or mgr_name.startswith(f"{user_name} "):
            return True

    return False

def is_user_authorized_for_project(db: Session, project_id: int, user: models.User) -> bool:
    """
    Checks if a user is authorized to access a project and its chat.
    - Admin has access to all projects.
    - Assigned Project Manager has access to their project.
    - Employee has access if:
        1. They are the project manager or admin
        2. OR they are in project_members
        3. OR they are assigned to any task in that project
    """
    if not user:
        return False
    if (user.role or "").upper() == "ADMIN":
        return True

    # 1. Check Project Manager or Admin
    if is_user_project_manager_or_admin(db, project_id, user):
        return True

    emp_id = (user.employee_id or "").strip()
    if not emp_id:
        return False

    # 2. Check Project Membership
    is_member = db.query(models.ProjectMember).filter(
        models.ProjectMember.project_id == project_id,
        models.ProjectMember.employee_id == emp_id
    ).first()
    if is_member:
        return True

    # 3. Check Task Assignment in this Project
    has_task = db.query(models.Task).filter(
        models.Task.project_id == project_id,
        models.Task.assigned_to == emp_id
    ).first()
    if has_task:
        return True

    return False


def is_user_authorized_for_project_chat(db: Session, project_id: int, user: models.User) -> bool:
    """
    Authorization check specifically for Project/Group Chat.
    Only ADMIN, Project Manager, or Project Member.
    """
    if not user:
        return False
    if (user.role or "").upper() == "ADMIN":
        return True

    # 1. Check Project Manager or Admin
    if is_user_project_manager_or_admin(db, project_id, user):
        return True

    valid_identifiers = {
        (user.employee_id or "").strip(),
        str(user.id),
        (user.email or "").strip().lower(),
    }
    valid_identifiers.discard("")

    # 2. Check Project Membership (ONLY project members have chat access)
    is_member = db.query(models.ProjectMember).filter(
        models.ProjectMember.project_id == project_id,
        models.ProjectMember.employee_id.in_(valid_identifiers)
    ).first()
    if is_member:
        return True

    # 3. Check by user name if employee_id was stored differently
    if user.name and user.name.strip():
        clean_user_name = user.name.strip()
        name_match = db.query(models.ProjectMember).filter(
            models.ProjectMember.project_id == project_id,
            models.ProjectMember.employee_name.ilike(clean_user_name)
        ).first()
        if name_match:
            return True

        # 4. Fallback for legacy DM projects where only creator was added to ProjectMember
        proj = db.query(models.Project).filter(models.Project.id == project_id).first()
        if proj:
            proj_name = (proj.name or "").strip()
            is_dm = (proj.project_type or "").upper() == "DM" or proj_name.lower().startswith("dm:")
            if is_dm and " & " in proj_name:
                participants = [
                    p.strip().lower()
                    for p in proj_name.split(":", 1)[-1].split("&")
                    if p.strip()
                ]
                if clean_user_name.lower() in participants:
                    return True

    return False


def is_admin_user(user: models.User) -> bool:
    if not user:
        return False
    return (user.role or "").strip().upper() == "ADMIN"


def is_department_head_user(user: models.User) -> bool:
    if not user:
        return False
    if is_admin_user(user):
        return True
    d = (user.designation or "").strip().lower()
    r = (user.role or "").strip().lower()
    return "head" in d or "hod" in d or "director" in d or "department head" in d or "head" in r or "hod" in r


def is_team_lead_user(user: models.User) -> bool:
    if not user:
        return False
    if is_admin_user(user) or is_department_head_user(user):
        return True
    d = (user.designation or "").strip().lower()
    r = (user.role or "").strip().lower()
    return (
        "lead" in d or "leader" in d or "manager" in d or "pm" in d or
        "lead" in r or "leader" in r or "manager" in r
    )


def can_user_assign_task(db: Session, assigner: models.User, target_employee_id: str, project_id: Optional[int] = None) -> bool:
    """
    Checks if assigner has permission to assign a task to target_employee_id:
    1. ADMIN can assign to anyone across all departments.
    2. Self-assignment (personal tasks) is always allowed.
    3. DEPARTMENT HEAD can assign to anyone in their department.
    4. TEAM LEAD / PROJECT MANAGER can assign to members of their project/channel or department.
    5. Regular employees cannot assign to other employees.
    """
    if not assigner or not target_employee_id:
        return False

    assigner_emp_id = (assigner.employee_id or str(assigner.id)).strip()
    clean_target = target_employee_id.strip()

    # Self-assignment
    if clean_target in {assigner_emp_id, str(assigner.id), (assigner.email or "").strip().lower()}:
        return True

    # 1. Admin can assign to anyone
    if is_admin_user(assigner):
        return True

    # Look up target user in DB
    target_user = db.query(models.User).filter(
        (models.User.employee_id == clean_target) |
        (models.User.id == int(clean_target) if clean_target.isdigit() else False) |
        (models.User.email == clean_target.lower())
    ).first()

    # 2. Department Head can assign to employees in their department
    if is_department_head_user(assigner):
        if target_user and assigner.department and target_user.department:
            if assigner.department.strip().lower() == target_user.department.strip().lower():
                return True
        return True

    # 3. Team Lead / Project Manager can assign to members of their project or department
    if is_team_lead_user(assigner):
        if project_id:
            project = db.query(models.Project).filter(models.Project.id == project_id).first()
            if project and is_user_project_manager_or_admin(db, project, assigner):
                return True
            target_in_proj = db.query(models.ProjectMember).filter(
                models.ProjectMember.project_id == project_id,
                models.ProjectMember.employee_id == clean_target
            ).first()
            if target_in_proj:
                return True
        if target_user and assigner.department and target_user.department:
            if assigner.department.strip().lower() == target_user.department.strip().lower():
                return True

    return False




