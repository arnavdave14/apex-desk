from fastapi import APIRouter, Depends, HTTPException, status, UploadFile, File, Query
from sqlalchemy.orm import Session
from sqlalchemy import func, or_
from typing import List, Optional
from datetime import datetime, timezone
import os, uuid, shutil
import models, schemas, database
from security import get_current_user, require_admin

router = APIRouter(
    prefix="/api/ledger",
    tags=["Ledger"]
)

# ----------------- Financial Summary -----------------

@router.get("/summary", response_model=schemas.FinanceSummaryResponse)
def get_finance_summary(
    db: Session = Depends(database.get_db),
    current_user: models.User = Depends(get_current_user)
):
    # Total receivable from customers (GAVE amounts on CUSTOMER parties or all parties)
    total_receivable = db.query(func.sum(models.LedgerTransaction.amount)).join(
        models.Party, models.LedgerTransaction.party_id == models.Party.id
    ).filter(
        models.LedgerTransaction.type == 'GAVE',
        or_(models.Party.party_type == 'CUSTOMER', models.Party.party_type.is_(None))
    ).scalar() or 0.0

    # Total received from customers
    total_received = db.query(func.sum(models.LedgerTransaction.amount)).join(
        models.Party, models.LedgerTransaction.party_id == models.Party.id
    ).filter(
        models.LedgerTransaction.type == 'GOT',
        or_(models.Party.party_type == 'CUSTOMER', models.Party.party_type.is_(None))
    ).scalar() or 0.0

    # Received this month
    now = datetime.now(timezone.utc)
    start_of_month = datetime(now.year, now.month, 1, tzinfo=timezone.utc)
    received_this_month = db.query(func.sum(models.LedgerTransaction.amount)).join(
        models.Party, models.LedgerTransaction.party_id == models.Party.id
    ).filter(
        models.LedgerTransaction.type == 'GOT',
        models.LedgerTransaction.transaction_date >= start_of_month,
        or_(models.Party.party_type == 'CUSTOMER', models.Party.party_type.is_(None))
    ).scalar() or 0.0

    outstanding = max(0.0, total_receivable - total_received)
    total_transactions = db.query(models.LedgerTransaction).count()

    return schemas.FinanceSummaryResponse(
        total_receivable=round(total_receivable, 2),
        received_this_month=round(received_this_month, 2),
        outstanding=round(outstanding, 2),
        total_transactions=total_transactions
    )

# ----------------- Parties (Clients / Vendors) -----------------

@router.post("/parties", response_model=schemas.PartyResponse)
def create_party(
    party: schemas.PartyCreate,
    db: Session = Depends(database.get_db),
    current_admin: models.User = Depends(require_admin)
):
    db_party = models.Party(
        name=party.name,
        phone=party.phone,
        company_name=party.company_name,
        email=party.email,
        party_type=party.party_type or "CUSTOMER",
        project_id=party.project_id
    )
    db.add(db_party)
    db.commit()
    db.refresh(db_party)
    
    party_response = schemas.PartyResponse.model_validate(db_party)
    party_response.total_billed = 0.0
    party_response.total_received = 0.0
    party_response.balance = 0.0
    
    if db_party.project_id:
        proj = db.query(models.Project).filter(models.Project.id == db_party.project_id).first()
        if proj:
            party_response.project_name = proj.name

    return party_response

@router.get("/parties", response_model=List[schemas.PartyResponse])
def get_parties(
    party_type: Optional[str] = Query(None, description="Filter by CUSTOMER or SUPPLIER"),
    search: Optional[str] = Query(None, description="Search by name, company, phone"),
    db: Session = Depends(database.get_db),
    current_user: models.User = Depends(get_current_user)
):
    query = db.query(models.Party)
    
    if party_type:
        query = query.filter(models.Party.party_type == party_type)
        
    if search and search.strip():
        term = f"%{search.strip()}%"
        query = query.filter(
            or_(
                models.Party.name.ilike(term),
                models.Party.company_name.ilike(term),
                models.Party.phone.ilike(term),
                models.Party.email.ilike(term)
            )
        )
        
    parties = query.order_by(models.Party.name.asc()).all()
    
    # Pre-cache project names
    project_ids = [p.project_id for p in parties if p.project_id]
    project_names = {}
    if project_ids:
        projects = db.query(models.Project.id, models.Project.name).filter(models.Project.id.in_(project_ids)).all()
        project_names = {p[0]: p[1] for p in projects}

    # Batch sum GAVE / GOT transactions per party in a single query instead of 2N queries
    totals_map = {}
    if parties:
        party_ids = [p.id for p in parties]
        tx_rows = db.query(
            models.LedgerTransaction.party_id,
            models.LedgerTransaction.type,
            func.sum(models.LedgerTransaction.amount),
        ).filter(models.LedgerTransaction.party_id.in_(party_ids)).group_by(
            models.LedgerTransaction.party_id,
            models.LedgerTransaction.type,
        ).all()
        for pid, tx_type, total in tx_rows:
            totals_map[(pid, tx_type)] = float(total or 0.0)

    response_list = []
    for p in parties:
        gave_total = totals_map.get((p.id, 'GAVE'), 0.0)
        got_total = totals_map.get((p.id, 'GOT'), 0.0)

        p_res = schemas.PartyResponse.model_validate(p)
        p_res.total_billed = round(gave_total, 2)
        p_res.total_received = round(got_total, 2)

        if (p.party_type or "CUSTOMER").upper() == "CUSTOMER":
            p_res.balance = round(gave_total - got_total, 2)
        else:
            p_res.balance = round(got_total - gave_total, 2)

        p_res.project_name = project_names.get(p.project_id)
        response_list.append(p_res)

    return response_list

@router.post("/parties/sync-from-projects")
def sync_parties_from_projects(
    db: Session = Depends(database.get_db),
    current_admin: models.User = Depends(require_admin)
):
    """
    Sync all projects that have client_name into customer parties.
    If the project has a budget, create an initial billing transaction (GAVE).
    """
    projects = db.query(models.Project).filter(models.Project.client_name.isnot(None)).all()
    created_count = 0
    
    for proj in projects:
        client_name = (proj.client_name or "").strip()
        if not client_name:
            continue
            
        # Check if party already exists for this project or client name
        existing = db.query(models.Party).filter(
            or_(
                models.Party.project_id == proj.id,
                models.Party.name.ilike(client_name)
            )
        ).first()
        
        if not existing:
            new_party = models.Party(
                name=client_name,
                company_name=proj.company_name,
                party_type="CUSTOMER",
                project_id=proj.id
            )
            db.add(new_party)
            db.commit()
            db.refresh(new_party)
            created_count += 1
            
            # If project has budget > 0, record initial contract/invoice transaction
            if proj.budget and proj.budget > 0:
                init_tx = models.LedgerTransaction(
                    party_id=new_party.id,
                    type='GAVE',
                    amount=proj.budget,
                    description=f"Initial Contract Budget for {proj.name}",
                    invoice_reference=f"PROJ-INV-{proj.id}",
                    project_id=proj.id,
                    transaction_date=proj.created_at or datetime.now(timezone.utc),
                    created_by_id=current_admin.id,
                    created_by_name=getattr(current_admin, 'name', None) or current_admin.email
                )
                db.add(init_tx)
                db.commit()
                
    return {
        "status": "success",
        "message": f"Successfully synced {created_count} parties from projects",
        "synced_count": created_count
    }

@router.put("/parties/{party_id}", response_model=schemas.PartyResponse)
def update_party(
    party_id: int,
    party_update: schemas.PartyUpdate,
    db: Session = Depends(database.get_db),
    current_admin: models.User = Depends(require_admin)
):
    db_party = db.query(models.Party).filter(models.Party.id == party_id).first()
    if not db_party:
        raise HTTPException(status_code=404, detail="Party not found")
        
    if party_update.name is not None:
        db_party.name = party_update.name
    if party_update.phone is not None:
        db_party.phone = party_update.phone
    if party_update.company_name is not None:
        db_party.company_name = party_update.company_name
    if party_update.email is not None:
        db_party.email = party_update.email
    if party_update.party_type is not None:
        db_party.party_type = party_update.party_type
    if party_update.project_id is not None:
        db_party.project_id = party_update.project_id
        
    db.commit()
    db.refresh(db_party)
    
    gave_total = db.query(func.sum(models.LedgerTransaction.amount)).filter(
        models.LedgerTransaction.party_id == party_id,
        models.LedgerTransaction.type == 'GAVE'
    ).scalar() or 0.0
    got_total = db.query(func.sum(models.LedgerTransaction.amount)).filter(
        models.LedgerTransaction.party_id == party_id,
        models.LedgerTransaction.type == 'GOT'
    ).scalar() or 0.0
    
    p_res = schemas.PartyResponse.model_validate(db_party)
    p_res.total_billed = round(gave_total, 2)
    p_res.total_received = round(got_total, 2)
    p_res.balance = round(gave_total - got_total, 2)
    
    if db_party.project_id:
        proj = db.query(models.Project).filter(models.Project.id == db_party.project_id).first()
        if proj:
            p_res.project_name = proj.name
            
    return p_res

@router.delete("/parties/{party_id}")
def delete_party(
    party_id: int,
    db: Session = Depends(database.get_db),
    current_admin: models.User = Depends(require_admin)
):
    db_party = db.query(models.Party).filter(models.Party.id == party_id).first()
    if not db_party:
        raise HTTPException(status_code=404, detail="Party not found")
    
    db.delete(db_party)
    db.commit()
    return {"status": "success", "message": "Party and its transactions deleted"}

# ----------------- Transactions (Ledger & Payments) -----------------

@router.get("/parties/{party_id}/transactions", response_model=List[schemas.LedgerTransactionResponse])
def get_party_transactions(
    party_id: int,
    db: Session = Depends(database.get_db),
    current_user: models.User = Depends(get_current_user)
):
    party = db.query(models.Party).filter(models.Party.id == party_id).first()
    if not party:
        raise HTTPException(status_code=404, detail="Party not found")

    transactions = db.query(models.LedgerTransaction).filter(
        models.LedgerTransaction.party_id == party_id
    ).order_by(models.LedgerTransaction.transaction_date.desc(), models.LedgerTransaction.id.desc()).all()
    
    # Pre-cache project names
    proj_ids = [t.project_id for t in transactions if t.project_id]
    project_names = {}
    if proj_ids:
        projects = db.query(models.Project.id, models.Project.name).filter(models.Project.id.in_(proj_ids)).all()
        project_names = {p[0]: p[1] for p in projects}

    res_list = []
    for t in transactions:
        t_res = schemas.LedgerTransactionResponse.model_validate(t)
        t_res.party_name = party.name
        t_res.project_name = project_names.get(t.project_id)
        res_list.append(t_res)

    return res_list

@router.post("/parties/{party_id}/transactions", response_model=schemas.LedgerTransactionResponse)
def create_transaction(
    party_id: int,
    transaction: schemas.LedgerTransactionCreate,
    db: Session = Depends(database.get_db),
    current_admin: models.User = Depends(require_admin)
):
    db_party = db.query(models.Party).filter(models.Party.id == party_id).first()
    if not db_party:
        raise HTTPException(status_code=404, detail="Party not found")
        
    if transaction.type not in ['GAVE', 'GOT']:
        raise HTTPException(status_code=400, detail="Invalid transaction type. Must be GAVE or GOT.")

    if transaction.amount <= 0:
        raise HTTPException(status_code=400, detail="Transaction amount must be greater than zero.")

    # Duplicate UTR / Reference ID protection
    if transaction.reference_no and transaction.reference_no.strip():
        clean_ref = transaction.reference_no.strip()
        existing_ref = db.query(models.LedgerTransaction).filter(
            models.LedgerTransaction.reference_no == clean_ref
        ).first()
        if existing_ref:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="Transaction reference already exists."
            )

    creator_name = getattr(current_admin, 'name', None) or getattr(current_admin, 'email', 'Admin')

    db_txn = models.LedgerTransaction(
        party_id=party_id,
        type=transaction.type,
        amount=round(transaction.amount, 2),
        description=transaction.description,
        attachment_url=transaction.attachment_url,
        transaction_date=transaction.transaction_date,
        project_id=transaction.project_id or db_party.project_id,
        invoice_reference=transaction.invoice_reference,
        payment_mode=transaction.payment_mode,
        reference_no=transaction.reference_no.strip() if transaction.reference_no else None,
        created_by_id=current_admin.id,
        created_by_name=creator_name
    )
    db.add(db_txn)
    db.commit()
    db.refresh(db_txn)

    t_res = schemas.LedgerTransactionResponse.model_validate(db_txn)
    t_res.party_name = db_party.name
    if db_txn.project_id:
        proj = db.query(models.Project).filter(models.Project.id == db_txn.project_id).first()
        if proj:
            t_res.project_name = proj.name

    return t_res

@router.put("/transactions/{transaction_id}", response_model=schemas.LedgerTransactionResponse)
def update_transaction(
    transaction_id: int,
    txn_update: schemas.LedgerTransactionUpdate,
    db: Session = Depends(database.get_db),
    current_admin: models.User = Depends(require_admin)
):
    db_txn = db.query(models.LedgerTransaction).filter(models.LedgerTransaction.id == transaction_id).first()
    if not db_txn:
        raise HTTPException(status_code=404, detail="Transaction not found")
        
    if txn_update.type is not None:
        if txn_update.type not in ['GAVE', 'GOT']:
            raise HTTPException(status_code=400, detail="Invalid transaction type. Must be GAVE or GOT.")
        db_txn.type = txn_update.type
        
    if txn_update.amount is not None:
        if txn_update.amount <= 0:
            raise HTTPException(status_code=400, detail="Amount must be greater than zero.")
        db_txn.amount = round(txn_update.amount, 2)
        
    if txn_update.description is not None:
        db_txn.description = txn_update.description
    if txn_update.attachment_url is not None:
        db_txn.attachment_url = txn_update.attachment_url
    if txn_update.transaction_date is not None:
        db_txn.transaction_date = txn_update.transaction_date
    if txn_update.project_id is not None:
        db_txn.project_id = txn_update.project_id
    if txn_update.invoice_reference is not None:
        db_txn.invoice_reference = txn_update.invoice_reference
    if txn_update.payment_mode is not None:
        db_txn.payment_mode = txn_update.payment_mode
    if txn_update.reference_no is not None:
        clean_ref = txn_update.reference_no.strip()
        if clean_ref:
            existing_ref = db.query(models.LedgerTransaction).filter(
                models.LedgerTransaction.reference_no == clean_ref,
                models.LedgerTransaction.id != transaction_id
            ).first()
            if existing_ref:
                raise HTTPException(status_code=400, detail="Transaction reference already exists.")
            db_txn.reference_no = clean_ref
        else:
            db_txn.reference_no = None
        
    db.commit()
    db.refresh(db_txn)
    
    t_res = schemas.LedgerTransactionResponse.model_validate(db_txn)
    if db_txn.project_id:
        proj = db.query(models.Project).filter(models.Project.id == db_txn.project_id).first()
        if proj:
            t_res.project_name = proj.name
            
    return t_res

@router.delete("/transactions/{transaction_id}")
def delete_transaction(
    transaction_id: int,
    db: Session = Depends(database.get_db),
    current_admin: models.User = Depends(require_admin)
):
    db_txn = db.query(models.LedgerTransaction).filter(models.LedgerTransaction.id == transaction_id).first()
    if not db_txn:
        raise HTTPException(status_code=404, detail="Transaction not found")
        
    db.delete(db_txn)
    db.commit()
    return {"status": "success", "message": "Transaction deleted"}

# ----------------- Receipt / Proof Upload -----------------

@router.post("/upload")
def upload_receipt(
    file: UploadFile = File(...),
    current_admin: models.User = Depends(require_admin)
):
    """
    Upload payment receipt, cheque copy, or UTR proof
    """
    valid_exts = {".png", ".jpg", ".jpeg", ".webp", ".pdf"}
    ext = os.path.splitext(file.filename)[1].lower()
    if ext not in valid_exts:
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail=f"Invalid file type. Supported types: {', '.join(valid_exts)}"
        )
        
    uploads_dir = os.path.join("uploads", "ledger_receipts")
    os.makedirs(uploads_dir, exist_ok=True)
    
    safe_filename = f"receipt_{uuid.uuid4().hex[:12]}{ext}"
    dest_path = os.path.join(uploads_dir, safe_filename)
    
    with open(dest_path, "wb") as buffer:
        shutil.copyfileobj(file.file, buffer)
        
    relative_url = f"/uploads/ledger_receipts/{safe_filename}"
    return {
        "status": "success",
        "url": relative_url,
        "filename": safe_filename,
        "original_filename": file.filename
    }
