import sys
import numpy
import PIL
import cv2
import fitz # PyMuPDF
import rapidfuzz
import pyodbc
import pytesseract
import fastapi
import sqlalchemy
from sqlalchemy import create_engine
import os
from dotenv import load_dotenv

print(f'Python version: {sys.version}')

load_dotenv()
db_url = os.getenv('DATABASE_URL')
if not db_url:
    print('ERROR: DATABASE_URL not found in environment')
else:
    try:
        engine = create_engine(db_url)
        with engine.connect() as conn:
            print('PostgreSQL Connectivity: SUCCESS')
    except Exception as e:
        print(f'PostgreSQL Connectivity: FAILED - {e}')

print('Imports and DB test completed successfully.')
