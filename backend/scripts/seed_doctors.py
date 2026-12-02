"""Idempotent seeding script for the MedOracle doctor directory (Step 14.1).

Run from repo root or backend/:
    backend\\.venv\\Scripts\\python.exe backend\\scripts\\seed_doctors.py
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path
from typing import Any, Dict, List, Optional

from sqlalchemy.orm import Session

# Ensure backend/ is on sys.path when invoked from repo root
BACKEND_DIR = Path(__file__).resolve().parents[1]
REPO_ROOT = BACKEND_DIR.parent
if str(BACKEND_DIR) not in sys.path:
    sys.path.insert(0, str(BACKEND_DIR))

from app.database.repositories import DoctorRepository
from app.database.session import SessionLocal

DEFAULT_DATASET_PATH = BACKEND_DIR / "app" / "doctors" / "synthetic_directory.json"


def load_doctor_dataset(dataset_path: Path) -> List[Dict[str, Any]]:
    """Load structured doctor records from JSON."""
    if not dataset_path.exists():
        raise FileNotFoundError(f"Doctor dataset not found: {dataset_path}")
    raw = json.loads(dataset_path.read_text(encoding="utf-8"))
    if isinstance(raw, dict):
        records = raw.get("doctors")
        if not isinstance(records, list):
            raise ValueError("Dataset JSON object must contain a 'doctors' list.")
        return records
    if isinstance(raw, list):
        return raw
    raise ValueError("Dataset JSON must be a list or an object with a 'doctors' list.")


def seed_doctors(
    db: Session,
    dataset_path: Path = DEFAULT_DATASET_PATH,
) -> Dict[str, Any]:
    """Idempotently seed doctor records into the database and return summary counts."""
    records = load_doctor_dataset(dataset_path)
    repo = DoctorRepository(db)
    return repo.upsert_batch(records)


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(description="Seed MedOracle doctor directory.")
    parser.add_argument(
        "--dataset",
        type=Path,
        default=DEFAULT_DATASET_PATH,
        help="Path to the doctor directory JSON dataset.",
    )
    args = parser.parse_args(argv)

    db = SessionLocal()
    try:
        summary = seed_doctors(db, dataset_path=args.dataset)
        print(
            "Doctor seeding complete: "
            f"inserted={summary['inserted']}, "
            f"updated={summary['updated']}, "
            f"skipped={summary['skipped']}, "
            f"failed={summary['failed']}"
        )
        for err in summary.get("errors", []):
            print(f"  [ERROR] index={err.get('index')} id={err.get('id')}: {err.get('error')}")
        return 0 if summary["failed"] == 0 else 1
    except Exception as exc:
        print(f"Doctor seeding failed: {exc}", file=sys.stderr)
        return 1
    finally:
        db.close()


if __name__ == "__main__":
    raise SystemExit(main())

