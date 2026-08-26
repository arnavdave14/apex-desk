# 🚀 AWS Cloud Deployment Guide for ApexDesk

This guide explains how to deploy the **ApexDesk Backend (FastAPI)** and **PostgreSQL Database** on **Amazon Web Services (AWS)** using standard, battle-tested methods.

---

## 🏗️ Architecture Options on AWS

### Option 1: AWS EC2 with Docker Compose (Recommended for Simplicity & Budget)
- **Services Used:** 1x EC2 Instance (`t3.small` or `t3.medium` with Ubuntu 24.04 LTS), Elastic IP, Let's Encrypt SSL.
- **Cost:** ~$10 - $15 / month (or Free Tier eligible with `t2.micro` / `t3.micro`).
- **Setup Time:** ~10 minutes.

### Option 2: AWS ECS (Fargate) + AWS RDS PostgreSQL (Enterprise Grade)
- **Services Used:** AWS ECS (Fargate Container), AWS RDS (PostgreSQL Managed Instance), Application Load Balancer (ALB) with AWS ACM SSL Certificate.
- **Cost:** ~$35 - $60 / month.

---

## 📋 Step-by-Step Deployment on AWS EC2 (Option 1)

### 1. Launch an EC2 Instance
1. Go to **AWS Management Console** ➡️ **EC2** ➡️ **Launch Instance**.
2. **Name:** `ApexDesk-Server`
3. **OS:** `Ubuntu Server 24.04 LTS (HVM), SSD Volume Type` (64-bit x86).
4. **Instance Type:** `t3.small` (2 vCPU, 2 GB RAM) or `t3.medium`.
5. **Key Pair:** Create or select your `.pem` key pair.
6. **Network Settings (Security Group):**
   - Allow **SSH** (`Port 22`) from your IP.
   - Allow **HTTP** (`Port 80`) from Anywhere (`0.0.0.0/0`).
   - Allow **HTTPS** (`Port 443`) from Anywhere (`0.0.0.0/0`).
   - Allow **Custom TCP** (`Port 8000`) for API testing.
7. **Storage:** 20 GB gp3 SSD.
8. Click **Launch Instance**.

---

### 2. Connect to EC2 & Install Docker
Connect via SSH:
```bash
ssh -i "your-key.pem" ubuntu@<YOUR-EC2-PUBLIC-IP>
```

Install Docker & Docker Compose:
```bash
# Update packages
sudo apt update && sudo apt upgrade -y

# Install Docker
sudo apt install -y docker.io docker-compose

# Start and enable Docker
sudo systemctl enable --now docker
sudo usermod -aG docker ubuntu
```

---

### 3. Clone Repository & Start Services
```bash
# Clone your project repository
git clone https://github.com/yourusername/project_office.git
cd project_office/deployment

# Start backend + PostgreSQL with Docker Compose
docker-compose up -d --build

# Check status
docker ps
docker-compose logs -f
```

---

### 4. Setup Domain & Free SSL with Nginx + Certbot (HTTPS)
Install Nginx and Certbot:
```bash
sudo apt install -y nginx certbot python3-certbot-nginx
```

Configure Nginx reverse proxy (`/etc/nginx/sites-available/apexdesk`):
```nginx
server {
    server_name api.yourcompany.com;

    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto $scheme;

        # WebSocket support
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
```

Enable site and generate SSL:
```bash
sudo ln -s /etc/nginx/sites-available/apexdesk /etc/nginx/sites-enabled/
sudo nginx -t
sudo systemctl restart nginx

# Get free automated SSL certificate
sudo certbot --nginx -d api.yourcompany.com
```

---

## 📱 Connecting Flutter Client to AWS API
In Flutter:
1. Update `lib/config/api_config.dart`:
```dart
static const String baseUrl = 'https://api.yourcompany.com';
```
2. Build the Windows installer:
```bash
flutter build windows --release
```
