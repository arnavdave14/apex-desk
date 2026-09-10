# pyrefly: ignore [missing-import]
from fastapi import APIRouter, Depends, HTTPException, status, Query, UploadFile, File
# pyrefly: ignore [missing-import]
from sqlalchemy.orm import Session
# pyrefly: ignore [missing-import]
from sqlalchemy import func
from typing import List, Optional
from datetime import datetime, timezone
import os
import shutil


from database import get_db
import models
import schemas
from security import get_current_user, is_user_authorized_for_project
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

def _recompute_project_progress(db: Session, project_id: int):
    tasks = db.query(models.Task).filter(models.Task.project_id == project_id).all()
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
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    query = db.query(models.Project)
    if not include_archived:
        query = query.filter(models.Project.archived_at == None)

    # RBAC: Non-admin employees only see authorized projects
    is_admin = (current_user.role or "").upper() == "ADMIN"
    if not is_admin:
        emp_id = current_user.employee_id or ""
        member_proj_ids = db.query(models.ProjectMember.project_id).filter(
            models.ProjectMember.employee_id == emp_id
        ).subquery()
        task_proj_ids = db.query(models.Task.project_id).filter(
            models.Task.assigned_to == emp_id
        ).subquery()

        query = query.filter(
            (models.Project.manager_id == emp_id) |
            (models.Project.id.in_(member_proj_ids)) |
            (models.Project.id.in_(task_proj_ids))
        )

    projects = query.order_by(models.Project.created_at.desc()).all()

    result = []
    for p in projects:
        tasks = db.query(models.Task).filter(models.Task.project_id == p.id).all()
        total_tasks = len(tasks)
        completed_tasks = len([t for t in tasks if (t.status or "").lower() in ["done", "completed"]])
        calc_progress = round((completed_tasks / total_tasks * 100.0), 1) if total_tasks > 0 else (p.progress or 0.0)
        member_count = db.query(models.ProjectMember).filter(models.ProjectMember.project_id == p.id).count()

        if total_tasks > 0 and p.progress != calc_progress:
            p.progress = calc_progress
            db.commit()
            db.refresh(p)

        p_dict = schemas.ProjectResponse.model_validate(p).model_dump()
        p_dict["member_count"] = member_count
        p_dict["total_tasks"] = total_tasks
        p_dict["completed_tasks"] = completed_tasks
        result.append(schemas.ProjectResponse(**p_dict))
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
    if (current_user.role or "").upper() != "ADMIN":
        raise HTTPException(status_code=403, detail="Admin privilege required to create projects")

    new_project = models.Project(**project.model_dump())
    db.add(new_project)
    db.commit()
    db.refresh(new_project)
    _log_project_activity(db, new_project.id, f"Project '{new_project.name}' created with status '{new_project.status}'", performed_by=current_user.name)
    return new_project

@router.patch("/projects/{id}", response_model=schemas.ProjectResponse)
def update_project(
    id: int,
    data: schemas.ProjectUpdateRequest,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if (current_user.role or "").upper() != "ADMIN":
        raise HTTPException(status_code=403, detail="Admin privilege required to edit project metadata")

    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")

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
    if (current_user.role or "").upper() != "ADMIN":
        raise HTTPException(status_code=403, detail="Admin privilege required to add project members")

    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")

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
def remove_project_member(
    id: int,
    employee_id: str,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if (current_user.role or "").upper() != "ADMIN":
        raise HTTPException(status_code=403, detail="Admin privilege required to remove project members")

    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")

    member = db.query(models.ProjectMember).filter(
        models.ProjectMember.project_id == id,
        models.ProjectMember.employee_id == employee_id
    ).first()
    if not member:
        raise HTTPException(status_code=404, detail="Member not found in project")

    emp_name = member.employee_name or member.employee_id
    db.delete(member)
    db.commit()
    _log_project_activity(db, id, f"Removed team member '{emp_name}'", performed_by=current_user.name)
    return {"success": True, "message": "Member removed successfully"}


# ---------------------------------------------------------
# TASKS & PROJECT TASKS
# ---------------------------------------------------------
@router.get("/tasks", response_model=List[schemas.TaskResponse])
def get_tasks(db: Session = Depends(get_db)):
    return db.query(models.Task).all()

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
    return db.query(models.Task).filter(models.Task.project_id == id).order_by(models.Task.created_at.desc()).all()

@router.post("/tasks", response_model=schemas.TaskResponse, status_code=status.HTTP_201_CREATED)
def create_task(
    task: schemas.TaskCreate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if (current_user.role or "").upper() != "ADMIN":
        if task.project_id and not is_user_authorized_for_project(db, task.project_id, current_user):
            raise HTTPException(status_code=403, detail="Admin privilege or Project access required to create task")

    new_task = models.Task(**task.model_dump())
    db.add(new_task)
    db.commit()
    db.refresh(new_task)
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

    data = task.model_dump()
    data["project_id"] = id
    new_task = models.Task(**data)
    db.add(new_task)
    db.commit()
    db.refresh(new_task)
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
    task = db.query(models.Task).filter(models.Task.id == id).first()
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")

    if task.project_id and not is_user_authorized_for_project(db, task.project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to update this task")

    update_data = data.model_dump(exclude_unset=True)
    status_changed = "status" in update_data and update_data["status"] != task.status
    for field, value in update_data.items():
        setattr(task, field, value)

    db.commit()
    db.refresh(task)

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
    if (current_user.role or "").upper() != "ADMIN":
        raise HTTPException(status_code=403, detail="Admin privilege required to delete tasks")

    task = db.query(models.Task).filter(models.Task.id == id).first()
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")
    project_id = task.project_id
    task_title = task.title
    db.delete(task)
    db.commit()
    if project_id:
        _recompute_project_progress(db, project_id)
        _log_project_activity(db, project_id, f"Deleted task '{task_title}'", performed_by=current_user.name)
    return {"success": True, "message": "Task deleted successfully"}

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
        for inq in inquiries:
            inq.contacts = db.query(models.LeadContact).filter(models.LeadContact.lead_id == inq.id).order_by(models.LeadContact.created_at.asc()).all()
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

@router.post("/inquiries/{id}/convert", response_model=schemas.ProjectResponse)
def convert_lead_to_project(
    id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    inquiry = _verify_lead_access(id, current_user, db, admin_only=True)
    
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
    db: Session = Depends(get_db)
):
    query = db.query(models.Notification)
    if employee_id:
        query = query.filter(models.Notification.employee_id == employee_id)
    return query.order_by(models.Notification.created_at.desc()).limit(100).all()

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
# PROJECT CHAT & COMMUNICATION
# ---------------------------------------------------------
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

    if not is_user_authorized_for_project(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied. You are not assigned to this project.")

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

    res = []
    for m in messages:
        m_dict = schemas.ProjectMessageResponse.model_validate(m).model_dump()
        m_dict["is_read"] = bool(max_other_read and m.id <= max_other_read)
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

    if not is_user_authorized_for_project(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied. You are not assigned to this project.")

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

    msg_dict = schemas.ProjectMessageResponse.model_validate(new_msg).model_dump(mode="json")
    await project_ws_manager.broadcast_to_project(project_id, {
        "type": "new_message",
        "project_id": project_id,
        "message": msg_dict
    })

    return new_msg

@router.patch("/projects/{project_id}/messages/{message_id}", response_model=schemas.ProjectMessageResponse)
async def edit_project_message(
    project_id: int,
    message_id: int,
    data: schemas.ProjectMessageUpdate,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project")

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

    msg_dict = schemas.ProjectMessageResponse.model_validate(msg).model_dump(mode="json")
    await project_ws_manager.broadcast_to_project(project_id, {
        "type": "edit_message",
        "project_id": project_id,
        "message": msg_dict
    })

    return msg

@router.delete("/projects/{project_id}/messages/{message_id}")
async def delete_project_message(
    project_id: int,
    message_id: int,
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project")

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

    msg_dict = schemas.ProjectMessageResponse.model_validate(msg).model_dump(mode="json")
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
    if not is_user_authorized_for_project(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project")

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
    if not is_user_authorized_for_project(db, project_id, current_user):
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

@router.post("/projects/{project_id}/messages/upload", response_model=schemas.ProjectFileUploadResponse)
def upload_project_chat_file(
    project_id: int,
    file: UploadFile = File(...),
    current_user: models.User = Depends(get_current_user),
    db: Session = Depends(get_db)
):
    if not is_user_authorized_for_project(db, project_id, current_user):
        raise HTTPException(status_code=403, detail="Access denied to this project")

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

    relative_url = f"http://127.0.0.1:8000/uploads/chat/{project_id}/{safe_filename}"
    return schemas.ProjectFileUploadResponse(
        url=relative_url,
        filename=clean_name,
        size=size_str
    )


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
        published_date=data.published_date or datetime.now(timezone.utc)
    )
    db.add(new_ann)
    db.commit()
    db.refresh(new_ann)
    return new_ann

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
    return new_h

@router.delete("/holidays/{id}")
def delete_holiday(id: int, db: Session = Depends(get_db)):
    h = db.query(models.Holiday).filter(models.Holiday.id == id).first()
    if not h:
        raise HTTPException(status_code=404, detail="Holiday not found")
    db.delete(h)
    db.commit()
    return {"success": True, "message": "Holiday deleted successfully"}

