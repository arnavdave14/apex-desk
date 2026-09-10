from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy.orm import Session
from sqlalchemy import func
from typing import List
import models, schemas, database
from security import get_current_user

router = APIRouter(
    prefix="/api/ledger",
    tags=["Ledger"]
)

@router.post("/parties", response_model=schemas.PartyResponse)
def create_party(party: schemas.PartyCreate, db: Session = Depends(database.get_db), current_user: models.User = Depends(get_current_user)):
    db_party = models.Party(
        name=party.name,
        phone=party.phone
    )
    db.add(db_party)
    db.commit()
    db.refresh(db_party)
    
    # Newly created party will have 0 balance
    party_response = schemas.PartyResponse.model_validate(db_party)
    party_response.balance = 0.0
    return party_response

@router.get("/parties", response_model=List[schemas.PartyResponse])
def get_parties(db: Session = Depends(database.get_db), current_user: models.User = Depends(get_current_user)):
    parties = db.query(models.Party).all()
    
    response_list = []
    for p in parties:
        # Calculate balance: GAVE increases balance, GOT decreases balance
        gave_total = db.query(func.sum(models.LedgerTransaction.amount)).filter(
            models.LedgerTransaction.party_id == p.id,
            models.LedgerTransaction.type == 'GAVE'
        ).scalar() or 0.0
        
        got_total = db.query(func.sum(models.LedgerTransaction.amount)).filter(
            models.LedgerTransaction.party_id == p.id,
            models.LedgerTransaction.type == 'GOT'
        ).scalar() or 0.0
        
        p_res = schemas.PartyResponse.model_validate(p)
        p_res.balance = gave_total - got_total
        response_list.append(p_res)
        
    return response_list

@router.put("/parties/{party_id}", response_model=schemas.PartyResponse)
def update_party(party_id: int, party_update: schemas.PartyUpdate, db: Session = Depends(database.get_db), current_user: models.User = Depends(get_current_user)):
    db_party = db.query(models.Party).filter(models.Party.id == party_id).first()
    if not db_party:
        raise HTTPException(status_code=404, detail="Party not found")
        
    if party_update.name is not None:
        db_party.name = party_update.name
    if party_update.phone is not None:
        db_party.phone = party_update.phone
        
    db.commit()
    db.refresh(db_party)
    
    # Calculate balance
    gave_total = db.query(func.sum(models.LedgerTransaction.amount)).filter(models.LedgerTransaction.party_id == party_id, models.LedgerTransaction.type == 'GAVE').scalar() or 0.0
    got_total = db.query(func.sum(models.LedgerTransaction.amount)).filter(models.LedgerTransaction.party_id == party_id, models.LedgerTransaction.type == 'GOT').scalar() or 0.0
    
    p_res = schemas.PartyResponse.model_validate(db_party)
    p_res.balance = gave_total - got_total
    return p_res

@router.delete("/parties/{party_id}")
def delete_party(party_id: int, db: Session = Depends(database.get_db), current_user: models.User = Depends(get_current_user)):
    db_party = db.query(models.Party).filter(models.Party.id == party_id).first()
    if not db_party:
        raise HTTPException(status_code=404, detail="Party not found")
    
    db.delete(db_party)
    db.commit()
    return {"status": "success", "message": "Party and its transactions deleted"}

@router.get("/parties/{party_id}/transactions", response_model=List[schemas.LedgerTransactionResponse])
def get_party_transactions(party_id: int, db: Session = Depends(database.get_db), current_user: models.User = Depends(get_current_user)):
    transactions = db.query(models.LedgerTransaction).filter(models.LedgerTransaction.party_id == party_id).order_by(models.LedgerTransaction.transaction_date.desc()).all()
    return transactions

@router.post("/parties/{party_id}/transactions", response_model=schemas.LedgerTransactionResponse)
def create_transaction(party_id: int, transaction: schemas.LedgerTransactionCreate, db: Session = Depends(database.get_db), current_user: models.User = Depends(get_current_user)):
    db_party = db.query(models.Party).filter(models.Party.id == party_id).first()
    if not db_party:
        raise HTTPException(status_code=404, detail="Party not found")
        
    if transaction.type not in ['GAVE', 'GOT']:
        raise HTTPException(status_code=400, detail="Invalid transaction type. Must be GAVE or GOT.")
        
    db_txn = models.LedgerTransaction(
        party_id=party_id,
        type=transaction.type,
        amount=transaction.amount,
        description=transaction.description,
        attachment_url=transaction.attachment_url,
        transaction_date=transaction.transaction_date
    )
    db.add(db_txn)
    db.commit()
    db.refresh(db_txn)
    
    return db_txn

@router.put("/transactions/{transaction_id}", response_model=schemas.LedgerTransactionResponse)
def update_transaction(transaction_id: int, txn_update: schemas.LedgerTransactionUpdate, db: Session = Depends(database.get_db), current_user: models.User = Depends(get_current_user)):
    db_txn = db.query(models.LedgerTransaction).filter(models.LedgerTransaction.id == transaction_id).first()
    if not db_txn:
        raise HTTPException(status_code=404, detail="Transaction not found")
        
    if txn_update.type is not None:
        if txn_update.type not in ['GAVE', 'GOT']:
            raise HTTPException(status_code=400, detail="Invalid transaction type. Must be GAVE or GOT.")
        db_txn.type = txn_update.type
        
    if txn_update.amount is not None:
        db_txn.amount = txn_update.amount
    if txn_update.description is not None:
        db_txn.description = txn_update.description
    if txn_update.attachment_url is not None:
        db_txn.attachment_url = txn_update.attachment_url
    if txn_update.transaction_date is not None:
        db_txn.transaction_date = txn_update.transaction_date
        
    db.commit()
    db.refresh(db_txn)
    return db_txn

@router.delete("/transactions/{transaction_id}")
def delete_transaction(transaction_id: int, db: Session = Depends(database.get_db), current_user: models.User = Depends(get_current_user)):
    db_txn = db.query(models.LedgerTransaction).filter(models.LedgerTransaction.id == transaction_id).first()
    if not db_txn:
        raise HTTPException(status_code=404, detail="Transaction not found")
        
    db.delete(db_txn)
    db.commit()
    return {"status": "success", "message": "Transaction deleted"}
