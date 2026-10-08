import os
import sys
import json
import base64
import uuid
from datetime import datetime, timedelta, timezone
import tkinter as tk
from tkinter import ttk, messagebox, filedialog

from cryptography.hazmat.primitives.asymmetric import padding
from cryptography.hazmat.primitives import hashes, serialization

def get_base_dir():
    if getattr(sys, 'frozen', False):
        return os.path.dirname(sys.executable)
    return os.path.dirname(os.path.abspath(__file__))

class LicenseGeneratorApp:
    def __init__(self, root):
        self.root = root
        self.root.title("ApexDesk Document Section – Admin License Generator")
        self.root.geometry("620x720")
        self.root.resizable(False, False)
        
        self.base_dir = get_base_dir()
        self.priv_key_path = os.path.join(self.base_dir, "private_key.pem")
        self.records_path = os.path.join(self.base_dir, "admin_license_records.json")

        self.generated_key_text = ""
        self.generated_payload_dict = None

        self._style_ui()
        self._build_widgets()
        self._load_private_key()

    def _style_ui(self):
        style = ttk.Style()
        style.theme_use('clam')
        style.configure('TLabel', font=('Segoe UI', 10), foreground='#1E293B')
        style.configure('Header.TLabel', font=('Segoe UI', 15, 'bold'), foreground='#0F172A')
        style.configure('SubHeader.TLabel', font=('Segoe UI', 9), foreground='#64748B')
        style.configure('TButton', font=('Segoe UI', 10, 'bold'), padding=6)
        style.configure('Accent.TButton', background='#1D6FDC', foreground='white')

    def _load_private_key(self):
        meipass = getattr(sys, '_MEIPASS', None)
        candidate_paths = [
            os.path.join(meipass, "private_key.pem") if meipass else None,
            os.path.join(self.base_dir, "private_key.pem"),
            os.path.join(os.path.dirname(self.base_dir), "private_key.pem"),
            os.path.join(os.path.dirname(os.path.dirname(self.base_dir)), "private_key.pem"),
        ]
        found_path = None
        for path in candidate_paths:
            if path and os.path.exists(path):
                found_path = path
                break

        if found_path:
            self.priv_key_path = found_path
            self.status_var.set("Ready. Private Signing Key Loaded.")
        else:
            messagebox.showwarning(
                "Private Key Missing",
                f"private_key.pem not found at:\n{self.priv_key_path}\n\n"
                "Please run generate_keys.py first or ensure private_key.pem is placed in the generator directory."
            )
            self.status_var.set("Error: private_key.pem missing!")
            self.generate_btn.config(state=tk.DISABLED)

    def _build_widgets(self):
        main_frame = ttk.Frame(self.root, padding=24)
        main_frame.pack(fill=tk.BOTH, expand=True)

        # Header
        ttk.Label(main_frame, text="ApexDesk License Generator", style='Header.TLabel').pack(anchor='w')
        ttk.Label(main_frame, text="Generate machine-bound RSA-2048 signed license keys for Document Section", style='SubHeader.TLabel').pack(anchor='w', pady=(0, 16))

        # Form Container
        form_frame = ttk.LabelFrame(main_frame, text=" License Details ", padding=16)
        form_frame.pack(fill=tk.X, pady=8)

        # 1. Client Name
        ttk.Label(form_frame, text="Client / Firm Name:").grid(row=0, column=0, sticky='w', pady=6)
        self.client_entry = ttk.Entry(form_frame, width=42)
        self.client_entry.insert(0, "Joshi Scale")
        self.client_entry.grid(row=0, column=1, sticky='w', pady=6)

        # 2. Machine ID
        ttk.Label(form_frame, text="Machine ID:").grid(row=1, column=0, sticky='w', pady=6)
        self.machine_entry = ttk.Entry(form_frame, width=42)
        self.machine_entry.insert(0, "JS-A7F4-92BC-81DE-45X2")
        self.machine_entry.grid(row=1, column=1, sticky='w', pady=6)

        # 3. License Type
        ttk.Label(form_frame, text="License Type:").grid(row=2, column=0, sticky='w', pady=6)
        self.type_combo = ttk.Combobox(
            form_frame, 
            values=["1 Year", "30 Days", "Trial (7 Days)", "Lifetime", "Custom"],
            state="readonly",
            width=39
        )
        self.type_combo.set("1 Year")
        self.type_combo.grid(row=2, column=1, sticky='w', pady=6)
        self.type_combo.bind("<<ComboboxSelected>>", self._on_type_change)

        # 4. Custom Expiry Date
        ttk.Label(form_frame, text="Expiry Date (YYYY-MM-DD):").grid(row=3, column=0, sticky='w', pady=6)
        self.expiry_entry = ttk.Entry(form_frame, width=42)
        self.expiry_entry.grid(row=3, column=1, sticky='w', pady=6)
        self._update_calculated_expiry()

        # 5. Notes
        ttk.Label(form_frame, text="Notes / Reference:").grid(row=4, column=0, sticky='w', pady=6)
        self.notes_entry = ttk.Entry(form_frame, width=42)
        self.notes_entry.insert(0, "Official Client Deployment")
        self.notes_entry.grid(row=4, column=1, sticky='w', pady=6)

        # Action Button: Generate
        self.generate_btn = tk.Button(
            main_frame, 
            text="Generate & Sign License Key",
            font=('Segoe UI', 11, 'bold'),
            bg='#1D6FDC',
            fg='white',
            activebackground='#1557B0',
            activeforeground='white',
            bd=0,
            padx=16,
            pady=8,
            command=self._handle_generate
        )
        self.generate_btn.pack(fill=tk.X, pady=12)

        # Output Output Area
        output_frame = ttk.LabelFrame(main_frame, text=" Generated License Key ", padding=12)
        output_frame.pack(fill=tk.BOTH, expand=True, pady=8)

        self.key_text_box = tk.Text(output_frame, height=6, font=('Consolas', 9), wrap=tk.WORD)
        self.key_text_box.pack(fill=tk.BOTH, expand=True, pady=(0, 8))

        btn_row = ttk.Frame(output_frame)
        btn_row.pack(fill=tk.X)

        self.copy_btn = ttk.Button(btn_row, text="📋 Copy License Key", command=self._copy_key)
        self.copy_btn.pack(side=tk.LEFT, padx=4)

        self.save_btn = ttk.Button(btn_row, text="💾 Save .apexlic File", command=self._save_file)
        self.save_btn.pack(side=tk.LEFT, padx=4)

        # Status Bar
        self.status_var = tk.StringVar(value="Ready")
        status_bar = ttk.Label(main_frame, textvariable=self.status_var, style='SubHeader.TLabel')
        status_bar.pack(anchor='w', pady=(8, 0))

    def _on_type_change(self, event=None):
        self._update_calculated_expiry()

    def _update_calculated_expiry(self):
        ltype = self.type_combo.get()
        now = datetime.now()
        if ltype == "1 Year":
            exp = now + timedelta(days=365)
            self.expiry_entry.delete(0, tk.END)
            self.expiry_entry.insert(0, exp.strftime("%Y-%m-%d"))
            self.expiry_entry.config(state=tk.DISABLED)
        elif ltype == "30 Days":
            exp = now + timedelta(days=30)
            self.expiry_entry.delete(0, tk.END)
            self.expiry_entry.insert(0, exp.strftime("%Y-%m-%d"))
            self.expiry_entry.config(state=tk.DISABLED)
        elif ltype == "Trial (7 Days)":
            exp = now + timedelta(days=7)
            self.expiry_entry.delete(0, tk.END)
            self.expiry_entry.insert(0, exp.strftime("%Y-%m-%d"))
            self.expiry_entry.config(state=tk.DISABLED)
        elif ltype == "Lifetime":
            self.expiry_entry.config(state=tk.NORMAL)
            self.expiry_entry.delete(0, tk.END)
            self.expiry_entry.insert(0, "9999-12-31")
            self.expiry_entry.config(state=tk.DISABLED)
        else: # Custom
            self.expiry_entry.config(state=tk.NORMAL)

    def _handle_generate(self):
        client_name = self.client_entry.get().strip()
        machine_id = self.machine_entry.get().strip()
        license_type = self.type_combo.get()
        expiry_str = self.expiry_entry.get().strip()
        notes = self.notes_entry.get().strip()

        if not client_name:
            messagebox.showerror("Error", "Client Name is required.")
            return
        if not machine_id:
            messagebox.showerror("Error", "Machine ID is required.")
            return

        # Parse expiry
        try:
            exp_date = datetime.strptime(expiry_str, "%Y-%m-%d")
            valid_until_iso = exp_date.replace(hour=23, minute=59, second=59).isoformat() + "Z"
        except Exception:
            messagebox.showerror("Error", "Invalid Expiry Date format. Use YYYY-MM-DD.")
            return

        now = datetime.now(timezone.utc)
        valid_from_iso = now.replace(hour=0, minute=0, second=0).isoformat().replace("+00:00", "Z")

        # Confirmation Summary Modal
        summary_msg = (
            "--------------------------------------------------\n"
            "   CONFIRM LICENSE GENERATION SUMMARY\n"
            "--------------------------------------------------\n\n"
            f"Client Name   : {client_name}\n"
            f"Machine ID    : {machine_id}\n"
            f"License Type  : {license_type}\n"
            f"Valid From    : {now.strftime('%d %b %Y')}\n"
            f"Valid Until   : {exp_date.strftime('%d %b %Y')}\n"
            f"Product ID    : APEXDESK_DOCUMENTS\n"
            f"Notes         : {notes}\n\n"
            "Are you sure you want to digitally sign this license?"
        )
        
        if not messagebox.askyesno("Confirm License Generation", summary_msg):
            return

        # Build payload dict
        lic_id = f"LIC-{now.strftime('%Y%m%d')}-{uuid.uuid4().hex[:6].upper()}"
        payload = {
            "license_id": lic_id,
            "product_id": "APEXDESK_DOCUMENTS",
            "client_name": client_name,
            "machine_id": machine_id,
            "license_type": license_type,
            "issued_at": now.isoformat().replace("+00:00", "Z"),
            "valid_from": valid_from_iso,
            "valid_until": valid_until_iso,
            "status": "ACTIVE",
            "version": "1.0",
            "notes": notes
        }

        # Canonicalize JSON
        canonical_json = json.dumps(payload, sort_keys=True, separators=(',', ':'))
        payload_bytes = canonical_json.encode('utf-8')

        # Sign with RSA-2048 Private Key
        try:
            with open(self.priv_key_path, "rb") as f:
                private_key = serialization.load_pem_private_key(f.read(), password=None)

            signature = private_key.sign(
                payload_bytes,
                padding.PKCS1v15(),
                hashes.SHA256()
            )

            payload_b64 = base64.b64encode(payload_bytes).decode('utf-8')
            sig_b64 = base64.b64encode(signature).decode('utf-8')

            # Full License Key Text
            license_key_text = f"APEXDESK-1.0:{payload_b64}.{sig_b64}"

            self.generated_key_text = license_key_text
            self.generated_payload_dict = payload

            self.key_text_box.delete("1.0", tk.END)
            self.key_text_box.insert(tk.END, license_key_text)

            self._save_record(payload)

            self.status_var.set(f"Successfully generated license: {lic_id}")
            messagebox.showinfo("Success", "License key generated and digitally signed successfully!")

        except Exception as e:
            messagebox.showerror("Error Signing License", f"Failed to sign license: {e}")

    def _save_record(self, payload):
        try:
            records = []
            if os.path.exists(self.records_path):
                try:
                    with open(self.records_path, "r", encoding="utf-8") as f:
                        records = json.load(f)
                except Exception:
                    records = []
            
            records.append(payload)
            with open(self.records_path, "w", encoding="utf-8") as f:
                json.dump(records, f, indent=2)
        except Exception as e:
            print(f"[Warning] Could not save admin record to {self.records_path}: {e}")

    def _copy_key(self):
        if not self.generated_key_text:
            messagebox.showwarning("Warning", "No generated license key to copy.")
            return
        self.root.clipboard_clear()
        self.root.clipboard_append(self.generated_key_text)
        messagebox.showinfo("Copied", "License Key copied to clipboard!")

    def _save_file(self):
        if not self.generated_key_text:
            messagebox.showwarning("Warning", "No generated license key to save.")
            return
        
        filepath = filedialog.asksaveasfilename(
            defaultextension=".apexlic",
            filetypes=[("ApexDesk License File", "*.apexlic"), ("All Files", "*.*")],
            initialfile=f"ApexDesk_{self.generated_payload_dict['client_name'].replace(' ', '_')}.apexlic"
        )
        if filepath:
            with open(filepath, "w", encoding="utf-8") as f:
                f.write(self.generated_key_text)
            messagebox.showinfo("Saved", f"License file saved to:\n{filepath}")

def main():
    root = tk.Tk()
    app = LicenseGeneratorApp(root)
    root.mainloop()

if __name__ == "__main__":
    main()
