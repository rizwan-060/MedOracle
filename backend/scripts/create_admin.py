"""CLI utility to provision or promote a MedOracle admin user (Step 16.1).

Usage (from backend/):
    .\\.venv\\Scripts\\python.exe scripts\\create_admin.py --email admin@medoracle.local --password StrongPassword123! --full-name "MedOracle Admin"
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

BACKEND_DIR = Path(__file__).resolve().parent.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.core.security import get_password_hash
from app.database.repositories import UserRepository
from app.database.session import SessionLocal


def provision_admin(email: str, password: str, full_name: str) -> str:
    """Create a new admin user or promote an existing account to admin."""
    if len(password) < 8:
        raise ValueError("Password must be at least 8 characters long.")

    db = SessionLocal()
    try:
        repo = UserRepository(db)
        hashed_pw = get_password_hash(password)
        existing = repo.get_by_email(email)
        if existing is not None:
            repo.set_admin_role(
                existing.id,
                hashed_password=hashed_pw,
                full_name=full_name,
                is_admin=True,
                role="admin",
                is_verified=True,
                is_active=True,
            )
            return f"Promoted existing user '{existing.email}' (id={existing.id}) to admin."

        created = repo.create(
            email=email,
            hashed_password=hashed_pw,
            full_name=full_name,
            role="admin",
            is_admin=True,
            is_verified=True,
        )
        return f"Created new admin user '{created.email}' (id={created.id})."
    finally:
        db.close()


def main() -> int:
    parser = argparse.ArgumentParser(description="Provision a MedOracle admin account.")
    parser.add_argument("--email", required=True, help="Admin email address")
    parser.add_argument("--password", required=True, help="Admin password (min 8 chars)")
    parser.add_argument("--full-name", default="MedOracle Admin", help="Admin display name")
    args = parser.parse_args()

    try:
        message = provision_admin(
            email=args.email,
            password=args.password,
            full_name=args.full_name,
        )
        print(f"[SUCCESS] {message}")
        return 0
    except Exception as exc:
        print(f"[ERROR] Failed to provision admin: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
