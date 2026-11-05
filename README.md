# ApexDesk — Office & Workspace Management System

[![Flutter](https://img.shields.io/badge/Frontend-Flutter_3.x-02569B?style=for-the-badge&logo=flutter)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Language-Dart_3.0-0175C2?style=for-the-badge&logo=dart)](https://dart.dev)
[![FastAPI](https://img.shields.io/badge/Backend-FastAPI_0.141.1-009688?style=for-the-badge&logo=fastapi)](https://fastapi.tiangolo.com)
[![Python](https://img.shields.io/badge/Language-Python_3.11-3776AB?style=for-the-badge&logo=python)](https://www.python.org)
[![PostgreSQL](https://img.shields.io/badge/Database-PostgreSQL-4169E1?style=for-the-badge&logo=postgresql)](https://www.postgresql.org)
[![Riverpod](https://img.shields.io/badge/State-Riverpod_3.3-000000?style=for-the-badge)](https://riverpod.dev)

---

## Overview

**ApexDesk** (Project Office) is an office and workspace management application designed for tracking employee attendance, managing daily tasks, monitoring project execution, handling documents, tracking CRM leads, managing financial ledgers, and providing role-based user portals. The application consists of a cross-platform **Flutter** desktop/web frontend and a **Python FastAPI** backend REST API server.

---

## Features

### 🔐 Authentication & Access Control
* **Role-Based Authentication**: Authentication for **Admin** and **Employee** roles using OAuth2 JWT Bearer tokens and bcrypt password hashing.
* **OTP Verification**: Email OTP verification endpoints for login verification and password reset flows.
* **Password Setup & Activation**: First-time password creation screens for newly added employees.

### ⏱️ Attendance & Time Tracking
* **Clock-In / Clock-Out**: Live worked time tracking with automated status pill updates (**Active** when clocked in today, **Inactive** when not clocked in, and **On Leave** when on approved leave).
* **Work Mode Tagging**: Support for **OFFICE** and **WFH** (Work From Home) work modes during clock-in.
* **Multi-Session Support**: Punch-in and punch-out handling across multiple sessions in a single day without resetting accumulated hours.
* **Regularization & WFH Requests**: Attendance correction submission, approval/rejection workflows, and request deletion capabilities.
* **Late & Overtime Calculation**: Configurable target hours (Full-time 8h, Part-time 4h) with late arrival and overtime minute tracking.

### 👥 Employee Management
* **Directory Views**: Switchable Grid and Data Table layouts with real-time department filtering, search, and status chips.
* **Initial Avatars**: Dynamic gradient fallback avatars generated from employee initials.
* **Profile Management**: Profile views displaying designation, department, contact information, salary, and join date.
* **CRUD Operations**: Admin functionality to add, edit, or delete employee records.

### 📋 Today's Tasks & Role Delegation
* **Date Navigation**: Day-by-day task switching using a date picker banner and quick "Today" navigation.
* **Incomplete Carry-Over**: Unfinished past tasks automatically surface in a dedicated "Carry-Over" section.
* **Role-Aware Assignment**: Admins can assign tasks to team members with delegation timestamps (`assigned_at`), while Employees manage personal task lists.
* **Optimistic State Management**: State updates powered by Flutter Riverpod with backend synchronization and automatic state rollback on failure.
* **Soft Deletion & Restore**: Soft deletion (`is_deleted=True`) with snackbar "Undo" restoration.

### 📁 Document Management System (DMS)
* **File Uploads**: Single and batch file upload support with category classification and tag assignment.
* **Project Documents**: Linking uploaded documents directly to specific client projects.
* **Document Security**: Password-protected document section login.

### 💼 Project & Task Execution
* **Project Management**: Project overview screens displaying budget, milestone completion, team members, and sub-task checklists.
* **Project Chat**: Real-time project messaging using WebSockets (`web_socket_channel` / `ws_manager.py`).

### 🎯 Leads & CRM
* **Pipeline Tracking**: Sales lead pipeline management from initial contact through negotiation to closing.
* **Lead Conversion**: Functionality to convert qualified leads into active projects.

### 💰 Accounting & Invoicing
* **Billing & Quotations**: Creation of performance invoices, quotations, and client payment entries.
* **Financial Ledger**: Account transaction ledger displaying credit/debit totals and balance history.

### 📊 Reports & Analytics
* **CSV & PDF Export**: Exporting attendance history to CSV files (`csv`) and generating PDF documents (`pdf` / `printing`).
* **Visual Charts**: Attendance and performance visualization charts powered by `fl_chart`.

---

## Technology Stack

### Frontend (Flutter)
| Library / Framework | Version / Constraint | Purpose |
| :--- | :--- | :--- |
| **Flutter SDK** | `>=3.0.0 <4.0.0` | Cross-platform UI Framework (Windows Desktop & Web) |
| **Dart** | `>=3.0.0` | Programming Language |
| **flutter_riverpod** | `^3.3.2` | State Management & Provider Injection |
| **go_router** | `^17.3.0` | Declarative Route Navigation |
| **fl_chart** | `^1.2.0` | Charting & Data Visualization |
| **lucide_icons_flutter** | `^3.1.14+2` | UI Icon Package |
| **pdf** / **printing** | `^3.13.0` / `^5.15.0` | PDF Generation & Print Services |
| **csv** | `^8.0.0` | CSV File Export |
| **web_socket_channel** | `^3.0.3` | WebSocket Client Connection |
| **window_manager** | `^0.5.2` | Native Window Controls on Windows |

### Backend (Python FastAPI)
| Dependency | Version | Purpose |
| :--- | :--- | :--- |
| **FastAPI** | `0.141.1` | ASGI Web API Framework |
| **Uvicorn** | `0.52.4` | ASGI Web Server |
| **SQLAlchemy** | `2.0.52` | Database ORM |
| **psycopg[binary]** | `3.3.5` | PostgreSQL Database Driver |
| **passlib[bcrypt]** / **bcrypt** | `1.7.4` / `3.2.2` | Password Hashing |
| **python-jose** | `3.5.0` | JWT Token Management |
| **python-dotenv** | `1.2.3` | Environment Configuration |
| **PyMuPDF** / **Pillow** | `1.28.2` / `12.3.0` | Document and Image Processing |

---

## System Architecture

ApexDesk uses a client-server architecture. The Flutter frontend communicates with the Python FastAPI backend using HTTP REST endpoints for data operations and WebSockets for real-time messaging. The backend interfaces with PostgreSQL (or SQLite as a fallback database).

```mermaid
graph TD
    User([User - Admin / Employee]) -->|Interacts with UI| FlutterApp["Flutter Frontend (Desktop / Web)"]
    
    subgraph Frontend Architecture
        FlutterApp --> GoRouter["GoRouter Engine"]
        GoRouter --> Screens["Admin & Employee Views"]
        Screens --> Riverpod["Riverpod Notifiers & State"]
        Riverpod --> HTTPRepo["HTTP Repositories & Services"]
    end

    HTTPRepo -->|REST API HTTP/HTTPS| FastAPI["FastAPI Backend (Python)"]
    Riverpod -->|WebSocket Connection| WSManager["WebSocket Manager"]
    WSManager <--> FastAPI

    subgraph Backend Architecture
        FastAPI --> AuthGuard["JWT OAuth2 Bearer Auth"]
        AuthGuard --> Routers["API Routers (Attendance, Core, Docs, Ledger)"]
        Routers --> SQLAlchemyORM["SQLAlchemy 2.0 ORM"]
    end

    SQLAlchemyORM -->|Psycopg / SQLite Driver| DB[("PostgreSQL / SQLite Database")]
```

---

## Project Structure

```text
project_office/
├── backend_python/                 # Python FastAPI Backend
│   ├── alembic/                    # Alembic Database Migration Scripts
│   ├── routers/                    # FastAPI Endpoint Routers
│   │   ├── attendance.py           # Attendance, Punch-in/out, WFH & Corrections
│   │   ├── core_modules.py         # Employees, Tasks, Projects & Leads
│   │   ├── documents.py            # Document Management System (DMS)
│   │   └── ledger.py               # Invoices, Quotations & Accounting Ledger
│   ├── database.py                 # SQLAlchemy DB Connection & SQLite Fallback
│   ├── models.py                   # SQLAlchemy ORM Models
│   ├── schemas.py                  # Pydantic Schemas
│   ├── security.py                 # Password Hashing & JWT Helpers
│   ├── main.py                     # FastAPI Application Entrypoint
│   ├── requirements.txt            # Python Backend Requirements
│   └── .env.example                # Environment Variable Template
├── lib/                            # Flutter Frontend Source Code
│   ├── models/                     # Data Models (Employee, Attendance, TodayTask)
│   ├── providers/                  # Riverpod Notifiers & State Providers
│   ├── repositories/               # Repository Layer for API Communication
│   ├── screens/                    # View Screens
│   │   ├── admin/                  # Admin Dashboard & Management Screens
│   │   ├── employee/               # Employee Portal Screens
│   │   ├── auth/                   # Login, Activation & Password Reset Screens
│   │   └── shared/                 # Shared Views (Project Documents)
│   ├── services/                   # Service Layer (Attendance, Auth, Engine)
│   ├── theme/                      # Color Palette & Styling Tokens
│   ├── widgets/                    # Reusable Custom Components
│   └── main.dart                   # Flutter Application Entrypoint
├── test/                           # Flutter Unit & Widget Tests (44 Test Files)
├── assets/                         # Application Images & Fonts
├── pubspec.yaml                    # Flutter Project Configuration
├── SETUP.md                        # Setup Instructions Document
└── README.md                       # Project Overview Documentation
```

---

## Installation & Setup

### Prerequisites
* **Flutter SDK**: `>=3.0.0` installed and available in PATH.
* **Python**: `3.11+` installed.
* **PostgreSQL** *(Optional)*: Running PostgreSQL instance (or SQLite local database fallback).

---

### 1. Backend Setup

1. Open a terminal and navigate to the backend directory:
   ```bash
   cd backend_python
   ```

2. Create and activate a Python virtual environment:
   * **Windows (PowerShell)**:
     ```powershell
     python -m venv .venv
     .\.venv\Scripts\Activate.ps1
     ```
   * **Linux / macOS**:
     ```bash
     python3 -m venv .venv
     source .venv/bin/activate
     ```

3. Install required Python packages:
   ```bash
   pip install -r requirements.txt
   ```

4. Create an `.env` file from `.env.example`:
   ```bash
   cp .env.example .env
   ```

5. Run the FastAPI development server:
   ```bash
   python main.py
   ```
   > The API server starts at `http://127.0.0.1:8000`. Swagger API documentation is accessible at `http://127.0.0.1:8000/docs`.

---

### 2. Frontend Setup

1. Navigate to the project root directory:
   ```bash
   cd ..
   ```

2. Fetch Flutter dependencies:
   ```bash
   flutter pub get
   ```

3. Run the Flutter application:
   * **Windows Desktop**:
     ```bash
     flutter run -d windows
     ```
   * **Web (Chrome)**:
     ```bash
     flutter run -d chrome
     ```

---

## Environment Variables

Configure backend environment variables in `backend_python/.env`. The available variables template in `backend_python/.env.example` includes:

```ini
# Database Connection URL (PostgreSQL)
DATABASE_URL=postgresql+psycopg://username:password@localhost:5432/apexdesk

# Security & Authentication
JWT_SECRET_KEY=your-jwt-secret-key
JWT_ALGORITHM=HS256

# SMTP Configuration (Optional Email Delivery)
SMTP_HOST=smtp.example.com
SMTP_PORT=587
SMTP_USERNAME=your-smtp-username
SMTP_PASSWORD=your-smtp-password
SMTP_USE_TLS=true

# Default Initial Admin Account Setup
ADMIN_EMAIL=admin@example.com
ADMIN_PASSWORD=your-secure-admin-password
```

---

## API Documentation Summary

Interactive API documentation is generated by OpenAPI / Swagger at `http://127.0.0.1:8000/docs`.

### Key Endpoints

#### Authentication (`/auth`)
* `POST /auth/admin/login`: Authenticate admin user, returns JWT access token.
* `POST /auth/employee/login`: Authenticate employee user, returns JWT access token.
* `POST /auth/verify-login-otp`: Verify email OTP code for login.

#### Attendance (`/attendance`)
* `POST /attendance/punch-in`: Record clock-in session with work mode (`OFFICE` / `WFH`).
* `POST /attendance/punch-out`: Record clock-out session and calculate worked duration.
* `GET /attendance/dashboard`: Fetch month summary, today's punch state, and attendance history.
* `POST /attendance/corrections`: Submit an attendance regularization request.
* `DELETE /attendance/corrections/{id}`: Delete a pending regularization request.
* `POST /attendance/wfh-requests`: Submit a Work From Home request.
* `DELETE /attendance/wfh-requests/{id}`: Delete a pending WFH request.

#### Task Management (`/api/v1/tasks`)
* `GET /api/v1/tasks/today`: Fetch tasks for a specified date and incomplete carry-over tasks.
* `POST /api/v1/tasks`: Create a task with optional team member assignment (`assigned_to`).
* `PUT /api/v1/tasks/{id}`: Update task properties, status (`pending`, `in_progress`, `completed`), or priority.
* `DELETE /api/v1/tasks/{id}`: Soft-delete a task (`is_deleted=True`).
* `POST /api/v1/tasks/{id}/restore`: Restore a soft-deleted task.

#### Employees (`/employees` & `/auth/employees`)
* `GET /employees`: Retrieve list of all employees.
* `POST /auth/employees`: Admin endpoint to register a new employee.
* `DELETE /employees/{id}`: Delete an employee record.

---

## Authentication & Authorization

* **Tokens**: OAuth2 Bearer Tokens (JSON Web Tokens) encoding user ID, email, role (`Admin` or `Employee`), and expiration timestamp.
* **Passwords**: Passwords hashed using `bcrypt` via `passlib`.
* **Role Permissions**:
  * **Admin**: Access to employee management, full task delegation, leave approvals, financial ledgers, and system settings.
  * **Employee**: Access restricted to personal attendance tracking, assigned tasks, project checklists, document access, and self profile details.

---

## Database Schema Overview

* **Engine**: PostgreSQL via `psycopg` driver (with SQLite fallback via `apexdesk.db` / `app.db`).
* **ORM**: SQLAlchemy 2.0.

### Main Data Models (`backend_python/models.py`)
* `users`: User identity, hashed passwords, roles (`Admin`, `Employee`), department, designation, salary, and status.
* `attendance_records`: Punch-in/out timestamps, working hours, late minutes, overtime minutes, and work mode.
* `attendance_corrections` & `wfh_requests`: Requests for attendance regularizations and WFH approvals.
* `today_tasks`: Task records with priority (`Low`, `Medium`, `High`), status, due date, assignee metadata, and soft-delete flags.
* `projects` & `project_tasks`: Project metadata, assigned team members, budget, and sub-task checklists.
* `documents`: DMS file metadata, categories, tags, and project associations.
* `leads`: CRM sales pipeline lead tracking.
* `invoices`, `quotations`, `payments`, `ledger`: Financial billing records and transaction ledger entries.

---

## Screenshots & Architecture Figures

The repository includes visual architecture and workflow diagrams:

* **System Architecture**:  
  ![System Architecture](fig1_architecture.png)

* **Workflow Diagram**:  
  ![Workflow Diagram](fig2_workflow.png)

* **Performance Overview**:  
  ![Performance Summary](fig3_performance.png)

---

## Testing

### Frontend Tests
The `test/` directory contains **44 test files** covering Flutter widgets, state providers, and domain model logic.

Run Flutter test suite:
```bash
flutter test
```

Run static analysis:
```bash
dart analyze
```

### Backend Tests
The `backend_python/` directory contains test files for authentication, task handling, document services, and chat modules.

Run backend tests using Pytest:
```bash
cd backend_python
pytest
```

---

## Build & Deployment

### Windows Release Build
```bash
flutter build windows --release
```
Output directory: `build/windows/x64/runner/Release/`

### Web Release Build
```bash
flutter build web --release
```
Output directory: `build/web/`

### Backend Production Server
Run Uvicorn with multiple workers behind a reverse proxy (e.g., Nginx):
```bash
uvicorn main:app --host 0.0.0.0 --port 8000 --workers 4
```

---

## Troubleshooting

1. **Database Connection Error**:
   * Confirm PostgreSQL is running on port `5432` or verify `.env` configuration. If PostgreSQL is unavailable, SQLite fallback will initialize.
2. **Flutter Windows Desktop Build Issue**:
   * Ensure C++ Desktop Development workload is installed in Visual Studio Installer.
3. **CORS Errors**:
   * Ensure origin URLs in `backend_python/main.py` include your local frontend client port (`http://localhost:*`).

---

## Security Notes

* **Environment Isolation**: Database credentials and JWT secret keys are loaded from environment variables (`.env`).
* **Password Security**: Passwords stored as `bcrypt` hashes.
* **Authorization Checks**: Route handlers inspect JWT claims for role verification before returning sensitive data.

---

## Future Improvements

* Mobile push notifications (FCM integration).
* Biometric hardware SDK integration for automated physical office attendance.

---

## License

All rights reserved. Property of **ApexDesk Workspace Management System**.
