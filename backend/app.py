from pathlib import Path
import json
from fastapi import FastAPI, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field
from backend.services.comparator import compare_programs
from backend.services.security import add_security_headers

BASE_DIR = Path(__file__).resolve().parent
DATA_FILE = BASE_DIR / "data" / "sample_programs.json"

app = FastAPI(title="SIEA API", version="0.1.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://127.0.0.1:5500", "http://localhost:5500", "null", "*"],
    allow_credentials=False,
    allow_methods=["GET", "POST"],
    allow_headers=["*"],
)

add_security_headers(app)

class AnalyzePayload(BaseModel):
    origin_institution: str = Field(..., min_length=2)
    origin_program: str = Field(..., min_length=2)
    target_institution: str = Field(..., min_length=2)
    target_program: str = Field(..., min_length=2)
    origin_text: str = Field(..., min_length=20)
    target_text: str = Field(..., min_length=20)
    threshold_course: int = Field(80, ge=1, le=100)
    threshold_program: int = Field(80, ge=1, le=100)

@app.get("/health")
def health():
    return {"ok": True, "message": "SIEA API funcionando"}

@app.get("/sample-programs")
def sample_programs():
    if not DATA_FILE.exists():
        raise HTTPException(status_code=404, detail="No existe sample_programs.json")
    return json.loads(DATA_FILE.read_text(encoding="utf-8"))

@app.post("/analyze")
def analyze(payload: AnalyzePayload):
    result = compare_programs(
        origin_text=payload.origin_text,
        target_text=payload.target_text,
        threshold_course=payload.threshold_course,
        threshold_program=payload.threshold_program,
    )
    return {
        "origin_institution": payload.origin_institution,
        "origin_program": payload.origin_program,
        "target_institution": payload.target_institution,
        "target_program": payload.target_program,
        "result": result,
    }
