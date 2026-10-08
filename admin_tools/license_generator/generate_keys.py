import os
from cryptography.hazmat.primitives.asymmetric import rsa
from cryptography.hazmat.primitives import serialization

def generate_rsa_keypair():
    generator_dir = os.path.dirname(os.path.abspath(__file__))
    priv_path = os.path.join(generator_dir, "private_key.pem")
    pub_path = os.path.join(generator_dir, "public_key.pem")

    if os.path.exists(priv_path) and os.path.exists(pub_path):
        print(f"[+] RSA Keypair already exists at: {priv_path}")
        with open(pub_path, "r", encoding="utf-8") as f:
            return f.read()

    print("[*] Generating new RSA-2048 keypair...")
    private_key = rsa.generate_private_key(
        public_exponent=65537,
        key_size=2048
    )

    private_pem = private_key.private_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PrivateFormat.PKCS8,
        encryption_algorithm=serialization.NoEncryption()
    )

    public_key = private_key.public_key()
    public_pem = public_key.public_bytes(
        encoding=serialization.Encoding.PEM,
        format=serialization.PublicFormat.SubjectPublicKeyInfo
    )

    with open(priv_path, "wb") as f:
        f.write(private_pem)

    with open(pub_path, "wb") as f:
        f.write(public_pem)

    print(f"[OK] Private key saved to (DO NOT DISTRIBUTE): {priv_path}")
    print(f"[OK] Public key saved to: {pub_path}")
    return public_pem.decode('utf-8')

if __name__ == "__main__":
    generate_rsa_keypair()
