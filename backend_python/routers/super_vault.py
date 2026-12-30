from datetime import date, datetime, timezone
from decimal import Decimal
import json
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel
from sqlalchemy import Boolean, Date, DateTime, Float, Integer, JSON, Numeric, String, Text, cast, or_
from sqlalchemy.orm import Session

from database import get_db
import models
from security import get_current_user, hash_password

ALLOWED_SUPER_VAULT_EMAILS = {
    "hatimpress786@gmail.com",
    "davearnav4@gmail.com",
}

SECTION_MAP = {
    "users": "Users & HR",
    "departments": "Users & HR",
    "used_employee_ids": "Users & HR",
    "user_social_profiles": "Users & HR",
    "admin_sessions": "Users & HR",
    "impersonation_sessions": "Users & HR",
    "attendance_logs": "Attendance & Leaves",
    "attendance_punch_logs": "Attendance & Leaves",
    "attendance_breaks": "Attendance & Leaves",
    "attendance_corrections": "Attendance & Leaves",
    "leave_requests": "Attendance & Leaves",
    "leave_adjustments": "Attendance & Leaves",
    "holidays": "Attendance & Leaves",
    "projects": "Projects & Tasks",
    "project_members": "Projects & Tasks",
    "project_activity_logs": "Projects & Tasks",
    "tasks": "Projects & Tasks",
    "task_daily_updates": "Projects & Tasks",
    "inquiries": "Leads & CRM",
    "lead_assignment_history": "Leads & CRM",
    "lead_activity_logs": "Leads & CRM",
    "lead_followups": "Leads & CRM",
    "lead_contacts": "Leads & CRM",
    "lead_payments": "Leads & CRM",
    "lead_whatsapp_messages": "Leads & CRM",
    "project_messages": "Messages & Notifications",
    "project_chat_reads": "Messages & Notifications",
    "project_message_reactions": "Messages & Notifications",
    "notifications": "Messages & Notifications",
    "announcements": "Messages & Notifications",
    "personal_notes": "Messages & Notifications",
    "documents": "Documents & Accounting",
    "document_types": "Documents & Accounting",
    "document_extraction_fields": "Documents & Accounting",
    "project_documents": "Documents & Accounting",
    "document_followups": "Documents & Accounting",
    "parties": "Documents & Accounting",
    "ledger_transactions": "Documents & Accounting",
    "office_settings": "System & Settings",
    "app_settings": "System & Settings",
    "activity_logs": "System & Settings",
    "security_audit_logs": "System & Settings",
    "password_audit_logs": "System & Settings",
    "otps": "System & Settings",
}


def require_super_vault_user(current_user: models.User = Depends(get_current_user)) -> models.User:
    email = (current_user.email or "").strip().lower()
    role = (current_user.role or "").strip().upper()
    if not current_user.is_active or role != "ADMIN" or email not in ALLOWED_SUPER_VAULT_EMAILS:
        # Return 404 so unauthorized users cannot even confirm this endpoint exists
        raise HTTPException(status_code=404, detail="Not found")
    return current_user


router = APIRouter(
    prefix="/api/super-vault",
    tags=["Super Vault"],
    dependencies=[Depends(require_super_vault_user)],
)


def _get_model_registry() -> Dict[str, Any]:
    registry: Dict[str, Any] = {}
    for mapper in models.Base.registry.mappers:
        cls = mapper.class_
        table_name = getattr(cls, "__tablename__", None)
        if table_name:
            registry[table_name] = cls
    return registry


def _resolve_model(table_name: str):
    registry = _get_model_registry()
    model_cls = registry.get(table_name)
    if not model_cls:
        raise HTTPException(status_code=404, detail=f"Unknown table '{table_name}'")
    return model_cls


def _serialize_value(val: Any) -> Any:
    if val is None:
        return None
    if isinstance(val, (datetime, date)):
        return val.isoformat()
    if isinstance(val, Decimal):
        return float(val)
    if isinstance(val, bytes):
        return val.decode("utf-8", errors="replace")
    return val


def _serialize_row(model_cls, obj) -> Dict[str, Any]:
    out: Dict[str, Any] = {}
    for col in model_cls.__table__.columns:
        out[col.name] = _serialize_value(getattr(obj, col.name, None))
    return out


def _coerce_value(col, raw_val: Any) -> Any:
    if raw_val is None or raw_val == "":
        if isinstance(col.type, (String, Text)) and raw_val == "":
            return ""
        return None if col.nullable else raw_val

    col_type = col.type
    if isinstance(col_type, Boolean):
        if isinstance(raw_val, bool):
            return raw_val
        if isinstance(raw_val, (int, float)):
            return bool(raw_val)
        return str(raw_val).strip().lower() in {"true", "1", "yes", "on"}

    if isinstance(col_type, Integer):
        return int(raw_val)

    if isinstance(col_type, (Float, Numeric)):
        return float(raw_val)

    if isinstance(col_type, DateTime):
        if isinstance(raw_val, datetime):
            return raw_val
        s = str(raw_val).strip()
        if s.endswith("Z"):
            s = s[:-1] + "+00:00"
        dt = datetime.fromisoformat(s)
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt

    if isinstance(col_type, Date):
        if isinstance(raw_val, date) and not isinstance(raw_val, datetime):
            return raw_val
        return date.fromisoformat(str(raw_val).strip()[:10])

    if isinstance(col_type, JSON):
        if isinstance(raw_val, (dict, list)):
            return raw_val
        return json.loads(str(raw_val))

    return str(raw_val)


def _column_kind(col) -> str:
    t = col.type
    if isinstance(t, Boolean):
        return "bool"
    if isinstance(t, Integer):
        return "int"
    if isinstance(t, (Float, Numeric)):
        return "float"
    if isinstance(t, DateTime):
        return "datetime"
    if isinstance(t, Date):
        return "date"
    if isinstance(t, JSON):
        return "json"
    return "string"


class RowPayload(BaseModel):
    data: Dict[str, Any]


@router.get("/tables")
def list_tables(db: Session = Depends(get_db)):
    registry = _get_model_registry()
    tables_info: List[Dict[str, Any]] = []
    for table_name, model_cls in sorted(registry.items()):
        try:
            row_count = db.query(model_cls).count()
        except Exception:
            row_count = 0

        pk_cols = [c.name for c in model_cls.__table__.primary_key.columns]
        columns = [
            {
                "name": col.name,
                "kind": _column_kind(col),
                "nullable": bool(col.nullable),
                "primary_key": bool(col.primary_key),
            }
            for col in model_cls.__table__.columns
        ]
        tables_info.append({
            "name": table_name,
            "section": SECTION_MAP.get(table_name, "System & Settings"),
            "row_count": row_count,
            "primary_key": pk_cols[0] if pk_cols else "id",
            "columns": columns,
        })
    return {"tables": tables_info}


@router.get("/tables/{table_name}")
def get_table_rows(
    table_name: str,
    q: Optional[str] = Query(None),
    limit: int = Query(100, ge=1, le=500),
    offset: int = Query(0, ge=0),
    db: Session = Depends(get_db),
):
    model_cls = _resolve_model(table_name)
    query = db.query(model_cls)

    if q and q.strip():
        term = f"%{q.strip()}%"
        filters = [cast(col, String).ilike(term) for col in model_cls.__table__.columns]
        if filters:
            query = query.filter(or_(*filters))

    total = query.count()
    pk_cols = list(model_cls.__table__.primary_key.columns)
    if pk_cols:
        query = query.order_by(pk_cols[0].desc())

    rows = query.offset(offset).limit(limit).all()
    return {
        "table": table_name,
        "total": total,
        "rows": [_serialize_row(model_cls, r) for r in rows],
    }


@router.post("/tables/{table_name}")
def create_table_row(
    table_name: str,
    payload: RowPayload,
    db: Session = Depends(get_db),
):
    model_cls = _resolve_model(table_name)
    col_map = {c.name: c for c in model_cls.__table__.columns}
    data = dict(payload.data)

    if table_name == "users" and data.get("password"):
        data["password_hash"] = hash_password(str(data.pop("password")))

    clean_kwargs: Dict[str, Any] = {}
    for key, val in data.items():
        if key not in col_map:
            continue
        col = col_map[key]
        if col.primary_key and (val is None or val == ""):
            continue
        try:
            clean_kwargs[key] = _coerce_value(col, val)
        except Exception as exc:
            raise HTTPException(status_code=400, detail=f"Invalid value for '{key}': {exc}")

    try:
        obj = model_cls(**clean_kwargs)
        db.add(obj)
        db.commit()
        db.refresh(obj)
        return {"success": True, "row": _serialize_row(model_cls, obj)}
    except Exception as exc:
        db.rollback()
        raise HTTPException(status_code=400, detail=f"Failed to create row: {exc}")


@router.patch("/tables/{table_name}/{row_id}")
def update_table_row(
    table_name: str,
    row_id: str,
    payload: RowPayload,
    db: Session = Depends(get_db),
):
    model_cls = _resolve_model(table_name)
    pk_cols = list(model_cls.__table__.primary_key.columns)
    if not pk_cols:
        raise HTTPException(status_code=400, detail="Table has no primary key")
    pk_col = pk_cols[0]

    try:
        pk_val = _coerce_value(pk_col, row_id)
    except Exception:
        pk_val = row_id

    obj = db.query(model_cls).filter(pk_col == pk_val).first()
    if not obj:
        raise HTTPException(status_code=404, detail="Row not found")

    col_map = {c.name: c for c in model_cls.__table__.columns}
    data = dict(payload.data)

    if table_name == "users" and data.get("password"):
        data["password_hash"] = hash_password(str(data.pop("password")))
    else:
        data.pop("password", None)

    for key, val in data.items():
        if key not in col_map or col_map[key].primary_key:
            continue
        try:
            setattr(obj, key, _coerce_value(col_map[key], val))
        except Exception as exc:
            raise HTTPException(status_code=400, detail=f"Invalid value for '{key}': {exc}")

    try:
        db.commit()
        db.refresh(obj)
        return {"success": True, "row": _serialize_row(model_cls, obj)}
    except Exception as exc:
        db.rollback()
        raise HTTPException(status_code=400, detail=f"Failed to update row: {exc}")


@router.delete("/tables/{table_name}/{row_id}")
def delete_table_row(
    table_name: str,
    row_id: str,
    db: Session = Depends(get_db),
):
    model_cls = _resolve_model(table_name)
    pk_cols = list(model_cls.__table__.primary_key.columns)
    if not pk_cols:
        raise HTTPException(status_code=400, detail="Table has no primary key")
    pk_col = pk_cols[0]

    try:
        pk_val = _coerce_value(pk_col, row_id)
    except Exception:
        pk_val = row_id

    obj = db.query(model_cls).filter(pk_col == pk_val).first()
    if not obj:
        raise HTTPException(status_code=404, detail="Row not found")

    try:
        db.delete(obj)
        db.commit()
        return {"success": True}
    except Exception as exc:
        db.rollback()
        raise HTTPException(status_code=400, detail=f"Failed to delete row: {exc}")
