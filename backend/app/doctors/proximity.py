"""Haversine geographic proximity utilities for doctor matching (Step 14.2)."""

from __future__ import annotations

import math
from typing import Optional, Tuple

EARTH_RADIUS_KM = 6371.0088


def validate_coordinates(lat: float, lng: float) -> Tuple[float, float]:
    """Validate latitude (-90..90) and longitude (-180..180) as finite floats."""
    lat_f = float(lat)
    lng_f = float(lng)
    if not (math.isfinite(lat_f) and -90.0 <= lat_f <= 90.0):
        raise ValueError(f"Invalid latitude {lat}: must be finite and within [-90, 90].")
    if not (math.isfinite(lng_f) and -180.0 <= lng_f <= 180.0):
        raise ValueError(f"Invalid longitude {lng}: must be finite and within [-180, 180].")
    return lat_f, lng_f


def haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    """Compute great-circle distance in kilometres using the Haversine formula."""
    phi1, lam1 = validate_coordinates(lat1, lng1)
    phi2, lam2 = validate_coordinates(lat2, lng2)

    r_phi1 = math.radians(phi1)
    r_phi2 = math.radians(phi2)
    d_phi = math.radians(phi2 - phi1)
    d_lam = math.radians(lng2 - lng1)

    a = (
        math.sin(d_phi / 2.0) ** 2
        + math.cos(r_phi1) * math.cos(r_phi2) * (math.sin(d_lam / 2.0) ** 2)
    )
    c = 2.0 * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1.0 - a)))
    return round(EARTH_RADIUS_KM * c, 2)


def compute_doctor_distance_km(
    patient_lat: Optional[float],
    patient_lng: Optional[float],
    doctor_lat: Optional[float],
    doctor_lng: Optional[float],
) -> Optional[float]:
    """Return distance in km when both patient and doctor have valid coordinates, else None."""
    if patient_lat is None or patient_lng is None:
        return None
    if doctor_lat is None or doctor_lng is None:
        return None
    try:
        return haversine_km(patient_lat, patient_lng, doctor_lat, doctor_lng)
    except (TypeError, ValueError):
        return None

