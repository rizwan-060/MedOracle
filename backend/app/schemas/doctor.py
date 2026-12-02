"""Doctor directory and recommendation Pydantic v2 schemas."""

from datetime import datetime
from typing import List, Optional
from pydantic import BaseModel, ConfigDict, Field


class DoctorBase(BaseModel):
    """Base doctor information schema."""

    name: str = Field(..., min_length=1, max_length=255)
    specialty: str = Field(..., min_length=1, max_length=100)
    sub_specialty: Optional[str] = Field(None, max_length=100)
    qualification: Optional[str] = Field(None, max_length=255)
    experience_years: Optional[int] = Field(None, ge=0, le=80)
    hospital_clinic: str = Field(..., min_length=1, max_length=255)
    city: str = Field(..., min_length=1, max_length=100)
    area: str = Field(..., min_length=1, max_length=150)
    address: Optional[str] = None
    contact_phone: Optional[str] = Field(None, max_length=50)
    contact_email: Optional[str] = Field(None, max_length=100)
    consultation_fee: Optional[float] = Field(None, ge=0.0)
    available_days: List[str] = Field(default_factory=list)
    latitude: Optional[float] = Field(None, ge=-90.0, le=90.0)
    longitude: Optional[float] = Field(None, ge=-180.0, le=180.0)
    rating: float = Field(5.0, ge=0.0, le=5.0)
    rating_count: int = Field(0, ge=0)
    is_available: bool = True
    record_source: str = Field("manual", min_length=1, max_length=100)
    is_verified: bool = False
    is_synthetic: bool = False
    last_verified_at: Optional[datetime] = None
    is_active: bool = True


class DoctorCreate(DoctorBase):
    """Schema for creating or seeding a doctor directory entry."""

    id: Optional[str] = Field(None, max_length=36)


class DoctorUpdate(BaseModel):
    """Schema for updating an existing doctor directory entry."""

    name: Optional[str] = Field(None, min_length=1, max_length=255)
    specialty: Optional[str] = Field(None, min_length=1, max_length=100)
    sub_specialty: Optional[str] = Field(None, max_length=100)
    qualification: Optional[str] = Field(None, max_length=255)
    experience_years: Optional[int] = Field(None, ge=0, le=80)
    hospital_clinic: Optional[str] = Field(None, min_length=1, max_length=255)
    city: Optional[str] = Field(None, min_length=1, max_length=100)
    area: Optional[str] = Field(None, min_length=1, max_length=150)
    address: Optional[str] = None
    contact_phone: Optional[str] = Field(None, max_length=50)
    contact_email: Optional[str] = Field(None, max_length=100)
    consultation_fee: Optional[float] = Field(None, ge=0.0)
    available_days: Optional[List[str]] = None
    latitude: Optional[float] = Field(None, ge=-90.0, le=90.0)
    longitude: Optional[float] = Field(None, ge=-180.0, le=180.0)
    rating: Optional[float] = Field(None, ge=0.0, le=5.0)
    rating_count: Optional[int] = Field(None, ge=0)
    is_available: Optional[bool] = None
    record_source: Optional[str] = Field(None, min_length=1, max_length=100)
    is_verified: Optional[bool] = None
    is_synthetic: Optional[bool] = None
    last_verified_at: Optional[datetime] = None
    is_active: Optional[bool] = None


class DoctorResponse(DoctorBase):
    """Response schema for doctor profile."""

    id: str
    specialty_normalized: str = ""
    distance_km: Optional[float] = None
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


class DoctorRecommendationResponse(BaseModel):
    """Doctor recommendations matched to consensus verdict."""

    specialty: str
    urgency: str
    recommended_doctors: List[DoctorResponse]
    disclaimer: str = (
        "Doctor recommendations are provided for second opinion referral and decision support."
    )
