from fastapi import APIRouter, Depends, HTTPException, status, Query
from sqlalchemy.orm import Session
from typing import List, Optional
from datetime import datetime, timezone

from database import get_db
import models
import schemas
from security import get_current_user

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
def get_projects(include_archived: bool = True, db: Session = Depends(get_db)):
    query = db.query(models.Project)
    if not include_archived:
        query = query.filter(models.Project.archived_at == None)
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
def get_project_detail(id: int, db: Session = Depends(get_db)):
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
def create_project(project: schemas.ProjectCreate, db: Session = Depends(get_db)):
    new_project = models.Project(**project.model_dump())
    db.add(new_project)
    db.commit()
    db.refresh(new_project)
    _log_project_activity(db, new_project.id, f"Project '{new_project.name}' created with status '{new_project.status}'")
    return new_project

@router.patch("/projects/{id}", response_model=schemas.ProjectResponse)
def update_project(id: int, data: schemas.ProjectUpdateRequest, db: Session = Depends(get_db)):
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
        _log_project_activity(db, id, f"Updated project: {', '.join(changes)}")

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
def archive_project(id: int, db: Session = Depends(get_db)):
    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")
    project.archived_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(project)
    _log_project_activity(db, id, "Project archived")
    return project

@router.post("/projects/{id}/unarchive", response_model=schemas.ProjectResponse)
def unarchive_project(id: int, db: Session = Depends(get_db)):
    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")
    project.archived_at = None
    db.commit()
    db.refresh(project)
    _log_project_activity(db, id, "Project unarchived")
    return project

@router.delete("/projects/{id}")
def delete_project(id: int, db: Session = Depends(get_db)):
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
def get_project_members(id: int, db: Session = Depends(get_db)):
    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")
    return db.query(models.ProjectMember).filter(models.ProjectMember.project_id == id).all()

@router.post("/projects/{id}/members", response_model=schemas.ProjectMemberResponse, status_code=status.HTTP_201_CREATED)
def add_project_member(id: int, data: schemas.ProjectMemberCreate, db: Session = Depends(get_db)):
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
    _log_project_activity(db, id, f"Added team member '{data.employee_name or data.employee_id}'")
    return member

@router.delete("/projects/{id}/members/{employee_id}")
def remove_project_member(id: int, employee_id: str, db: Session = Depends(get_db)):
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
    _log_project_activity(db, id, f"Removed team member '{emp_name}'")
    return {"success": True, "message": "Member removed successfully"}

# ---------------------------------------------------------
# TASKS & PROJECT TASKS
# ---------------------------------------------------------
@router.get("/tasks", response_model=List[schemas.TaskResponse])
def get_tasks(db: Session = Depends(get_db)):
    return db.query(models.Task).all()

@router.get("/projects/{id}/tasks", response_model=List[schemas.TaskResponse])
def get_project_tasks(id: int, db: Session = Depends(get_db)):
    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")
    return db.query(models.Task).filter(models.Task.project_id == id).order_by(models.Task.created_at.desc()).all()

@router.post("/tasks", response_model=schemas.TaskResponse, status_code=status.HTTP_201_CREATED)
def create_task(task: schemas.TaskCreate, db: Session = Depends(get_db)):
    new_task = models.Task(**task.model_dump())
    db.add(new_task)
    db.commit()
    db.refresh(new_task)
    if new_task.project_id:
        _recompute_project_progress(db, new_task.project_id)
        _log_project_activity(db, new_task.project_id, f"Created task '{new_task.title}' assigned to '{new_task.assigned_employee_name or new_task.assigned_to or 'Unassigned'}'")
    return new_task

@router.post("/projects/{id}/tasks", response_model=schemas.TaskResponse, status_code=status.HTTP_201_CREATED)
def create_project_task(id: int, task: schemas.TaskCreate, db: Session = Depends(get_db)):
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
    _log_project_activity(db, id, f"Created task '{new_task.title}' assigned to '{new_task.assigned_employee_name or new_task.assigned_to or 'Unassigned'}'")
    return new_task

@router.patch("/tasks/{id}", response_model=schemas.TaskResponse)
def update_task(id: int, data: schemas.TaskUpdateRequest, db: Session = Depends(get_db)):
    task = db.query(models.Task).filter(models.Task.id == id).first()
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")

    update_data = data.model_dump(exclude_unset=True)
    status_changed = "status" in update_data and update_data["status"] != task.status
    for field, value in update_data.items():
        setattr(task, field, value)

    db.commit()
    db.refresh(task)

    if task.project_id:
        _recompute_project_progress(db, task.project_id)
        if status_changed:
            _log_project_activity(db, task.project_id, f"Task '{task.title}' status changed to '{task.status}'")

    return task

@router.delete("/tasks/{id}")
def delete_task(id: int, db: Session = Depends(get_db)):
    task = db.query(models.Task).filter(models.Task.id == id).first()
    if not task:
        raise HTTPException(status_code=404, detail="Task not found")
    project_id = task.project_id
    task_title = task.title
    db.delete(task)
    db.commit()
    if project_id:
        _recompute_project_progress(db, project_id)
        _log_project_activity(db, project_id, f"Deleted task '{task_title}'")
    return {"success": True, "message": "Task deleted successfully"}

@router.get("/projects/{id}/activity", response_model=List[schemas.ProjectActivityLogResponse])
def get_project_activity(id: int, db: Session = Depends(get_db)):
    project = db.query(models.Project).filter(models.Project.id == id).first()
    if not project:
        raise HTTPException(status_code=404, detail="Project not found")
    return db.query(models.ProjectActivityLog).filter(
        models.ProjectActivityLog.project_id == id
    ).order_by(models.ProjectActivityLog.created_at.desc()).all()

# ---------------------------------------------------------
# INQUIRIES / LEADS
# ---------------------------------------------------------
@router.get("/inquiries", response_model=List[schemas.InquiryResponse])
def get_inquiries(
    handler_type: Optional[str] = None,
    assigned_employee_id: Optional[str] = None,
    status_filter: Optional[str] = Query(None, alias="status"),
    db: Session = Depends(get_db)
):
    query = db.query(models.Inquiry)
    if handler_type:
        query = query.filter(models.Inquiry.handler_type == handler_type)
    if assigned_employee_id:
        query = query.filter(models.Inquiry.assigned_employee_id == assigned_employee_id)
    if status_filter and status_filter.lower() != "all":
        query = query.filter(models.Inquiry.status == status_filter)
    return query.order_by(models.Inquiry.created_at.desc()).all()

@router.post("/inquiries", response_model=schemas.InquiryResponse, status_code=status.HTTP_201_CREATED)
def create_inquiry(inquiry: schemas.InquiryCreate, db: Session = Depends(get_db)):
    new_inquiry = models.Inquiry(**inquiry.model_dump())
    db.add(new_inquiry)
    db.commit()
    db.refresh(new_inquiry)

    # Notification logic: If assigned to employee, notify employee. If admin handles it personally, NO notification.
    if new_inquiry.handler_type == "EMPLOYEE" and new_inquiry.assigned_employee_id:
        try:
            notif = models.Notification(
                employee_id=new_inquiry.assigned_employee_id,
                title="New Lead Assigned",
                message=f"Lead '{new_inquiry.customer_name}' ({new_inquiry.subject}) has been assigned to you.",
                type="LEAD",
                entity_type="lead",
                entity_id=str(new_inquiry.id)
            )
            db.add(notif)
            db.commit()
        except Exception as e:
            print(f"Warning: Failed to create lead assignment notification: {e}")

    return new_inquiry

@router.patch("/inquiries/{id}", response_model=schemas.InquiryResponse)
def update_inquiry(id: int, data: schemas.InquiryUpdateRequest, db: Session = Depends(get_db)):
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Inquiry not found")
    
    old_handler = inquiry.handler_type
    old_assigned = inquiry.assigned_employee_id

    update_data = data.model_dump(exclude_unset=True)
    for field, value in update_data.items():
        setattr(inquiry, field, value)

    db.commit()
    db.refresh(inquiry)

    # Check reassignment notification trigger
    if inquiry.handler_type == "EMPLOYEE" and inquiry.assigned_employee_id:
        if old_handler != "EMPLOYEE" or old_assigned != inquiry.assigned_employee_id:
            try:
                notif = models.Notification(
                    employee_id=inquiry.assigned_employee_id,
                    title="Lead Assigned / Reassigned",
                    message=f"Lead '{inquiry.customer_name}' ({inquiry.subject}) has been assigned to you.",
                    type="LEAD",
                    entity_type="lead",
                    entity_id=str(inquiry.id)
                )
                db.add(notif)
                db.commit()
            except Exception as e:
                print(f"Warning: Failed to create reassignment notification: {e}")

    return inquiry

@router.patch("/inquiries/{id}/status", response_model=schemas.InquiryResponse)
def update_inquiry_status(id: int, data: schemas.InquiryStatusUpdate, db: Session = Depends(get_db)):
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Inquiry not found")
    
    old_status = inquiry.status
    inquiry.status = data.status
    db.commit()
    db.refresh(inquiry)

    # Create notification if status changed to Confirmed or Lost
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

    return inquiry

@router.post("/inquiries/{id}/convert", response_model=schemas.ProjectResponse)
def convert_lead_to_project(id: int, db: Session = Depends(get_db)):
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Lead not found")
    
    if inquiry.project_id or (inquiry.status or "").lower() == "converted":
        # Check if linked project exists
        existing_proj = db.query(models.Project).filter(models.Project.id == inquiry.project_id).first() if inquiry.project_id else None
        if existing_proj:
            raise HTTPException(status_code=400, detail=f"Lead is already converted to Project '{existing_proj.name}' (ID: {existing_proj.id}).")
    
    # 1. Create Project transferring lead data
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

    # 2. Update Lead status and project_id link
    inquiry.status = "Converted"
    inquiry.project_id = new_project.id
    db.commit()

    # 3. Associate all lead documents with new project
    lead_docs = db.query(models.Document).filter(models.Document.lead_id == id).all()
    for doc in lead_docs:
        doc.project_id = new_project.id
    if lead_docs:
        db.commit()

    # 4. Log project activity
    _log_project_activity(
        db, 
        new_project.id, 
        f"Project created from converted Lead LD-{id:04d} ({inquiry.customer_name})",
        meta=f"Source Lead ID: {id}"
    )

    # 5. Send notification to lead handler if assigned to employee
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

    # Re-query project for full response payload
    tasks = db.query(models.Task).filter(models.Task.project_id == new_project.id).all()
    p_dict = schemas.ProjectResponse.model_validate(new_project).model_dump()
    p_dict["member_count"] = 0
    p_dict["total_tasks"] = len(tasks)
    p_dict["completed_tasks"] = 0
    return schemas.ProjectResponse(**p_dict)

@router.delete("/inquiries/{id}")
def delete_inquiry(id: int, db: Session = Depends(get_db)):
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Inquiry not found")
    # Cascade delete related records
    db.query(models.LeadFollowup).filter(models.LeadFollowup.inquiry_id == id).delete()
    db.query(models.LeadPayment).filter(models.LeadPayment.inquiry_id == id).delete()
    db.query(models.LeadWhatsAppMessage).filter(models.LeadWhatsAppMessage.inquiry_id == id).delete()
    db.delete(inquiry)
    db.commit()
    return {"success": True, "message": "Inquiry deleted successfully"}

# ---------------------------------------------------------
# LEAD CONTACTS
# ---------------------------------------------------------
@router.get("/inquiries/{id}/contacts", response_model=List[schemas.LeadContactResponse])
def get_contacts(id: int, db: Session = Depends(get_db)):
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Inquiry not found")
    return db.query(models.LeadContact).filter(
        models.LeadContact.lead_id == id
    ).order_by(models.LeadContact.created_at.asc()).all()

@router.post("/inquiries/{id}/contacts", response_model=schemas.LeadContactResponse, status_code=status.HTTP_201_CREATED)
def add_contact(id: int, data: schemas.LeadContactCreate, db: Session = Depends(get_db)):
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Inquiry not found")
    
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
def delete_contact(id: int, contact_id: int, db: Session = Depends(get_db)):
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
# LEAD FOLLOW-UPS
# ---------------------------------------------------------
@router.get("/inquiries/{id}/followups", response_model=List[schemas.LeadFollowupResponse])
def get_followups(id: int, db: Session = Depends(get_db)):
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Inquiry not found")
    return db.query(models.LeadFollowup).filter(
        models.LeadFollowup.inquiry_id == id
    ).order_by(models.LeadFollowup.created_at.desc()).all()

@router.post("/inquiries/{id}/followups", response_model=schemas.LeadFollowupResponse, status_code=status.HTTP_201_CREATED)
def add_followup(id: int, data: schemas.LeadFollowupCreate, db: Session = Depends(get_db)):
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Inquiry not found")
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
    return followup

# ---------------------------------------------------------
# LEAD DOCUMENTS
# ---------------------------------------------------------
@router.get("/inquiries/{id}/documents", response_model=List[schemas.DocumentResponse])
def get_lead_documents(id: int, db: Session = Depends(get_db)):
    return db.query(models.Document).filter(models.Document.lead_id == id).order_by(models.Document.created_at.desc()).all()

@router.post("/inquiries/{id}/documents", response_model=schemas.DocumentResponse, status_code=status.HTTP_201_CREATED)
def upload_lead_document(id: int, doc: schemas.DocumentCreate, db: Session = Depends(get_db)):
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Inquiry not found")
    new_doc = models.Document(
        title=doc.title,
        file_path=doc.file_path,
        file_type=doc.file_type,
        uploaded_by=doc.uploaded_by,
        lead_id=id,
        project_id=inquiry.project_id
    )
    db.add(new_doc)
    db.commit()
    db.refresh(new_doc)
    return new_doc

# ---------------------------------------------------------
# LEAD PAYMENTS
# ---------------------------------------------------------
@router.get("/inquiries/{id}/payments", response_model=List[schemas.LeadPaymentResponse])
def get_payments(id: int, db: Session = Depends(get_db)):
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Inquiry not found")
    return db.query(models.LeadPayment).filter(
        models.LeadPayment.inquiry_id == id
    ).order_by(models.LeadPayment.created_at.desc()).all()

@router.post("/inquiries/{id}/payments", response_model=schemas.LeadPaymentResponse, status_code=status.HTTP_201_CREATED)
def add_payment(id: int, data: schemas.LeadPaymentCreate, db: Session = Depends(get_db)):
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Inquiry not found")
    payment = models.LeadPayment(inquiry_id=id, **data.model_dump())
    db.add(payment)
    db.commit()
    db.refresh(payment)
    return payment

# ---------------------------------------------------------
# LEAD WHATSAPP MESSAGE
# ---------------------------------------------------------
@router.get("/inquiries/{id}/whatsapp-message", response_model=Optional[schemas.LeadWhatsAppMessageResponse])
def get_whatsapp_message(id: int, db: Session = Depends(get_db)):
    return db.query(models.LeadWhatsAppMessage).filter(
        models.LeadWhatsAppMessage.inquiry_id == id
    ).first()

@router.post("/inquiries/{id}/whatsapp-message", response_model=schemas.LeadWhatsAppMessageResponse)
def save_whatsapp_message(id: int, data: schemas.LeadWhatsAppMessageCreate, db: Session = Depends(get_db)):
    inquiry = db.query(models.Inquiry).filter(models.Inquiry.id == id).first()
    if not inquiry:
        raise HTTPException(status_code=404, detail="Inquiry not found")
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
