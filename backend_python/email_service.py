import os
import smtplib
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart

def _send_email_smtp(to_email: str, subject: str, body: str):
    smtp_host = os.getenv("SMTP_HOST")
    smtp_port = os.getenv("SMTP_PORT")
    smtp_username = os.getenv("SMTP_USERNAME")
    smtp_password = os.getenv("SMTP_PASSWORD")
    smtp_from = os.getenv("SMTP_FROM_EMAIL", smtp_username)
    smtp_use_tls = os.getenv("SMTP_USE_TLS", "true").lower() == "true"

    if not smtp_host or not smtp_port or not smtp_username or not smtp_password or smtp_username == "your_email@gmail.com":
        print("\n========================================================")
        print(f"[DEV EMAIL SIMULATOR] To: {to_email}")
        print(f"Subject: {subject}")
        print("--------------------------------------------------------")
        print(body.strip())
        print("========================================================\n")
        return

    msg = MIMEMultipart()
    msg['From'] = smtp_from
    msg['To'] = to_email
    msg['Subject'] = subject
    msg.attach(MIMEText(body, 'plain'))

    try:
        server = smtplib.SMTP(smtp_host, int(smtp_port), timeout=10)
        if smtp_use_tls:
            server.starttls()
        server.login(smtp_username, smtp_password)
        server.send_message(msg)
        server.quit()
    except Exception as e:
        print(f"SMTP Error: {e}")
        raise Exception("Failed to send email via SMTP.")

def send_otp_email(to_email: str, otp: str, otp_type: str = "LOGIN"):
    type_display = "Login Verification" if "LOGIN" in otp_type.upper() else "Password Reset"
    subject = f"ApexDesk {type_display} OTP Code"
    body = f"""Hello,

Your ApexDesk verification code for {type_display.lower()} is:

{otp}

This OTP is single-use and will expire in 5 minutes.

If you did not request this code, please ignore this email or contact support immediately.

Regards,
ApexDesk Team
"""
    _send_email_smtp(to_email, subject, body)

def send_employee_invite_email(to_email: str, name: str, employee_id: str, temp_password: str):
    subject = "Welcome to ApexDesk - Your Account Credentials"
    body = f"""Hello {name},

Welcome to ApexDesk! An employee account has been created for you.

Your login details:
- Employee ID: {employee_id}
- Email: {to_email}
- Temporary Password: {temp_password}

Please log in using your email and temporary password. Upon your first login, you will be required to set a permanent password.

Regards,
ApexDesk Administrator
"""
    _send_email_smtp(to_email, subject, body)
