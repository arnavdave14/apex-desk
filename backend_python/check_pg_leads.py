import sqlalchemy
from sqlalchemy import create_engine, text

pg_url = 'postgresql+psycopg://postgres:ERP%4012345@127.0.0.1:5432/apexdesk'
engine = create_engine(pg_url)

with engine.connect() as conn:
    result = conn.execute(text('SELECT id, customer_name, company_name, subject, status, created_at FROM inquiries'))
    leads = result.fetchall()
    print('PostgreSQL leads:')
    for lead in leads:
        print(lead)
