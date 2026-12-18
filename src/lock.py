"""Optional password that guards the Settings page.

Only a salted PBKDF2 hash is stored. This is a convenience lock for the user
interface (for example to keep a child from re-enabling Shorts), not a
protection for the files on disk.
"""

import hashlib
import hmac
import json
import os
import secrets
import threading
import time

ITERATIONS = 100000
MIN_LENGTH = 4
MAX_LENGTH = 128
FAILURE_DELAY_SECONDS = 0.8

_path = None
_lock = threading.Lock()


def init(base):
    global _path
    _path = os.path.join(base, "lock.json")


def _read():
    try:
        with open(_path, encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, ValueError):
        return None
    if isinstance(data, dict) and isinstance(data.get("salt"), str) and isinstance(data.get("hash"), str):
        return data
    return None


def _digest(password, salt, iterations):
    return hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), bytes.fromhex(salt), iterations).hex()


def enabled():
    with _lock:
        return _read() is not None


def verify(password):
    with _lock:
        data = _read()
        if data is None:
            return True
        iterations = data.get("iterations", ITERATIONS)
        ok = hmac.compare_digest(_digest(password or "", data["salt"], iterations), data["hash"])
    if not ok:
        time.sleep(FAILURE_DELAY_SECONDS)
    return ok


def set_password(current, password):
    """Create or change the password. Returns an error message, or ``""``."""
    if not isinstance(password, str) or not MIN_LENGTH <= len(password) <= MAX_LENGTH:
        return "Use a password with %d to %d characters." % (MIN_LENGTH, MAX_LENGTH)
    if enabled() and not verify(current):
        return "Wrong password."
    salt = secrets.token_hex(16)
    data = {"salt": salt, "iterations": ITERATIONS, "hash": _digest(password, salt, ITERATIONS)}
    with _lock:
        temporary = _path + ".tmp"
        with open(temporary, "w", encoding="utf-8") as handle:
            json.dump(data, handle)
        os.replace(temporary, _path)
    return ""


def clear(current):
    """Remove the password. Returns an error message, or ``""``."""
    if enabled() and not verify(current):
        return "Wrong password."
    with _lock:
        try:
            os.remove(_path)
        except FileNotFoundError:
            pass
    return ""
