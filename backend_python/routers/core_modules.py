# pyrefly: ignore [missing-import]
from fastapi import APIRouter, Depends, HTTPException, status, Query, UploadFile, File
# pyrefly: ignore [missing-import]
from sqlalchemy.orm import Session
# pyrefly: ignore [missing-import]
from sqlalchemy import func, or_, and_, String, case
from collections import defaultdict
from typing import List, Optional
from datetime import datetime, date as datetime_date, timedelta, timezone
import zoneinfo
import os
import shutil
import json
import logging

logger = logging.getLogger(__name__)


from database import get_db
import models
import schemas
from security import (
    get_current_user,
    require_admin,
    is_user_authorized_for_project,
    is_user_authorized_for_project_chat,
    is_user_project_manager_or_admin,
    is_admin_user,
    is_department_head_user,
    is_team_lead_user,
    can_user_assign_task,
)
from ws_manager import project_ws_manager

router = APIRouter(
    prefix="/core",
    tags=["Core Modules"],
    dependencies=[Depends(get_current_user)]
)

def _log_project_activity(db: Session, project_id: int, action: str, performed_by: Optional[str] = "Admin", meta: Optional[str] = None):
    log = models.ProjectActivityLog(
        project_id=project_id,
        action=action,
        performed_by=performed_by,
        meta_data=meta
    )
    db.add(log)
    db.commit()

def _create_notification(
    db: Session,
    employee_id: Optional[str] = None,
    user_id: Optional[int] = None,
    title: str = "",
    message: str = "",
    notif_type: str = "SYSTEM",
    entity_type: Optional[str] = None,
    entity_id: Optional[str] = None,
) -> Optional[models.Notification]:
    """
    Centralized, deduplicated notification helper.
    Prevents repeated notification spam for the same event/entity/recipient within 10 minutes or if unread.
    """
    if not employee_id and not user_id:
        return None

    try:
        ten_mins_ago = datetime.now(timezone.utc) - timedelta(minutes=10)
        query = db.query(models.Notification).filter(
            models.Notification.title == title,
            models.Notification.entity_type == entity_type,
            models.Notification.entity_id == (str(entity_id) if entity_id is not None else None)
        )
        if employee_id:
            query = query.filter(models.Notification.employee_id == employee_id)
        if user_id:
            query = query.filter(models.Notification.user_id == user_id)

        duplicate = query.filter(
            or_(
                models.Notification.is_read == False,
                models.Notification.created_at >= ten_mins_ago
            )
        ).first()

        if duplicate:
            return duplicate

        notif = models.Notification(
            user_id=user_id,
            employee_id=employee_id,
            title=title,
            message=message,
            type=notif_type,
            entity_type=entity_type,
            entity_id=str(entity_id) if entity_id is not None else None,
            is_read=False
        )
        db.add(notif)
        db.commit()
        db.refresh(notif)
        return notif
    except Exception as e:
        print(f"Warning: Could not create notification: {e}")
        return None

def _recompute_project_progress(db: Session, project_id: int):
    tasks = db.query(models.Task).filter(
        models.Task.project_id == project_id,
        models.Task.is_deleted == False
    ).all()
    if not tasks:
        db.query(models.Project).filter(models.Project.id == project_id).update({"progress": 0.0})
        db.commit()
        return 0.0, 0, 0
    total = len(tasks)
    completed = len([t for t in tasks if (t.status or "").lower() in ["done", "completed"]])
    pct = round((completed / total) * 100.0, 1)
    project = db.query(models.Project).filter(models.Project.id == project_id).first()
    if project:
        project.progress = pct
        if pct == 100.0 and project.status != "Done":
            project.status = "Done"
            _log_project_activity(db, project_id, "Project reached 100% completion and status changed to Done")
        elif pct < 100.0 and project.status == "Done":
            project.status = "Running"
        db.commit()
        db.refresh(project)
    return pct, total, completed

# ---------------------------------------------------------
# PROJECTS
# ---------------------------------------------------------
@router.get("/projects", response_model=List[schemas.ProjectResponse])
def get_projects(
    include_archived: bool = True,
    project_type: Optional[str] = None,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    query = db.query(models.Project)
    if not include_archived:
        query = query.filter(models.Project.archived_at == None)
    if project_type:
        query = query.filter(models.Project.project_type == project_type)

    # RBAC: Non-admin employees only see authorized projects where they are added
    is_admin = (current_user.role or "").upper() == "ADMIN"
    if not is_admin:
        valid_emp_ids = {
            str(current_user.id),
            (current_user.employee_id or "").strip(),
            (current_user.email or "").strip().lower(),
        }
        valid_emp_ids.discard("")

        user_name_clean = (current_user.name or "").strip()

        member_proj_ids = db.query(models.ProjectMember.project_id).filter(
            (models.ProjectMember.employee_id.in_(valid_emp_ids)) |
            (models.ProjectMember.employee_name.ilike(user_name_clean))
        ).subquery()

        manager_identifiers = valid_emp_ids | {user_name_clean}
        manager_identifiers.discard("")

        dm_filter = (
            (models.Project.project_type == "DM") |
            (models.Project.name.ilike("DM:%"))
        ) & (
            (models.Project.name.ilike(f"DM: {user_name_clean} & %")) |
            (models.Project.name.ilike(f"% & {user_name_clean}"))
        ) if user_name_clean else False

        query = query.filter(
            (models.Project.manager_id.in_(manager_identifiers)) |
            (models.Project.manager_name.ilike(user_name_clean)) |
            (models.Project.id.in_(member_proj_ids)) |
            dm_filter
        )

    projects = query.order_by(models.Project.created_at.desc()).all()
    if not projects:
        return []

    project_ids = [p.id for p in projects]

    # Batch aggregate task stats & member counts in O(1) queries instead of N+1 loops
    task_stats_rows = db.query(
        models.Task.project_id,
        func.count(models.Task.id),
        func.sum(
            case(
                (func.lower(func.coalesce(models.Task.status, "")).in_(["done", "completed"]), 1),
                else_=0,
            )
        ),
    ).filter(models.Task.project_id.in_(project_ids)).group_by(models.Task.project_id).all()

    task_stats_map = {
        pid: (int(total or 0), int(done or 0))
        for pid, total, done in task_stats_rows
    }

    member_count_rows = db.query(
        models.ProjectMember.project_id,
        func.count(models.ProjectMember.id),
    ).filter(models.ProjectMember.project_id.in_(project_ids)).group_by(models.ProjectMember.project_id).all()

    member_count_map = {pid: int(cnt or 0) for pid, cnt in member_count_rows}

    members_by_project = {}
    member_rows = db.query(models.ProjectMember).filter(models.ProjectMember.project_id.in_(project_ids)).all()
    for m in member_rows:
        members_by_project.setdefault(m.project_id, []).append(
            schemas.ProjectMemberResponse.model_validate(m).model_dump()
        )

    result = []
    progress_dirty = False
    for p in projects:
        total_tasks, completed_tasks = task_stats_map.get(p.id, (0, 0))
        calc_progress = round((completed_tasks / total_tasks * 100.0), 1) if total_tasks > 0 else (p.progress or 0.0)
        member_count = member_count_map.get(p.id, 0)

        if total_tasks > 0 and p.progress != calc_progress:
            p.progress = calc_progress
            progress_dirty = True

        p_dict = schemas.ProjectResponse.model_validate(p).model_dump()
        p_dict["member_count"] = member_count
        p_dict["total_tasks"] = total_tasks
        p_dict["completed_tasks"] = completed_tasks
        p_dict["members"] = members_by_project.get(p.id, [])
        # Role-based budget visibility: only Admins and the Project Manager may see the exact budget
        if not is_admin and (p.manager_id != (current_user.employee_id or "")):
            p_dict["budget"] = 0.0
        result.append(schemas.ProjectResponse(**p_dict))

    if progress_dirty:
        db.commit()

    return result

@router.get("/projects/{id}", response_model=schemas.ProjectDetailResponse)
def get_project_detail(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project(db, id, current_user):
        raise HTTPException(status_code=403, detail="Access denied. You are not authorized for this project.")

    p = db.query(models.Project).filter(models.Project.id == id).first()
    if not p:
        raise HTTPException(status_code=404, detail="Project not found")

    tasks = db.query(models.Task).filter(models.Task.project_id == id).order_by(models.Task.created_at.desc()).all()
    members = db.query(models.ProjectMember).filter(models.ProjectMember.project_id == id).all()
    activity_logs = db.query(models.ProjectActivityLog).filter(models.ProjectActivityLog.project_id == id).order_by(models.ProjectActivityLog.created_at.desc()).all()

    total_tasks = len(tasks)
    completed_tasks = len([t for t in tasks if (t.status or "").lower() in ["done", "completed"]])
    calc_progress = round((completed_tasks / total_tasks * 100.0), 1) if total_tasks > 0 else (p.progress or 0.0)

    if total_tasks > 0 and p.progress != calc_progress:
        p.progress = calc_progress
        db.commit()
        db.refresh(p)

    p_dict = schemas.ProjectResponse.model_validate(p).model_dump()
    p_dict["member_count"] = len(members)
    p_dict["total_tasks"] = total_tasks
    p_dict["completed_tasks"] = completed_tasks
    # Role-based budget visibility: only Admins and the Project Manager may see the exact budget
    is_admin = (current_user.role or "").upper() == "ADMIN"
    if not is_admin and (p.manager_id != (current_user.employee_id or "")):
        p_dict["budget"] = 0.0
    p_dict["tasks"] = [schemas.TaskResponse.model_validate(t) for t in tasks]
    p_dict["members"] = [schemas.ProjectMemberResponse.model_validate(m) for m in members]
    p_dict["activity_logs"] = [schemas.ProjectActivityLogResponse.model_validate(a) for a in activity_logs]

    return schemas.ProjectDetailResponse(**p_dict)

@router.post("/projects", response_model=schemas.ProjectResponse, status_code=status.HTTP_201_CREATED)
def create_project(
    project: schemas.ProjectCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    # Admin, Department Head, and Team Lead can create channels/groups/projects
    is_admin = is_admin_user(current_user)
    is_lead = is_team_lead_user(current_user)
    is_hod = is_department_head_user(current_user)
    is_dm = (project.project_type or "").upper() == "DM"

    if not (is_admin or is_lead or is_hod or is_dm):
        raise HTTPException(
            status_code=403,
            detail="Admin, Department Head, or Team Lead privilege required to create groups"
        )

    proj_data = project.model_dump()
    raw_team_members = proj_data.pop("team_members", None)
    emp_id = (current_user.employee_id or str(current_user.id)).strip()

    # Collect DM participant names from team_members or "DM: A & B" name
    dm_participant_names = []
    if is_dm:
        if raw_team_members:
            if isinstance(raw_team_members, str):
                try:
                    raw_team_members = json.loads(raw_team_members)
                except Exception:
                    raw_team_members = [m.strip() for m in raw_team_members.split(",") if m.strip()]
            if isinstance(raw_team_members, list):
                dm_participant_names = [str(m).strip() for m in raw_team_members if str(m).strip()]
        if not dm_participant_names and " & " in (proj_data.get("name") or ""):
            dm_participant_names = [
                p.strip()
                for p in proj_data["name"].split(":", 1)[-1].split("&")
                if p.strip()
            ]

        # Return existing DM room between the same two participants if it already exists
        if len(dm_participant_names) >= 2:
            p1, p2 = dm_participant_names[0], dm_participant_names[1]
            existing_dm = db.query(models.Project).filter(
                models.Project.archived_at == None,
                (models.Project.project_type == "DM") | (models.Project.name.ilike("DM:%")),
                (models.Project.name.ilike(f"DM: {p1} & {p2}")) |
                (models.Project.name.ilike(f"DM: {p2} & {p1}"))
            ).first()
            if existing_dm:
                existing_members = db.query(models.ProjectMember).filter(
                    models.ProjectMember.project_id == existing_dm.id
                ).all()
                existing_names = {(m.employee_name or "").strip().lower() for m in existing_members}
                for m_name in dm_participant_names:
                    if m_name.lower() not in existing_names:
                        target_u = db.query(models.User).filter(
                            or_(models.User.name.ilike(m_name), models.User.employee_id.ilike(m_name))
                        ).first()
                        t_emp_id = (target_u.employee_id if target_u else None) or (str(target_u.id) if target_u else m_name)
                        db.add(models.ProjectMember(
                            project_id=existing_dm.id,
                            employee_id=t_emp_id,
                            employee_name=target_u.name if target_u else m_name,
                            role="Member"
                        ))
                db.commit()
                db.refresh(existing_dm)
                return existing_dm

    # If created by non-admin and manager not set, set current user as manager
    if not is_admin:
        if not proj_data.get("manager_id"):
            proj_data["manager_id"] = emp_id
        if not proj_data.get("manager_name"):
            proj_data["manager_name"] = current_user.name

    new_project = models.Project(**proj_data)
    db.add(new_project)
    db.commit()
    db.refresh(new_project)

    # Automatically add creator as a member of the new group
    creator_member = models.ProjectMember(
        project_id=new_project.id,
        employee_id=emp_id,
        employee_name=current_user.name,
        role="Team Lead" if is_lead else ("Department Head" if is_hod else "Member")
    )
    db.add(creator_member)

    # If it's a DM, also add the other participant(s) to ProjectMember
    if is_dm and dm_participant_names:
        for clean_name in dm_participant_names:
            if clean_name and clean_name.lower() != current_user.name.strip().lower():
                target_u = db.query(models.User).filter(
                    or_(models.User.name.ilike(clean_name), models.User.employee_id.ilike(clean_name))
                ).first()
                t_emp_id = (target_u.employee_id if target_u else None) or (str(target_u.id) if target_u else clean_name)
                db.add(models.ProjectMember(
                    project_id=new_project.id,
                    employee_id=t_emp_id,
                    employee_name=target_u.name if target_u else clean_name,
                    role="Member"
                ))

    db.commit()

    if new_project.lead_id:
        inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == new_project.lead_id).first()
        if inquiry:
            inquiry.status = "Converted"
            inquiry.conversion_status = "APPROVED"
            inquiry.project_id = new_project.id
            lead_docs = db.query(models.Document).filter(models.Document.lead_id == inquiry.id).all()
            for doc in lead_docs:
                doc.project_id = new_project.id
            db.commit()
            _log_lead_activity(
                db,
                inquiry.id,
                "CONVERTED",
                current_user.name,
                f"Lead converted to Project '{new_project.name}' (ID: {new_project.id}) by {current_user.name}."
            )
            if inquiry.assigned_employee_id:
                try:
                    _create_notification(
                        db,
                        employee_id=inquiry.assigned_employee_id,
                        title="Conversion Approved & Project Created",
                        message=f"Lead '{inquiry.customer_name}' was approved and converted into Project '{new_project.name}'.",
                        notif_type="PROJECT",
                        entity_type="project",
                        entity_id=str(new_project.id)
                    )
                except Exception:
                    pass

    _log_project_activity(db, new_project.id, f"Project '{new_project.name}' created with status '{new_project.status}'", performed_by=current_user.name)
    return new_project

@router.patch("/projects/{id}", response_model=schemas.ProjectResponse)
def update_project(
    id: int,
    data: schemas.ProjectUpdateRequest,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")

    if not is_user_project_manager_or_admin(db, project, current_user):
        raise HTTPException(status_code=403, detail="Admin or Project Manager privilege required to edit project metadata")

    update_data = data.model_dump(exclude_unset=True)
    changes = []
    for field, value in update_data.items():
        old_val = getattr(project, field)
        if old_val != value:
            changes.append(f"{field}: {old_val} -> {value}")
        setattr(project, field, value)

    db.commit()
    db.refresh(project)

    if changes:
        _log_project_activity(db, id, f"Updated project: {', '.join(changes)}", performed_by=current_user.name)

    tasks = db.query(models.Task).filter(models.Task.project_id == id).all()
    total_tasks = len(tasks)
    completed_tasks = len([t for t in tasks if (t.status or "").lower() in ["done", "completed"]])
    member_count = db.query(models.ProjectMember).filter(models.ProjectMember.project_id == id).count()

    p_dict = schemas.ProjectResponse.model_validate(project).model_dump()
    p_dict["member_count"] = member_count
    p_dict["total_tasks"] = total_tasks
    p_dict["completed_tasks"] = completed_tasks
    return schemas.ProjectResponse(**p_dict)

@router.post("/projects/{id}/archive", response_model=schemas.ProjectResponse)
def archive_project(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if (current_user.role or "").upper() != "ADMIN":
        raise HTTPException(status_code=403, detail="Admin privilege required to archive projects")

    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")
    project.archived_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(project)
    _log_project_activity(db, id, "Project archived", performed_by=current_user.name)
    return project

@router.post("/projects/{id}/unarchive", response_model=schemas.ProjectResponse)
def unarchive_project(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if (current_user.role or "").upper() != "ADMIN":
        raise HTTPException(status_code=403, detail="Admin privilege required to unarchive projects")

    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")
    project.archived_at = None
    db.commit()
    db.refresh(project)
    _log_project_activity(db, id, "Project unarchived", performed_by=current_user.name)
    return project

@router.delete("/projects/{id}")
def delete_project(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if (current_user.role or "").upper() != "ADMIN":
        raise HTTPException(status_code=403, detail="Admin privilege required to delete projects")

    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")
    # Cascading cleanup
    db.query(models.ProjectMember).filter(models.ProjectMember.project_id == id).delete()
    db.query(models.ProjectActivityLog).filter(models.ProjectActivityLog.project_id == id).delete()
    db.query(models.Task).filter(models.Task.project_id == id).delete()
    db.delete(project)
    db.commit()
    return {"success": True, "message": "Project and associated records deleted successfully"}

# ---------------------------------------------------------
# PROJECT MEMBERS
# ---------------------------------------------------------
@router.get("/projects/{id}/members", response_model=List[schemas.ProjectMemberResponse])
def get_project_members(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project(db, id, current_user):
        raise HTTPException(status_code=403, detail="Access denied. You are not authorized for this project.")

    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")
    return db.query(models.ProjectMember).filter(models.ProjectMember.project_id == id).all()

@router.post("/projects/{id}/members", response_model=schemas.ProjectMemberResponse, status_code=status.HTTP_201_CREATED)
def add_project_member(
    id: int,
    data: schemas.ProjectMemberCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")

    if not is_user_project_manager_or_admin(db, project, current_user):
        raise HTTPException(status_code=403, detail="Admin or Project Manager privilege required to add project members")

    existing = db.query(models.ProjectMember).filter(
        models.ProjectMember.project_id == id,
        models.ProjectMember.employee_id == data.employee_id
    ).first()
    if existing:
        raise HTTPException(status_code=400, detail="Employee already a member of this project")

    member = models.ProjectMember(
        project_id=id,
        employee_id=data.employee_id,
        employee_name=data.employee_name,
        role=data.role or "Member"
    )
    db.add(member)
    db.commit()
    db.refresh(member)
    _log_project_activity(db, id, f"Added team member '{data.employee_name or data.employee_id}'", performed_by=current_user.name)
    return member

@router.delete("/projects/{id}/members/{employee_id}")
async def remove_project_member(
    id: int,
    employee_id: str,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")

    if not is_user_project_manager_or_admin(db, project, current_user):
        raise HTTPException(status_code=403, detail="Admin or Project Manager privilege required to remove project members")

    member = db.query(models.ProjectMember).filter(
        models.ProjectMember.project_id == id,
        models.ProjectMember.employee_id == employee_id
    ).first()
    if not member:
        raise HTTPException(status_code=404, detail="Member not found in project")

    # RULE: Team Lead / Group Leader cannot leave or abandon the group
    is_lead_member = (
        (project.manager_id and project.manager_id.strip() == employee_id.strip()) or
        (member.role and member.role.lower() in ["leader", "team lead", "manager", "head"])
    )
    if is_lead_member:
        curr_emp_id = (current_user.employee_id or str(current_user.id)).strip()
        if curr_emp_id == employee_id.strip():
            raise HTTPException(
                status_code=400,
                detail="Team Leads / Group Leaders cannot leave their own group. Please contact Admin to reassign leadership."
            )
        if not is_admin_user(current_user):
            raise HTTPException(
                status_code=403,
                detail="Only Admin can remove or reassign a Team Lead from a group."
            )

    emp_name = member.employee_name or member.employee_id
    db.delete(member)
    db.commit()

    # Disconnect active project chat WebSocket connection immediately
    try:
        user_rec = db.query(models.User).filter(models.User.employee_id == employee_id).first()
        await project_ws_manager.disconnect_member(
            project_id=id,
            employee_id=employee_id,
            user_id=user_rec.id if user_rec else None
        )
    except Exception as e:
        print(f"Warning: Failed to disconnect member WebSocket: {e}")

    _log_project_activity(db, id, f"Removed team member '{emp_name}'", performed_by=current_user.name)
    return {"success": True, "message": "Member removed successfully"}


# ---------------------------------------------------------
# TASKS & PROJECT TASKS
# ---------------------------------------------------------
@router.get("/tasks", response_model=List[schemas.TaskResponse])
def get_tasks(
    date: Optional[datetime_date] = None,
    employee_id: Optional[str] = None,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    query = db.query(models.Task).filter(models.Task.is_deleted == False)

    emp_id = current_user.employee_id or str(current_user.id)
    is_admin = (current_user.role or "").upper() == "ADMIN"

    # 1. Identity & Scope Authorization
    if not is_admin:
        if is_department_head_user(current_user):
            dept_users = db.query(models.User.employee_id).filter(
                models.User.department == current_user.department,
                models.User.employee_id != None
            ).all()
            dept_emp_ids = [u[0] for u in dept_users if u[0]]
            query = query.filter(
                or_(
                    models.Task.assigned_to.in_(dept_emp_ids),
                    models.Task.assigned_to == emp_id,
                    models.Task.created_by == emp_id
                )
            )
        elif is_team_lead_user(current_user):
            led_projs = db.query(models.Project.id).filter(
                (models.Project.manager_id == emp_id) |
                (models.Project.manager_name.ilike(current_user.name or ""))
            ).all()
            led_proj_ids = [p[0] for p in led_projs]
            query = query.filter(
                or_(
                    models.Task.project_id.in_(led_proj_ids),
                    models.Task.assigned_to == emp_id,
                    models.Task.created_by == emp_id
                )
            )
        else:
            # Regular employee: MUST only see tasks assigned to them or created by them
            query = query.filter(
                or_(
                    models.Task.assigned_to == emp_id,
                    models.Task.created_by == emp_id
                )
            )
    else:
        # Admin sees every task in the workspace (optionally filtered by employee_id)
        if employee_id:
            query = query.filter(models.Task.assigned_to == employee_id)

    # 2. Date Semantics (Application timezone: Asia/Kolkata)
    # Selected date strictly matches canonical task work date (task_date).
    # Yesterday's tasks never appear on today's view merely because of due date or carry-over.
    if date:
        kolkata_tz = zoneinfo.ZoneInfo("Asia/Kolkata")
        start_dt = datetime(date.year, date.month, date.day, 0, 0, 0, tzinfo=kolkata_tz)
        end_dt = start_dt + timedelta(days=1)

        query = query.filter(
            or_(
                models.Task.task_date == date,
                and_(
                    models.Task.task_date == None,
                    models.Task.created_at >= start_dt,
                    models.Task.created_at < end_dt
                )
            )
        )

    tasks = query.order_by(models.Task.created_at.desc()).all()
    return _attach_task_metrics(db, tasks)

@router.get("/projects/{id}/tasks", response_model=List[schemas.TaskResponse])
def get_project_tasks(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project(db, id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project's tasks")

    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")
    tasks = db.query(models.Task).filter(
        models.Task.project_id == id,
        models.Task.is_deleted == False
    ).order_by(models.Task.created_at.desc()).all()
    return _attach_task_metrics(db, tasks)

@router.post("/tasks", response_model=schemas.TaskResponse, status_code=status.HTTP_201_CREATED)
def create_task(
    task: schemas.TaskCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    kolkata_tz = zoneinfo.ZoneInfo("Asia/Kolkata")
    today = datetime.now(kolkata_tz).date()
    now_dt = datetime.now(kolkata_tz)
    emp_id = current_user.employee_id or str(current_user.id)
    is_admin = (current_user.role or "").upper() == "ADMIN"

    valid_identifiers = {
        str(current_user.id),
        (current_user.employee_id or "").strip(),
        (current_user.email or "").strip().lower(),
    }
    valid_identifiers.discard("")

    # Authorization checks
    if not is_admin:
        target_assignee = (task.assigned_to or "").strip()
        if target_assignee and target_assignee not in valid_identifiers:
            if not can_user_assign_task(db, current_user, target_assignee, task.project_id):
                raise HTTPException(
                    status_code=403,
                    detail="Permission denied: Only Department Heads, Team Leads, and Admins can assign tasks to other employees."
                )
        if task.project_id and not is_user_authorized_for_project(db, task.project_id, current_user):
            raise HTTPException(status_code=403, detail="Project access required to create task")

    data = task.model_dump()
    data["created_by"] = emp_id

    # If employee and no assignee given, default to self-assignment
    if not data.get("assigned_to"):
        data["assigned_to"] = current_user.employee_id or str(current_user.id)
        data["assigned_employee_name"] = current_user.name
    elif not data.get("assigned_employee_name"):
        assigned_user = db.query(models.User).filter(
            (models.User.employee_id == data["assigned_to"]) |
            (models.User.id == int(data["assigned_to"]) if data["assigned_to"].isdigit() else False)
        ).first()
        if assigned_user:
            data["assigned_employee_name"] = assigned_user.name

    # Only stamp assigned_at when delegated/assigned to someone other than the creator
    # (Personal tasks for employee or admin have assigned_at = NULL)
    assigned_target = data.get("assigned_to")
    if assigned_target and assigned_target != emp_id:
        data["assigned_at"] = now_dt
    else:
        data["assigned_at"] = None

    # Default task_date to today if omitted
    if not data.get("task_date"):
        data["task_date"] = today

    # If status is already Done/Completed on creation, stamp completed_at
    if data.get("status") in ["Done", "Completed"]:
        data["completed_at"] = now_dt

    data["created_at"] = now_dt

    new_task = models.Task(**data)
    db.add(new_task)
    db.commit()
    db.refresh(new_task)

    # 1. Notification when Admin/manager assigns task to employee
    if new_task.assigned_to and new_task.assigned_to != emp_id:
        _create_notification(
            db=db,
            employee_id=new_task.assigned_to,
            title="New task assigned to you",
            message=f"Task '{new_task.title}' assigned by {current_user.name}.",
            notif_type="TASK",
            entity_type="task",
            entity_id=new_task.id
        )

    if new_task.project_id:
        _recompute_project_progress(db, new_task.project_id)
        _log_project_activity(db, new_task.project_id, f"Created task '{new_task.title}' assigned to '{new_task.assigned_employee_name or new_task.assigned_to or 'Unassigned'}'", performed_by=current_user.name)
    return new_task

@router.post("/projects/{id}/tasks", response_model=schemas.TaskResponse, status_code=status.HTTP_201_CREATED)
def create_project_task(
    id: int,
    task: schemas.TaskCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project(db, id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project")

    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")

    kolkata_tz = zoneinfo.ZoneInfo("Asia/Kolkata")
    today = datetime.now(kolkata_tz).date()
    now_dt = datetime.now(kolkata_tz)
    emp_id = current_user.employee_id or str(current_user.id)
    is_admin = is_admin_user(current_user)

    target_assignee = (task.assigned_to or "").strip()
    if not is_admin and target_assignee and target_assignee not in {str(current_user.id), (current_user.employee_id or "").strip()}:
        if not can_user_assign_task(db, current_user, target_assignee, id):
            raise HTTPException(
                status_code=403,
                detail="Permission denied: Only Team Leads, Department Heads, and Admins can assign tasks in this project."
            )

    data = task.model_dump()
    data["project_id"] = id
    data["created_by"] = emp_id

    assigned_target = data.get("assigned_to")
    if assigned_target and assigned_target != emp_id:
        data["assigned_at"] = now_dt
    else:
        data["assigned_at"] = None

    if not data.get("task_date"):
        data["task_date"] = today
    if data.get("status") in ["Done", "Completed"]:
        data["completed_at"] = now_dt

    new_task = models.Task(**data)
    db.add(new_task)
    db.commit()
    db.refresh(new_task)

    # Notification for project task assignment
    if new_task.assigned_to and new_task.assigned_to != emp_id:
        _create_notification(
            db=db,
            employee_id=new_task.assigned_to,
            title="New task assigned to you",
            message=f"Task '{new_task.title}' assigned by {current_user.name}.",
            notif_type="TASK",
            entity_type="task",
            entity_id=new_task.id
        )

    _recompute_project_progress(db, id)
    _log_project_activity(db, id, f"Created task '{new_task.title}' assigned to '{new_task.assigned_employee_name or new_task.assigned_to or 'Unassigned'}'", performed_by=current_user.name)
    return new_task

@router.patch("/tasks/{id}", response_model=schemas.TaskResponse)
def update_task(
    id: int,
    data: schemas.TaskUpdateRequest,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    kolkata_tz = zoneinfo.ZoneInfo("Asia/Kolkata")
    now_dt = datetime.now(kolkata_tz)
    emp_id = current_user.employee_id or str(current_user.id)
    is_admin = (current_user.role or "").upper() == "ADMIN"

    task = db.query(models.Task).filter(models.Task.id == id, models.Task.is_deleted == False).first()
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")

    # Authorization: Admin or task owner/assignee
    if not is_admin:
        if task.assigned_to != emp_id and task.created_by != emp_id:
            raise HTTPException(status_code=403, detail="Access denied to update this task")
        # Employee CANNOT edit Admin-assigned task fields (only status change allowed)
        if (task.created_by and task.created_by != emp_id) or task.assigned_at is not None:
            non_status_fields = [k for k in data.model_dump(exclude_unset=True).keys() if k != "status"]
            if non_status_fields:
                raise HTTPException(status_code=403, detail="Employees can only mark Admin-assigned tasks as Completed or Incomplete")
        if task.project_id and not is_user_authorized_for_project(db, task.project_id, current_user):
            raise HTTPException(status_code=403, detail="Access denied to update this task")

    update_data = data.model_dump(exclude_unset=True)
    old_assigned_to = task.assigned_to
    old_status = task.status
    old_title = task.title

    # 1. Handle Status Change (Completed / Reopened)
    status_changed = "status" in update_data and update_data["status"] != task.status
    if status_changed:
        new_status = update_data["status"]
        if new_status in ["Done", "Completed"]:
            if task.started_at is None:
                task.started_at = task.assigned_at or task.created_at or now_dt
            task.completed_at = now_dt
            task.progress_percent = 100
        elif new_status in ["Pending", "In Progress", "Running"]:
            task.completed_at = None
            if new_status in ["In Progress", "Running"] and task.started_at is None:
                task.started_at = now_dt

    # 2. Handle Assignment Change
    assignment_changed = "assigned_to" in update_data and update_data["assigned_to"] != task.assigned_to
    if assignment_changed:
        if not is_admin and update_data["assigned_to"] != emp_id:
            raise HTTPException(status_code=403, detail="Employees cannot reassign tasks to other employees")
        new_assignee = update_data["assigned_to"]
        if is_admin:
            if new_assignee and new_assignee != emp_id:
                task.assigned_at = now_dt
            else:
                task.assigned_at = None
        else:
            task.assigned_at = None

    for field, value in update_data.items():
        setattr(task, field, value)

    task.updated_at = now_dt
    db.commit()
    db.refresh(task)

    # ── Notification Triggers ────────────────────────────────────────────────
    # A. Employee completes task created by Admin
    if status_changed and task.status in ["Done", "Completed"]:
        if task.created_by and task.created_by != emp_id:
            _create_notification(
                db=db,
                employee_id=task.created_by,
                title="Task Completed",
                message=f"{current_user.name} completed: {task.title}",
                notif_type="TASK",
                entity_type="task",
                entity_id=task.id
            )

    # B. Admin reassigns task to a new employee
    if assignment_changed and task.assigned_to and task.assigned_to != emp_id:
        _create_notification(
            db=db,
            employee_id=task.assigned_to,
            title="New task assigned to you",
            message=f"Task '{task.title}' has been assigned to you by {current_user.name}.",
            notif_type="TASK",
            entity_type="task",
            entity_id=task.id
        )

    # C. Admin materially edits an assigned task (title, description, deadline, priority)
    elif is_admin and task.assigned_to and task.assigned_to != emp_id and not assignment_changed:
        material_changes = [k for k in ["title", "description", "due_date", "priority"] if k in update_data]
        if material_changes:
            _create_notification(
                db=db,
                employee_id=task.assigned_to,
                title="Task Updated",
                message=f"Task '{task.title}' details updated by {current_user.name}.",
                notif_type="TASK",
                entity_type="task",
                entity_id=task.id
            )

    if task.project_id:
        _recompute_project_progress(db, task.project_id)
        if status_changed:
            _log_project_activity(db, task.project_id, f"Task '{task.title}' status changed to '{task.status}'", performed_by=current_user.name)

    return task

@router.delete("/tasks/{id}")
def delete_task(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    kolkata_tz = zoneinfo.ZoneInfo("Asia/Kolkata")
    now_dt = datetime.now(kolkata_tz)
    emp_id = current_user.employee_id or str(current_user.id)
    is_admin = (current_user.role or "").upper() == "ADMIN"

    task = db.query(models.Task).filter(models.Task.id == id, models.Task.is_deleted == False).first()
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")

    # Authorization:
    # Admin can delete any task.
    # Employee can ONLY delete tasks they personally created (created_by == emp_id).
    # Employee CANNOT delete tasks assigned by Admin (where created_by != emp_id).
    if not is_admin:
        if task.created_by != emp_id:
            raise HTTPException(status_code=403, detail="Employees can only delete tasks personally created by them")

    # Immediate Server-Side Soft Delete
    task.is_deleted = True
    task.updated_at = now_dt
    db.commit()

    if task.project_id:
        _recompute_project_progress(db, task.project_id)
        _log_project_activity(db, task.project_id, f"Deleted task '{task.title}'", performed_by=current_user.name)

    return {"success": True, "message": "Task deleted successfully", "id": id}

@router.post("/tasks/{id}/restore", response_model=schemas.TaskResponse)
def restore_task(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    kolkata_tz = zoneinfo.ZoneInfo("Asia/Kolkata")
    now_dt = datetime.now(kolkata_tz)
    emp_id = current_user.employee_id or str(current_user.id)
    is_admin = (current_user.role or "").upper() == "ADMIN"

    task = db.query(models.Task).filter(models.Task.id == id).first()
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")

    if not task.is_deleted:
        return task

    # Authorization: Must be Admin or the author
    if not is_admin and task.created_by != emp_id:
        raise HTTPException(status_code=403, detail="Access denied to restore this task")

    task.is_deleted = False
    task.updated_at = now_dt
    db.commit()
    db.refresh(task)

    if task.project_id:
        _recompute_project_progress(db, task.project_id)
        _log_project_activity(db, task.project_id, f"Restored task '{task.title}'", performed_by=current_user.name)

    return task


def _attach_task_metrics(db: Session, tasks: List[models.Task]) -> List[models.Task]:
    if not tasks:
        return tasks
    kolkata_tz = zoneinfo.ZoneInfo("Asia/Kolkata")
    now_dt = datetime.now(kolkata_tz).date()
    task_ids = [t.id for t in tasks]
    counts_rows = (
        db.query(models.TaskDailyUpdate.task_id, func.count(models.TaskDailyUpdate.id))
        .filter(models.TaskDailyUpdate.task_id.in_(task_ids))
        .group_by(models.TaskDailyUpdate.task_id)
        .all()
    )
    counts_map = {tid: cnt for tid, cnt in counts_rows}

    for t in tasks:
        cnt = counts_map.get(t.id, 0)
        setattr(t, "updates_count", cnt)
        start_ref = t.started_at or t.assigned_at or t.created_at
        if start_ref is None or (t.status in ["Pending"] and t.started_at is None and cnt == 0):
            setattr(t, "days_taken", 0)
        else:
            start_d = start_ref.date() if hasattr(start_ref, "date") else start_ref
            end_ref = t.completed_at if (t.status in ["Done", "Completed"] and t.completed_at) else None
            end_d = end_ref.date() if (end_ref and hasattr(end_ref, "date")) else now_dt
            setattr(t, "days_taken", max(1, (end_d - start_d).days + 1))
    return tasks


@router.get("/tasks/{task_id}/updates", response_model=List[schemas.TaskDailyUpdateResponse])
def get_task_daily_updates(
    task_id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    task = db.query(models.Task).filter(models.Task.id == task_id, models.Task.is_deleted == False).first()
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")

    emp_id = current_user.employee_id or str(current_user.id)
    is_admin = (current_user.role or "").upper() == "ADMIN"
    if not is_admin:
        if task.assigned_to != emp_id and task.created_by != emp_id:
            if not (task.project_id and is_user_authorized_for_project(db, task.project_id, current_user)):
                raise HTTPException(status_code=403, detail="Access denied")

    return (
        db.query(models.TaskDailyUpdate)
        .filter(models.TaskDailyUpdate.task_id == task_id)
        .order_by(models.TaskDailyUpdate.update_date.desc(), models.TaskDailyUpdate.created_at.desc())
        .all()
    )


@router.post("/tasks/{task_id}/updates", response_model=schemas.TaskDailyUpdateResponse, status_code=status.HTTP_201_CREATED)
async def create_task_daily_update(
    task_id: int,
    payload: schemas.TaskDailyUpdateCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    if not payload.summary.strip():
        raise HTTPException(status_code=400, detail="Daily update summary is required.")

    task = db.query(models.Task).filter(models.Task.id == task_id, models.Task.is_deleted == False).first()
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")

    emp_id = current_user.employee_id or str(current_user.id)
    is_admin = (current_user.role or "").upper() == "ADMIN"
    if not is_admin:
        if task.assigned_to != emp_id and task.created_by != emp_id:
            if not (task.project_id and is_user_authorized_for_project(db, task.project_id, current_user)):
                raise HTTPException(status_code=403, detail="Access denied to post update for this task")

    kolkata_tz = zoneinfo.ZoneInfo("Asia/Kolkata")
    now_dt = datetime.now(kolkata_tz)
    upd_date = payload.update_date or now_dt.date()
    progress_val = max(0, min(100, int(payload.progress_percent)))

    upd = models.TaskDailyUpdate(
        task_id=task_id,
        employee_id=emp_id,
        employee_name=current_user.name or current_user.email,
        update_date=upd_date,
        summary=payload.summary.strip(),
        blockers=payload.blockers.strip() if payload.blockers else None,
        hours_spent=max(0.0, float(payload.hours_spent)),
        progress_percent=progress_val,
        status_after=payload.status_after or task.status,
    )
    db.add(upd)

    if task.started_at is None:
        task.started_at = now_dt
    task.progress_percent = progress_val
    if payload.status_after:
        task.status = payload.status_after
        if payload.status_after in ["Done", "Completed"]:
            task.completed_at = now_dt
            task.progress_percent = 100
        elif payload.status_after in ["Pending", "In Progress", "Running"]:
            task.completed_at = None
    task.updated_at = now_dt

    if task.project_id:
        _recompute_project_progress(db, task.project_id)
        _log_project_activity(
            db,
            task.project_id,
            f"Daily update on '{task.title}' ({progress_val}%): {payload.summary.strip()[:80]}",
            performed_by=current_user.name or emp_id,
        )

    # Notify task creator / admin if employee posted update
    if task.created_by and task.created_by != emp_id:
        _create_notification(
            db=db,
            employee_id=task.created_by,
            title=f"Task Update: {task.title}",
            message=f"{current_user.name or emp_id} posted a daily update ({progress_val}%): {payload.summary.strip()[:100]}",
            notif_type="TASK",
            entity_type="task",
            entity_id=str(task.id),
        )

    db.commit()
    db.refresh(upd)
    return upd


@router.get("/my-task-updates", response_model=List[schemas.TaskDailyUpdateResponse])
def get_my_task_updates_feed(
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    emp_id = current_user.employee_id or str(current_user.id)
    is_admin = (current_user.role or "").upper() == "ADMIN"
    q = db.query(models.TaskDailyUpdate, models.Task.title).join(
        models.Task, models.Task.id == models.TaskDailyUpdate.task_id
    )
    if not is_admin:
        q = q.filter(
            or_(
                models.TaskDailyUpdate.employee_id == emp_id,
                models.Task.assigned_to == emp_id,
                models.Task.created_by == emp_id,
            )
        )
    rows = q.order_by(models.TaskDailyUpdate.update_date.desc(), models.TaskDailyUpdate.created_at.desc()).limit(100).all()
    results = []
    for upd, t_title in rows:
        setattr(upd, "task_title", t_title)
        results.append(upd)
    return results


@router.get("/admin/task-updates", response_model=List[schemas.TaskDailyUpdateResponse])
def get_admin_task_updates_feed(
    employee_id: Optional[str] = None,
    task_id: Optional[int] = None,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    if (current_user.role or "").upper() != "ADMIN":
        raise HTTPException(status_code=403, detail="Admin access required")
    q = db.query(models.TaskDailyUpdate, models.Task.title).join(
        models.Task, models.Task.id == models.TaskDailyUpdate.task_id
    )
    if employee_id:
        q = q.filter(models.TaskDailyUpdate.employee_id == employee_id)
    if task_id:
        q = q.filter(models.TaskDailyUpdate.task_id == task_id)
    rows = q.order_by(models.TaskDailyUpdate.update_date.desc(), models.TaskDailyUpdate.created_at.desc()).limit(200).all()
    results = []
    for upd, t_title in rows:
        setattr(upd, "task_title", t_title)
        results.append(upd)
    return results

@router.get("/projects/{id}/activity", response_model=List[schemas.ProjectActivityLogResponse])
def get_project_activity(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project(db, id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project's activity history")

    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")
    return db.query(models.ProjectActivityLog).filter(
        models.ProjectActivityLog.project_id == id
    ).order_by(models.ProjectActivityLog.created_at.desc()).all()


# ---------------------------------------------------------
# INQUIRIES / LEADS (SECURED RBAC & PRIVACY)
# ---------------------------------------------------------

def _log_lead_activity(db: Session, lead_id: int, action: str, performed_by: Optional[str], details: Optional[str] = None):
    try:
        log = models.LeadActivityLog(
            lead_id=lead_id,
            action=action,
            performed_by=performed_by,
            details=details
        )
        db.add(log)
        db.commit()
    except Exception as e:
        print(f"Warning: Failed to log lead activity: {e}")

def _verify_lead_access(id: int, current_user: models.User, db: Session, admin_only: bool = False) -> models.Inquiry:
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Inquiry not found")
    
    is_admin = (current_user.role or "").upper() == "ADMIN"
    if admin_only and not is_admin:
        raise HTTPException(status_code=403, detail="Admin privilege required for this action")

    if not is_admin:
        if inquiry.assigned_employee_id != current_user.employee_id or not inquiry.is_visible_to_employee:
            raise HTTPException(status_code=403, detail="You do not have permission to access this lead")

    return inquiry

@router.get("/inquiries")
def get_inquiries(
    handler_type: Optional[str] = None,
    assigned_employee_id: Optional[str] = None,
    status_filter: Optional[str] = Query(None, alias="status"),
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    query = db.query(models.Inquiry)
    is_admin = (current_user.role or "").upper() == "ADMIN"

    if not is_admin:
        if current_user.employee_id:
            query = query.filter(
                models.Inquiry.assigned_employee_id == current_user.employee_id,
                models.Inquiry.is_visible_to_employee == True
            )
        else:
            return []
    else:
        if handler_type:
            query = query.filter(models.Inquiry.handler_type == handler_type)
        if assigned_employee_id:
            query = query.filter(models.Inquiry.assigned_employee_id == assigned_employee_id)

    if status_filter and status_filter.lower() != "all":
        query = query.filter(models.Inquiry.status == status_filter)
        
    inquiries = query.order_by(models.Inquiry.created_at.desc()).all()
    
    if is_admin:
        if inquiries:
            lead_ids = [inq.id for inq in inquiries]
            all_contacts = db.query(models.LeadContact).filter(
                models.LeadContact.lead_id.in_(lead_ids)
            ).order_by(models.LeadContact.created_at.asc()).all()
            contacts_by_lead = defaultdict(list)
            for contact in all_contacts:
                contacts_by_lead[contact.lead_id].append(contact)
            for inq in inquiries:
                inq.contacts = contacts_by_lead.get(inq.id, [])
        return [schemas.InquiryResponse.model_validate(inq) for inq in inquiries]
    else:
        # Return sanitized employee response
        return [schemas.EmployeeInquiryResponse.model_validate(inq) for inq in inquiries]

@router.get("/inquiries/{id}")
def get_inquiry_by_id(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    inquiry = _verify_lead_access(id, current_user, db, admin_only=False)
    is_admin = (current_user.role or "").upper() == "ADMIN"
    if is_admin:
        inquiry.contacts = db.query(models.LeadContact).filter(models.LeadContact.lead_id == inquiry.id).order_by(models.LeadContact.created_at.asc()).all()
        return schemas.InquiryResponse.model_validate(inquiry)
    else:
        return schemas.EmployeeInquiryResponse.model_validate(inquiry)

@router.post("/inquiries", response_model=schemas.InquiryResponse, status_code=status.HTTP_201_CREATED)
def create_inquiry(
    inquiry: schemas.InquiryCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    inquiry_data = inquiry.model_dump(exclude={"extra_phones"})
    
    # Automatically record creator and assignment info
    inquiry_data["created_by"] = current_user.name
    inquiry_data["status"] = "New"  # Auto-default newly created lead to New
    inquiry_data["is_visible_to_employee"] = True

    if inquiry.handler_type == "ADMIN" or not inquiry.assigned_employee_id:
        inquiry_data["handler_type"] = "ADMIN"
        inquiry_data["assigned_employee_id"] = current_user.employee_id
        inquiry_data["assigned_employee_name"] = current_user.name
        inquiry_data["assigned_by"] = current_user.name
    else:
        inquiry_data["handler_type"] = "EMPLOYEE"
        inquiry_data["assigned_by"] = current_user.name

    new_inquiry = models.Inquiry(**inquiry_data)
    db.add(new_inquiry)
    db.commit()
    db.refresh(new_inquiry)

    # 1. Primary phone contact
    if new_inquiry.phone:
        primary_contact = models.LeadContact(
            lead_id=new_inquiry.id,
            contact_name=new_inquiry.customer_name,
            phone_number=new_inquiry.phone,
            contact_type="Primary",
            is_primary=True
        )
        db.add(primary_contact)

    # 2. Secondary phone contacts
    if inquiry.extra_phones:
        for p in inquiry.extra_phones:
            cleaned_p = p.strip()
            if cleaned_p and cleaned_p != new_inquiry.phone:
                sec_contact = models.LeadContact(
                    lead_id=new_inquiry.id,
                    contact_name=new_inquiry.customer_name,
                    phone_number=cleaned_p,
                    contact_type="Secondary",
                    is_primary=False
                )
                db.add(sec_contact)

    # 3. Log initial assignment history if assigned to an employee
    if new_inquiry.assigned_employee_id:
        assign_hist = models.LeadAssignmentHistory(
            lead_id=new_inquiry.id,
            previous_employee_id=None,
            previous_employee_name=None,
            new_employee_id=new_inquiry.assigned_employee_id,
            new_employee_name=new_inquiry.assigned_employee_name,
            assigned_by=current_user.name,
            assignment_note=new_inquiry.assignment_note
        )
        db.add(assign_hist)

    db.commit()
    db.refresh(new_inquiry)

    # 4. Activity log
    _log_lead_activity(
        db,
        new_inquiry.id,
        "CREATED",
        current_user.name,
        f"Lead created by {current_user.name}." + (f" Assigned to {new_inquiry.assigned_employee_name}." if new_inquiry.assigned_employee_name else "")
    )

    # 5. Notification if assigned to another employee
    if new_inquiry.handler_type == "EMPLOYEE" and new_inquiry.assigned_employee_id and new_inquiry.assigned_employee_id != current_user.employee_id:
        try:
            notif = models.Notification(
                employee_id=new_inquiry.assigned_employee_id,
                title="New Lead Assigned",
                message=f"Lead '{new_inquiry.customer_name}' ({new_inquiry.subject}) has been assigned to you by {current_user.name}." + (f" Note: {new_inquiry.assignment_note}" if new_inquiry.assignment_note else ""),
                type="LEAD",
                entity_type="lead",
                entity_id=str(new_inquiry.id)
            )
            db.add(notif)
            db.commit()
        except Exception as e:
            print(f"Warning: Failed to create lead assignment notification: {e}")

    new_inquiry.contacts = db.query(models.LeadContact).filter(models.LeadContact.lead_id == new_inquiry.id).all()
    return new_inquiry

@router.patch("/inquiries/{id}", response_model=schemas.InquiryResponse)
def update_inquiry(
    id: int,
    data: schemas.InquiryUpdateRequest,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    is_admin = (current_user.role or "").upper() == "ADMIN"
    inquiry = _verify_lead_access(id, current_user, db, admin_only=False)
    
    old_assigned = inquiry.assigned_employee_id
    old_assigned_name = inquiry.assigned_employee_name
    old_status = inquiry.status

    update_data = data.model_dump(exclude_unset=True)

    # If employee is updating, only allow permitted fields
    if not is_admin:
        disallowed_fields = {"customer_name", "company_name", "email", "phone", "budget", "notes", "assigned_employee_id", "assigned_employee_name", "is_visible_to_employee"}
        for f in disallowed_fields:
            update_data.pop(f, None)

    # Track reassignment
    new_assigned = update_data.get("assigned_employee_id")
    is_reassigned = False
    if is_admin and new_assigned is not None and new_assigned != old_assigned:
        is_reassigned = True
        assign_hist = models.LeadAssignmentHistory(
            lead_id=inquiry.id,
            previous_employee_id=old_assigned,
            previous_employee_name=old_assigned_name,
            new_employee_id=new_assigned,
            new_employee_name=update_data.get("assigned_employee_name"),
            assigned_by=current_user.name,
            assignment_note=update_data.get("assignment_note")
        )
        db.add(assign_hist)

    for field, value in update_data.items():
        setattr(inquiry, field, value)

    db.commit()
    db.refresh(inquiry)

    # Activity log
    if is_reassigned:
        _log_lead_activity(
            db,
            inquiry.id,
            "REASSIGNED",
            current_user.name,
            f"Reassigned from {old_assigned_name or 'None'} to {inquiry.assigned_employee_name} by {current_user.name}."
        )
    else:
        _log_lead_activity(
            db,
            inquiry.id,
            "UPDATED",
            current_user.name,
            f"Lead updated by {current_user.name}."
        )

    # Reassignment notification
    if is_reassigned and inquiry.assigned_employee_id and inquiry.assigned_employee_id != current_user.employee_id:
        try:
            notif = models.Notification(
                employee_id=inquiry.assigned_employee_id,
                title="Lead Assigned / Reassigned",
                message=f"Lead '{inquiry.customer_name}' ({inquiry.subject}) has been assigned to you by {current_user.name}.",
                type="LEAD",
                entity_type="lead",
                entity_id=str(inquiry.id)
            )
            db.add(notif)
            db.commit()
        except Exception as e:
            print(f"Warning: Failed to create reassignment notification: {e}")

    inquiry.contacts = db.query(models.LeadContact).filter(models.LeadContact.lead_id == inquiry.id).all()
    return inquiry

@router.patch("/inquiries/{id}/status", response_model=schemas.InquiryResponse)
def update_inquiry_status(
    id: int,
    data: schemas.InquiryStatusUpdate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    inquiry = _verify_lead_access(id, current_user, db, admin_only=False)
    
    old_status = inquiry.status
    inquiry.status = data.status
    if (data.status or "").lower() == "lost" and data.lost_reason:
        inquiry.lost_reason = data.lost_reason
    db.commit()
    db.refresh(inquiry)

    _log_lead_activity(
        db,
        inquiry.id,
        "STATUS_CHANGED",
        current_user.name,
        f"Status changed from {old_status} to {data.status} by {current_user.name}."
    )

    # Notification if status changed
    if old_status != data.status and inquiry.assigned_employee_id:
        try:
            notif = models.Notification(
                employee_id=inquiry.assigned_employee_id,
                title=f"Lead Status Updated: {data.status}",
                message=f"Lead '{inquiry.customer_name}' status changed to {data.status}.",
                type="LEAD",
                entity_type="lead",
                entity_id=str(inquiry.id)
            )
            db.add(notif)
            db.commit()
        except Exception:
            pass

    inquiry.contacts = db.query(models.LeadContact).filter(models.LeadContact.lead_id == inquiry.id).all()
    return inquiry

@router.patch("/inquiries/{id}/visibility")
def update_inquiry_visibility(
    id: int,
    data: schemas.InquiryVisibilityUpdate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    inquiry = _verify_lead_access(id, current_user, db, admin_only=True)
    inquiry.is_visible_to_employee = data.is_visible_to_employee
    db.commit()
    db.refresh(inquiry)

    status_str = "visible to" if data.is_visible_to_employee else "hidden from"
    _log_lead_activity(
        db,
        inquiry.id,
        "VISIBILITY_CHANGED",
        current_user.name,
        f"Lead made {status_str} employee by {current_user.name}."
    )
    return {"success": True, "is_visible_to_employee": inquiry.is_visible_to_employee}

@router.post("/inquiries/{id}/request-conversion", response_model=schemas.InquiryResponse)
def request_lead_conversion(
    id: int,
    data: schemas.InquiryConversionRequest,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    inquiry = _verify_lead_access(id, current_user, db, admin_only=False)
    
    if inquiry.project_id or (inquiry.status or "").lower() == "converted":
        raise HTTPException(status_code=400, detail="This lead is already converted to a project.")
        
    inquiry.conversion_status = "PENDING"
    inquiry.conversion_notes = data.notes
    inquiry.conversion_requested_by = current_user.name
    inquiry.conversion_requested_at = datetime.now(timezone.utc)
    inquiry.conversion_rejection_reason = None
    if data.quoted_budget is not None and data.quoted_budget > 0:
        inquiry.quoted_budget = data.quoted_budget
    db.commit()
    db.refresh(inquiry)

    _log_lead_activity(
        db,
        inquiry.id,
        "CONVERSION_REQUESTED",
        current_user.name,
        f"Project conversion requested by {current_user.name}." + (f" Note: {data.notes}" if data.notes else "")
    )

    # Notify Admins
    try:
        admins = db.query(models.User).filter(func.upper(models.User.role) == "ADMIN").all()
        for admin in admins:
            _create_notification(
                db,
                user_id=admin.id,
                title="Project Conversion Request",
                message=f"{current_user.name} requested project conversion for lead '{inquiry.customer_name}'.",
                notif_type="LEAD",
                entity_type="lead",
                entity_id=str(inquiry.id)
            )
    except Exception:
        pass

    inquiry.contacts = db.query(models.LeadContact).filter(models.LeadContact.lead_id == inquiry.id).all()
    return inquiry

@router.post("/inquiries/{id}/reject-conversion", response_model=schemas.InquiryResponse)
def reject_lead_conversion(
    id: int,
    data: schemas.InquiryConversionRejectRequest,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    inquiry = _verify_lead_access(id, current_user, db, admin_only=True)
    
    inquiry.conversion_status = "REJECTED"
    inquiry.conversion_rejection_reason = data.reason
    db.commit()
    db.refresh(inquiry)

    _log_lead_activity(
        db,
        inquiry.id,
        "CONVERSION_REJECTED",
        current_user.name,
        f"Project conversion rejected by {current_user.name}. Reason: {data.reason}"
    )

    # Notify assigned employee
    if inquiry.assigned_employee_id:
        try:
            _create_notification(
                db,
                employee_id=inquiry.assigned_employee_id,
                title="Conversion Request Rejected",
                message=f"Conversion request for lead '{inquiry.customer_name}' was rejected: {data.reason}",
                notif_type="LEAD",
                entity_type="lead",
                entity_id=str(inquiry.id)
            )
        except Exception:
            pass

    inquiry.contacts = db.query(models.LeadContact).filter(models.LeadContact.lead_id == inquiry.id).all()
    return inquiry

@router.post("/inquiries/{id}/convert", response_model=schemas.ProjectResponse)
def convert_lead_to_project(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    inquiry = _verify_lead_access(id, current_user, db, admin_only=False)
    
    if inquiry.project_id or (inquiry.status or "").lower() == "converted":
        existing_proj = db.query(models.Project).filter(models.Project.id == inquiry.project_id).first() if inquiry.project_id else None
        if existing_proj:
            raise HTTPException(status_code=400, detail=f"Lead is already converted to Project '{existing_proj.name}' (ID: {existing_proj.id}).")
    
    proj_name = inquiry.subject if (inquiry.subject and inquiry.subject.strip()) else f"Project for {inquiry.customer_name}"
    new_project = models.Project(
        name=proj_name,
        client_name=inquiry.customer_name,
        company_name=inquiry.company_name,
        lead_id=inquiry.id,
        budget=inquiry.budget or 0.0,
        status="Pending",
        priority=inquiry.priority or "Medium",
        description=inquiry.requirements if inquiry.requirements else inquiry.message,
        progress=0.0
    )
    db.add(new_project)
    db.commit()
    db.refresh(new_project)

    inquiry.status = "Converted"
    inquiry.conversion_status = "APPROVED"
    inquiry.project_id = new_project.id
    db.commit()

    lead_docs = db.query(models.Document).filter(models.Document.lead_id == id).all()
    for doc in lead_docs:
        doc.project_id = new_project.id
    if lead_docs:
        db.commit()

    _log_lead_activity(
        db,
        inquiry.id,
        "CONVERTED",
        current_user.name,
        f"Lead converted to Project '{new_project.name}' (ID: {new_project.id}) by {current_user.name}."
    )

    if inquiry.assigned_employee_id:
        try:
            notif = models.Notification(
                employee_id=inquiry.assigned_employee_id,
                title="Lead Converted to Project",
                message=f"Lead '{inquiry.customer_name}' was converted into Project '{new_project.name}'.",
                type="PROJECT",
                entity_type="project",
                entity_id=str(new_project.id)
            )
            db.add(notif)
            db.commit()
        except Exception:
            pass

    tasks = db.query(models.Task).filter(models.Task.project_id == new_project.id).all()
    p_dict = schemas.ProjectResponse.model_validate(new_project).model_dump()
    p_dict["member_count"] = 0
    p_dict["total_tasks"] = len(tasks)
    p_dict["completed_tasks"] = 0
    return schemas.ProjectResponse(**p_dict)

@router.delete("/inquiries/{id}")
def delete_inquiry(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    inquiry = _verify_lead_access(id, current_user, db, admin_only=True)
    
    db.query(models.LeadAssignmentHistory).filter(models.LeadAssignmentHistory.lead_id == id).delete()
    db.query(models.LeadActivityLog).filter(models.LeadActivityLog.lead_id == id).delete()
    db.query(models.LeadFollowup).filter(models.LeadFollowup.inquiry_id == id).delete()
    db.query(models.LeadPayment).filter(models.LeadPayment.inquiry_id == id).delete()
    db.query(models.LeadWhatsAppMessage).filter(models.LeadWhatsAppMessage.inquiry_id == id).delete()
    db.query(models.LeadContact).filter(models.LeadContact.lead_id == id).delete()
    db.delete(inquiry)
    db.commit()
    return {"success": True, "message": "Inquiry deleted successfully"}

# ---------------------------------------------------------
# LEAD CONTACTS (ADMIN ONLY)
# ---------------------------------------------------------
@router.get("/inquiries/{id}/contacts", response_model=List[schemas.LeadContactResponse])
def get_contacts(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    _verify_lead_access(id, current_user, db, admin_only=True)
    return db.query(models.LeadContact).filter(
        models.LeadContact.lead_id == id
    ).order_by(models.LeadContact.created_at.asc()).all()

@router.post("/inquiries/{id}/contacts", response_model=schemas.LeadContactResponse, status_code=status.HTTP_201_CREATED)
def add_contact(
    id: int,
    data: schemas.LeadContactCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    inquiry = _verify_lead_access(id, current_user, db, admin_only=True)
    if data.is_primary:
        db.query(models.LeadContact).filter(models.LeadContact.lead_id == id).update({"is_primary": False})
        inquiry.phone = data.phone_number

    contact = models.LeadContact(
        lead_id=id,
        contact_name=data.contact_name,
        phone_number=data.phone_number,
        contact_type=data.contact_type or "Phone",
        is_primary=data.is_primary or False,
    )
    db.add(contact)
    db.commit()
    db.refresh(contact)
    return contact

@router.delete("/inquiries/{id}/contacts/{contact_id}")
def delete_contact(
    id: int,
    contact_id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    _verify_lead_access(id, current_user, db, admin_only=True)
    contact = db.query(models.LeadContact).filter(
        models.LeadContact.id == contact_id,
        models.LeadContact.lead_id == id
    ).first()
    if not contact:
        raise HTTPException(status_code=404, detail="Contact not found")
    db.delete(contact)
    db.commit()
    return {"success": True, "message": "Contact deleted successfully"}

# ---------------------------------------------------------
# LEAD FOLLOW-UPS (ADMIN & ASSIGNED EMPLOYEE)
# ---------------------------------------------------------
@router.get("/inquiries/{id}/followups", response_model=List[schemas.LeadFollowupResponse])
def get_followups(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    _verify_lead_access(id, current_user, db, admin_only=False)
    return db.query(models.LeadFollowup).filter(
        models.LeadFollowup.inquiry_id == id
    ).order_by(models.LeadFollowup.created_at.desc()).all()

@router.post("/inquiries/{id}/followups", response_model=schemas.LeadFollowupResponse, status_code=status.HTTP_201_CREATED)
def add_followup(
    id: int,
    data: schemas.LeadFollowupCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    inquiry = _verify_lead_access(id, current_user, db, admin_only=False)
    if inquiry.status == "New":
        inquiry.status = "Contacted"
    if data.followup_date:
        inquiry.next_followup = data.followup_date
    followup = models.LeadFollowup(
        inquiry_id=id,
        note=data.note,
        followup_date=data.followup_date,
        followup_type=data.followup_type or "Call",
        is_completed=data.is_completed or False,
    )
    db.add(followup)
    db.commit()
    db.refresh(followup)

    _log_lead_activity(
        db,
        inquiry.id,
        "FOLLOWUP_ADDED",
        current_user.name,
        f"Follow-up added by {current_user.name}: {data.note[:50]}..."
    )
    return followup

@router.put("/inquiries/{id}/followups/{followup_id}", response_model=schemas.LeadFollowupResponse)
def update_followup(
    id: int,
    followup_id: int,
    data: schemas.LeadFollowupCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    _verify_lead_access(id, current_user, db, admin_only=False)
    followup = db.query(models.LeadFollowup).filter(
        models.LeadFollowup.id == followup_id,
        models.LeadFollowup.inquiry_id == id
    ).first()
    if not followup:
        raise HTTPException(status_code=404, detail="Follow-up not found")
    followup.note = data.note
    if data.followup_date is not None:
        followup.followup_date = data.followup_date
    if data.followup_type:
        followup.followup_type = data.followup_type
    db.commit()
    db.refresh(followup)
    return followup

@router.delete("/inquiries/{id}/followups/{followup_id}")
def delete_followup(
    id: int,
    followup_id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    _verify_lead_access(id, current_user, db, admin_only=False)
    followup = db.query(models.LeadFollowup).filter(
        models.LeadFollowup.id == followup_id,
        models.LeadFollowup.inquiry_id == id
    ).first()
    if not followup:
        raise HTTPException(status_code=404, detail="Follow-up not found")
    db.delete(followup)
    db.commit()
    return {"message": "Follow-up deleted successfully"}

# ---------------------------------------------------------
# LEAD DOCUMENTS (ADMIN & ASSIGNED EMPLOYEE)
# ---------------------------------------------------------
@router.get("/inquiries/{id}/documents", response_model=List[schemas.DocumentResponse])
def get_lead_documents(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    _verify_lead_access(id, current_user, db, admin_only=False)
    return db.query(models.Document).filter(models.Document.lead_id == id).order_by(models.Document.created_at.desc()).all()

@router.post("/inquiries/{id}/documents", response_model=schemas.DocumentResponse, status_code=status.HTTP_201_CREATED)
def upload_lead_document(
    id: int,
    doc: schemas.DocumentCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    inquiry = _verify_lead_access(id, current_user, db, admin_only=False)
    new_doc = models.Document(
        title=doc.title,
        file_path=doc.file_path,
        file_type=doc.file_type,
        uploaded_by=doc.uploaded_by or current_user.name,
        lead_id=id,
        project_id=inquiry.project_id
    )
    db.add(new_doc)
    db.commit()
    db.refresh(new_doc)
    return new_doc

# ---------------------------------------------------------
# LEAD PAYMENTS (ADMIN ONLY)
# ---------------------------------------------------------
@router.get("/inquiries/{id}/payments", response_model=List[schemas.LeadPaymentResponse])
def get_payments(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    _verify_lead_access(id, current_user, db, admin_only=True)
    return db.query(models.LeadPayment).filter(
        models.LeadPayment.inquiry_id == id
    ).order_by(models.LeadPayment.created_at.desc()).all()

@router.post("/inquiries/{id}/payments", response_model=schemas.LeadPaymentResponse, status_code=status.HTTP_201_CREATED)
def add_payment(
    id: int,
    data: schemas.LeadPaymentCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    _verify_lead_access(id, current_user, db, admin_only=True)
    payment = models.LeadPayment(inquiry_id=id, **data.model_dump())
    db.add(payment)
    db.commit()
    db.refresh(payment)
    return payment

# ---------------------------------------------------------
# LEAD WHATSAPP MESSAGE (ADMIN ONLY)
# ---------------------------------------------------------
@router.get("/inquiries/{id}/whatsapp-message", response_model=Optional[schemas.LeadWhatsAppMessageResponse])
def get_whatsapp_message(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    _verify_lead_access(id, current_user, db, admin_only=True)
    return db.query(models.LeadWhatsAppMessage).filter(
        models.LeadWhatsAppMessage.inquiry_id == id
    ).first()

@router.post("/inquiries/{id}/whatsapp-message", response_model=schemas.LeadWhatsAppMessageResponse)
def save_whatsapp_message(
    id: int,
    data: schemas.LeadWhatsAppMessageCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    _verify_lead_access(id, current_user, db, admin_only=True)
    existing = db.query(models.LeadWhatsAppMessage).filter(
        models.LeadWhatsAppMessage.inquiry_id == id
    ).first()
    if existing:
        existing.message_template = data.message_template
        existing.attachment_url = data.attachment_url
        existing.attachment_name = data.attachment_name
        db.commit()
        db.refresh(existing)
        return existing
    msg = models.LeadWhatsAppMessage(inquiry_id=id, **data.model_dump())
    db.add(msg)
    db.commit()
    db.refresh(msg)
    return msg

# ---------------------------------------------------------
# LEAD ASSIGNMENT HISTORY & ACTIVITY LOGS
# ---------------------------------------------------------
@router.get("/inquiries/{id}/assignment-history", response_model=List[schemas.LeadAssignmentHistoryResponse])
def get_assignment_history(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    _verify_lead_access(id, current_user, db, admin_only=True)
    return db.query(models.LeadAssignmentHistory).filter(
        models.LeadAssignmentHistory.lead_id == id
    ).order_by(models.LeadAssignmentHistory.created_at.desc()).all()

@router.get("/inquiries/{id}/activity-logs", response_model=List[schemas.LeadActivityLogResponse])
def get_lead_activity_logs(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    _verify_lead_access(id, current_user, db, admin_only=False)
    return db.query(models.LeadActivityLog).filter(
        models.LeadActivityLog.lead_id == id
    ).order_by(models.LeadActivityLog.created_at.desc()).all()

# ---------------------------------------------------------
# NOTIFICATIONS & DOCUMENTS
# ---------------------------------------------------------
@router.get("/notifications", response_model=List[schemas.NotificationResponse])
def get_notifications(
    employee_id: Optional[str] = None,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    query = db.query(models.Notification)
    is_admin = (current_user.role or "").upper() == "ADMIN"

    if not is_admin:
        # Strictly scope Employee notifications to their own employee_id or user_id
        emp_id = current_user.employee_id or str(current_user.id)
        query = query.filter(
            or_(
                models.Notification.employee_id == emp_id,
                models.Notification.user_id == current_user.id
            )
        )
    else:
        # Admin can optionally filter by employee_id or view admin notifications
        if employee_id:
            query = query.filter(models.Notification.employee_id == employee_id)

    return query.order_by(models.Notification.created_at.desc()).limit(100).all()

@router.patch("/notifications/{id}/read")
@router.put("/notifications/{id}/read")
def mark_notification_read(
    id: str,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    try:
        notif_id = int(id)
    except (ValueError, TypeError):
        return {"success": True, "message": "In-memory notification marked as read"}
    notif = db.query(models.Notification).filter(models.Notification.id == notif_id).first()
    if not notif:
        return {"success": True, "message": "Notification not found or already deleted"}
    notif.is_read = True
    db.commit()
    return {"success": True, "message": "Notification marked as read"}

@router.patch("/notifications/{id}/unread")
@router.put("/notifications/{id}/unread")
def mark_notification_unread(
    id: str,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    try:
        notif_id = int(id)
    except (ValueError, TypeError):
        return {"success": True, "message": "In-memory notification marked as unread"}
    notif = db.query(models.Notification).filter(models.Notification.id == notif_id).first()
    if not notif:
        return {"success": True, "message": "Notification not found"}
    notif.is_read = False
    db.commit()
    return {"success": True, "message": "Notification marked as unread"}

@router.post("/notifications/read-all")
@router.patch("/notifications/read-all")
@router.put("/notifications/read-all")
def mark_all_notifications_read(
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    is_admin = (current_user.role or "").upper() == "ADMIN"
    query = db.query(models.Notification).filter(models.Notification.is_read == False)
    if not is_admin:
        emp_id = current_user.employee_id or str(current_user.id)
        query = query.filter(
            or_(
                models.Notification.employee_id == emp_id,
                models.Notification.user_id == current_user.id
            )
        )
    query.update({models.Notification.is_read: True}, synchronize_session=False)
    db.commit()
    return {"success": True, "message": "All notifications marked as read"}

@router.delete("/notifications/{id}")
def delete_notification(
    id: str,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    try:
        notif_id = int(id)
    except (ValueError, TypeError):
        return {"success": True, "message": "In-memory notification deleted"}
    query = db.query(models.Notification).filter(models.Notification.id == notif_id)
    is_admin = (current_user.role or "").upper() == "ADMIN"
    if not is_admin:
        emp_id = current_user.employee_id or str(current_user.id)
        query = query.filter(
            or_(
                models.Notification.employee_id == emp_id,
                models.Notification.user_id == current_user.id
            )
        )
    notif = query.first()
    if not notif:
        return {"success": True, "message": "Notification not found or already deleted"}
    db.delete(notif)
    db.commit()
    return {"success": True, "message": "Notification deleted successfully"}

@router.delete("/notifications")
def clear_all_notifications(
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    is_admin = (current_user.role or "").upper() == "ADMIN"
    query = db.query(models.Notification)
    if not is_admin:
        emp_id = current_user.employee_id or str(current_user.id)
        query = query.filter(
            or_(
                models.Notification.employee_id == emp_id,
                models.Notification.user_id == current_user.id
            )
        )
    query.delete(synchronize_session=False)
    db.commit()
    return {"success": True, "message": "All notifications cleared"}

@router.get("/documents", response_model=List[schemas.DocumentResponse])
def get_documents(db: Session = Depends(get_db)):
    return db.query(models.Document).all()

@router.post("/documents", response_model=schemas.DocumentResponse, status_code=status.HTTP_201_CREATED)
def create_document(document: schemas.DocumentCreate, db: Session = Depends(get_db)):
    new_doc = models.Document(**document.model_dump())
    db.add(new_doc)
    db.commit()
    db.refresh(new_doc)
    return new_doc

@router.delete("/documents/{id}")
def delete_document(id: int, db: Session = Depends(get_db)):
    doc = db.query(models.Document).filter(models.Document.id == id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")
    db.delete(doc)
    db.commit()
    return {"success": True, "message": "Document deleted successfully"}

# ---------------------------------------------------------
# =============================================================
# PROJECT CHAT & COMMUNICATION
# =============================================================
def _gather_message_reactions(db: Session, message_ids: List[int], current_user_id: int):
    """Helper to batch fetch and format reactions for a list of message IDs."""
    if not message_ids:
        return {}, {}
    all_rxns = db.query(models.ProjectMessageReaction).filter(
        models.ProjectMessageReaction.message_id.in_(message_ids)
    ).all()
    reactions_by_msg = {}
    user_reactions_by_msg = {}
    for rxn in all_rxns:
        if rxn.message_id not in reactions_by_msg:
            reactions_by_msg[rxn.message_id] = {}
        if rxn.reaction not in reactions_by_msg[rxn.message_id]:
            reactions_by_msg[rxn.message_id][rxn.reaction] = []
        reactions_by_msg[rxn.message_id][rxn.reaction].append(rxn.user_name)

        if rxn.user_id == current_user_id:
            if rxn.message_id not in user_reactions_by_msg:
                user_reactions_by_msg[rxn.message_id] = []
            user_reactions_by_msg[rxn.message_id].append(rxn.reaction)
    return reactions_by_msg, user_reactions_by_msg


@router.get("/projects/{project_id}/messages", response_model=List[schemas.ProjectMessageResponse])
def get_project_messages(
    project_id: int,
    limit: int = Query(50, ge=1, le=100),
    before_id: Optional[int] = Query(None),
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    project = db.query(models.Project).filter(models.Project.id == project_id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")

    if not is_user_authorized_for_project_chat(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied. You are not a member of this project.")

    query = db.query(models.ProjectMessage).filter(models.ProjectMessage.project_id == project_id)
    if before_id:
        query = query.filter(models.ProjectMessage.id < before_id)

    messages = query.order_by(models.ProjectMessage.id.desc()).limit(limit).all()
    messages.reverse()

    # Max read message ID by any other project member
    max_other_read = db.query(func.max(models.ProjectChatRead.last_read_message_id)).filter(
        models.ProjectChatRead.project_id == project_id,
        models.ProjectChatRead.user_id != current_user.id
    ).scalar() or 0

    message_ids = [m.id for m in messages]
    reactions_by_msg, user_reactions_by_msg = _gather_message_reactions(db, message_ids, current_user.id)

    res = []
    for m in messages:
        m_dict = schemas.ProjectMessageResponse.model_validate(m).model_dump()
        m_dict["is_read"] = bool(max_other_read and m.id <= max_other_read)
        m_dict["reactions"] = reactions_by_msg.get(m.id, {})
        m_dict["user_reactions"] = user_reactions_by_msg.get(m.id, [])
        res.append(schemas.ProjectMessageResponse(**m_dict))
    return res


@router.post("/projects/{project_id}/messages", response_model=schemas.ProjectMessageResponse, status_code=status.HTTP_201_CREATED)
async def send_project_message(
    project_id: int,
    data: schemas.ProjectMessageCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    project = db.query(models.Project).filter(models.Project.id == project_id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")

    if not is_user_authorized_for_project_chat(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied. You are not a member of this project.")

    if project.archived_at is not None:
        raise HTTPException(status_code=400, detail="This project is archived. New messages cannot be sent.")

    msg_text = data.message.strip()
    if not msg_text and not data.attachment_url:
        raise HTTPException(status_code=400, detail="Message cannot be empty")

    reply_to_text = None
    reply_to_sender = None
    if data.reply_to_id:
        parent_msg = db.query(models.ProjectMessage).filter(
            models.ProjectMessage.id == data.reply_to_id,
            models.ProjectMessage.project_id == project_id
        ).first()
        if parent_msg:
            reply_to_text = parent_msg.message[:100] if not parent_msg.is_deleted else "Deleted message"
            reply_to_sender = parent_msg.sender_name

    new_msg = models.ProjectMessage(
        project_id=project_id,
        sender_id=current_user.id,
        sender_name=current_user.name,
        sender_employee_id=current_user.employee_id,
        sender_role=(current_user.role or "EMPLOYEE").upper(),
        message=msg_text if msg_text else (f"Attachment: {data.attachment_name or 'file'}" if data.attachment_url else ""),
        message_type=data.message_type or "TEXT",
        attachment_url=data.attachment_url,
        attachment_name=data.attachment_name,
        attachment_size=data.attachment_size,
        reply_to_id=data.reply_to_id,
        reply_to_text=reply_to_text,
        reply_to_sender=reply_to_sender,
        is_pinned=False,
    )
    db.add(new_msg)
    db.commit()
    db.refresh(new_msg)

    # Auto-update sender's own last read message
    try:
        sender_read = db.query(models.ProjectChatRead).filter(
            models.ProjectChatRead.project_id == project_id,
            models.ProjectChatRead.user_id == current_user.id
        ).first()
        if sender_read:
            sender_read.last_read_message_id = new_msg.id
            sender_read.last_read_at = datetime.now(timezone.utc)
        else:
            db.add(models.ProjectChatRead(
                project_id=project_id,
                user_id=current_user.id,
                last_read_message_id=new_msg.id,
                last_read_at=datetime.now(timezone.utc)
            ))
        db.commit()
    except Exception as e:
        print(f"Warning: Failed to update sender read record: {e}")

    # Mentions & Message Notification Trigger
    try:
        proj_title = project.name or f"Channel {project_id}"
        lowered_text = msg_text.lower()
        notified_user_ids = {current_user.id}

        is_dm = (project.project_type or "").upper() == "DM" or (project.name or "").startswith("DM:") or "direct message" in (project.description or "").lower()

        if is_dm:
            # 1. Direct Message: Find the other participant in this DM
            dm_target_users = set()
            # Check project name e.g. "DM: Admin & aavra" or "DM: aavra & Admin"
            if " & " in (project.name or ""):
                parts = project.name.split(":", 1)[-1].split("&")
                for part in parts:
                    clean_part = part.strip()
                    if clean_part and clean_part.lower() != current_user.name.lower():
                        matched_users = db.query(models.User).filter(
                            or_(
                                models.User.name.ilike(f"%{clean_part}%"),
                                models.User.employee_id.ilike(clean_part)
                            )
                        ).all()
                        for u in matched_users:
                            if u.id != current_user.id:
                                dm_target_users.add(u)

            # Also check project members table
            members = db.query(models.ProjectMember).filter(
                models.ProjectMember.project_id == project_id
            ).all()
            for mem in members:
                if mem.employee_id and mem.employee_id != current_user.employee_id:
                    matched_user = db.query(models.User).filter(models.User.employee_id == mem.employee_id).first()
                    if matched_user and matched_user.id != current_user.id:
                        dm_target_users.add(matched_user)

            # If sent to Admin (e.g. employee chatting with Admin)
            if "admin" in (project.name or "").lower() or (project.manager_name or "").lower() == "admin":
                admin_users = db.query(models.User).filter(func.upper(models.User.role) == "ADMIN").all()
                for adm in admin_users:
                    if adm.id != current_user.id:
                        dm_target_users.add(adm)

            for target in dm_target_users:
                if target.id not in notified_user_ids:
                    notified_user_ids.add(target.id)
                    _create_notification(
                        db=db,
                        user_id=target.id,
                        employee_id=target.employee_id,
                        title=f"New message from {current_user.name}",
                        message=msg_text[:120] if msg_text else "Sent an attachment",
                        notif_type="CHAT",
                        entity_type="project_chat",
                        entity_id=str(project_id)
                    )
        else:
            # 2. Group Channel Message
            # Notify mentioned members or channel broadcast
            members = db.query(models.ProjectMember).filter(
                models.ProjectMember.project_id == project_id
            ).all()
            member_emp_ids = [m.employee_id for m in members if m.employee_id and m.employee_id != current_user.employee_id]
            if member_emp_ids:
                target_users = db.query(models.User).filter(models.User.employee_id.in_(member_emp_ids)).all()
                for target in target_users:
                    if target.id not in notified_user_ids:
                        notified_user_ids.add(target.id)
                        _create_notification(
                            db=db,
                            user_id=target.id,
                            employee_id=target.employee_id,
                            title=f"New message in {proj_title}",
                            message=f"{current_user.name}: {msg_text[:120] if msg_text else 'Sent an attachment'}",
                            notif_type="CHAT",
                            entity_type="project_chat",
                            entity_id=str(project_id)
                        )

            # Always notify Admin if employee sends message in group channel
            if (current_user.role or "").upper() != "ADMIN":
                admins = db.query(models.User).filter(func.upper(models.User.role) == "ADMIN").all()
                for adm in admins:
                    if adm.id not in notified_user_ids:
                        notified_user_ids.add(adm.id)
                        _create_notification(
                            db=db,
                            user_id=adm.id,
                            employee_id=adm.employee_id,
                            title=f"New message in {proj_title}",
                            message=f"{current_user.name}: {msg_text[:120] if msg_text else 'Sent an attachment'}",
                            notif_type="CHAT",
                            entity_type="project_chat",
                            entity_id=str(project_id)
                        )
    except Exception as e:
        print(f"Warning: Failed to trigger mention/chat notifications: {e}")

    msg_dict = schemas.ProjectMessageResponse.model_validate(new_msg).model_dump(mode="json")
    msg_dict["reactions"] = {}
    msg_dict["user_reactions"] = []

    await project_ws_manager.broadcast_to_project(project_id, {
        "type": "new_message",
        "project_id": project_id,
        "message": msg_dict
    })

    try:
        from sync_manager import sync_manager
        await sync_manager.broadcast({
            "type": "sync",
            "domain": "chat",
            "project_id": project_id,
            "sender_id": current_user.id,
            "sender_name": current_user.name,
            "sender_role": current_user.role or "Employee",
            "message": new_msg.message[:120] if new_msg.message else "Sent an attachment"
        })
    except Exception as e:
        print(f"Warning: Failed to broadcast chat sync event: {e}")

    return schemas.ProjectMessageResponse(**msg_dict)

@router.patch("/projects/{project_id}/messages/{message_id}", response_model=schemas.ProjectMessageResponse)
async def edit_project_message(
    project_id: int,
    message_id: int,
    data: schemas.ProjectMessageUpdate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project_chat(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project chat")

    msg = db.query(models.ProjectMessage).filter(
        models.ProjectMessage.id == message_id,
        models.ProjectMessage.project_id == project_id
    ).first()
    if not msg:
        raise HTTPException(status_code=404, detail="Message not found")

    if msg.is_deleted:
        raise HTTPException(status_code=400, detail="Cannot edit a deleted message")

    is_admin = (current_user.role or "").upper() == "ADMIN"
    if not is_admin and msg.sender_id != current_user.id:
        raise HTTPException(status_code=403, detail="You can only edit your own messages")

    msg.message = data.message.strip()
    msg.is_edited = True
    msg.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(msg)

    reactions_by_msg, user_reactions_by_msg = _gather_message_reactions(db, [message_id], current_user.id)
    msg_dict = schemas.ProjectMessageResponse.model_validate(msg).model_dump(mode="json")
    msg_dict["reactions"] = reactions_by_msg.get(message_id, {})
    msg_dict["user_reactions"] = user_reactions_by_msg.get(message_id, [])

    await project_ws_manager.broadcast_to_project(project_id, {
        "type": "edit_message",
        "project_id": project_id,
        "message": msg_dict
    })

    return schemas.ProjectMessageResponse(**msg_dict)

@router.delete("/projects/{project_id}/messages/{message_id}")
async def delete_project_message(
    project_id: int,
    message_id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project_chat(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project chat")

    msg = db.query(models.ProjectMessage).filter(
        models.ProjectMessage.id == message_id,
        models.ProjectMessage.project_id == project_id
    ).first()
    if not msg:
        raise HTTPException(status_code=404, detail="Message not found")

    is_admin = (current_user.role or "").upper() == "ADMIN"
    if not is_admin and msg.sender_id != current_user.id:
        raise HTTPException(status_code=403, detail="You can only delete your own messages")

    msg.is_deleted = True
    msg.message = "This message was deleted"
    msg.attachment_url = None
    msg.attachment_name = None
    msg.attachment_size = None
    msg.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(msg)

    # Delete any reactions associated with deleted message
    db.query(models.ProjectMessageReaction).filter(
        models.ProjectMessageReaction.message_id == message_id
    ).delete()
    db.commit()

    msg_dict = schemas.ProjectMessageResponse.model_validate(msg).model_dump(mode="json")
    msg_dict["reactions"] = {}
    msg_dict["user_reactions"] = []

    await project_ws_manager.broadcast_to_project(project_id, {
        "type": "delete_message",
        "project_id": project_id,
        "message": msg_dict
    })

    return {"success": True, "message": "Message deleted"}

@router.post("/projects/{project_id}/messages/read")
async def mark_project_messages_as_read(
    project_id: int,
    data: schemas.ProjectChatReadRequest,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project_chat(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project chat")

    read_record = db.query(models.ProjectChatRead).filter(
        models.ProjectChatRead.project_id == project_id,
        models.ProjectChatRead.user_id == current_user.id
    ).first()

    if read_record:
        if data.last_message_id > (read_record.last_read_message_id or 0):
            read_record.last_read_message_id = data.last_message_id
            read_record.last_read_at = datetime.now(timezone.utc)
    else:
        read_record = models.ProjectChatRead(
            project_id=project_id,
            user_id=current_user.id,
            last_read_message_id=data.last_message_id,
            last_read_at=datetime.now(timezone.utc)
        )
        db.add(read_record)

    db.commit()

    # Broadcast read event in realtime to project room
    await project_ws_manager.broadcast_to_project(project_id, {
        "type": "messages_read",
        "project_id": project_id,
        "user_id": current_user.id,
        "last_read_message_id": data.last_message_id
    })

    unread_count = db.query(models.ProjectMessage).filter(
        models.ProjectMessage.project_id == project_id,
        models.ProjectMessage.sender_id != current_user.id,
        models.ProjectMessage.id > data.last_message_id
    ).count()

    return {"success": True, "unread_count": unread_count}


@router.get("/projects/{project_id}/messages/unread", response_model=schemas.ProjectUnreadCountResponse)
def get_project_unread_count(
    project_id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project_chat(db, project_id, current_user):
        return schemas.ProjectUnreadCountResponse(project_id=project_id, unread_count=0)

    read_record = db.query(models.ProjectChatRead).filter(
        models.ProjectChatRead.project_id == project_id,
        models.ProjectChatRead.user_id == current_user.id
    ).first()

    if not read_record or read_record.last_read_message_id is None:
        count = db.query(models.ProjectMessage).filter(
            models.ProjectMessage.project_id == project_id,
            models.ProjectMessage.sender_id != current_user.id
        ).count()
    else:
        count = db.query(models.ProjectMessage).filter(
            models.ProjectMessage.project_id == project_id,
            models.ProjectMessage.sender_id != current_user.id,
            models.ProjectMessage.id > read_record.last_read_message_id
        ).count()

    return schemas.ProjectUnreadCountResponse(project_id=project_id, unread_count=count)


@router.get("/messages/unread-summary", response_model=schemas.WorkspaceUnreadSummaryResponse)
def get_unread_messages_summary(
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    is_admin = (current_user.role or "").upper() == "ADMIN"
    if is_admin:
        projects = db.query(models.Project).filter(models.Project.archived_at == None).all()
    else:
        member_proj_ids = [m.project_id for m in db.query(models.ProjectMember.project_id).filter(
            models.ProjectMember.employee_id == current_user.employee_id
        ).all()] if current_user.employee_id else []

        candidate_projects = db.query(models.Project).filter(
            models.Project.archived_at == None,
            or_(
                models.Project.manager_name == current_user.name,
                models.Project.id.in_(member_proj_ids),
                models.Project.project_type.in_(["CHANNEL", "GENERAL"]),
                models.Project.name.ilike("#%"),
                models.Project.name.ilike(f"%{current_user.name}%")
            )
        ).all()
        # Strictly verify authorization so users never get unread counts for channels they are not part of
        projects = [p for p in candidate_projects if is_user_authorized_for_project_chat(db, p.id, current_user)]

    by_project = {}
    by_sender = {}
    latest_unread_info = None
    total_unread = 0

    if not projects:
        return schemas.WorkspaceUnreadSummaryResponse(total_unread=0, by_project={}, by_sender={}, latest=None)

    proj_ids = [p.id for p in projects]
    reads = {r.project_id: (r.last_read_message_id or 0) for r in db.query(models.ProjectChatRead).filter(
        models.ProjectChatRead.user_id == current_user.id,
        models.ProjectChatRead.project_id.in_(proj_ids)
    ).all()}

    for p in projects:
        last_read_id = reads.get(p.id, 0)
        unread_msgs = db.query(models.ProjectMessage).filter(
            models.ProjectMessage.project_id == p.id,
            models.ProjectMessage.sender_id != current_user.id,
            models.ProjectMessage.id > last_read_id,
            models.ProjectMessage.is_deleted == False
        ).order_by(models.ProjectMessage.id.desc()).all()

        count = len(unread_msgs)
        if count > 0:
            by_project[p.id] = count
            total_unread += count
            
            # Attribute unread messages to specific direct senders ONLY for 1-on-1 DM projects.
            # Group channel messages must NEVER contaminate individual sender DM unread counts.
            is_dm = (p.project_type or "").upper() == "DM" or (p.name or "").lower().startswith("dm:")
            if is_dm:
                for m in unread_msgs:
                    s_name = (m.sender_name or "").strip().lower()
                    s_emp_id = (m.sender_employee_id or "").strip().lower()
                    if s_name:
                        by_sender[s_name] = by_sender.get(s_name, 0) + 1
                    if s_emp_id and s_emp_id != s_name:
                        by_sender[s_emp_id] = by_sender.get(s_emp_id, 0) + 1

            if latest_unread_info is None and unread_msgs:
                latest_unread_info = {
                    "project_id": p.id,
                    "project_name": p.name,
                    "sender_name": unread_msgs[0].sender_name,
                    "message": unread_msgs[0].message[:100] if unread_msgs[0].message else "Sent an attachment",
                    "created_at": unread_msgs[0].created_at.isoformat() if unread_msgs[0].created_at else None
                }

    return schemas.WorkspaceUnreadSummaryResponse(
        total_unread=total_unread,
        by_project=by_project,
        by_sender=by_sender,
        latest=latest_unread_info
    )

@router.post("/projects/{project_id}/messages/upload", response_model=schemas.ProjectFileUploadResponse)
def upload_project_chat_file(
    project_id: int,
    file: UploadFile = File(...),
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project_chat(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project chat")

    project = db.query(models.Project).filter(models.Project.id == project_id).first()
    if not project or project.archived_at is not None:
        raise HTTPException(status_code=400, detail="Cannot upload to this project")

    upload_dir = os.path.join("uploads", "chat", str(project_id))
    os.makedirs(upload_dir, exist_ok=True)

    original_name = file.filename or "attachment"
    clean_name = os.path.basename(original_name)
    safe_filename = f"{int(datetime.now().timestamp())}_{clean_name}"
    file_path = os.path.join(upload_dir, safe_filename)

    with open(file_path, "wb") as buffer:
        shutil.copyfileobj(file.file, buffer)

    file_size_bytes = os.path.getsize(file_path)
    if file_size_bytes < 1024:
        size_str = f"{file_size_bytes} B"
    elif file_size_bytes < 1024 * 1024:
        size_str = f"{round(file_size_bytes / 1024, 1)} KB"
    else:
        size_str = f"{round(file_size_bytes / (1024 * 1024), 1)} MB"

    relative_url = f"/uploads/chat/{project_id}/{safe_filename}"
    return schemas.ProjectFileUploadResponse(
        url=relative_url,
        filename=clean_name,
        size=size_str
    )


# ─── Reactions Endpoint ───
@router.post("/projects/{project_id}/messages/{message_id}/reactions")
async def toggle_project_message_reaction(
    project_id: int,
    message_id: int,
    data: schemas.ProjectMessageReactionRequest,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project_chat(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project chat")

    msg = db.query(models.ProjectMessage).filter(
        models.ProjectMessage.id == message_id,
        models.ProjectMessage.project_id == project_id
    ).first()
    if not msg:
        raise HTTPException(status_code=404, detail="Message not found")

    reaction = data.reaction.strip()
    if not reaction:
        raise HTTPException(status_code=400, detail="Reaction cannot be empty")

    allowed_reactions = {"👍", "❤️", "😂", "😮", "😢", "🎉"}
    if reaction not in allowed_reactions:
        raise HTTPException(status_code=400, detail=f"Reaction must be one of: {', '.join(allowed_reactions)}")

    existing = db.query(models.ProjectMessageReaction).filter(
        models.ProjectMessageReaction.message_id == message_id,
        models.ProjectMessageReaction.user_id == current_user.id,
        models.ProjectMessageReaction.reaction == reaction
    ).first()

    if existing:
        db.delete(existing)
        db.commit()
    else:
        new_rxn = models.ProjectMessageReaction(
            message_id=message_id,
            project_id=project_id,
            user_id=current_user.id,
            user_name=current_user.name,
            employee_id=current_user.employee_id,
            reaction=reaction
        )
        db.add(new_rxn)
        db.commit()

    # Recalculate message reactions
    reactions_by_msg, user_reactions_by_msg = _gather_message_reactions(db, [message_id], current_user.id)
    msg_reactions = reactions_by_msg.get(message_id, {})
    user_rxns = user_reactions_by_msg.get(message_id, [])

    await project_ws_manager.broadcast_to_project(project_id, {
        "type": "reaction_update",
        "project_id": project_id,
        "message_id": message_id,
        "reactions": msg_reactions,
        "user_id": current_user.id
    })

    return {
        "success": True,
        "message_id": message_id,
        "reactions": msg_reactions,
        "user_reactions": user_rxns
    }


# ─── Pin Message Endpoint ───
@router.post("/projects/{project_id}/messages/{message_id}/pin", response_model=schemas.ProjectMessageResponse)
async def toggle_project_message_pin(
    project_id: int,
    message_id: int,
    data: schemas.ProjectMessagePinRequest,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project_chat(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project chat")

    msg = db.query(models.ProjectMessage).filter(
        models.ProjectMessage.id == message_id,
        models.ProjectMessage.project_id == project_id
    ).first()
    if not msg:
        raise HTTPException(status_code=404, detail="Message not found")

    msg.is_pinned = data.is_pinned
    msg.pinned_at = datetime.now(timezone.utc) if data.is_pinned else None
    msg.pinned_by_id = current_user.id if data.is_pinned else None
    msg.pinned_by_name = current_user.name if data.is_pinned else None
    db.commit()
    db.refresh(msg)

    reactions_by_msg, user_reactions_by_msg = _gather_message_reactions(db, [message_id], current_user.id)
    msg_dict = schemas.ProjectMessageResponse.model_validate(msg).model_dump(mode="json")
    msg_dict["reactions"] = reactions_by_msg.get(message_id, {})
    msg_dict["user_reactions"] = user_reactions_by_msg.get(message_id, [])

    await project_ws_manager.broadcast_to_project(project_id, {
        "type": "pin_message",
        "project_id": project_id,
        "message_id": message_id,
        "is_pinned": msg.is_pinned,
        "message": msg_dict
    })

    return schemas.ProjectMessageResponse(**msg_dict)


# ─── Pinned Messages Endpoint ───
@router.get("/projects/{project_id}/messages/pinned", response_model=List[schemas.ProjectMessageResponse])
def get_pinned_project_messages(
    project_id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project_chat(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project chat")

    messages = db.query(models.ProjectMessage).filter(
        models.ProjectMessage.project_id == project_id,
        models.ProjectMessage.is_pinned == True,
        models.ProjectMessage.is_deleted == False
    ).order_by(models.ProjectMessage.pinned_at.desc(), models.ProjectMessage.id.desc()).all()

    message_ids = [m.id for m in messages]
    reactions_by_msg, user_reactions_by_msg = _gather_message_reactions(db, message_ids, current_user.id)

    res = []
    for m in messages:
        m_dict = schemas.ProjectMessageResponse.model_validate(m).model_dump()
        m_dict["reactions"] = reactions_by_msg.get(m.id, {})
        m_dict["user_reactions"] = user_reactions_by_msg.get(m.id, [])
        res.append(schemas.ProjectMessageResponse(**m_dict))
    return res


# ─── Search Messages Endpoint ───
@router.get("/projects/{project_id}/messages/search", response_model=List[schemas.ProjectMessageResponse])
def search_project_messages(
    project_id: int,
    q: str = Query(..., min_length=1),
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project_chat(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project chat")

    clean_q = q.strip()
    if not clean_q:
        return []

    messages = db.query(models.ProjectMessage).filter(
        models.ProjectMessage.project_id == project_id,
        models.ProjectMessage.message.ilike(f"%{clean_q}%"),
        models.ProjectMessage.is_deleted == False
    ).order_by(models.ProjectMessage.id.desc()).limit(50).all()

    message_ids = [m.id for m in messages]
    reactions_by_msg, user_reactions_by_msg = _gather_message_reactions(db, message_ids, current_user.id)

    res = []
    for m in messages:
        m_dict = schemas.ProjectMessageResponse.model_validate(m).model_dump()
        m_dict["reactions"] = reactions_by_msg.get(m.id, {})
        m_dict["user_reactions"] = user_reactions_by_msg.get(m.id, [])
        res.append(schemas.ProjectMessageResponse(**m_dict))
    return res


# ---------------------------------------------------------
# ANNOUNCEMENTS
# ---------------------------------------------------------
@router.get("/announcements", response_model=List[schemas.AnnouncementResponse])
def get_announcements(db: Session = Depends(get_db)):
    return db.query(models.Announcement).order_by(models.Announcement.created_at.desc()).all()

@router.post("/announcements", response_model=schemas.AnnouncementResponse, status_code=status.HTTP_201_CREATED)
def create_announcement(data: schemas.AnnouncementCreate, db: Session = Depends(get_db)):
    new_ann = models.Announcement(
        title=data.title,
        description=data.description,
        priority=data.priority or "NORMAL",
        published_date=data.published_date or datetime.now(timezone.utc),
        expires_at=datetime.now(timezone.utc) + timedelta(days=365)
    )
    db.add(new_ann)
    db.commit()
    db.refresh(new_ann)

    # Broadcast notification to all users
    try:
        users = db.query(models.User).all()
        for u in users:
            emp_id = u.employee_id or str(u.id)
            notif = models.Notification(
                user_id=u.id,
                employee_id=emp_id,
                title=f"New Announcement: {new_ann.title}",
                message=new_ann.description or "",
                type="SYSTEM",
                entity_type="system",
                entity_id=str(new_ann.id),
                is_read=False,
            )
            db.add(notif)
        db.commit()
    except Exception as e:
        logger.error(f"Error creating announcement notifications: {e}")

    return new_ann

@router.put("/announcements/{id}", response_model=schemas.AnnouncementResponse)
def update_announcement(id: int, data: schemas.AnnouncementCreate, db: Session = Depends(get_db)):
    ann = db.query(models.Announcement).filter(models.Announcement.id == id).first()
    if not ann:
        raise HTTPException(status_code=404, detail="Announcement not found")
    ann.title = data.title
    ann.description = data.description
    if data.priority:
        ann.priority = data.priority
    if data.published_date:
        ann.published_date = data.published_date
    db.commit()
    db.refresh(ann)
    return ann

@router.delete("/announcements/{id}")
def delete_announcement(id: int, db: Session = Depends(get_db)):
    ann = db.query(models.Announcement).filter(models.Announcement.id == id).first()
    if not ann:
        raise HTTPException(status_code=404, detail="Announcement not found")
    db.delete(ann)
    db.commit()
    return {"success": True, "message": "Announcement deleted successfully"}


# ---------------------------------------------------------
# HOLIDAYS
# ---------------------------------------------------------
@router.get("/holidays", response_model=List[schemas.HolidayResponse])
def get_holidays(db: Session = Depends(get_db)):
    return db.query(models.Holiday).order_by(models.Holiday.date.asc()).all()

@router.post("/holidays", response_model=schemas.HolidayResponse, status_code=status.HTTP_201_CREATED)
def create_holiday(data: schemas.HolidayCreate, db: Session = Depends(get_db)):
    new_h = models.Holiday(
        name=data.name,
        date=data.date,
        holiday_type=data.holiday_type or "Public Holiday",
        description=data.description
    )
    db.add(new_h)
    db.commit()
    db.refresh(new_h)

    # Broadcast notification to all users
    try:
        users = db.query(models.User).all()
        date_str = new_h.date.strftime("%d %b %Y") if hasattr(new_h.date, 'strftime') else str(new_h.date)
        for u in users:
            emp_id = u.employee_id or str(u.id)
            notif = models.Notification(
                user_id=u.id,
                employee_id=emp_id,
                title=f"New Holiday: {new_h.name}",
                message=f"Scheduled on {date_str} ({new_h.holiday_type})",
                type="ATTENDANCE",
                entity_type="attendance",
                entity_id=str(new_h.id),
                is_read=False,
            )
            db.add(notif)
        db.commit()
    except Exception as e:
        logger.error(f"Error creating holiday notifications: {e}")

    return new_h

@router.put("/holidays/{id}", response_model=schemas.HolidayResponse)
def update_holiday(id: int, data: schemas.HolidayCreate, db: Session = Depends(get_db)):
    h = db.query(models.Holiday).filter(models.Holiday.id == id).first()
    if not h:
        raise HTTPException(status_code=404, detail="Holiday not found")
    h.name = data.name
    h.date = data.date
    if data.holiday_type:
        h.holiday_type = data.holiday_type
    if data.description is not None:
        h.description = data.description
    db.commit()
    db.refresh(h)
    return h

@router.delete("/holidays/{id}")
def delete_holiday(id: int, db: Session = Depends(get_db)):
    h = db.query(models.Holiday).filter(models.Holiday.id == id).first()
    if not h:
        raise HTTPException(status_code=404, detail="Holiday not found")
    db.delete(h)
    db.commit()
    return {"success": True, "message": "Holiday deleted successfully"}


# ---------------------------------------------------------
# SYSTEM / CANONICAL ACTIVITY LOGS
# ---------------------------------------------------------
@router.get("/activity-logs")
def get_activity_logs(
    limit: int = Query(50, ge=1, le=200),
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Exposes canonical ActivityLog records.
    - Admins see system-wide activity.
    - Employees see activity where employee_id matches their employee ID / user ID or is null (global).
    """
    user_role = (current_user.role or "").lower()
    query = db.query(models.ActivityLog)

    if user_role != "admin":
        user_emp_id = current_user.employee_id or str(current_user.id)
        user_id_str = str(current_user.id)
        query = query.filter(
            or_(
                models.ActivityLog.employee_id == user_emp_id,
                models.ActivityLog.employee_id == user_id_str,
                models.ActivityLog.employee_id == None,
                models.ActivityLog.employee_id == ""
            )
        )

    logs = query.order_by(models.ActivityLog.created_at.desc()).limit(limit).all()

    items = []
    for l in logs:
        perf = l.employee_id or "System"
        if l.employee_id:
            user_match = db.query(models.User).filter(
                models.User.employee_id == l.employee_id
            ).first()
            if user_match and user_match.name:
                perf = user_match.name

        created_str = (
            l.created_at.isoformat()
            if l.created_at
            else datetime.now(timezone.utc).isoformat()
        )

        items.append({
            "id": str(l.id),
            "module": l.action or "General",
            "description": l.details or l.action or "Activity recorded",
            "performedBy": perf,
            "performed_by": perf,
            "timestamp": created_str,
            "created_at": created_str,
        })

    return items


@router.post("/activity-logs", status_code=status.HTTP_201_CREATED)
def create_activity_log(
    payload: dict,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Persists a new activity log record to models.ActivityLog.
    Uses authenticated user identity for employee_id / authorization.
    """
    module = payload.get("module") or payload.get("action") or "General"
    description = payload.get("description") or payload.get("details") or module
    emp_id = current_user.employee_id or str(current_user.id)
    perf_by = current_user.name or payload.get("performed_by") or payload.get("performedBy") or "User"

    new_log = models.ActivityLog(
        action=module,
        employee_id=emp_id,
        details=description,
    )
    db.add(new_log)
    db.commit()
    db.refresh(new_log)

    created_str = (
        new_log.created_at.isoformat()
        if new_log.created_at
        else datetime.now(timezone.utc).isoformat()
    )

    return {
        "id": str(new_log.id),
        "module": module,
        "description": description,
        "performedBy": perf_by,
        "performed_by": perf_by,
        "timestamp": created_str,
        "created_at": created_str,
    }


# ---------------------------------------------------------
# UNIFIED GLOBAL SEARCH (ADMIN & EMPLOYEE)
# ---------------------------------------------------------
@router.get("/search")
def global_search(
    q: str = Query("", min_length=1),
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    """
    Unified, role-aware, debounced global search across:
    - Employees (real DB users)
    - Tasks (filtered by user assignment if employee)
    - Projects (title, code, client, description)
    - Documents & Files (reusing existing raw_ocr_text, filename, title, extracted_data)
    - Leaves (filtered by employee identity if employee)
    - Leads (admin only)
    - Notifications (user scoped)
    """
    query_str = q.strip()
    if not query_str:
        return {
            "employees": [],
            "tasks": [],
            "projects": [],
            "documents": [],
            "leaves": [],
            "leads": [],
            "notifications": []
        }

    term = f"%{query_str}%"
    is_admin = (current_user.role or "").upper() == "ADMIN"
    emp_id = current_user.employee_id or str(current_user.id)

    # 1. Employees (Real Users)
    emp_query = db.query(models.User).filter(
        models.User.is_active == True,
        or_(
            models.User.name.ilike(term),
            models.User.employee_id.ilike(term),
            models.User.email.ilike(term),
            models.User.designation.ilike(term),
            models.User.department.ilike(term)
        )
    ).limit(8).all()
    employees_res = [
        {
            "id": str(u.id),
            "employee_id": u.employee_id or "",
            "name": u.name,
            "email": u.email,
            "role": u.role,
            "department": u.department or "",
            "designation": u.designation or "",
            "avatar_id": u.avatar_id,
        }
        for u in emp_query
    ]

    # 2. Tasks
    task_q = db.query(models.Task).filter(
        models.Task.is_deleted == False,
        or_(
            models.Task.title.ilike(term),
            models.Task.description.ilike(term)
        )
    )
    if not is_admin:
        task_q = task_q.filter(
            or_(
                models.Task.assigned_to == emp_id,
                models.Task.created_by == emp_id
            )
        )
    tasks_res = [
        {
            "id": str(t.id),
            "title": t.title,
            "description": t.description or "",
            "status": t.status or "Pending",
            "priority": t.priority or "Medium",
            "assigned_to": t.assigned_to or "",
            "assigned_employee_name": t.assigned_employee_name or "",
        }
        for t in task_q.limit(8).all()
    ]

    # 3. Projects
    proj_query = db.query(models.Project).filter(
        or_(
            models.Project.name.ilike(term),
            models.Project.description.ilike(term),
            models.Project.company_name.ilike(term),
            models.Project.client_name.ilike(term)
        )
    )
    if not is_admin:
        member_proj_ids = [
            pm.project_id
            for pm in db.query(models.ProjectMember.project_id).filter(
                or_(
                    models.ProjectMember.user_id == current_user.id,
                    models.ProjectMember.employee_id == emp_id
                )
            ).all()
        ]
        proj_query = proj_query.filter(
            or_(
                models.Project.manager_id == emp_id,
                models.Project.id.in_(member_proj_ids) if member_proj_ids else False
            )
        )
    proj_q = proj_query.limit(8).all()
    projects_res = [
        {
            "id": str(p.id),
            "title": p.name,
            "name": p.name,
            "description": p.description or "",
            "company_name": p.company_name or "",
            "status": p.status or "In Progress",
            "client_name": p.client_name or "",
        }
        for p in proj_q
    ]

    # 4. Documents & Files (respect project RBAC for non-admin users)
    doc_query = db.query(models.ProjectDocument).filter(
        or_(
            models.ProjectDocument.title.ilike(term),
            models.ProjectDocument.original_filename.ilike(term),
            models.ProjectDocument.doc_unique_id.ilike(term),
            models.ProjectDocument.uploaded_by_name.ilike(term),
            models.ProjectDocument.raw_ocr_text.ilike(term),
            func.cast(models.ProjectDocument.extracted_data, String).ilike(term)
        )
    )
    if not is_admin:
        doc_query = doc_query.filter(
            or_(
                models.ProjectDocument.uploaded_by_id == current_user.id,
                models.ProjectDocument.project_id.in_(
                    db.query(models.ProjectMember.project_id).filter(
                        or_(
                            models.ProjectMember.user_id == current_user.id,
                            models.ProjectMember.employee_id == emp_id
                        )
                    )
                )
            )
        )
    doc_q = doc_query.limit(8).all()

    docs_res = []
    for d in doc_q:
        snippet = ""
        if d.raw_ocr_text and query_str.lower() in d.raw_ocr_text.lower():
            idx = d.raw_ocr_text.lower().find(query_str.lower())
            start = max(0, idx - 20)
            end = min(len(d.raw_ocr_text), idx + len(query_str) + 30)
            snippet = d.raw_ocr_text[start:end].replace("\n", " ").strip()
            if start > 0:
                snippet = f"...{snippet}"
            if end < len(d.raw_ocr_text):
                snippet = f"{snippet}..."

        docs_res.append({
            "id": str(d.id),
            "doc_unique_id": d.doc_unique_id,
            "project_id": str(d.project_id) if d.project_id else None,
            "title": d.title,
            "original_filename": d.original_filename,
            "mime_type": d.mime_type or "application/pdf",
            "status": d.status or "Completed",
            "uploaded_by_name": d.uploaded_by_name,
            "snippet": snippet,
        })

    # 5. Leaves
    leave_q = db.query(models.LeaveRequest).filter(
        or_(
            models.LeaveRequest.leave_type.ilike(term),
            models.LeaveRequest.reason.ilike(term),
            models.LeaveRequest.employee_name.ilike(term)
        )
    )
    if not is_admin:
        leave_q = leave_q.filter(models.LeaveRequest.employee_id == emp_id)
    leaves_res = [
        {
            "id": str(l.id),
            "employee_name": l.employee_name or "",
            "leave_type": l.leave_type,
            "status": l.status,
            "total_days": l.total_days,
            "reason": l.reason,
        }
        for l in leave_q.limit(6).all()
    ]

    # 6. Leads (Admin sees all; Employee sees assigned leads)
    leads_res = []
    leads_q = db.query(models.Inquiry).filter(
        or_(
            models.Inquiry.customer_name.ilike(term),
            models.Inquiry.company_name.ilike(term),
            models.Inquiry.subject.ilike(term),
            models.Inquiry.phone.ilike(term),
            models.Inquiry.email.ilike(term)
        )
    )
    if not is_admin:
        leads_q = leads_q.filter(
            or_(
                models.Inquiry.assigned_employee_id == emp_id,
                models.Inquiry.created_by == emp_id
            )
        )
    leads_res = [
        {
            "id": str(lead.id),
            "customer_name": lead.customer_name,
            "company_name": lead.company_name or "",
            "subject": lead.subject,
            "status": lead.status or "New",
            "phone": lead.phone or "",
        }
        for lead in leads_q.limit(6).all()
    ]

    # 7. Payments & Parties (Admin only)
    payments_res = []
    if is_admin:
        party_q = db.query(models.Party).filter(
            or_(
                models.Party.name.ilike(term),
                models.Party.company_name.ilike(term),
                models.Party.phone.ilike(term),
                models.Party.email.ilike(term)
            )
        ).limit(6).all()
        payments_res = [
            {
                "id": str(p.id),
                "name": p.name,
                "company_name": p.company_name or "",
                "phone": p.phone or "",
                "party_type": p.party_type or "CUSTOMER",
            }
            for p in party_q
        ]

    # 8. Notifications
    notif_q = db.query(models.Notification).filter(
        or_(
            models.Notification.employee_id == emp_id,
            models.Notification.user_id == current_user.id
        ),
        or_(
            models.Notification.title.ilike(term),
            models.Notification.message.ilike(term)
        )
    ).limit(5).all()
    notifs_res = [
        {
            "id": str(n.id),
            "title": n.title,
            "message": n.message,
            "type": n.type or "SYSTEM",
        }
        for n in notif_q
    ]

    return {
        "employees": employees_res,
        "tasks": tasks_res,
        "projects": projects_res,
        "documents": docs_res,
        "leaves": leaves_res,
        "leads": leads_res,
        "payments": payments_res,
        "notifications": notifs_res,
    }


# ---------------------------------------------------------
# APP SETTINGS (POSTGRESQL KEY-VALUE PERSISTENCE)
# ---------------------------------------------------------
@router.get("/app-settings/{key}")
def get_app_setting(
    key: str,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    setting = db.query(models.AppSetting).filter(models.AppSetting.key == key).first()
    if not setting:
        return {"key": key, "value": None}
    return {"key": setting.key, "value": setting.value, "updated_at": setting.updated_at}


@router.put("/app-settings/{key}")
def upsert_app_setting(
    key: str,
    payload: schemas.AppSettingBase,
    db: Session = Depends(get_db),
    current_admin: models.User = Depends(require_admin)
):
    clean_key = (key or "").strip()
    if not clean_key:
        raise HTTPException(status_code=400, detail="Setting key cannot be empty.")

    setting = db.query(models.AppSetting).filter(models.AppSetting.key == clean_key).first()
    if not setting:
        setting = models.AppSetting(key=clean_key, value=payload.value)
        db.add(setting)
    else:
        setting.value = payload.value
    db.commit()
    db.refresh(setting)
    return {"key": setting.key, "value": setting.value, "updated_at": setting.updated_at}



