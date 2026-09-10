import sqlite3
import os

db_path = 'apexdesk.db'
if os.path.exists(db_path):
    conn = sqlite3.connect(db_path)
    cursor = conn.cursor()
    cursor.execute("SELECT name FROM sqlite_master WHERE type='table'")
    tables = cursor.fetchall()
    print('SQLite tables:', tables)
    conn.close()
else:
    print('Database does not exist at', db_path)
