# 🚀 ApexDesk Deployment Suite

This folder contains all configuration files and scripts required to deploy the **ApexDesk** system to **Cloud Servers (Render / Railway / AWS)** and create the **Windows Desktop Setup Installer (`.exe`)**.

---

## 📁 Folder Contents

| File | Purpose |
| :--- | :--- |
| **`Dockerfile`** | Multi-stage Docker container packaging Python FastAPI + Tesseract OCR + PyMuPDF + PostgreSQL drivers. |
| **`docker-compose.yml`** | 1-Command local or AWS EC2 production deployment of API + PostgreSQL Database. |
| **`render.yaml`** | 1-Click deployment blueprint for free hosting on Render.com. |
| **`aws_deploy_guide.md`** | Complete, step-by-step production deployment guide for **Amazon Web Services (AWS EC2 / RDS / SSL)**. |
| **`windows_installer.iss`** | Inno Setup configuration script to compile the **Single-File Windows Installer (`ApexDesk_Setup.exe`)**. |

---

## ⚡ Quick 5-Minute Free Cloud Deployment (Render.com)

1. Push your code to **GitHub**.
2. Go to [render.com](https://render.com) and create a free account.
3. Click **New +** ➡️ **Blueprint** ➡️ Connect your GitHub repository.
4. Render will automatically read `deployment/render.yaml` and create:
   - Managed **PostgreSQL Database**
   - **FastAPI Web Service** (e.g. `https://apexdesk-api.onrender.com`)
5. Copy your live API URL (e.g., `https://apexdesk-api.onrender.com`) and update `lib/config/api_config.dart`.

---

## ☁️ Deploying to AWS (Amazon Web Services)

When you are ready to migrate to your office's AWS cloud:
- Open [`aws_deploy_guide.md`](file:///c:/flutterdev/project/project_office/deployment/aws_deploy_guide.md) for complete step-by-step instructions for AWS EC2, Nginx, and SSL setup.

---

## 📦 How to Generate `ApexDesk_Setup.exe` (Windows Installer)

1. Run Flutter release build:
   ```bash
   flutter build windows --release
   ```
2. Open [Inno Setup Compiler](https://jrsoftware.org/isdl.php), open `deployment/windows_installer.iss`, and click **Build / Compile**.
3. Your installer will be generated at:
   `build\installer\ApexDesk_Setup_v1.0.0.exe`
