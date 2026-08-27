import os
import shutil
import uuid
import re
import logging
from datetime import datetime, timezone
from typing import List, Optional, Dict, Any

import io
from fastapi import APIRouter, Depends, HTTPException, status, Query, UploadFile, File, Form, BackgroundTasks
from fastapi.responses import FileResponse, Response
from pydantic import BaseModel, Field
from sqlalchemy.orm import Session
from sqlalchemy import or_, and_, desc, func, text, String, cast

logger = logging.getLogger(__name__)

from database import get_db
import models
from security import get_current_user
from services.document_ai_service import DocumentAIService

router = APIRouter(
    prefix="/documents",
    tags=["Documents Management"],
    dependencies=[Depends(get_current_user)]
)

UPLOAD_BASE_DIR = os.path.join(os.path.dirname(os.path.dirname(__file__)), "uploads", "documents")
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

        # 1.5 Auto-detect document type if not set
        if not doc.document_type_id:
            detected_id = _auto_detect_document_type(db, raw_text, doc.title)
            if detected_id:
                doc.document_type_id = detected_id
                db.commit()

        # 2. Get Fields Schema for Document Type
        fields_schema = _get_fields_schema(db, doc.document_type_id)

        # 3. AI Extraction
        extracted = DocumentAIService.extract_structured_data(
            raw_text=raw_text,
            fields_schema=fields_schema,
            file_path=doc.file_path,
            mime_type=doc.mime_type
        )
        doc.extracted_data = extracted

        # Check if required fields are missing or any confidence is low -> "Needs Review"
        needs_review = False
        confidences = extracted.get("_confidence", {}) if isinstance(extracted, dict) else {}
        for f in fields_schema:
            k = f.get("field_key")
            val = extracted.get(k)
            req = f.get("is_required", False)
            if req and (val is None or str(val).strip() in ["", "Not found"]):
                needs_review = True
                break
            conf = confidences.get(k, 1.0)
            if conf is not None and conf < 0.70 and str(val).strip() != "Not found":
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
    result = []
    for t in types:
        fields_count = db.query(models.DocumentExtractionField).filter(
            models.DocumentExtractionField.document_type_id == t.id
        ).count()
        searchable_count = db.query(models.DocumentExtractionField).filter(
            models.DocumentExtractionField.document_type_id == t.id,
            models.DocumentExtractionField.is_searchable == True
        ).count()
        docs_count = db.query(models.ProjectDocument).filter(
            models.ProjectDocument.document_type_id == t.id
        ).count()
        result.append({
            "id": t.id,
            "name": t.name,
            "code": t.code,
            "description": t.description,
            "icon": t.icon,
            "is_active": t.is_active,
            "fields_count": fields_count,
            "searchable_fields_count": searchable_count,
            "docs_count": docs_count,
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

    clean_key = re.sub(r'[^a-zA-Z0-9_]', '_', payload.field_key.strip().lower())
    if not clean_key:
        raise HTTPException(status_code=400, detail="Invalid field key")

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
        uploaded_by_name=current_user.name if current_user else "Admin"
    )
    db.add(doc)
    db.commit()
    db.refresh(doc)

    # 8. Trigger Synchronous or Background OCR + AI Extraction
    # Run synchronously so client immediately gets the extracted JSON on save!
    _process_document_extraction(doc.id, db)
    db.refresh(doc)

    # 9. Create System Notification for Document Upload & Extraction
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

    return _format_document_response(doc, db)

# =============================================================
# Document Queries & Actions
# =============================================================

@router.get("")
def list_documents(
    project_id: Optional[int] = Query(None),
    document_type_id: Optional[int] = Query(None),
    status: Optional[str] = Query(None),
    search: Optional[str] = Query(None),
    date_from: Optional[str] = Query(None),
    date_to: Optional[str] = Query(None),
    limit: int = Query(50, ge=1, le=200),
    offset: int = Query(0, ge=0),
    db: Session = Depends(get_db)
):
    query = db.query(models.ProjectDocument)

    if project_id is not None:
        query = query.filter(models.ProjectDocument.project_id == project_id)

    if document_type_id is not None:
        query = query.filter(models.ProjectDocument.document_type_id == document_type_id)

    if status and status.lower() != "all":
        query = query.filter(models.ProjectDocument.status.ilike(status))

    if date_from:
        try:
            dt_from = datetime.fromisoformat(date_from.strip())
            query = query.filter(models.ProjectDocument.created_at >= dt_from)
        except:
            pass

    if date_to:
        try:
            dt_to = datetime.fromisoformat(date_to.strip())
            query = query.filter(models.ProjectDocument.created_at <= dt_to)
        except:
            pass

    # Global Smart Search
    if search and search.strip():
        term = search.strip()
        search_pattern = f"%{term}%"
        # Search in title, doc_unique_id, original_filename, raw_ocr_text, and JSONB extracted_data
        query = query.filter(
            or_(
                models.ProjectDocument.title.ilike(search_pattern),
                models.ProjectDocument.doc_unique_id.ilike(search_pattern),
                models.ProjectDocument.original_filename.ilike(search_pattern),
                models.ProjectDocument.raw_ocr_text.ilike(search_pattern),
                models.ProjectDocument.uploaded_by_name.ilike(search_pattern),
                # Cast JSONB to text for partial matching across all fields
                func.cast(models.ProjectDocument.extracted_data, String).ilike(search_pattern)
            )
        )

    total = query.count()
    docs = query.order_by(desc(models.ProjectDocument.created_at)).offset(offset).limit(limit).all()

    return {
        "total": total,
        "limit": limit,
        "offset": offset,
        "items": [_format_document_response(d, db) for d in docs]
    }

@router.get("/{doc_id}")
def get_document_details(doc_id: int, db: Session = Depends(get_db)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")
    return _format_document_response(doc, db)

def _resolve_document_file_path(file_path: Optional[str]) -> Optional[str]:
    if not file_path:
        return None
    if os.path.exists(file_path):
        return file_path
    fname = os.path.basename(file_path)
    if os.path.exists(UPLOAD_BASE_DIR):
        for root, _, files in os.walk(UPLOAD_BASE_DIR):
            if fname in files:
                return os.path.join(root, fname)
    return None

@router.get("/{doc_id}/download")
def download_document(doc_id: int, db: Session = Depends(get_db)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")
    real_path = _resolve_document_file_path(doc.file_path)
    if not real_path:
        raise HTTPException(status_code=404, detail="Physical document file not found")
    return FileResponse(
        path=real_path,
        filename=doc.original_filename,
        media_type=doc.mime_type
    )

def _generate_synthetic_document_preview(doc: models.ProjectDocument) -> io.BytesIO:
    from PIL import Image, ImageDraw, ImageFont
    
    width, height = 1200, 1600
    img = Image.new("RGB", (width, height), color=(255, 255, 255))
    draw = ImageDraw.Draw(img)

    # Header background bar
    draw.rectangle([0, 0, width, 140], fill=(24, 32, 54))
    
    # Title & Metadata
    draw.text((50, 35), doc.title or "Document Report", fill=(255, 255, 255))
    meta_text = f"ID: {doc.doc_unique_id}  |  Status: {doc.status}  |  Uploaded: {doc.created_at.strftime('%d %b %Y') if doc.created_at else ''}"
    draw.text((50, 85), meta_text, fill=(160, 175, 200))

    # Decorative separator
    draw.line([(50, 160), (width - 50, 160)], fill=(220, 226, 235), width=2)

    # Extracted Fields Section
    draw.text((50, 180), "EXTRACTED INFORMATION & FIELDS", fill=(79, 70, 229))
    
    y = 220
    if doc.extracted_data and isinstance(doc.extracted_data, dict):
        for k, v in list(doc.extracted_data.items())[:10]:
            label = str(k).replace("_", " ").title()
            val = str(v) if v is not None else "N/A"
            draw.rectangle([50, y, width - 50, y + 45], fill=(245, 247, 252), outline=(225, 230, 242))
            draw.text((70, y + 12), f"{label}:", fill=(70, 80, 100))
            draw.text((320, y + 12), val[:65], fill=(20, 30, 50))
            y += 55
            if y > 750:
                break

    # Raw OCR Text section
    y += 20
    draw.line([(50, y), (width - 50, y)], fill=(220, 226, 235), width=2)
    y += 20
    draw.text((50, y), "OCR EXTRACTED DOCUMENT TEXT", fill=(79, 70, 229))
    y += 40

    if doc.raw_ocr_text:
        words = doc.raw_ocr_text.split()
        line = []
        for word in words:
            line.append(word)
            if len(" ".join(line)) > 75:
                draw.text((50, y), " ".join(line), fill=(40, 50, 70))
                y += 28
                line = []
                if y > height - 60:
                    break
        if line and y <= height - 60:
            draw.text((50, y), " ".join(line), fill=(40, 50, 70))

    buf = io.BytesIO()
    img.save(buf, format="JPEG", quality=90)
    buf.seek(0)
    return buf

@router.get("/{doc_id}/preview")
def get_document_preview(doc_id: int, db: Session = Depends(get_db)):
    """
    Returns visual high-resolution preview image.
    For PDF documents, automatically renders Page 1 as high-res RGB image.
    For Image documents, returns the original image.
    """
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")

    if not doc.file_path or not os.path.exists(doc.file_path):
        buf = _generate_synthetic_document_preview(doc)
        return Response(content=buf.getvalue(), media_type="image/jpeg")

    is_pdf = doc.mime_type == "application/pdf" or doc.file_path.lower().endswith(".pdf")
    if not is_pdf:
        return FileResponse(doc.file_path, media_type=doc.mime_type or "image/jpeg")

    # If already rasterized thumbnail exists, return it
    if doc.thumbnail_path and os.path.exists(doc.thumbnail_path):
        return FileResponse(doc.thumbnail_path, media_type="image/jpeg")

    # Rasterize PDF on the fly
    try:
        from services.ocr_engine import PdfRasterizer
        page_img = PdfRasterizer.rasterize_page(doc.file_path, page_index=0, dpi=200)
        if page_img:
            folder = os.path.dirname(doc.file_path)
            preview_path = os.path.join(folder, f"{doc.doc_unique_id}_preview.jpg")
            page_img.save(preview_path, "JPEG", quality=90)
            doc.thumbnail_path = preview_path
            db.commit()
            return FileResponse(preview_path, media_type="image/jpeg")
    except Exception as e:
        logger.warning(f"Could not rasterize PDF for preview: {e}")

    # Fallback to downloading raw PDF
    return FileResponse(doc.file_path, media_type=doc.mime_type)

@router.get("/{doc_id}/ocr-words")
def get_document_ocr_words(doc_id: int, db: Session = Depends(get_db)):
    """
    Returns word-level OCR bounding boxes and coordinates for interactive Google-Lens style selection.
    Uses PyMuPDF native words for digital PDFs and WinOCR/Tesseract for scanned PDFs and images.
    """
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")

    real_path = _resolve_document_file_path(doc.file_path)
    if not real_path:
        # Generate synthetic word boxes from raw_ocr_text
        words_list = []
        img_width, img_height = 1200, 1600
        cur_x, cur_y = 50.0, 850.0
        line_h = 28.0
        char_w = 9.0
        line_id = 0

        raw_words = (doc.raw_ocr_text or doc.title or "").split()
        for idx, w in enumerate(raw_words):
            word_w = max(len(w) * char_w, 20.0)
            if cur_x + word_w > img_width - 50:
                cur_x = 50.0
                cur_y += line_h
                line_id += 1
                if cur_y > img_height - 60:
                    break
            words_list.append({
                "text": w,
                "x": float(cur_x),
                "y": float(cur_y),
                "w": float(word_w),
                "h": float(line_h),
                "line_id": int(line_id),
                "block_id": 1,
            })
            cur_x += word_w + 10.0

        return {
            "success": True,
            "document_id": doc.id,
            "doc_unique_id": doc.doc_unique_id,
            "words_count": len(words_list),
            "image_width": img_width,
            "image_height": img_height,
            "words": words_list,
        }

    try:
        from services.ocr_engine import PdfRasterizer
        from PIL import Image
        import fitz

        words_list = []
        img_width = 0
        img_height = 0

        is_pdf = doc.mime_type == "application/pdf" or real_path.lower().endswith(".pdf")

        # 1. Try PyMuPDF embedded digital words first if PDF
        if is_pdf:
            try:
                pdf = fitz.open(real_path)
                page = pdf[0]
                rect = page.rect
                pdf_words = page.get_text("words")
                if pdf_words and len(pdf_words) > 5:
                    img_width = int(rect.width)
                    img_height = int(rect.height)
                    for w in pdf_words:
                        words_list.append({
                            "text": str(w[4]),
                            "x": float(w[0]),
                            "y": float(w[1]),
                            "w": float(w[2] - w[0]),
                            "h": float(w[3] - w[1]),
                            "line_id": int(w[6]),
                            "block_id": int(w[5]),
                        })
            except Exception as e:
                logger.info(f"PyMuPDF words extraction error: {e}")

        # 2. If no words yet (scanned PDF or Image file), run OCR on rasterized image / image file
        if not words_list:
            if is_pdf:
                img = PdfRasterizer.rasterize_page(real_path, page_index=0, dpi=150)
            else:
                img = Image.open(real_path)

            if img:
                img_width = img.width
                img_height = img.height
                try:
                    import pytesseract
                    from pytesseract import Output
                    ocr_data = pytesseract.image_to_data(img, output_type=Output.DICT)
                    n_boxes = len(ocr_data['text'])
                    for i in range(n_boxes):
                        txt = ocr_data['text'][i].strip()
                        if txt:
                            words_list.append({
                                "text": txt,
                                "x": float(ocr_data['left'][i]),
                                "y": float(ocr_data['top'][i]),
                                "w": float(ocr_data['width'][i]),
                                "h": float(ocr_data['height'][i]),
                                "line_id": int(ocr_data['line_num'][i]),
                                "block_id": int(ocr_data['block_num'][i]),
                            })
                except Exception as e:
                    logger.info(f"OCR words extraction error: {e}")

        return {
            "success": True,
            "document_id": doc.id,
            "doc_unique_id": doc.doc_unique_id,
            "words_count": len(words_list),
            "image_width": img_width if img_width > 0 else 1200,
            "image_height": img_height if img_height > 0 else 1600,
            "words": words_list,
        }
    except Exception as e:
        logger.error(f"Error fetching OCR words for doc {doc_id}: {e}")
        return {
            "success": True,
            "document_id": doc.id,
            "doc_unique_id": doc.doc_unique_id,
            "words_count": 0,
            "image_width": 1200,
            "image_height": 1600,
            "words": [],
        }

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
                page = pdf[0]
                rect = page.rect
                pdf_words = page.get_text("words")
                if pdf_words and len(pdf_words) > 5:
                    img_width = int(rect.width)
                    img_height = int(rect.height)
                    for w in pdf_words:
                        words_list.append({
                            "text": str(w[4]),
                            "x": float(w[0]),
                            "y": float(w[1]),
                            "w": float(w[2] - w[0]),
                            "h": float(w[3] - w[1]),
                            "line_id": int(w[6]),
                            "block_id": int(w[5]),
                        })
            except Exception as e:
                logger.info(f"PyMuPDF words extraction error: {e}")

        # 2. If no words yet (scanned PDF or Image file), run WinOCR on rasterized image / image file
        if not words_list:
            if is_pdf:
                img = PdfRasterizer.rasterize_page(doc.file_path, page_index=0, dpi=150)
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
                            text = str(w.get("text", "")).strip()
                            if text:
                                words_list.append({
                                    "text": text,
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

@router.get("/{doc_id}/thumbnail")
def get_document_thumbnail(doc_id: int, db: Session = Depends(get_db)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")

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
def update_document_extracted_data(doc_id: int, payload: DocumentDataUpdate, db: Session = Depends(get_db)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")

    if payload.title is not None:
        doc.title = payload.title.strip()
    if payload.document_type_id is not None:
        doc.document_type_id = payload.document_type_id

    if payload.status is not None:
        doc.status = payload.status
    elif doc.status in ("Needs Review", "Processing", "Failed"):
        doc.status = "Verified"

    doc.extracted_data = payload.extracted_data
    doc.updated_at = datetime.now(timezone.utc)
    db.commit()
    db.refresh(doc)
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

    return {"message": "Document replaced and re-processed successfully", "document": _format_document_response(doc, db)}

@router.post("/{doc_id}/retry")
@router.post("/{doc_id}/reprocess")
def reprocess_document_extraction(doc_id: int, db: Session = Depends(get_db)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")

    _process_document_extraction(doc.id, db)
    db.refresh(doc)
    return {"message": "Document reprocessed successfully", "document": _format_document_response(doc, db)}

@router.delete("/{doc_id}")
def delete_document(doc_id: int, db: Session = Depends(get_db)):
    doc = db.query(models.ProjectDocument).filter(models.ProjectDocument.id == doc_id).first()
    if not doc:
        raise HTTPException(status_code=404, detail="Document not found")

    # Delete physical file
    if os.path.exists(doc.file_path):
        try:
            os.remove(doc.file_path)
        except Exception as e:
            pass

    if doc.thumbnail_path and os.path.exists(doc.thumbnail_path):
        try:
            os.remove(doc.thumbnail_path)
        except:
            pass

    db.delete(doc)
    db.commit()
    return {"message": "Document deleted successfully", "id": doc_id}

# =============================================================
# Helper Response Formatter
# =============================================================

def _format_document_response(doc: models.ProjectDocument, db: Session) -> Dict[str, Any]:
    doc_type_name = "General"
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
        "created_at": doc.created_at.isoformat() if doc.created_at else None,
        "updated_at": doc.updated_at.isoformat() if doc.updated_at else None,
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
        except Exception as e:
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
