import hashlib
import hmac
import os
import time

from app.config import get_settings


def _secret() -> bytes:
    # Anahtar kaynak kodda değil ortamda (SECRET_KEY). Bkz. Settings.effective_secret_key.
    return get_settings().effective_secret_key().encode("utf-8")

def hash_password(password: str) -> str:
    """Hash a password using salted PBKDF2-HMAC-SHA256 (100,000 iterations)."""
    salt = os.urandom(16)
    iterations = 100_000
    derived = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, iterations)
    return f"pbkdf2_sha256${iterations}${salt.hex()}${derived.hex()}"

def verify_password(password: str, stored_hash: str) -> bool:
    """Verify a plaintext password against a stored PBKDF2-HMAC-SHA256 hash."""
    try:
        parts = stored_hash.split("$")
        if len(parts) != 4 or parts[0] != "pbkdf2_sha256":
            return False
        iterations = int(parts[1])
        salt = bytes.fromhex(parts[2])
        expected_derived = bytes.fromhex(parts[3])
        derived = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, iterations)
        return hmac.compare_digest(derived, expected_derived)
    except Exception:
        return False

def create_access_token(user_id: int, expires_in_seconds: int | None = None) -> str:
    """Generate a signed, tamper-proof access token for a user."""
    if expires_in_seconds is None:
        expires_in_seconds = get_settings().access_token_expire_minutes * 60
    expires_at = int(time.time()) + expires_in_seconds
    payload = f"{user_id}:{expires_at}"
    sig = hmac.new(_secret(), payload.encode("utf-8"), hashlib.sha256).hexdigest()
    return f"{payload}:{sig}"

def verify_access_token(token: str) -> int | None:
    """Verify an access token and return the user_id if valid and not expired."""
    try:
        parts = token.split(":")
        if len(parts) != 3:
            return None
        user_id_str, expires_at_str, sig = parts
        payload = f"{user_id_str}:{expires_at_str}"
        expected_sig = hmac.new(_secret(), payload.encode("utf-8"), hashlib.sha256).hexdigest()
        if not hmac.compare_digest(sig, expected_sig):
            return None
        if int(expires_at_str) < int(time.time()):
            return None
        return int(user_id_str)
    except Exception:
        return None
