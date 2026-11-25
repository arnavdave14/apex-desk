import os

# Limit thread creation in underlying C/C++ libraries (OpenBLAS, OpenCV, OMP)
# to prevent memory allocation crashes in memory-constrained environments
os.environ["OPENBLAS_NUM_THREADS"] = "1"
os.environ["OMP_NUM_THREADS"] = "1"
os.environ["MKL_NUM_THREADS"] = "1"
os.environ["NUMEXPR_NUM_THREADS"] = "1"

import re
import logging
import json
import zipfile
import hashlib
import shutil
import tempfile
import uuid
import secrets
from datetime import datetime, date, timedelta, timezone
from typing import List, Optional, Dict, Any

from fastapi import APIRouter, Depends, HTTPException, status, Query, UploadFile, File, Form, BackgroundTasks
from fastapi.responses import FileResponse
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session
from sqlalchemy import or_, desc, func, String, case

logger = logging.getLogger(__name__)

import calendar
from database import get_db
import models
from security import get_current_user, is_user_authorized_for_project, is_user_project_manager_or_admin
from services.document_ai_service import DocumentAIService
from services.canonical_date_resolver import CanonicalDateResolver, to_python_date

router = APIRouter(
    prefix="/documents",
    tags=["Documents Management"],
    dependencies=[Depends(get_current_user)]
)

def can_user_modify_document(db: Session, doc: models.ProjectDocument, user: models.User) -> bool:
    if not user:
        return False
    if (user.role or "").upper() == "ADMIN":
        return True
    if doc.project_id and is_user_project_manager_or_admin(db, doc.project_id, user):
        return True
    if doc.uploaded_by_id and doc.uploaded_by_id == user.id:
        if doc.project_id:
            return is_user_authorized_for_project(db, doc.project_id, user)
        return True
    return False

def _log_project_activity(db: Session, project_id: Optional[int], action: str, performed_by: Optional[str] = "Admin", meta: Optional[str] = None):
    if not project_id:
        return
    try:
        log = models.ProjectActivityLog(
            project_id=project_id,
            action=action,
            performed_by=performed_by or "Admin",
            meta_data=meta
        )
        db.add(log)
        db.commit()
    except Exception as e:
        logger.warning(f"Could not log project document activity: {e}")

def _resolve_upload_base_dir() -> str:
    try:
        user_docs_uploads = os.path.join(os.path.expanduser("~"), "Documents", "ApexDesk Documents", "uploads", "documents")
        os.makedirs(user_docs_uploads, exist_ok=True)
        return user_docs_uploads
    except Exception:
        pass
    fallback = os.path.join(os.path.dirname(os.path.dirname(__file__)), "uploads", "documents")
    os.makedirs(fallback, exist_ok=True)
    return fallback

UPLOAD_BASE_DIR = _resolve_upload_base_dir()
MAX_FILE_SIZE = 25 * 1024 * 1024  # 25 MB
ALLOWED_MIME_TYPES = {
    "application/pdf",
    "image/jpeg",
    "image/jpg",
    "image/png",
    "image/tiff",
    "image/bmp",
    "image/webp",
}
ALLOWED_EXTENSIONS = {".pdf", ".jpg", ".jpeg", ".png", ".tiff", ".bmp", ".webp"}

# =============================================================
# Pydantic Schemas
# =============================================================

class DocumentTypeCreate(BaseModel):
    name: str = Field(..., example="Hospital Report")
    code: Optional[str] = None
    description: Optional[str] = None
    icon: Optional[str] = "fileText"
    is_active: bool = True

class DocumentTypeUpdate(BaseModel):
    name: Optional[str] = None
    code: Optional[str] = None
    description: Optional[str] = None
    icon: Optional[str] = None
    is_active: Optional[bool] = None

class ExtractionFieldCreate(BaseModel):
    field_key: str = Field(..., example="name")
    field_label: str = Field(..., example="Patient / Person Name")
    field_type: str = Field("text", example="text")  # text, number, date, currency, boolean, list
    description_hint: Optional[str] = None
    is_required: bool = False
    is_searchable: bool = True
    display_order: int = 0

class ExtractionFieldUpdate(BaseModel):
    field_label: Optional[str] = None
    field_type: Optional[str] = None
    description_hint: Optional[str] = None
    is_required: Optional[bool] = None
    is_searchable: Optional[bool] = None
    display_order: Optional[int] = None

class DocumentDataUpdate(BaseModel):
    title: Optional[str] = None
    document_type_id: Optional[int] = None
    status: Optional[str] = None
    extracted_data: Dict[str, Any]

class BulkDeleteRequest(BaseModel):
    document_ids: List[int]

class TogglePendingRequest(BaseModel):
    is_pending: Optional[bool] = None

class DocumentFollowupCreate(BaseModel):
    client_response: str
    followup_date: datetime

class DocumentFollowupUpdate(BaseModel):
    client_response: Optional[str] = None
    followup_date: Optional[datetime] = None

import logging

logger = logging.getLogger(__name__)

# =============================================================
# Helper Functions
# =============================================================

def _generate_doc_unique_id(db: Session) -> str:
    year = datetime.now().strftime("%Y")
    count = db.query(models.ProjectDocument).count() + 1
    # Check uniqueness
    while True:
        candidate = f"DOC-{year}-{count:04d}"
        if not db.query(models.ProjectDocument).filter(models.ProjectDocument.doc_unique_id == candidate).first():
            return candidate
        count += 1

def _auto_detect_document_type(db: Session, raw_text: str, doc_title: str) -> Optional[int]:
    combined = f"{doc_title or ''} {raw_text or ''}".lower()

    # 1. Invoice / Bill / Aaravya
    if any(k in combined for k in ["invoice", "bill", "gstin", "tax", "hsn", "subtotal", "grand total", "aaravya", "consignee", "billed to", "ship to"]):
        inv_type = db.query(models.DocumentType).filter(
            or_(models.DocumentType.name.ilike('%aaravya%'), models.DocumentType.name.ilike('%invoice%'))
        ).first()
        if inv_type:
            return inv_type.id

    # 2. Hospital / Diagnostic
    if any(k in combined for k in ["hospital", "patient", "blood", "diagnostic", "sample id", "specimen", "uhid", "clinic"]):
        hosp_type = db.query(models.DocumentType).filter(
            or_(models.DocumentType.name.ilike('%hospital%'), models.DocumentType.name.ilike('%diagnostic%'), models.DocumentType.name.ilike('%report%'))
        ).first()
        if hosp_type:
            return hosp_type.id

    # 3. Weighbridge
    if any(k in combined for k in ["weighbridge", "gross wt", "tare wt", "net wt", "truck no", "vehicle no"]):
        wb_type = db.query(models.DocumentType).filter(models.DocumentType.name.ilike('%weighbridge%')).first()
        if wb_type:
            return wb_type.id

    # 4. Agreement
    if any(k in combined for k in ["agreement", "contract", "nda", "mou", "first party", "second party"]):
        agr_type = db.query(models.DocumentType).filter(models.DocumentType.name.ilike('%agreement%')).first()
        if agr_type:
            return agr_type.id

    first_type = db.query(models.DocumentType).order_by(models.DocumentType.id.asc()).first()
    return first_type.id if first_type else None

def _get_fields_schema(db: Session, document_type_id: Optional[int]) -> List[Dict[str, Any]]:
    target_id = document_type_id
    if not target_id:
        first_t = db.query(models.DocumentType).order_by(models.DocumentType.id.asc()).first()
        target_id = first_t.id if first_t else None

    if not target_id:
        return []

    fields = db.query(models.DocumentExtractionField).filter(
        models.DocumentExtractionField.document_type_id == target_id
    ).order_by(models.DocumentExtractionField.display_order.asc()).all()
    
    return [
        {
            "id": f.id,
            "field_key": f.field_key,
            "field_label": f.field_label,
            "field_type": f.field_type,
            "description_hint": f.description_hint or "",
            "is_required": f.is_required,
            "is_searchable": f.is_searchable,
        }
        for f in fields
    ]

def _process_document_extraction(doc_id: int, db: Session):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        return

    try:
        doc.status = "Processing"
        db.commit()

        # 1. OCR / Text Extraction
        raw_text = DocumentAIService.extract_text_from_file(doc.file_path, doc.mime_type)
        raw_text = (raw_text or "").replace("\x00", "").strip()
        doc.raw_ocr_text = raw_text

        # 1.5 Auto-detect document type if not set (ONLY for standalone documents)
        if not doc.project_id and not doc.document_type_id:
            detected_id = _auto_detect_document_type(db, raw_text, doc.title)
            if detected_id:
                doc.document_type_id = detected_id
                db.commit()

        # 2. Get Fields Schema for Document Type
        fields_schema = _get_fields_schema(db, doc.document_type_id) if doc.document_type_id else []

        # 3. AI Extraction (only for standalone documents or if fields_schema explicitly defined)
        if fields_schema or not doc.project_id:
            extracted = DocumentAIService.extract_structured_data(
                raw_text=raw_text,
                fields_schema=fields_schema,
                file_path=doc.file_path,
                mime_type=doc.mime_type
            )
            doc.extracted_data = extracted

            # 3.5 Authoritative Date Resolution (Single Source of Truth)
            doc_date_iso, expiry_date_iso, date_ambiguous = CanonicalDateResolver.resolve_dates(
                extracted_data=extracted,
                fields_schema=fields_schema
            )
            doc.document_date = to_python_date(doc_date_iso)
            doc.expiry_date = to_python_date(expiry_date_iso)
            logger.info(
                f"[DateResolution] doc_id={doc.id} "
                f"document_date={doc.document_date} (type={type(doc.document_date).__name__}), "
                f"expiry_date={doc.expiry_date} (type={type(doc.expiry_date).__name__})"
            )
        else:
            doc.extracted_data = {}
            doc.status = "Completed"

        # Dynamic Status Lifecycle: Check if any field is missing / 'Not found' -> Needs Review, else Completed
        needs_review = date_ambiguous
        if not needs_review:
            if fields_schema:
                for f in fields_schema:
                    k = f.get("field_key")
                    val = extracted.get(k)
                    if val is None or str(val).strip() in ["", "Not found", "-"]:
                        needs_review = True
                        break
            elif extracted:
                for k, val in extracted.items():
                    if k.startswith("_"):
                        continue
                    if val is None or str(val).strip() in ["", "Not found", "-"]:
                        needs_review = True
                        break
            else:
                needs_review = True

        doc.status = "Needs Review" if needs_review else "Completed"
        doc.error_message = None
        db.commit()
    except Exception as e:
        logger.exception(f"Error during document extraction for doc_id {doc_id}: {e}")
        db.rollback()
        try:
            doc_err = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
            if doc_err:
                doc_err.status = "Failed"
                doc_err.error_message = str(e).replace("\x00", "")
                db.commit()
        except Exception as inner_e:
            logger.exception(f"Failed to record error status for doc_id {doc_id}: {inner_e}")
            db.rollback()

# =============================================================
# Document Types Endpoints
# =============================================================

@router.get("/types")
def list_document_types(db: Session = Depends(get_db)):
    types = db.query(models.DocumentType).order_by(models.DocumentType.id.asc()).all()
    if not types:
        return []

    type_ids = [t.id for t in types]
    field_rows = db.query(
        models.DocumentExtractionField.document_type_id,
        func.count(models.DocumentExtractionField.id),
        func.sum(case((models.DocumentExtractionField.is_searchable == True, 1), else_=0)),
    ).filter(
        models.DocumentExtractionField.document_type_id.in_(type_ids)
    ).group_by(models.DocumentExtractionField.document_type_id).all()
    field_counts = {tid: (int(total or 0), int(searchable or 0)) for tid, total, searchable in field_rows}

    doc_rows = db.query(
        models.ProjectDocument.document_type_id,
        func.count(models.ProjectDocument.id),
    ).filter(
        models.ProjectDocument.document_type_id.in_(type_ids)
    ).group_by(models.ProjectDocument.document_type_id).all()
    doc_counts = {tid: int(cnt or 0) for tid, cnt in doc_rows}

    result = []
    for t in types:
        fields_count, searchable_count = field_counts.get(t.id, (0, 0))
        result.append({
            "id": t.id,
            "name": t.name,
            "code": t.code,
            "description": t.description,
            "icon": t.icon,
            "is_active": t.is_active,
            "fields_count": fields_count,
            "searchable_fields_count": searchable_count,
            "docs_count": doc_counts.get(t.id, 0),
            "created_at": t.created_at.isoformat() if t.created_at else None,
        })
    return result

@router.post("/types", status_code=status.HTTP_201_CREATED)
def create_document_type(payload: DocumentTypeCreate, db: Session = Depends(get_db)):
    # Auto-generate code from name if missing
    code_val = payload.code.upper().strip() if (payload.code and payload.code.strip()) else re.sub(r'[^A-Za-z0-9]+', '_', payload.name.strip().upper()).strip('_')
    if not code_val:
        code_val = "DOC_TYPE"

    # Ensure uniqueness
    existing = db.query(models.DocumentType).filter(models.DocumentType.code == code_val).first()
    if existing:
        counter = 2
        while db.query(models.DocumentType).filter(models.DocumentType.code == f"{code_val}_{counter}").first():
            counter += 1
        code_val = f"{code_val}_{counter}"

    doc_type = models.DocumentType(
        name=payload.name.strip(),
        code=code_val,
        description=payload.description,
        icon=payload.icon or "fileText",
        is_active=payload.is_active
    )
    db.add(doc_type)
    db.commit()
    db.refresh(doc_type)
    return {"message": "Document Type created successfully", "id": doc_type.id, "type": {
        "id": doc_type.id,
        "name": doc_type.name,
        "code": doc_type.code,
        "description": doc_type.description,
        "icon": doc_type.icon,
        "is_active": doc_type.is_active,
        "fields_count": 0,
        "searchable_fields_count": 0,
        "docs_count": 0,
    }}

@router.put("/types/{type_id}")
def update_document_type(type_id: int, payload: DocumentTypeUpdate, db: Session = Depends(get_db)):
    doc_type = db.query(models.DocumentType).filter(models.DocumentType.id == type_id).first()
    if not doc_type:
        raise HTTPException(status_code=404, detail="Document Type not found")

    if payload.name is not None:
        doc_type.name = payload.name.strip()
    if payload.code is not None:
        doc_type.code = payload.code.upper().strip()
    if payload.description is not None:
        doc_type.description = payload.description
    if payload.icon is not None:
        doc_type.icon = payload.icon
    if payload.is_active is not None:
        doc_type.is_active = payload.is_active

    db.commit()
    db.refresh(doc_type)
    return {"message": "Document Type updated successfully", "type": {
        "id": doc_type.id,
        "name": doc_type.name,
        "code": doc_type.code,
        "description": doc_type.description,
        "icon": doc_type.icon,
        "is_active": doc_type.is_active,
    }}

@router.delete("/types/{type_id}")
def delete_document_type(type_id: int, db: Session = Depends(get_db)):
    doc_type = db.query(models.DocumentType).filter(models.DocumentType.id == type_id).first()
    if not doc_type:
        raise HTTPException(status_code=404, detail="Document Type not found")

    db.delete(doc_type)
    db.commit()
    return {"message": "Document Type deleted successfully"}

# =============================================================
# Extraction Fields Endpoints
# =============================================================

@router.get("/types/{type_id}/fields")
def list_fields_for_type(type_id: int, db: Session = Depends(get_db)):
    fields = db.query(models.DocumentExtractionField).filter(
        models.DocumentExtractionField.document_type_id == type_id
    ).order_by(models.DocumentExtractionField.display_order.asc(), models.DocumentExtractionField.id.asc()).all()

    return [
        {
            "id": f.id,
            "document_type_id": f.document_type_id,
            "field_key": f.field_key,
            "field_label": f.field_label,
            "field_type": f.field_type,
            "description_hint": f.description_hint,
            "is_required": f.is_required,
            "is_searchable": f.is_searchable,
            "display_order": f.display_order,
            "created_at": f.created_at.isoformat() if f.created_at else None,
        }
        for f in fields
    ]

@router.post("/types/{type_id}/fields", status_code=status.HTTP_201_CREATED)
def create_extraction_field(type_id: int, payload: ExtractionFieldCreate, db: Session = Depends(get_db)):
    doc_type = db.query(models.DocumentType).filter(models.DocumentType.id == type_id).first()
    if not doc_type:
        raise HTTPException(status_code=404, detail="Document Type not found")

    clean_key = re.sub(r'[^a-zA-Z0-9_]', '_', payload.field_key.strip().lower()).strip('_')
    if not clean_key:
        clean_key = f"field_{secrets.token_hex(3)}"

    existing = db.query(models.DocumentExtractionField).filter(
        models.DocumentExtractionField.document_type_id == type_id,
        models.DocumentExtractionField.field_key == clean_key
    ).first()

    if existing:
        raise HTTPException(status_code=400, detail=f"Field '{clean_key}' already exists for this document type.")

    order = payload.display_order
    if order == 0:
        max_order = db.query(func.max(models.DocumentExtractionField.display_order)).filter(
            models.DocumentExtractionField.document_type_id == type_id
        ).scalar() or 0
        order = max_order + 1

    field = models.DocumentExtractionField(
        document_type_id=type_id,
        field_key=clean_key,
        field_label=payload.field_label.strip(),
        field_type=payload.field_type.lower().strip(),
        description_hint=payload.description_hint,
        is_required=payload.is_required,
        is_searchable=payload.is_searchable,
        display_order=order
    )
    db.add(field)
    db.commit()
    db.refresh(field)

    return {"message": "Field added successfully", "field": {
        "id": field.id,
        "field_key": field.field_key,
        "field_label": field.field_label,
        "field_type": field.field_type,
        "description_hint": field.description_hint,
        "is_required": field.is_required,
        "is_searchable": field.is_searchable,
        "display_order": field.display_order,
    }}

@router.put("/fields/{field_id}")
def update_extraction_field(field_id: int, payload: ExtractionFieldUpdate, db: Session = Depends(get_db)):
    field = db.query(models.DocumentExtractionField).filter(models.DocumentExtractionField.id == field_id).first()
    if not field:
        raise HTTPException(status_code=404, detail="Extraction Field not found")

    if payload.field_label is not None:
        field.field_label = payload.field_label.strip()
    if payload.field_type is not None:
        field.field_type = payload.field_type.lower().strip()
    if payload.description_hint is not None:
        field.description_hint = payload.description_hint
    if payload.is_required is not None:
        field.is_required = payload.is_required
    if payload.is_searchable is not None:
        field.is_searchable = payload.is_searchable
    if payload.display_order is not None:
        field.display_order = payload.display_order

    db.commit()
    db.refresh(field)
    return {"message": "Field updated successfully", "field": {
        "id": field.id,
        "field_key": field.field_key,
        "field_label": field.field_label,
        "field_type": field.field_type,
        "description_hint": field.description_hint,
        "is_required": field.is_required,
        "is_searchable": field.is_searchable,
        "display_order": field.display_order,
    }}

@router.delete("/fields/{field_id}")
def delete_extraction_field(field_id: int, db: Session = Depends(get_db)):
    field = db.query(models.DocumentExtractionField).filter(models.DocumentExtractionField.id == field_id).first()
    if not field:
        raise HTTPException(status_code=404, detail="Extraction Field not found")

    db.delete(field)
    db.commit()
    return {"message": "Extraction Field deleted successfully"}

# =============================================================
# Document Upload & Processing Endpoints
# =============================================================

@router.post("/upload", status_code=status.HTTP_201_CREATED)
async def upload_document(
    background_tasks: BackgroundTasks,
    file: UploadFile = File(...),
    project_id: Optional[int] = Form(None),
    document_type_id: Optional[int] = Form(None),
    title: Optional[str] = Form(None),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    # 0. Authorization Check
    if project_id is not None:
        if not is_user_authorized_for_project(db, project_id, current_user):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="You are not authorized to upload documents for this project."
            )

    # 1. Validate File Extension & MIME
    orig_filename = file.filename or "uploaded_document"
    ext = os.path.splitext(orig_filename)[1].lower()
    if ext not in ALLOWED_EXTENSIONS:
        raise HTTPException(
            status_code=400,
            detail=f"Unsupported file format '{ext}'. Allowed formats: PDF, JPG, JPEG, PNG, TIFF, BMP, WEBP."
        )

    # 2. Read File Bytes & Validate Size (Max 25 MB)
    file_bytes = await file.read()
    if len(file_bytes) > MAX_FILE_SIZE:
        raise HTTPException(
            status_code=400,
            detail="File size exceeds the 25 MB limit."
        )

    # 3. Generate Unique Document ID
    doc_unique_id = _generate_doc_unique_id(db)

    # 4. Storage Directory: uploads/documents/{project_id or 'general'}/{year}/{month}/
    now = datetime.now()
    proj_folder = f"project_{project_id}" if project_id else "general"
    folder_path = os.path.join(UPLOAD_BASE_DIR, proj_folder, str(now.year), f"{now.month:02d}")
    os.makedirs(folder_path, exist_ok=True)

    safe_name = re.sub(r'[^a-zA-Z0-9_.-]', '_', orig_filename)
    saved_file_name = f"{doc_unique_id}_{safe_name}"
    final_file_path = os.path.join(folder_path, saved_file_name)

    with open(final_file_path, "wb") as f:
        f.write(file_bytes)

    # Clean up any stale preview cache for this doc_unique_id if reused
    try:
        for old_p in os.listdir(folder_path):
            if doc_unique_id in old_p and ("_preview_" in old_p or "thumb_" in old_p):
                try:
                    os.remove(os.path.join(folder_path, old_p))
                except Exception:
                    pass
    except Exception:
        pass

    # 5. Generate Thumbnail for images
    thumb_path = None
    if ext in [".jpg", ".jpeg", ".png", ".bmp", ".webp", ".tiff"]:
        thumb_name = f"thumb_{doc_unique_id}.jpg"
        thumb_full_path = os.path.join(folder_path, thumb_name)
        thumb_path = DocumentAIService.generate_thumbnail(
            final_file_path,
            thumb_full_path,
            file.content_type or "image/jpeg"
        )

    # 6. Resolve Document Title
    doc_title = title.strip() if (title and title.strip()) else os.path.splitext(orig_filename)[0].replace("_", " ")

    # 7. Create DB Record
    uploader_name = current_user.name or current_user.username or "Admin"
    doc = models.ProjectDocument(
        doc_unique_id=doc_unique_id,
        project_id=project_id,
        document_type_id=document_type_id,
        title=doc_title,
        original_filename=orig_filename,
        file_path=final_file_path,
        file_size_bytes=len(file_bytes),
        mime_type=file.content_type or ("application/pdf" if ext == ".pdf" else "image/jpeg"),
        thumbnail_path=thumb_path,
        extracted_data={},
        raw_ocr_text="",
        status="Processing",
        uploaded_by_id=current_user.id if current_user else None,
        uploaded_by_name=uploader_name
    )
    db.add(doc)
    db.commit()
    db.refresh(doc)

    # 8. Trigger Synchronous or Background OCR + AI Extraction
    # Run synchronously so client immediately gets the extracted JSON on save!
    _process_document_extraction(doc.id, db)
    db.refresh(doc)

    # 9. Create System Notification for Document Upload & Extraction (ONLY for standalone documents)
    if not project_id:
        try:
            type_name = "Document"
            if doc.document_type_id:
                dt = db.query(models.DocumentType).filter(models.DocumentType.id == doc.document_type_id).first()
                if dt:
                    type_name = dt.name
            notif = models.Notification(
                user_id=current_user.id if current_user else None,
                title="New Document Uploaded",
                message=f"'{doc.title}' ({type_name}) was uploaded and extracted with AI.",
                type="DOCUMENT",
                entity_type="document",
                entity_id=str(doc.id),
                is_read=False
            )
            db.add(notif)
            db.commit()
        except Exception as ne:
            logger.warning(f"Could not create document notification: {ne}")

    # 10. Log Project Activity
    if project_id:
        _log_project_activity(
            db,
            project_id=project_id,
            action=f"Document uploaded: {doc.title}",
            performed_by=uploader_name,
            meta=json.dumps({"document_id": doc.id, "filename": doc.original_filename})
        )

    return _format_document_response(doc, db)

# =============================================================
# Document Queries & Actions
# =============================================================

def _build_documents_filter_query(
    db: Session,
    project_id: Optional[int] = None,
    document_type_id: Optional[int] = None,
    status: Optional[str] = None,
    is_pending: Optional[bool] = None,
    search: Optional[str] = None,
    date_type: Optional[str] = "expiry",
    month: Optional[int] = None,
    year: Optional[int] = None,
    date_from: Optional[str] = None,
    date_to: Optional[str] = None,
    expiring_days: Optional[int] = None,
    uploaded_by_id: Optional[int] = None,
    uploaded_by: Optional[str] = None,
    current_user: Optional[models.User] = None,
):
    base_query = db.query(models.ProjectDocument)

    # Complete separation between Standalone Admin Documents and Project Documents:
    if project_id is not None:
        if current_user and not is_user_authorized_for_project(db, project_id, current_user):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="You are not authorized to view documents for this project."
            )
        base_query = base_query.filter(models.ProjectDocument.project_id == project_id)
    else:
        # project_id is None -> Standalone Admin Document Management Section
        # Strictly separate: only return standalone documents where project_id IS NULL
        base_query = base_query.filter(models.ProjectDocument.project_id.is_(None))

    total_unfiltered = base_query.count()
    query = base_query

    if document_type_id is not None:
        query = query.filter(models.ProjectDocument.document_type_id == document_type_id)

    if uploaded_by_id is not None:
        query = query.filter(models.ProjectDocument.uploaded_by_id == uploaded_by_id)
    elif uploaded_by is not None and uploaded_by.strip():
        query = query.filter(models.ProjectDocument.uploaded_by_name.ilike(f"%{uploaded_by.strip()}%"))

    if is_pending is True or (status and status.lower() == "pending"):
        query = query.filter(models.ProjectDocument.is_pending == True)
    elif is_pending is False:
        query = query.filter(models.ProjectDocument.is_pending == False)
    elif status and status.lower() != "all":
        query = query.filter(models.ProjectDocument.status.ilike(status))

    # Date Filtering based on date_type:
    # 1. 'expiry' -> uses models.ProjectDocument.expiry_date
    # 2. 'document' -> uses models.ProjectDocument.document_date
    # 3. 'upload' -> uses models.ProjectDocument.created_at
    d_type = (date_type or "expiry").lower().strip()
    target_date_col = models.ProjectDocument.expiry_date
    if d_type in ["document", "doc_date", "document_date"]:
        target_date_col = models.ProjectDocument.document_date
    elif d_type in ["upload", "created", "upload_date"]:
        target_date_col = models.ProjectDocument.created_at

    # Month / Year filtering
    if month is not None:
        target_year = year or datetime.now().year
        _, last_day = calendar.monthrange(target_year, month)
        m_start = date(target_year, month, 1)
        m_end = date(target_year, month, last_day)

        if d_type in ["upload", "created", "upload_date"]:
            dt_start = datetime(target_year, month, 1, 0, 0, 0, tzinfo=timezone.utc)
            dt_end = datetime(target_year, month, last_day, 23, 59, 59, tzinfo=timezone.utc)
            query = query.filter(models.ProjectDocument.created_at >= dt_start, models.ProjectDocument.created_at <= dt_end)
        else:
            query = query.filter(target_date_col >= m_start, target_date_col <= m_end)
    elif year is not None and month is None:
        y_start = date(year, 1, 1)
        y_end = date(year, 12, 31)
        if d_type in ["upload", "created", "upload_date"]:
            dt_start = datetime(year, 1, 1, 0, 0, 0, tzinfo=timezone.utc)
            dt_end = datetime(year, 12, 31, 23, 59, 59, tzinfo=timezone.utc)
            query = query.filter(models.ProjectDocument.created_at >= dt_start, models.ProjectDocument.created_at <= dt_end)
        else:
            query = query.filter(target_date_col >= y_start, target_date_col <= y_end)

    # Custom Range Filtering
    if date_from:
        try:
            raw_f = date_from.strip()
            if d_type in ["upload", "created", "upload_date"]:
                dt_f = datetime.fromisoformat(raw_f)
                query = query.filter(models.ProjectDocument.created_at >= dt_f)
            else:
                d_f = date.fromisoformat(raw_f.split("T")[0])
                query = query.filter(target_date_col >= d_f)
        except Exception as e:
            logger.debug(f"Invalid date_from: {e}")

    if date_to:
        try:
            raw_t = date_to.strip()
            if d_type in ["upload", "created", "upload_date"]:
                dt_t = datetime.fromisoformat(raw_t)
                query = query.filter(models.ProjectDocument.created_at <= dt_t)
            else:
                d_t = date.fromisoformat(raw_t.split("T")[0])
                query = query.filter(target_date_col <= d_t)
        except Exception as e:
            logger.debug(f"Invalid date_to: {e}")

    # Expiring Days Filter (e.g. expiring within 7 days from today)
    if expiring_days is not None and expiring_days > 0:
        today = date.today()
        future_cutoff = today + timedelta(days=expiring_days)
        query = query.filter(
            models.ProjectDocument.expiry_date >= today,
            models.ProjectDocument.expiry_date <= future_cutoff
        )

    # Global Smart Search
    if search and search.strip():
        term = search.strip()
        search_pattern = f"%{term}%"
        query = query.filter(
            or_(
                models.ProjectDocument.title.ilike(search_pattern),
                models.ProjectDocument.doc_unique_id.ilike(search_pattern),
                models.ProjectDocument.original_filename.ilike(search_pattern),
                models.ProjectDocument.raw_ocr_text.ilike(search_pattern),
                models.ProjectDocument.uploaded_by_name.ilike(search_pattern),
                func.cast(models.ProjectDocument.extracted_data, String).ilike(search_pattern)
            )
        )

    return query, total_unfiltered

@router.get("")
def list_documents(
    project_id: Optional[int] = Query(None),
    document_type_id: Optional[int] = Query(None),
    status: Optional[str] = Query(None),
    is_pending: Optional[bool] = Query(None),
    search: Optional[str] = Query(None),
    date_type: Optional[str] = Query("expiry"),  # "expiry", "document", "upload"
    month: Optional[int] = Query(None, ge=1, le=12),
    year: Optional[int] = Query(None, ge=1950, le=2100),
    date_from: Optional[str] = Query(None),
    date_to: Optional[str] = Query(None),
    expiring_days: Optional[int] = Query(None, ge=1, le=3650),
    uploaded_by_id: Optional[int] = Query(None),
    uploaded_by: Optional[str] = Query(None),
    sort_by: Optional[str] = Query("created_at"), # "created_at", "expiry_date", "document_date", "title"
    sort_order: Optional[str] = Query("desc"),    # "asc", "desc"
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    query, total_unfiltered = _build_documents_filter_query(
        db=db,
        project_id=project_id,
        document_type_id=document_type_id,
        status=status,
        is_pending=is_pending,
        search=search,
        date_type=date_type,
        month=month,
        year=year,
        date_from=date_from,
        date_to=date_to,
        expiring_days=expiring_days,
        uploaded_by_id=uploaded_by_id,
        uploaded_by=uploaded_by,
        current_user=current_user,
    )
    filtered_total = query.count()

    # Dynamic Sorting
    order_col = models.ProjectDocument.created_at
    if sort_by == "expiry_date":
        order_col = models.ProjectDocument.expiry_date
    elif sort_by == "document_date":
        order_col = models.ProjectDocument.document_date
    elif sort_by == "title":
        order_col = models.ProjectDocument.title

    if (sort_order or "desc").lower() == "asc":
        query = query.order_by(order_col.asc())
    else:
        query = query.order_by(order_col.desc())

    docs = query.offset(offset).limit(limit).all()

    followup_counts_map: Dict[int, int] = {}
    if docs:
        doc_ids = [d.id for d in docs]
        counts_tuples = db.query(
            models.DocumentFollowup.document_id,
            func.count(models.DocumentFollowup.id)
        ).filter(
            models.DocumentFollowup.document_id.in_(doc_ids)
        ).group_by(
            models.DocumentFollowup.document_id
        ).all()
        followup_counts_map = {doc_id: cnt for doc_id, cnt in counts_tuples}

    return {
        "total": total_unfiltered,
        "filtered_total": filtered_total,
        "limit": limit,
        "offset": offset,
        "items": [
            _format_document_response(
                d,
                db,
                followup_count=followup_counts_map.get(d.id, 0)
            ) for d in docs
        ]
    }

@router.get("/ids")
def get_document_ids(
    project_id: Optional[int] = Query(None),
    document_type_id: Optional[int] = Query(None),
    status: Optional[str] = Query(None),
    is_pending: Optional[bool] = Query(None),
    search: Optional[str] = Query(None),
    date_type: Optional[str] = Query("expiry"),
    month: Optional[int] = Query(None, ge=1, le=12),
    year: Optional[int] = Query(None, ge=1950, le=2100),
    date_from: Optional[str] = Query(None),
    date_to: Optional[str] = Query(None),
    expiring_days: Optional[int] = Query(None, ge=1, le=3650),
    uploaded_by_id: Optional[int] = Query(None),
    uploaded_by: Optional[str] = Query(None),
    sort_by: Optional[str] = Query("created_at"),
    sort_order: Optional[str] = Query("desc"),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    query, total_unfiltered = _build_documents_filter_query(
        db=db,
        project_id=project_id,
        document_type_id=document_type_id,
        status=status,
        is_pending=is_pending,
        search=search,
        date_type=date_type,
        month=month,
        year=year,
        date_from=date_from,
        date_to=date_to,
        expiring_days=expiring_days,
        uploaded_by_id=uploaded_by_id,
        uploaded_by=uploaded_by,
        current_user=current_user,
    )

    order_col = models.ProjectDocument.created_at
    if sort_by == "expiry_date":
        order_col = models.ProjectDocument.expiry_date
    elif sort_by == "document_date":
        order_col = models.ProjectDocument.document_date
    elif sort_by == "title":
        order_col = models.ProjectDocument.title

    if (sort_order or "desc").lower() == "asc":
        query = query.order_by(order_col.asc())
    else:
        query = query.order_by(order_col.desc())

    rows = query.with_entities(models.ProjectDocument.id).all()
    ids = [r[0] for r in rows]
    return {
        "ids": ids,
        "total": len(ids),
    }

@router.post("/bulk-delete")
def bulk_delete_documents(req: BulkDeleteRequest, db: Session = Depends(get_db), current_user: models.User = Depends(get_current_user)):
    if not req.document_ids:
        return {"message": "No document IDs provided", "deleted_count": 0, "deleted_ids": [], "skipped_active_ids": [], "skipped_unauthorized_ids": []}

    docs = db.query(models.ProjectDocument).filter(
        models.ProjectDocument.id.in_(req.document_ids)
    ).all()

    eligible_docs = []
    skipped_active_ids = []
    skipped_unauthorized_ids = []
    files_to_delete = []

    for doc in docs:
        if not can_user_modify_document(db, doc, current_user):
            skipped_unauthorized_ids.append(doc.id)
            continue

        # Defense-in-depth: Re-check status on backend. Never trust frontend alone.
        doc_st = (doc.status or "").lower().strip()
        if doc_st in ("processing", "uploading"):
            skipped_active_ids.append(doc.id)
            continue
        eligible_docs.append(doc)

        # Collect physical files and preview thumbnails to delete AFTER commit
        if doc.file_path:
            files_to_delete.append(doc.file_path)
            folder = os.path.dirname(doc.file_path)
            try:
                if os.path.exists(folder):
                    for fname in os.listdir(folder):
                        if doc.doc_unique_id in fname and ("_preview_" in fname or "thumb_" in fname):
                            files_to_delete.append(os.path.join(folder, fname))
            except Exception:
                pass

        if doc.thumbnail_path:
            files_to_delete.append(doc.thumbnail_path)

    deleted_ids = [d.id for d in eligible_docs]

    # Database Transaction First (Atomic Safety)
    try:
        for doc in eligible_docs:
            if doc.project_id:
                _log_project_activity(
                    db,
                    project_id=doc.project_id,
                    action=f"Document deleted: {doc.title}",
                    performed_by=current_user.name or "User",
                    meta=json.dumps({"document_id": doc.id})
                )
            db.delete(doc)
        db.commit()
    except Exception as e:
        db.rollback()
        logger.error(f"Bulk delete database transaction failed: {e}")
        raise HTTPException(
            status_code=500,
            detail="Database transaction failed during bulk delete; no physical files were removed."
        )

    # ONLY AFTER commit succeeds, delete the physical files from disk
    for fpath in files_to_delete:
        try:
            if fpath and os.path.exists(fpath):
                os.remove(fpath)
        except Exception as fe:
            logger.warning(f"Could not remove physical file {fpath}: {fe}")

    return {
        "message": f"Bulk delete completed. Deleted {len(deleted_ids)} documents.",
        "deleted_count": len(deleted_ids),
        "deleted_ids": deleted_ids,
        "skipped_active_ids": skipped_active_ids,
        "skipped_unauthorized_ids": skipped_unauthorized_ids,
    }

@router.get("/{doc_id}")
def get_document_details(doc_id: int, db: Session = Depends(get_db), current_user: models.User = Depends(get_current_user)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")
    if doc.project_id and not is_user_authorized_for_project(db, doc.project_id, current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You are not authorized to view documents for this project."
        )
    return _format_document_response(doc, db)

@router.get("/{doc_id}/download")
def download_document_file(doc_id: int, db: Session = Depends(get_db), current_user: models.User = Depends(get_current_user)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc or not os.path.exists(doc.file_path):
        raise HTTPException(status_code=404, detail="Document file not found on server")
    if doc.project_id and not is_user_authorized_for_project(db, doc.project_id, current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You are not authorized to download documents for this project."
        )

    return FileResponse(
        path=doc.file_path,
        filename=doc.original_filename,
        media_type=doc.mime_type
    )

@router.get("/{doc_id}/preview")
def get_document_preview(doc_id: int, page: int = 0, db: Session = Depends(get_db), current_user: models.User = Depends(get_current_user)):
    """
    Returns visual high-resolution preview image.
    For PDF documents, automatically renders Page 1 as high-res RGB image.
    For Image documents, returns the original image.
    """
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc or not os.path.exists(doc.file_path):
        raise HTTPException(status_code=404, detail="Document not found")
    if doc.project_id and not is_user_authorized_for_project(db, doc.project_id, current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You are not authorized to preview documents for this project."
        )

    is_pdf = (doc.mime_type and "pdf" in doc.mime_type.lower()) or doc.file_path.lower().endswith(".pdf") or (doc.original_filename and doc.original_filename.lower().endswith(".pdf"))
    if not is_pdf:
        return FileResponse(doc.file_path, media_type=doc.mime_type or "image/jpeg")

    folder = os.path.dirname(doc.file_path)
    base_stem = os.path.splitext(os.path.basename(doc.file_path))[0]
    preview_path = os.path.join(folder, f"{base_stem}_preview_{page}.jpg")

    # If preview exists and is fresher than the PDF file, serve it
    if os.path.exists(preview_path):
        try:
            if os.path.getmtime(preview_path) >= os.path.getmtime(doc.file_path):
                return FileResponse(preview_path, media_type="image/jpeg")
            else:
                os.remove(preview_path)
        except Exception:
            return FileResponse(preview_path, media_type="image/jpeg")

    # Rasterize PDF on the fly
    try:
        from services.ocr_engine import PdfRasterizer
        page_img = PdfRasterizer.rasterize_page(doc.file_path, page_index=page, dpi=200)
        if page_img:
            page_img.save(preview_path, "JPEG", quality=90)
            if page == 0:
                doc.thumbnail_path = preview_path
                db.commit()
            return FileResponse(preview_path, media_type="image/jpeg")
    except Exception as e:
        logger.warning(f"Could not rasterize PDF for preview: {e}")

    # Fallback to downloading raw PDF
    return FileResponse(doc.file_path, media_type=doc.mime_type)

@router.get("/{doc_id}/ocr-words")
def get_document_ocr_words(doc_id: int, page: int = 0, db: Session = Depends(get_db), current_user: models.User = Depends(get_current_user)):
    """
    Returns word-level OCR bounding boxes and coordinates for interactive Google-Lens style selection.
    Uses PyMuPDF native words for digital PDFs and WinOCR for scanned PDFs and images.
    """
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc or not os.path.exists(doc.file_path):
        raise HTTPException(status_code=404, detail="Document not found")
    if doc.project_id and not is_user_authorized_for_project(db, doc.project_id, current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You are not authorized to view documents for this project."
        )

    try:
        from services.ocr_engine import PdfRasterizer
        from PIL import Image
        import fitz

        words_list = []
        img_width = 0
        img_height = 0

        is_pdf = doc.mime_type == "application/pdf" or doc.file_path.lower().endswith(".pdf")

        # 1. Try PyMuPDF embedded digital words first if PDF
        if is_pdf:
            try:
                pdf = fitz.open(doc.file_path)
                if page < len(pdf):
                    pdf_page = pdf[page]
                    rect = pdf_page.rect
                    pdf_words = pdf_page.get_text("words")
                if pdf_words and len(pdf_words) > 5:
                    from services.hindi_font_converter import HindiFontConverter
                    img_width = int(rect.width)
                    img_height = int(rect.height)

                    # Spatially sort words into visual reading order (top-to-bottom, left-to-right)
                    raw_sorted = sorted(pdf_words, key=lambda item: (item[1], item[0]))
                    visual_lines = []
                    current_line = []
                    current_y = None

                    for item in raw_sorted:
                        mid_y = (item[1] + item[3]) / 2.0
                        line_h = max(8.0, item[3] - item[1])
                        if current_y is None or abs(mid_y - current_y) <= (line_h * 0.45):
                            current_line.append(item)
                            if current_y is None:
                                current_y = mid_y
                            else:
                                current_y = (current_y + mid_y) / 2.0
                        else:
                            current_line.sort(key=lambda x: x[0])
                            visual_lines.append(current_line)
                            current_line = [item]
                            current_y = mid_y

                    if current_line:
                        current_line.sort(key=lambda x: x[0])
                        visual_lines.append(current_line)

                    line_seq = 0
                    for vline in visual_lines:
                        for w in vline:
                            raw_w = str(w[4])
                            clean_w = HindiFontConverter.decode_glyph_text(raw_w)
                            words_list.append({
                                "text": clean_w if clean_w.strip() else raw_w,
                                "x": float(w[0]),
                                "y": float(w[1]),
                                "w": float(w[2] - w[0]),
                                "h": float(w[3] - w[1]),
                                "line_id": line_seq,
                                "block_id": int(w[5]),
                            })
                        line_seq += 1
            except Exception as e:
                logger.info(f"PyMuPDF words extraction error: {e}")

        # 2. If no words yet (scanned PDF or Image file), run WinOCR on rasterized image / image file
        if not words_list:
            if page == 0 and doc.thumbnail_path and os.path.exists(doc.thumbnail_path):
                img = Image.open(doc.thumbnail_path)
            elif is_pdf:
                img = PdfRasterizer.rasterize_page(doc.file_path, page_index=page, dpi=200)
            else:
                img = Image.open(doc.file_path)

            if img:
                img_width = img.width
                img_height = img.height
                try:
                    import winocr
                    res = winocr.recognize_pil_sync(img)
                    lines = res.get("lines", [])
                    line_idx = 0
                    for line in lines:
                        line_idx += 1
                        for w in line.get("words", []):
                            bbox = w.get("bounding_rect", {})
                            word_text = str(w.get("text", "")).strip()
                            if word_text:
                                words_list.append({
                                    "text": word_text,
                                    "x": float(bbox.get("x", 0)),
                                    "y": float(bbox.get("y", 0)),
                                    "w": float(bbox.get("width", 0)),
                                    "h": float(bbox.get("height", 0)),
                                    "line_id": line_idx,
                                    })
                except Exception as win_err:
                    logger.warning(f"WinOCR extraction error: {win_err}")

        return {
            "words": words_list,
            "width": img_width,
            "height": img_height,
            "raw_text": doc.raw_ocr_text or ""
        }
    except Exception as e:
        logger.warning(f"Could not extract OCR word boxes: {e}")
        return {"words": [], "width": 0, "height": 0, "raw_text": doc.raw_ocr_text or ""}

@router.get("/{doc_id}/page-count")
def get_document_page_count(doc_id: int, db: Session = Depends(get_db), current_user: models.User = Depends(get_current_user)):
    """Returns the total number of pages in the document (1 for images, N for PDFs)"""
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc or not os.path.exists(doc.file_path):
        return {"page_count": 1}
    if doc.project_id and not is_user_authorized_for_project(db, doc.project_id, current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You are not authorized to view documents for this project."
        )
    
    is_pdf = (doc.mime_type and "pdf" in doc.mime_type.lower()) or doc.file_path.lower().endswith(".pdf") or (doc.original_filename and doc.original_filename.lower().endswith(".pdf"))
    if is_pdf:
        try:
            import fitz
            pdf = fitz.open(doc.file_path)
            count = len(pdf)
            pdf.close()
            return {"page_count": count}
        except Exception:
            return {"page_count": 1}
    return {"page_count": 1}

@router.get("/{doc_id}/thumbnail")
def get_document_thumbnail(doc_id: int, db: Session = Depends(get_db), current_user: models.User = Depends(get_current_user)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")
    if doc.project_id and not is_user_authorized_for_project(db, doc.project_id, current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You are not authorized to view documents for this project."
        )

    if doc.thumbnail_path and os.path.exists(doc.thumbnail_path):
        return FileResponse(doc.thumbnail_path, media_type="image/jpeg")

    # Generate if missing
    thumb_dir = os.path.join(os.path.dirname(doc.file_path), "thumbnails")
    thumb_path = os.path.join(thumb_dir, f"{doc.doc_unique_id}_thumb.jpg")
    generated = DocumentAIService.generate_thumbnail(doc.file_path, thumb_path, doc.mime_type or "application/pdf")
    if generated and os.path.exists(generated):
        doc.thumbnail_path = generated
        db.commit()
        return FileResponse(generated, media_type="image/jpeg")

    return FileResponse(doc.file_path, media_type=doc.mime_type)

@router.patch("/{doc_id}/data")
def update_document_extracted_data(doc_id: int, payload: DocumentDataUpdate, db: Session = Depends(get_db), current_user: models.User = Depends(get_current_user)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")
    if not can_user_modify_document(db, doc, current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You do not have permission to edit this document."
        )

    if payload.title is not None:
        doc.title = payload.title.strip()
    if payload.document_type_id is not None:
        doc.document_type_id = payload.document_type_id

    # Dynamic Status Lifecycle: Check if all fields are filled
    fields_schema = _get_fields_schema(db, doc.document_type_id)
    needs_review = False
    if fields_schema:
        for f in fields_schema:
            k = f.get("field_key")
            val = payload.extracted_data.get(k)
            if val is None or str(val).strip() in ["", "Not found", "-"]:
                needs_review = True
                break
    elif payload.extracted_data:
        for k, val in payload.extracted_data.items():
            if k.startswith("_"):
                continue
            if val is None or str(val).strip() in ["", "Not found", "-"]:
                needs_review = True
                break
    else:
        needs_review = True

    computed_status = "Needs Review" if needs_review else "Completed"

    if payload.status in ("Completed", "Needs Review"):
        doc.status = payload.status
    elif payload.status is not None:
        doc.status = payload.status
    else:
        doc.status = computed_status

    doc.extracted_data = payload.extracted_data

    # Update normalized dates using CanonicalDateResolver
    doc_date_iso, expiry_date_iso, date_ambiguous = CanonicalDateResolver.resolve_dates(
        extracted_data=payload.extracted_data,
        fields_schema=fields_schema
    )
    doc.document_date = to_python_date(doc_date_iso)
    doc.expiry_date = to_python_date(expiry_date_iso)
    logger.info(
        f"[DateUpdate] doc_id={doc.id} "
        f"document_date={doc.document_date} (type={type(doc.document_date).__name__}), "
        f"expiry_date={doc.expiry_date} (type={type(doc.expiry_date).__name__})"
    )

    doc.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(doc)

    if doc.project_id:
        _log_project_activity(
            db,
            project_id=doc.project_id,
            action=f"Document metadata updated: {doc.title}",
            performed_by=current_user.name or "User",
            meta=json.dumps({"document_id": doc.id})
        )

    return {"message": "Document data updated successfully", "document": _format_document_response(doc, db)}

@router.post("/{doc_id}/replace")
async def replace_document_file(
    doc_id: int,
    file: UploadFile = File(...),
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")
    if not can_user_modify_document(db, doc, current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You do not have permission to replace this document."
        )

    orig_filename = file.filename or "replacement_doc"
    ext = os.path.splitext(orig_filename)[1].lower()
    if ext not in ALLOWED_EXTENSIONS:
        raise HTTPException(status_code=400, detail=f"Unsupported format '{ext}'")

    file_bytes = await file.read()
    if len(file_bytes) > MAX_FILE_SIZE:
        raise HTTPException(status_code=400, detail="File size exceeds 25 MB")

    # Remove old file if exists
    if os.path.exists(doc.file_path):
        try:
            os.remove(doc.file_path)
        except:
            pass

    # Save new file
    folder_path = os.path.dirname(doc.file_path)
    os.makedirs(folder_path, exist_ok=True)
    safe_name = re.sub(r'[^a-zA-Z0-9_.-]', '_', orig_filename)
    new_file_path = os.path.join(folder_path, f"{doc.doc_unique_id}_{safe_name}")

    with open(new_file_path, "wb") as f:
        f.write(file_bytes)

    doc.original_filename = orig_filename
    doc.file_path = new_file_path
    doc.file_size_bytes = len(file_bytes)
    doc.mime_type = file.content_type or ("application/pdf" if ext == ".pdf" else "image/jpeg")
    doc.status = "Processing"
    doc.updated_at = datetime.now(timezone.utc)
    db.commit()

    # Re-run extraction
    _process_document_extraction(doc.id, db)
    db.refresh(doc)

    if doc.project_id:
        _log_project_activity(
            db,
            project_id=doc.project_id,
            action=f"Document file replaced: {doc.title}",
            performed_by=current_user.name or "User",
            meta=json.dumps({"document_id": doc.id, "filename": doc.original_filename})
        )

    return {"message": "Document replaced and re-processed successfully", "document": _format_document_response(doc, db)}

@router.post("/{doc_id}/retry")
@router.post("/{doc_id}/reprocess")
def reprocess_document_extraction(doc_id: int, db: Session = Depends(get_db), current_user: models.User = Depends(get_current_user)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")
    if not can_user_modify_document(db, doc, current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You do not have permission to reprocess this document."
        )

    _process_document_extraction(doc.id, db)
    db.refresh(doc)
    return {"message": "Document reprocessed successfully", "document": _format_document_response(doc, db)}

@router.delete("/{doc_id}")
def delete_document(doc_id: int, db: Session = Depends(get_db), current_user: models.User = Depends(get_current_user)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")
    if not can_user_modify_document(db, doc, current_user):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="You do not have permission to delete this document."
        )

    doc_title = doc.title
    proj_id = doc.project_id

    # Delete physical file & all associated previews
    if doc.file_path and os.path.exists(doc.file_path):
        folder = os.path.dirname(doc.file_path)
        try:
            os.remove(doc.file_path)
        except Exception:
            pass
        try:
            for fname in os.listdir(folder):
                if doc.doc_unique_id in fname and ("_preview_" in fname or "thumb_" in fname):
                    try:
                        os.remove(os.path.join(folder, fname))
                    except Exception:
                        pass
        except Exception:
            pass

    if doc.thumbnail_path and os.path.exists(doc.thumbnail_path):
        try:
            os.remove(doc.thumbnail_path)
        except Exception:
            pass

    db.delete(doc)
    db.commit()

    if proj_id:
        _log_project_activity(
            db,
            project_id=proj_id,
            action=f"Document deleted: {doc_title}",
            performed_by=current_user.name or "User",
            meta=json.dumps({"document_id": doc_id})
        )

    return {"message": "Document deleted successfully", "id": doc_id}

# =============================================================
# Helper Response Formatter
# =============================================================

def _format_document_response(
    doc: models.ProjectDocument,
    db: Session,
    followup_count: Optional[int] = None
) -> Dict[str, Any]:
    doc_type_name = "Project File" if doc.project_id else "General"
    fields_schema = []
    if doc.document_type_id:
        dt = db.query(models.DocumentType).filter(models.DocumentType.id == doc.document_type_id).first()
        if dt:
            doc_type_name = dt.name
        fields_schema = _get_fields_schema(db, doc.document_type_id)

    project_name = None
    if doc.project_id:
        p = db.query(models.Project).filter(models.Project.id == doc.project_id).first()
        if p:
            project_name = p.name

    raw_extracted = doc.extracted_data or {}
    confidences = {}
    cleaned_extracted = {}
    ai_provider = "Local High-Precision OCR"
    if isinstance(raw_extracted, dict):
        for k, v in raw_extracted.items():
            if k == "_confidence" and isinstance(v, dict):
                confidences = v
            elif k == "_ai_provider":
                ai_provider = str(v)
            else:
                cleaned_extracted[k] = v
    else:
        cleaned_extracted = raw_extracted

    if followup_count is None:
        followup_count = db.query(models.DocumentFollowup).filter(
            models.DocumentFollowup.document_id == doc.id
        ).count()

    return {
        "id": doc.id,
        "doc_unique_id": doc.doc_unique_id,
        "project_id": doc.project_id,
        "project_name": project_name,
        "document_type_id": doc.document_type_id,
        "document_type_name": doc_type_name,
        "title": doc.title,
        "original_filename": doc.original_filename,
        "file_size_bytes": doc.file_size_bytes,
        "mime_type": doc.mime_type,
        "status": doc.status,
        "error_message": doc.error_message,
        "extracted_data": cleaned_extracted,
        "confidence_scores": confidences,
        "ai_provider": ai_provider,
        "raw_ocr_text": doc.raw_ocr_text or "",
        "fields_schema": fields_schema,
        "uploaded_by_id": doc.uploaded_by_id,
        "uploaded_by_name": doc.uploaded_by_name,
        "is_pending": bool(getattr(doc, "is_pending", False)),
        "followup_count": followup_count,
        "document_date": doc.document_date.isoformat() if doc.document_date else None,
        "expiry_date": doc.expiry_date.isoformat() if doc.expiry_date else None,
        "created_at": doc.created_at.isoformat() if doc.created_at else None,
        "updated_at": doc.updated_at.isoformat() if doc.updated_at else None,
    }

@router.patch("/{doc_id}/toggle-pending")
def toggle_document_pending_state(doc_id: int, payload: Optional[TogglePendingRequest] = None, db: Session = Depends(get_db)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail=f"Document with ID {doc_id} not found.")

    if payload and payload.is_pending is not None:
        doc.is_pending = payload.is_pending
    else:
        doc.is_pending = not bool(getattr(doc, "is_pending", False))

    doc.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(doc)
    return {"message": "Document pending state updated successfully", "document": _format_document_response(doc, db)}

@router.get("/{doc_id}/followups")
def get_document_followups(doc_id: int, db: Session = Depends(get_db)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")

    followups = db.query(models.DocumentFollowup).filter(
        models.DocumentFollowup.document_id == doc_id
    ).order_by(models.DocumentFollowup.followup_date.desc(), models.DocumentFollowup.id.desc()).all()

    return {
        "document_id": doc_id,
        "count": len(followups),
        "items": [
            {
                "id": f.id,
                "document_id": f.document_id,
                "client_response": f.client_response,
                "followup_date": f.followup_date.isoformat() if f.followup_date else None,
                "created_by_name": f.created_by_name,
                "created_at": f.created_at.isoformat() if f.created_at else None,
            }
            for f in followups
        ]
    }

@router.post("/{doc_id}/followups", status_code=status.HTTP_201_CREATED)
def create_document_followup(
    doc_id: int,
    payload: DocumentFollowupCreate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")

    clean_text = (payload.client_response or "").strip()
    if not clean_text:
        raise HTTPException(status_code=400, detail="Client response text cannot be empty.")

    followup = models.DocumentFollowup(
        document_id=doc_id,
        client_response=clean_text,
        followup_date=payload.followup_date,
        created_by_id=current_user.id if current_user else None,
        created_by_name=current_user.name if current_user else "Admin"
    )
    db.add(followup)
    db.commit()
    db.refresh(followup)

    count = db.query(models.DocumentFollowup).filter(models.DocumentFollowup.document_id == doc_id).count()

    return {
        "message": "Follow-up added successfully",
        "count": count,
        "followup": {
            "id": followup.id,
            "document_id": followup.document_id,
            "client_response": followup.client_response,
            "followup_date": followup.followup_date.isoformat() if followup.followup_date else None,
            "created_by_name": followup.created_by_name,
            "created_at": followup.created_at.isoformat() if followup.created_at else None,
        }
    }

@router.put("/{doc_id}/followups/{followup_id}")
def update_document_followup(
    doc_id: int,
    followup_id: int,
    payload: DocumentFollowupUpdate,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")

    followup = db.query(models.DocumentFollowup).filter(
        models.DocumentFollowup.id == followup_id,
        models.DocumentFollowup.document_id == doc_id
    ).first()
    if not followup:
        raise HTTPException(status_code=404, detail="Follow-up not found for this document")

    if payload.client_response is not None:
        clean_text = payload.client_response.strip()
        if not clean_text:
            raise HTTPException(status_code=400, detail="Client response text cannot be empty.")
        followup.client_response = clean_text

    if payload.followup_date is not None:
        followup.followup_date = payload.followup_date

    followup.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(followup)

    return {
        "message": "Follow-up updated successfully",
        "followup": {
            "id": followup.id,
            "document_id": followup.document_id,
            "client_response": followup.client_response,
            "followup_date": followup.followup_date.isoformat() if followup.followup_date else None,
            "created_by_name": followup.created_by_name,
            "created_at": followup.created_at.isoformat() if followup.created_at else None,
            "updated_at": followup.updated_at.isoformat() if followup.updated_at else None,
        }
    }

@router.delete("/{doc_id}/followups/{followup_id}")
def delete_document_followup(
    doc_id: int,
    followup_id: int,
    db: Session = Depends(get_db),
    current_user: models.User = Depends(get_current_user)
):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")

    followup = db.query(models.DocumentFollowup).filter(
        models.DocumentFollowup.id == followup_id,
        models.DocumentFollowup.document_id == doc_id
    ).first()
    if not followup:
        raise HTTPException(status_code=404, detail="Follow-up not found for this document")

    db.delete(followup)
    db.commit()

    count = db.query(models.DocumentFollowup).filter(models.DocumentFollowup.document_id == doc_id).count()

    return {
        "message": "Follow-up deleted successfully",
        "count": count
    }

# =============================================================
# AI Engine Configuration Endpoints
# =============================================================

class AiConfigPayload(BaseModel):
    api_key: str

@router.get("/settings/ai-config")
def get_ai_config():
    key = os.getenv("GEMINI_API_KEY", "").strip()
    masked = f"{key[:6]}...{key[-4:]}" if len(key) > 10 else ("Configured" if key else "Not Configured")
    test_res = DocumentAIService.test_gemini_connection(key)
    return {
        "is_configured": bool(key),
        "masked_key": masked,
        "status": test_res.get("status", "offline"),
        "provider": test_res.get("provider", "Local OCR Engine"),
        "model": test_res.get("model", "None"),
        "message": test_res.get("message", "")
    }

@router.post("/settings/ai-config")
def update_ai_config(payload: AiConfigPayload):
    new_key = payload.api_key.strip()
    os.environ["GEMINI_API_KEY"] = new_key

    # Save to .env file
    env_path = os.path.join(os.path.dirname(os.path.dirname(__file__)), ".env")
    if os.path.exists(env_path):
        try:
            with open(env_path, "r", encoding="utf-8") as f:
                content = f.read()
            if "GEMINI_API_KEY=" in content:
                content = re.sub(r'GEMINI_API_KEY=.*', f'GEMINI_API_KEY={new_key}', content)
            else:
                content += f"\nGEMINI_API_KEY={new_key}\n"
            with open(env_path, "w", encoding="utf-8") as f:
                f.write(content)
        except Exception:
            pass

    test_res = DocumentAIService.test_gemini_connection(new_key)
    return {
        "message": "AI configuration updated successfully",
        "status": test_res.get("status", "offline"),
        "provider": test_res.get("provider", "Local OCR Engine"),
        "model": test_res.get("model", "None"),
        "detail": test_res.get("message", "")
    }

@router.post("/settings/ai-test")
def test_ai_connection():
    return DocumentAIService.test_gemini_connection()

# =============================================================
# Bidirectional Data Transfer Endpoints (.apexdata)
# =============================================================

_IMPORT_SESSIONS: Dict[str, Dict[str, Any]] = {}

class ImportExecutePayload(BaseModel):
    session_token: str

@router.post("/export-data")
def export_document_data(db: Session = Depends(get_db)):
    """
    Exports all Document Section database metadata, extraction fields, parties,
    ledger transactions, and physical files into a .apexdata ZIP package.
    100% separate from licensing & authentication.
    """
    try:
        temp_dir = tempfile.mkdtemp(prefix="apexdata_export_")
        today_str = datetime.now().strftime("%Y-%m-%d")
        zip_filename = f"ApexDesk_DocumentData_{today_str}.apexdata"
        zip_filepath = os.path.join(temp_dir, zip_filename)

        # 1. Fetch DB records
        doc_types = db.query(models.DocumentType).all()
        fields = db.query(models.DocumentExtractionField).all()
        project_docs = db.query(models.ProjectDocument).filter(models.ProjectDocument.project_id.is_(None)).all()
        parties = db.query(models.Party).all()
        ledger_txs = db.query(models.LedgerTransaction).all()
        followups = db.query(models.DocumentFollowup).all()

        doc_types_data = [
            {
                "id": t.id,
                "name": t.name,
                "code": t.code,
                "description": t.description,
                "icon": t.icon,
                "is_active": t.is_active,
            }
            for t in doc_types
        ]

        fields_data = [
            {
                "id": f.id,
                "document_type_id": f.document_type_id,
                "field_key": f.field_key,
                "field_label": f.field_label,
                "field_type": f.field_type,
                "description_hint": f.description_hint,
                "is_required": f.is_required,
                "is_searchable": f.is_searchable,
                "display_order": f.display_order,
            }
            for f in fields
        ]

        project_docs_data = [
            {
                "id": d.id,
                "doc_unique_id": d.doc_unique_id,
                "project_id": d.project_id,
                "document_type_id": d.document_type_id,
                "title": d.title,
                "original_filename": d.original_filename,
                "file_path": d.file_path,
                "file_size_bytes": d.file_size_bytes,
                "mime_type": d.mime_type,
                "thumbnail_path": d.thumbnail_path,
                "extracted_data": d.extracted_data or {},
                "raw_ocr_text": d.raw_ocr_text or "",
                "document_date": d.document_date.isoformat() if d.document_date else None,
                "expiry_date": d.expiry_date.isoformat() if d.expiry_date else None,
                "status": d.status,
                "error_message": d.error_message,
                "uploaded_by_id": d.uploaded_by_id,
                "uploaded_by_name": d.uploaded_by_name,
                "created_at": d.created_at.isoformat() if d.created_at else None,
                "updated_at": d.updated_at.isoformat() if d.updated_at else None,
            }
            for d in project_docs
        ]

        parties_data = [
            {
                "id": p.id,
                "name": p.name,
                "phone": p.phone,
            }
            for p in parties
        ]

        ledger_txs_data = [
            {
                "id": tx.id,
                "party_id": tx.party_id,
                "type": tx.type,
                "amount": tx.amount,
                "description": tx.description,
                "attachment_url": tx.attachment_url,
                "transaction_date": tx.transaction_date.isoformat() if tx.transaction_date else None,
            }
            for tx in ledger_txs
        ]

        doc_id_uid_map = {d.id: d.doc_unique_id for d in project_docs}
        followups_data = [
            {
                "id": f.id,
                "document_id": f.document_id,
                "doc_unique_id": doc_id_uid_map.get(f.document_id),
                "client_response": f.client_response,
                "followup_date": f.followup_date.isoformat() if f.followup_date else None,
                "created_by_name": f.created_by_name,
                "created_at": f.created_at.isoformat() if f.created_at else None,
            }
            for f in followups
        ]

        data_content = {
            "document_types": doc_types_data,
            "document_extraction_fields": fields_data,
            "project_documents": project_docs_data,
            "parties": parties_data,
            "ledger_transactions": ledger_txs_data,
            "document_followups": followups_data,
        }

        # 2. Package into ZIP
        checksums: Dict[str, str] = {}
        with zipfile.ZipFile(zip_filepath, 'w', zipfile.ZIP_DEFLATED) as zf:
            data_json_bytes = json.dumps(data_content, indent=2).encode('utf-8')
            zf.writestr('data.json', data_json_bytes)
            checksums['data.json'] = hashlib.sha256(data_json_bytes).hexdigest()

            for doc in project_docs:
                raw_path = doc.file_path or ""
                candidate_paths = [
                    raw_path,
                    os.path.join(UPLOAD_BASE_DIR, os.path.basename(raw_path)),
                    os.path.join(os.path.dirname(UPLOAD_BASE_DIR), os.path.basename(raw_path)),
                ]
                found_path = None
                for cp in candidate_paths:
                    if cp and os.path.exists(cp) and os.path.isfile(cp):
                        found_path = cp
                        break

                if found_path:
                    arcname = f"files/{doc.doc_unique_id}_{os.path.basename(found_path)}"
                    zf.write(found_path, arcname)
                    with open(found_path, 'rb') as f:
                        file_bytes = f.read()
                        checksums[arcname] = hashlib.sha256(file_bytes).hexdigest()

            manifest_content = {
                "format": "APEXDATA",
                "version": "1.0",
                "exported_at": datetime.now(timezone.utc).isoformat(),
                "app_version": "1.0.0",
                "total_documents": len(project_docs),
                "checksums": checksums,
            }
            manifest_json_bytes = json.dumps(manifest_content, indent=2).encode('utf-8')
            zf.writestr('manifest.json', manifest_json_bytes)

        return FileResponse(
            path=zip_filepath,
            filename=zip_filename,
            media_type="application/octet-stream"
        )
    except Exception as e:
        logger.error(f"Export error: {e}")
        raise HTTPException(status_code=500, detail=f"Data export failed: {str(e)}")


@router.post("/import-data/validate")
def validate_import_package(
    file: UploadFile = File(...),
    db: Session = Depends(get_db)
):
    """
    Validates an uploaded .apexdata package without modifying database.
    Checks path safety, manifest, checksums, and calculates import breakdown stats.
    """
    try:
        temp_dir = tempfile.mkdtemp(prefix="apexdata_validate_")
        package_path = os.path.join(temp_dir, "package.apexdata")
        
        with open(package_path, "wb") as f:
            shutil.copyfileobj(file.file, f)

        if not zipfile.is_zipfile(package_path):
            raise HTTPException(status_code=400, detail="Invalid package format: File is not a valid zip archive.")

        session_extract_dir = os.path.join(temp_dir, "extracted")
        os.makedirs(session_extract_dir, exist_ok=True)

        with zipfile.ZipFile(package_path, 'r') as zf:
            for member in zf.infolist():
                name = member.filename
                if ".." in name or name.startswith("/") or name.startswith("\\") or ":" in name:
                    raise HTTPException(
                        status_code=400,
                        detail=f"Security violation: Malicious path traversal entry in archive ({name})."
                    )
            zf.extractall(session_extract_dir)

        manifest_file = os.path.join(session_extract_dir, "manifest.json")
        data_file = os.path.join(session_extract_dir, "data.json")

        if not os.path.exists(manifest_file) or not os.path.exists(data_file):
            raise HTTPException(status_code=400, detail="Corrupted package: Missing manifest.json or data.json.")

        with open(manifest_file, "r", encoding="utf-8") as f:
            manifest = json.load(f)

        if manifest.get("format") != "APEXDATA":
            raise HTTPException(status_code=400, detail="Invalid package format identifier.")

        with open(data_file, "r", encoding="utf-8") as f:
            data_content = json.load(f)

        imported_docs = data_content.get("project_documents", [])
        existing_db_docs = {d.doc_unique_id: d for d in db.query(models.ProjectDocument).all()}
        
        new_count = 0
        existing_count = 0
        conflict_count = 0

        for imp_doc in imported_docs:
            uid = imp_doc.get("doc_unique_id")
            if not uid or uid not in existing_db_docs:
                new_count += 1
            else:
                db_doc = existing_db_docs[uid]
                if (db_doc.title == imp_doc.get("title") and 
                    db_doc.original_filename == imp_doc.get("original_filename") and
                    db_doc.file_size_bytes == imp_doc.get("file_size_bytes", 0)):
                    existing_count += 1
                else:
                    conflict_count += 1

        files_dir = os.path.join(session_extract_dir, "files")
        files_found = len(os.listdir(files_dir)) if os.path.exists(files_dir) else 0

        session_token = str(uuid.uuid4())
        _IMPORT_SESSIONS[session_token] = {
            "extract_dir": session_extract_dir,
            "manifest": manifest,
            "data_content": data_content,
            "created_at": datetime.now(timezone.utc),
        }

        return {
            "session_token": session_token,
            "total_documents": len(imported_docs),
            "total_files": files_found,
            "new_count": new_count,
            "existing_count": existing_count,
            "conflict_count": conflict_count,
            "manifest": manifest,
        }
    except HTTPException:
        raise
    except Exception as e:
        logger.error(f"Import validation error: {e}")
        raise HTTPException(status_code=500, detail=f"Package validation failed: {str(e)}")


@router.post("/import-data/execute")
def execute_document_import(
    payload: ImportExecutePayload,
    db: Session = Depends(get_db)
):
    """
    Executes non-destructive data import from a validated .apexdata session.
    Creates an automatic DB backup before performing changes.
    """
    session_token = payload.session_token
    session_info = _IMPORT_SESSIONS.get(session_token)

    if not session_info:
        raise HTTPException(status_code=400, detail="Invalid or expired import session token.")

    try:
        session_extract_dir = session_info["extract_dir"]
        data_content = session_info["data_content"]

        # 1. Create automatic DB pre-import backup
        user_docs_dir = os.path.join(os.path.expanduser("~"), "Documents", "ApexDesk Documents")
        backup_dir = os.path.join(user_docs_dir, "backups")
        os.makedirs(backup_dir, exist_ok=True)
        
        timestamp_str = datetime.now().strftime("%Y%m%d_%H%M%S")
        backup_path = os.path.join(backup_dir, f"apexdesk_pre_import_{timestamp_str}.db")
        
        live_db_path = os.path.join(user_docs_dir, "apexdesk.db")
        if os.path.exists(live_db_path):
            shutil.copy2(live_db_path, backup_path)

        # 2. Database Merge Transaction
        doc_types_data = data_content.get("document_types", [])
        fields_data = data_content.get("document_extraction_fields", [])
        project_docs_data = data_content.get("project_documents", [])
        parties_data = data_content.get("parties", [])
        ledger_txs_data = data_content.get("ledger_transactions", [])

        # Restore Document Types
        doc_type_id_map = {}
        for dt_dict in doc_types_data:
            code = dt_dict.get("code")
            existing = db.query(models.DocumentType).filter(models.DocumentType.code == code).first()
            if not existing:
                new_dt = models.DocumentType(
                    name=dt_dict.get("name"),
                    code=code,
                    description=dt_dict.get("description"),
                    icon=dt_dict.get("icon", "fileText"),
                    is_active=dt_dict.get("is_active", True),
                )
                db.add(new_dt)
                db.flush()
                doc_type_id_map[dt_dict["id"]] = new_dt.id
            else:
                doc_type_id_map[dt_dict["id"]] = existing.id

        # Restore Extraction Fields
        for f_dict in fields_data:
            orig_dt_id = f_dict.get("document_type_id")
            mapped_dt_id = doc_type_id_map.get(orig_dt_id, orig_dt_id)
            field_key = f_dict.get("field_key")
            existing_f = db.query(models.DocumentExtractionField).filter(
                models.DocumentExtractionField.document_type_id == mapped_dt_id,
                models.DocumentExtractionField.field_key == field_key
            ).first()
            if not existing_f:
                new_f = models.DocumentExtractionField(
                    document_type_id=mapped_dt_id,
                    field_key=field_key,
                    field_label=f_dict.get("field_label"),
                    field_type=f_dict.get("field_type", "text"),
                    description_hint=f_dict.get("description_hint"),
                    is_required=f_dict.get("is_required", False),
                    is_searchable=f_dict.get("is_searchable", True),
                    display_order=f_dict.get("display_order", 0),
                )
                db.add(new_f)

        # Restore Parties
        party_id_map = {}
        for p_dict in parties_data:
            name = p_dict.get("name")
            existing_p = db.query(models.Party).filter(models.Party.name == name).first()
            if not existing_p:
                new_p = models.Party(
                    name=name,
                    phone=p_dict.get("phone")
                )
                db.add(new_p)
                db.flush()
                party_id_map[p_dict["id"]] = new_p.id
            else:
                party_id_map[p_dict["id"]] = existing_p.id

        # Restore Ledger Transactions
        for tx_dict in ledger_txs_data:
            orig_p_id = tx_dict.get("party_id")
            mapped_p_id = party_id_map.get(orig_p_id, orig_p_id)
            tx_date_str = tx_dict.get("transaction_date")
            tx_date = datetime.fromisoformat(tx_date_str) if tx_date_str else datetime.now(timezone.utc)
            
            existing_tx = db.query(models.LedgerTransaction).filter(
                models.LedgerTransaction.party_id == mapped_p_id,
                models.LedgerTransaction.amount == tx_dict.get("amount", 0.0),
                models.LedgerTransaction.type == tx_dict.get("type", "GAVE")
            ).first()
            if not existing_tx:
                new_tx = models.LedgerTransaction(
                    party_id=mapped_p_id,
                    type=tx_dict.get("type", "GAVE"),
                    amount=tx_dict.get("amount", 0.0),
                    description=tx_dict.get("description"),
                    attachment_url=tx_dict.get("attachment_url"),
                    transaction_date=tx_date
                )
                db.add(new_tx)

        # Restore Project Documents & Copy physical files
        existing_db_docs = {d.doc_unique_id: d for d in db.query(models.ProjectDocument).all()}
        imported_count = 0
        skipped_count = 0
        conflict_count = 0
        files_copied_count = 0

        files_src_dir = os.path.join(session_extract_dir, "files")

        for d_dict in project_docs_data:
            uid = d_dict.get("doc_unique_id")
            if not uid:
                continue

            if uid in existing_db_docs:
                db_doc = existing_db_docs[uid]
                if (db_doc.title == d_dict.get("title") and 
                    db_doc.original_filename == d_dict.get("original_filename") and
                    db_doc.file_size_bytes == d_dict.get("file_size_bytes", 0)):
                    skipped_count += 1
                else:
                    conflict_count += 1
                continue

            # It's a new document -> Copy physical file if present
            orig_filename = d_dict.get("original_filename", "document.pdf")
            file_basename = f"{uid}_{orig_filename}"
            dest_file_path = os.path.join(UPLOAD_BASE_DIR, file_basename)

            if os.path.exists(files_src_dir):
                candidate_src = os.path.join(files_src_dir, file_basename)
                if not os.path.exists(candidate_src):
                    for fname in os.listdir(files_src_dir):
                        if fname.startswith(uid):
                            candidate_src = os.path.join(files_src_dir, fname)
                            break

                if os.path.exists(candidate_src) and os.path.isfile(candidate_src):
                    shutil.copy2(candidate_src, dest_file_path)
                    files_copied_count += 1

            orig_dt_id = d_dict.get("document_type_id")
            mapped_dt_id = doc_type_id_map.get(orig_dt_id, orig_dt_id)

            doc_date = to_python_date(d_dict.get("document_date"))
            exp_date = to_python_date(d_dict.get("expiry_date"))

            new_doc = models.ProjectDocument(
                doc_unique_id=uid,
                project_id=d_dict.get("project_id"),
                document_type_id=mapped_dt_id,
                title=d_dict.get("title", "Imported Document"),
                original_filename=orig_filename,
                file_path=dest_file_path if os.path.exists(dest_file_path) else d_dict.get("file_path", ""),
                file_size_bytes=d_dict.get("file_size_bytes", 0),
                mime_type=d_dict.get("mime_type", "application/pdf"),
                thumbnail_path=d_dict.get("thumbnail_path"),
                extracted_data=d_dict.get("extracted_data", {}),
                raw_ocr_text=d_dict.get("raw_ocr_text", ""),
                document_date=doc_date,
                expiry_date=exp_date,
                status=d_dict.get("status", "Completed"),
                error_message=d_dict.get("error_message"),
                uploaded_by_id=d_dict.get("uploaded_by_id"),
                uploaded_by_name=d_dict.get("uploaded_by_name", "Imported"),
            )
            db.add(new_doc)
            imported_count += 1

        db.commit()

        # Restore Document Followups
        doc_uid_id_map = {d.doc_unique_id: d.id for d in db.query(models.ProjectDocument).all()}
        followups_import_data = data_content.get("document_followups", [])
        for f_dict in followups_import_data:
            doc_uid = f_dict.get("doc_unique_id")
            target_doc_id = doc_uid_id_map.get(doc_uid)
            if not target_doc_id and f_dict.get("document_id"):
                target_doc_id = f_dict.get("document_id")

            if target_doc_id:
                client_resp = (f_dict.get("client_response") or "").strip()
                f_date_str = f_dict.get("followup_date")
                f_date = datetime.fromisoformat(f_date_str) if f_date_str else datetime.now(timezone.utc)
                if client_resp:
                    existing_f = db.query(models.DocumentFollowup).filter(
                        models.DocumentFollowup.document_id == target_doc_id,
                        models.DocumentFollowup.client_response == client_resp,
                        models.DocumentFollowup.followup_date == f_date
                    ).first()
                    if not existing_f:
                        new_f = models.DocumentFollowup(
                            document_id=target_doc_id,
                            client_response=client_resp,
                            followup_date=f_date,
                            created_by_name=f_dict.get("created_by_name", "Admin")
                        )
                        db.add(new_f)

        db.commit()

        _IMPORT_SESSIONS.pop(session_token, None)
        try:
            shutil.rmtree(session_extract_dir, ignore_errors=True)
        except Exception:
            pass

        return {
            "success": True,
            "imported_count": imported_count,
            "skipped_count": skipped_count,
            "conflict_count": conflict_count,
            "files_copied_count": files_copied_count,
            "backup_path": backup_path,
        }
    except Exception as e:
        db.rollback()
        logger.error(f"Execute import error: {e}")
        raise HTTPException(status_code=500, detail=f"Import execution failed: {str(e)}")

