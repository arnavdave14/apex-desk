from datetime import datetime, timezone, timedelta
from typing import List, Optional
from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session
from sqlalchemy import func, or_

from database import get_db
import models
import schemas
from security import get_current_user

router = APIRouter(prefix="/notes", tags=["Personal Notes & Alarms"])


@router.get("", response_model=List[schemas.NoteResponse])
def get_notes(
    category: Optional[str] = None,
    search: Optional[str] = None,
    has_reminder_only: bool = False,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    """
    List all personal notes for the logged in user (employee or admin).
    Supports category filtering, keyword searching, and reminders filter.
    Sorted by pinned first, then updated_at descending.
    """
    query = db.query(models.PersonalNote).filter(models.PersonalNote.user_id == current_user.id)

    if category and category.lower() != "all":
        query = query.filter(func.lower(models.PersonalNote.category) == category.lower())

    if search and search.strip():
        term = f"%{search.strip().lower()}%"
        query = query.filter(
            or_(
                func.lower(models.PersonalNote.title).like(term),
                func.lower(models.PersonalNote.content).like(term),
                func.lower(models.PersonalNote.tags).like(term)
            )
        )

    if has_reminder_only:
        query = query.filter(models.PersonalNote.has_reminder == True)

    notes = query.order_by(
        models.PersonalNote.is_pinned.desc(),
        models.PersonalNote.updated_at.desc()
    ).all()

    return notes


@router.post("", response_model=schemas.NoteResponse, status_code=status.HTTP_201_CREATED)
def create_note(
    payload: schemas.NoteCreateRequest,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    """Create a new note or code snippet or alarm."""
    emp_id = (current_user.employee_id or "").strip()

    note = models.PersonalNote(
        user_id=current_user.id,
        employee_id=emp_id,
        title=payload.title.strip() if payload.title else "Untitled Note",
        content=payload.content,
        category=payload.category or "General",
        tags=payload.tags or "",
        color_hex=payload.color_hex or "#6366F1",
        is_pinned=payload.is_pinned or False,
        is_code=payload.is_code or False,
        code_language=payload.code_language or "dart",
        has_reminder=payload.has_reminder or False,
        reminder_time=payload.reminder_time,
        reminder_title=payload.reminder_title or payload.title,
        reminder_priority=payload.reminder_priority or "Normal",
        is_reminder_dismissed=False
    )
    db.add(note)
    db.commit()
    db.refresh(note)
    return note


@router.get("/active-reminders", response_model=List[schemas.NoteResponse])
def get_active_reminders(
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    """
    Returns pending and due reminders for the current user that have not been dismissed.
    Used by the client to sound alarms or pop up alert notifications.
    """
    now = datetime.now(timezone.utc)
    notes = db.query(models.PersonalNote).filter(
        models.PersonalNote.user_id == current_user.id,
        models.PersonalNote.has_reminder == True,
        models.PersonalNote.is_reminder_dismissed == False,
        models.PersonalNote.reminder_time != None
    ).order_by(models.PersonalNote.reminder_time.asc()).all()

    return notes


@router.get("/{note_id}", response_model=schemas.NoteResponse)
def get_note(
    note_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    note = db.query(models.PersonalNote).filter(
        models.PersonalNote.id == note_id,
        models.PersonalNote.user_id == current_user.id
    ).first()
    if not note:
        raise HTTPException(status_code=404, detail="Note not found")
    return note


@router.put("/{note_id}", response_model=schemas.NoteResponse)
def update_note(
    note_id: int,
    payload: schemas.NoteUpdateRequest,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    note = db.query(models.PersonalNote).filter(
        models.PersonalNote.id == note_id,
        models.PersonalNote.user_id == current_user.id
    ).first()
    if not note:
        raise HTTPException(status_code=404, detail="Note not found")

    update_data = payload.model_dump(exclude_unset=True)
    for field, value in update_data.items():
        setattr(note, field, value)

    # If reminder_time was updated, re-arm the reminder
    if "reminder_time" in update_data and update_data["reminder_time"] is not None:
        note.is_reminder_dismissed = False
        note.has_reminder = True

    note.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(note)
    return note


@router.delete("/{note_id}")
def delete_note(
    note_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    note = db.query(models.PersonalNote).filter(
        models.PersonalNote.id == note_id,
        models.PersonalNote.user_id == current_user.id
    ).first()
    if not note:
        raise HTTPException(status_code=404, detail="Note not found")

    db.delete(note)
    db.commit()
    return {"message": "Note deleted successfully", "id": note_id}


@router.post("/{note_id}/dismiss-reminder", response_model=schemas.NoteResponse)
def dismiss_reminder(
    note_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    """Dismiss the active alarm/reminder for this note."""
    note = db.query(models.PersonalNote).filter(
        models.PersonalNote.id == note_id,
        models.PersonalNote.user_id == current_user.id
    ).first()
    if not note:
        raise HTTPException(status_code=404, detail="Note not found")

    note.is_reminder_dismissed = True
    db.commit()
    db.refresh(note)
    return note


@router.post("/{note_id}/snooze-reminder", response_model=schemas.NoteResponse)
def snooze_reminder(
    note_id: int,
    minutes: int = Query(5, ge=1, le=1440),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    """Snooze the alarm by N minutes (default 5)."""
    note = db.query(models.PersonalNote).filter(
        models.PersonalNote.id == note_id,
        models.PersonalNote.user_id == current_user.id
    ).first()
    if not note:
        raise HTTPException(status_code=404, detail="Note not found")

    now = datetime.now(timezone.utc)
    base_time = note.reminder_time if (note.reminder_time and note.reminder_time > now) else now
    note.reminder_time = base_time + timedelta(minutes=minutes)
    note.is_reminder_dismissed = False
    note.has_reminder = True
    db.commit()
    db.refresh(note)
    return note
