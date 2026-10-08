import os
import json
import base64
from datetime import datetime, timedelta, timezone
from cryptography.hazmat.primitives.asymmetric import padding
from cryptography.hazmat.primitives import hashes, serialization

def generate_signed_key(client_name, machine_id, ltype="1 Year"):
    generator_dir = os.path.dirname(os.path.abspath(__file__))
    priv_path = os.path.join(generator_dir, "private_key.pem")

    now = datetime.now(timezone.utc)
    if ltype == "1 Year":
        exp = now + timedelta(days=365)
    elif ltype == "30 Days":
        exp = now + timedelta(days=30)
    elif ltype == "Trial":
        exp = now + timedelta(days=7)
    elif ltype == "Lifetime":
        exp = datetime(9999, 12, 31, 23, 59, 59, tzinfo=timezone.utc)
    else:
        exp = now + timedelta(days=365)

    payload = {
        "license_id": f"LIC-TEST-{now.strftime('%Y%m%d')}-001",
        "product_id": "APEXDESK_DOCUMENTS",
        "client_name": client_name,
        "machine_id": machine_id,
        "license_type": ltype,
        "issued_at": now.isoformat().replace("+00:00", "Z"),
        "valid_from": now.replace(hour=0, minute=0, second=0).isoformat().replace("+00:00", "Z"),
        "valid_until": exp.isoformat().replace("+00:00", "Z"),
        "status": "ACTIVE",
        "version": "1.0",
        "notes": "Automated Test Key"
    }

    canonical_json = json.dumps(payload, sort_keys=True, separators=(',', ':'))
    payload_bytes = canonical_json.encode('utf-8')

    with open(priv_path, "rb") as f:
        private_key = serialization.load_pem_private_key(f.read(), password=None)

    signature = private_key.sign(
        payload_bytes,
        padding.PKCS1v15(),
        hashes.SHA256()
    )

    payload_b64 = base64.b64encode(payload_bytes).decode('utf-8')
    sig_b64 = base64.b64encode(signature).decode('utf-8')

    full_key = f"APEXDESK-1.0:{payload_b64}.{sig_b64}"
    return full_key, payload

if __name__ == "__main__":
    key, payload = generate_signed_key("Joshi Scale Test", "JS-A7F4-92BC-81DE-45X2", "1 Year")
    print("Generated Test License Key:")
    print(key)
