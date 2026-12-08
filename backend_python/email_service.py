import os
import smtplib
import socket
import ssl
import time
from datetime import datetime
from email.mime.text import MIMEText
from email.mime.multipart import MIMEMultipart
from email.utils import formatdate, make_msgid
from dotenv import load_dotenv

def _get_env_config():
    # Reload .env on each send so any password or config updates take effect immediately
    env_path = os.path.join(os.path.dirname(__file__), ".env")
    if os.path.exists(env_path):
        load_dotenv(env_path, override=True)
    else:
        load_dotenv(override=True)

    smtp_host = os.getenv("SMTP_HOST", "smtp.gmail.com")
    smtp_port = os.getenv("SMTP_PORT", "587")
    smtp_username = (os.getenv("SMTP_USERNAME") or os.getenv("SMTP_USER") or "").strip().strip('"').strip("'")
    smtp_password = os.getenv("SMTP_PASSWORD") or os.getenv("SMTP_PASS")
    if smtp_password:
        smtp_password = smtp_password.strip().strip('"').strip("'").replace(" ", "")
    smtp_from = os.getenv("EMAILS_FROM_EMAIL") or os.getenv("SMTP_FROM_EMAIL") or smtp_username
    from_name = os.getenv("EMAILS_FROM_NAME") or os.getenv("SMTP_FROM_NAME") or "Weighment"
    smtp_use_tls = os.getenv("SMTP_USE_TLS", "true").lower() == "true"
    return smtp_host, smtp_port, smtp_username, smtp_password, smtp_from, from_name, smtp_use_tls

def _send_email_smtp(to_email: str, subject: str, body_text: str, body_html: str = None):
    smtp_host, smtp_port, smtp_username, smtp_password, smtp_from, from_name, smtp_use_tls = _get_env_config()

    if not smtp_host or not smtp_port or not smtp_username or not smtp_password or "your_email" in str(smtp_username):
        print("\n========================================================")
        print(f"[DEV EMAIL SIMULATOR] To: {to_email}")
        print(f"Subject: {subject}")
        print("--------------------------------------------------------")
        print(body_text.strip())
        print("========================================================\n")
        return

    msg = MIMEMultipart("alternative")
    msg["From"] = f"{from_name} <{smtp_from}>"
    msg["To"] = to_email
    msg["Subject"] = subject
    msg["Date"] = formatdate(localtime=True)
    msg["Message-ID"] = make_msgid(domain="apexdesk.app")
    msg["X-Priority"] = "1"
    msg["Importance"] = "High"
    msg["Priority"] = "urgent"

    # Attach Plain text part
    msg.attach(MIMEText(body_text, "plain", "utf-8"))

    # Attach HTML part if provided
    if body_html:
        msg.attach(MIMEText(body_html, "html", "utf-8"))

    last_err = None
    ssl_ctx = ssl.create_default_context()

    class _IPv4SMTP(smtplib.SMTP):
        def _get_socket(self, host, port, timeout):
            ipv4 = socket.getaddrinfo(host, port, socket.AF_INET, socket.SOCK_STREAM)[0][4][0]
            return socket.create_connection((ipv4, port), timeout, self.source_address)

    class _IPv4SMTP_SSL(smtplib.SMTP_SSL):
        def _get_socket(self, host, port, timeout):
            ipv4 = socket.getaddrinfo(host, port, socket.AF_INET, socket.SOCK_STREAM)[0][4][0]
            new_socket = socket.create_connection((ipv4, port), timeout, self.source_address)
            return self.context.wrap_socket(new_socket, server_hostname=self._host)

    attempts = [
        (str(smtp_port), smtp_use_tls),
        ("465" if str(smtp_port) != "465" else "587", True),
    ]
    for idx, (port_str, use_tls) in enumerate(attempts):
        try:
            if port_str == "465":
                server = _IPv4SMTP_SSL(smtp_host, 465, timeout=12, context=ssl_ctx)
                server.ehlo()
                server.login(smtp_username, smtp_password)
                server.send_message(msg)
                server.quit()
            else:
                server = _IPv4SMTP(smtp_host, int(port_str), timeout=12)
                server.ehlo()
                if use_tls:
                    server.starttls(context=ssl_ctx)
                    server.ehlo()
                server.login(smtp_username, smtp_password)
                server.send_message(msg)
                server.quit()
            print(f"[SMTP SUCCESS] Dispatched email to {to_email} with subject: {subject}", flush=True)
            return
        except Exception as e:
            last_err = e
            print(f"[SMTP ATTEMPT {idx + 1} FAILED] port={port_str}: {repr(e)}", flush=True)
            if idx < len(attempts) - 1:
                time.sleep(0.5)

    print("\n========================================================")
    print(f"[SMTP FAIL - DEV FALLBACK SIMULATOR] To: {to_email}")
    print(f"Subject: {subject}")
    print(f"SMTP Error: {last_err}")
    print("--------------------------------------------------------")
    print(body_text.strip())
    print("========================================================\n")

def send_otp_email(to_email: str, otp: str, otp_type: str = "LOGIN"):
    type_display = "Login Verification" if "LOGIN" in otp_type.upper() else "Password Reset"
    time_str = datetime.now().strftime("%I:%M:%S %p")
    
    # Adding timestamp and OTP into Subject ensures Gmail will NEVER thread/collapse it
    # into an old conversation. It arrives as a brand-new notification instantly.
    subject = f"ApexDesk {type_display} OTP [{otp}] ({time_str})"
    
    body_text = f"""Hello,

Your ApexDesk verification code for {type_display.lower()} is:

{otp}

This OTP is valid for 5 minutes. (Requested at {time_str})

If you did not request this code, please ignore this email or contact security immediately.

Regards,
ApexDesk Team
"""

    body_html = f"""<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <title>{subject}</title>
</head>
<body style="font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif; background-color: #f4f6f8; margin: 0; padding: 24px;">
  <table width="100%" border="0" cellspacing="0" cellpadding="0" style="max-width: 520px; margin: 0 auto; background-color: #ffffff; border-radius: 16px; overflow: hidden; box-shadow: 0 4px 12px rgba(0,0,0,0.08); border: 1px solid #e2e8f0;">
    <tr>
      <td style="padding: 28px 32px; background: linear-gradient(135deg, #1e3a8a, #3b82f6); text-align: center;">
        <h1 style="color: #ffffff; margin: 0; font-size: 24px; font-weight: 700; letter-spacing: -0.5px;">ApexDesk Security</h1>
      </td>
    </tr>
    <tr>
      <td style="padding: 32px;">
        <p style="font-size: 15px; color: #334155; margin-top: 0;">Hello,</p>
        <p style="font-size: 15px; color: #334155; line-height: 1.5;">Use the one-time verification code below for <strong>{type_display.lower()}</strong>:</p>
        
        <div style="text-align: center; margin: 28px 0;">
          <div style="display: inline-block; background-color: #f8fafc; border: 2px dashed #3b82f6; border-radius: 12px; padding: 16px 36px;">
            <span style="font-size: 34px; font-weight: 800; letter-spacing: 8px; color: #1e3a8a; font-family: monospace;">{otp}</span>
          </div>
          <p style="color: #64748b; font-size: 13px; margin-top: 10px;">Requested at {time_str} &bull; Valid for 5 minutes</p>
        </div>

        <p style="font-size: 13px; color: #94a3b8; line-height: 1.5; margin-bottom: 0;">
          If you did not request this OTP, please ignore this email or review your account activity.
        </p>
      </td>
    </tr>
    <tr>
      <td style="background-color: #f8fafc; padding: 16px 32px; text-align: center; border-top: 1px solid #e2e8f0;">
        <p style="font-size: 12px; color: #94a3b8; margin: 0;">&copy; {datetime.now().year} ApexDesk. All rights reserved.</p>
      </td>
    </tr>
  </table>
</body>
</html>"""

    # Record latest OTP to disk as immediate backup
    try:
        latest_file = os.path.join(os.path.dirname(__file__), "latest_otp.txt")
        with open(latest_file, "w") as f:
            f.write(f"Timestamp: {datetime.now()}\nEmail: {to_email}\nOTP Code: {otp}\nType: {otp_type}\n")
    except Exception:
        pass

    _send_email_smtp(to_email, subject, body_text, body_html)

def send_employee_invite_email(to_email: str, name: str, employee_id: str, temp_password: str):
    subject = "Welcome to ApexDesk - Your Account Credentials"
    body_text = f"""Hello {name},

Welcome to ApexDesk! An employee account has been created for you.

Your login details:
- Employee ID: {employee_id}
- Email: {to_email}
- Temporary Password: {temp_password}

Please log in using your email and temporary password. Upon your first login, you will be required to set a permanent password.

Regards,
ApexDesk Administrator
"""
    _send_email_smtp(to_email, subject, body_text)

