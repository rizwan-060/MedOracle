"""API v1 router package for MedOracle."""

from fastapi import APIRouter
from app.api.v1.admin import router as admin_router
from app.api.v1.agents import router as agents_router
from app.api.v1.analysis import router as analysis_router
from app.api.v1.auth import router as auth_router
from app.api.v1.consensus import router as consensus_router
from app.api.v1.counterfactual import router as counterfactual_router
from app.api.v1.doctors import router as doctors_router
from app.api.v1.laboratory import router as laboratory_router
from app.api.v1.medical_history import router as medical_history_router
from app.api.v1.llm import router as llm_router
from app.api.v1.nlp import router as nlp_router
from app.api.v1.patient import router as patient_router
from app.api.v1.predictions import router as predictions_router
from app.api.v1.risk import router as risk_router
from app.api.v1.symptoms import router as symptoms_router
from app.api.v1.trajectory import router as trajectory_router

v1_router = APIRouter()

# Mount sub-routers
v1_router.include_router(admin_router)
v1_router.include_router(auth_router)
v1_router.include_router(patient_router)
v1_router.include_router(medical_history_router)
v1_router.include_router(symptoms_router)
v1_router.include_router(laboratory_router)
v1_router.include_router(risk_router)
v1_router.include_router(predictions_router)
v1_router.include_router(nlp_router)
v1_router.include_router(llm_router)
v1_router.include_router(agents_router)
v1_router.include_router(analysis_router)
v1_router.include_router(consensus_router)
v1_router.include_router(counterfactual_router)
v1_router.include_router(doctors_router)
v1_router.include_router(trajectory_router)



@v1_router.get("/", tags=["API v1"])
def v1_root():
    """API v1 status checkpoint."""
    return {
        "version": "v1",
        "status": "active",
        "description": "MedOracle API v1 root",
    }
