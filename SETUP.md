# ApexDesk - Project Setup Guide

Complete guide to set up and run both the **FastAPI Backend** and the **Flutter Frontend**.

---

## 🚀 Quick Setup (One-Click)

On Windows, simply double-click or run:
```bash
setup.bat
```
This script will automatically:
1. Create the Python virtual environment (`backend_python/venv`).
2. Install all backend dependencies (FastAPI, Uvicorn standard, SQLAlchemy, etc.).
3. Generate `.env` from `.env.example` (if not present).
4. Run `flutter pub get` for the frontend.

---

## 📋 Manual Setup

### 1. Prerequisites
- **Python 3.10+ / 3.12+ / 3.13+** (Added to PATH)
- **PostgreSQL 14+**
- **Flutter SDK 3.x+**

---

### 2. Database Setup (PostgreSQL)
1. Open pgAdmin or `psql` and create the database:
   ```sql
   CREATE DATABASE apexdesk;
   ```
2. Verify PostgreSQL service is running on port `5432`.

---

### 3. Backend Setup (`backend_python`)
1. Open terminal in the `backend_python` directory:
   ```bash
   cd backend_python
   ```
2. Create and activate a virtual environment:
   ```bash
   python -m venv venv
   # On Windows:
   .\venv\Scripts\activate
   # On Linux/macOS:
   source venv/bin/activate
   ```
3. Install required packages:
   ```bash
   pip install --upgrade pip
   pip install -r requirements.txt
   pip install "uvicorn[standard]" websockets
   ```
4. Configure `.env` file (`backend_python/.env`):
   ```env
   DATABASE_URL=postgresql+psycopg://postgres:YOUR_PASSWORD@127.0.0.1:5432/apexdesk
   JWT_SECRET_KEY=my_super_secret_jwt_key_for_development
   JWT_ALGORITHM=HS256

   SMTP_HOST=smtp.gmail.com
   SMTP_PORT=587
   SMTP_USERNAME=your_email@gmail.com
   SMTP_PASSWORD=your_app_password
   SMTP_FROM_EMAIL=your_email@gmail.com

   ADMIN_EMAIL=admin@apexdesk.com
   ADMIN_PASSWORD=Admin@ApexDesk2026
   ```

5. **Start the Backend Server:**
   ```bash
   uvicorn main:app --reload --host 127.0.0.1 --port 8000
   ```
   * Or simply double-click `start_backend.bat`.
   * **Swagger API Docs:** [http://127.0.0.1:8000/docs](http://127.0.0.1:8000/docs)

---

### 4. Frontend Setup (Flutter)
1. In the project root directory:
   ```bash
   flutter pub get
   ```
2. Run the application (Windows Desktop / Web / Mobile):
   ```bash
   flutter run -d windows
   ```
