#!/usr/bin/env bash
set -e

PROJECT_DIR="SIEA_Proyecto"
mkdir -p "$PROJECT_DIR/backend/services" "$PROJECT_DIR/backend/data" "$PROJECT_DIR/frontend"

cat > "$PROJECT_DIR/README.md" <<'EOF'
# SIEA - Proyecto organizado

## Carpeta principal
- `backend/` API en Python con FastAPI
- `frontend/` vista web en HTML, CSS y JavaScript
- `backend/services/` lógica separada
- `backend/data/` ejemplos base
- `start_backend.bat` y `start_backend.sh` para iniciar más fácil

## Paso a paso
1. Instala Python 3.11 o superior.
2. Abre terminal en esta carpeta.
3. Crea entorno virtual.

Windows:
```bash
python -m venv .venv
.venv\\Scripts\\activate
```

Mac/Linux:
```bash
python3 -m venv .venv
source .venv/bin/activate
```

4. Instala dependencias:
```bash
pip install -r backend/requirements.txt
```

5. Ejecuta backend:
```bash
uvicorn backend.app:app --reload
```

6. Abre `frontend/index.html` o sirve la carpeta con:
```bash
python -m http.server 5500
```

## Qué hace esta versión
- compara programas por texto
- compara asignaturas
- calcula equivalencia por asignatura
- calcula compatibilidad conceptual del programa
- emite dictamen final con umbral mínimo del 80%

## Qué queda preparado para una fase 2
- OCR real
- lectura PDF
- lectura web segura con scraping
- autenticación con usuarios
- base de datos PostgreSQL
- auditoría
EOF

cat > "$PROJECT_DIR/.env.example" <<'EOF'
APP_ENV=development
APP_HOST=127.0.0.1
APP_PORT=8000
EOF

cat > "$PROJECT_DIR/start_backend.bat" <<'EOF'
@echo off
python -m venv .venv
call .venv\Scripts\activate
pip install -r backend\requirements.txt
uvicorn backend.app:app --reload
EOF

cat > "$PROJECT_DIR/start_backend.sh" <<'EOF'
#!/usr/bin/env bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r backend/requirements.txt
uvicorn backend.app:app --reload
EOF

cat > "$PROJECT_DIR/backend/requirements.txt" <<'EOF'
fastapi==0.115.0
uvicorn==0.30.6
pydantic==2.9.2
EOF

cat > "$PROJECT_DIR/backend/services/parser.py" <<'EOF'
import re
from collections import Counter

STOPWORDS = set("de del la el los las y en con para por una un al lo se que como a o u sobre desde entre mediante segun según nivel modulo módulo curso asignatura materia programa profesional universitaria universidad facultad escuela area área formación formacion básico basico aplicada aplicado general generales".split())
VERBS = ["analizar","gestionar","formular","diseñar","disenar","evaluar","aplicar","interpretar","desarrollar","integrar","resolver","modelar","administrar","planear","planificar","investigar","argumentar","liderar","optimizar","proponer","diagnosticar","innovar"]
METHOD_WORDS = ["caso","casos","proyecto","proyectos","taller","laboratorio","investigacion","investigación","examen","evaluacion","evaluación","rubrica","rúbrica","foro","practica","práctica","simulacion","simulación","seminario"]
AREA_MAP = {"finanzas":"Finanzas","financiero":"Finanzas","contabilidad":"Contabilidad","contable":"Contabilidad","auditoria":"Contabilidad","auditoría":"Contabilidad","marketing":"Marketing","mercadeo":"Marketing","marca":"Marketing","mercados":"Marketing","estrategia":"Estrategia","estrategica":"Estrategia","estrategico":"Estrategia","talento":"Talento Humano","liderazgo":"Talento Humano","clima":"Talento Humano","seleccion":"Talento Humano","selección":"Talento Humano","operaciones":"Operaciones","procesos":"Operaciones","calidad":"Operaciones","logistica":"Operaciones","logística":"Operaciones","investigacion":"Investigación","investigación":"Investigación","metodologia":"Investigación","metodología":"Investigación","derecho":"Derecho","juridico":"Derecho","jurídico":"Derecho","psicologia":"Psicología","psicología":"Psicología","educacion":"Educación","educación":"Educación","sistemas":"Tecnología","software":"Tecnología","datos":"Tecnología"}

def safe_string(value):
    return "" if value is None else str(value)

def normalize_text(text=""):
    return safe_string(text).lower().replace("\r", " ").replace("\n", " ")

def tokenize(text=""):
    tokens = re.split(r"[^a-z0-9áéíóúñü]+", normalize_text(text), flags=re.IGNORECASE)
    return [t.strip() for t in tokens if t.strip() and len(t.strip()) > 2 and t.strip() not in STOPWORDS]

def unique(items):
    return list(dict.fromkeys(items))

def detect_credits(text=""):
    m = re.search(r"(\d+(?:[\.,]\d+)?)\s*(creditos|créditos|ects|credit|cr)", safe_string(text), flags=re.IGNORECASE)
    return float(m.group(1).replace(",", ".")) if m else None

def detect_area(tokens):
    for token in tokens:
        if token in AREA_MAP:
            return AREA_MAP[token]
    return "General"

def contains_course_hint(line=""):
    if len(safe_string(line)) < 8:
        return False
    if detect_credits(line) is not None:
        return True
    tk = tokenize(line)
    return 2 <= len(tk) <= 14

def extract_courses(raw, max_items=40):
    lines = [x.strip() for x in safe_string(raw).replace("\r", "\n").split("\n") if x.strip()]
    items = []
    current = None
    for line in lines:
        trimmed = re.sub(r"^[-–—\d.\s]+", "", line).strip()
        if not trimmed:
            continue
        is_course = contains_course_hint(trimmed) or re.match(r"^[A-ZÁÉÍÓÚÑ0-9][^:]{3,140}$", trimmed) is not None
        if is_course:
            if current:
                items.append(current)
            current = {"name": trimmed[:140], "credits": detect_credits(trimmed), "description": trimmed, "topics": unique(tokenize(trimmed))[:60], "competences": [], "methodology": [], "evaluation": [], "area": "General"}
        elif current:
            current["description"] += " " + trimmed
            current["topics"] = unique(current["topics"] + tokenize(trimmed))[:90]
    if current:
        items.append(current)
    for item in items:
        n = normalize_text(item["description"])
        item["competences"] = [v for v in VERBS if v in n][:12]
        item["methodology"] = [w for w in METHOD_WORDS if w in n][:8]
        item["evaluation"] = [w for w in ["examen","evaluacion","evaluación","rubrica","rúbrica","foro","proyecto","casos"] if w in n][:8]
        item["area"] = detect_area(item["topics"])
    return items[:max_items]

def build_program_profile(raw, courses):
    text = safe_string(raw)
    tk = tokenize(text)
    areas = Counter([c.get("area", "General") for c in courses])
    top_areas = [a for a, _ in areas.most_common(5)]
    descriptors = unique([t for t in tk if t not in {"creditos", "semestre", "curso", "electiva", "trabajo"}])[:140]
    outcome_terms = [v for v in VERBS if v in normalize_text(text)][:20]
    return {"descriptors": descriptors, "top_areas": top_areas, "outcome_terms": outcome_terms, "total_courses": len(courses), "total_credits": sum(c.get("credits", 0) or 0 for c in courses)}
EOF

cat > "$PROJECT_DIR/backend/services/comparator.py" <<'EOF'
from backend.services.parser import extract_courses, build_program_profile, unique

COURSE_WEIGHTS = {"contents": 40, "credits": 20, "competences": 20, "methodology": 10, "evaluation": 10}
PROGRAM_WEIGHTS = {"profile": 35, "curricular": 45, "outcomes": 20}

def jaccard(a, b):
    a = set(a or [])
    b = set(b or [])
    union = len(a.union(b)) or 1
    return len(a.intersection(b)) / union

def credit_score(a, b):
    if not a or not b:
        return 0.65
    max_v = max(a, b)
    return max(0, 1 - abs(a - b) / max_v)

def method_score(a, b):
    return max(0.2, jaccard(a, b) or 0.2)

def competence_score(a, b, desc_a, desc_b):
    score = jaccard(a, b)
    bonus = ["competencias", "resultados", "aprendizaje", "outcomes", "habilidades"]
    has_a = any(w in desc_a.lower() for w in bonus)
    has_b = any(w in desc_b.lower() for w in bonus)
    return min(1, score + (0.15 if has_a and has_b else 0))

def weighted_score(s):
    total = sum(COURSE_WEIGHTS.values())
    return (
        s["contents"] * COURSE_WEIGHTS["contents"] +
        s["credits"] * COURSE_WEIGHTS["credits"] +
        s["competences"] * COURSE_WEIGHTS["competences"] +
        s["methodology"] * COURSE_WEIGHTS["methodology"] +
        s["evaluation"] * COURSE_WEIGHTS["evaluation"]
    ) / total

def compare_programs(origin_text, target_text, threshold_course=80, threshold_program=80):
    origin_courses = extract_courses(origin_text)
    target_courses = extract_courses(target_text)
    rows = []
    approved_credits = 0
    total_origin_credits = sum(c.get("credits", 0) or 0 for c in origin_courses)
    for origin in origin_courses:
        best = None
        for target in target_courses:
            s = {
                "contents": jaccard(origin["topics"], target["topics"]),
                "credits": credit_score(origin.get("credits"), target.get("credits")),
                "competences": competence_score(origin["competences"], target["competences"], origin["description"], target["description"]),
                "methodology": method_score(origin["methodology"], target["methodology"]),
                "evaluation": method_score(origin["evaluation"], target["evaluation"]),
            }
            percent = round(weighted_score(s) * 100)
            approved = percent >= threshold_course
            overlap = unique([x for x in origin["topics"] if x in target["topics"]])[:10]
            row = {
                "origin": origin,
                "target": target,
                "percent": percent,
                "approved": approved,
                "homologated_credits": origin.get("credits", 0) if approved else 0,
                "overlap": overlap,
                "scores": s,
                "explanation": f"Asignatura origen: {origin['name']} | Destino sugerido: {target['name']} | Coincidencias: {', '.join(overlap) if overlap else 'sin coincidencias claras'} | Contenidos: {round(s['contents'] * 100)}% | Créditos: {round(s['credits'] * 100)}% | Competencias: {round(s['competences'] * 100)}% | Metodología: {round(s['methodology'] * 100)}% | Evaluación: {round(s['evaluation'] * 100)}% | Dictamen: {'HOMOLOGABLE' if approved else 'NO HOMOLOGABLE'}"
            }
            if best is None or row["percent"] > best["percent"]:
                best = row
        if best:
            if best["approved"]:
                approved_credits += best["homologated_credits"]
            rows.append(best)
    origin_profile = build_program_profile(origin_text, origin_courses)
    target_profile = build_program_profile(target_text, target_courses)
    conceptual = (
        jaccard(origin_profile["top_areas"], target_profile["top_areas"]) * PROGRAM_WEIGHTS["profile"] +
        jaccard(origin_profile["descriptors"], target_profile["descriptors"]) * PROGRAM_WEIGHTS["curricular"] +
        jaccard(origin_profile["outcome_terms"], target_profile["outcome_terms"]) * PROGRAM_WEIGHTS["outcomes"]
    ) / sum(PROGRAM_WEIGHTS.values()) * 100
    course_percent = (approved_credits / total_origin_credits * 100) if total_origin_credits else 0
    final_percent = course_percent * 0.7 + conceptual * 0.3
    return {
        "rows": rows,
        "origin_courses": origin_courses,
        "target_courses": target_courses,
        "origin_profile": origin_profile,
        "target_profile": target_profile,
        "approved_credits": approved_credits,
        "total_origin_credits": total_origin_credits,
        "course_percent": round(course_percent, 2),
        "conceptual_percent": round(conceptual, 2),
        "final_percent": round(final_percent, 2),
        "approved": final_percent >= threshold_program,
    }
EOF

cat > "$PROJECT_DIR/backend/services/security.py" <<'EOF'
from fastapi import FastAPI, Request
from fastapi.responses import JSONResponse

MAX_TEXT_SIZE = 200000

def add_security_headers(app: FastAPI):
    @app.middleware("http")
    async def security_middleware(request: Request, call_next):
        if request.method in {"POST", "PUT", "PATCH"}:
            body = await request.body()
            if len(body) > MAX_TEXT_SIZE:
                return JSONResponse(status_code=413, content={"detail": "Payload demasiado grande"})
        response = await call_next(request)
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Frame-Options"] = "DENY"
        response.headers["Referrer-Policy"] = "strict-origin-when-cross-origin"
        response.headers["Permissions-Policy"] = "camera=(), microphone=(), geolocation=()"
        response.headers["Cache-Control"] = "no-store"
        return response
EOF

cat > "$PROJECT_DIR/backend/app.py" <<'EOF'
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
EOF

cat > "$PROJECT_DIR/frontend/index.html" <<'EOF'
<!doctype html>
<html lang="es">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <title>SIEA - Vista funcional</title>
  <link rel="stylesheet" href="styles.css">
</head>
<body>
  <header class="hero">
    <div class="container">
      <p class="eyebrow">Sistema Inteligente de Equivalencia Académica</p>
      <h1>SIEA · App funcional para convalidación y doble titulación</h1>
      <p class="hero-text">Esta versión se conecta al backend en Python y ya compara programas por asignaturas y compatibilidad conceptual.</p>
    </div>
  </header>

  <main class="container main-grid">
    <section class="card sidebar">
      <h2>1. Datos del caso</h2>
      <label>Institución origen</label>
      <input id="originInstitution" value="Corporación Universitaria Americana">
      <label>Programa origen</label>
      <input id="originProgram" value="Maestría en Administración (MBA)">
      <label>Institución destino</label>
      <input id="targetInstitution" value="Universidad destino">
      <label>Programa destino</label>
      <input id="targetProgram" value="Maestría en Administración de Negocios">

      <h2>2. Configuración</h2>
      <div class="two-col">
        <div><label>Umbral asignatura</label><input id="thresholdCourse" type="number" value="80"></div>
        <div><label>Umbral programa</label><input id="thresholdProgram" type="number" value="80"></div>
      </div>

      <h2>3. Cargas rápidas</h2>
      <div class="button-stack">
        <button id="loadMBA">Cargar MBA Americana</button>
        <button id="loadContabilidad">Cargar Contabilidad Americana</button>
        <button id="loadSamples">Cargar datos ejemplo</button>
      </div>

      <h2>4. Estado</h2>
      <div id="status" class="status-box">Esperando acción del usuario.</div>
      <button class="primary" id="analyzeBtn">Analizar</button>
    </section>

    <section class="content">
      <div class="card"><h2>Programa origen</h2><textarea id="originText"></textarea></div>
      <div class="card"><h2>Programa destino</h2><textarea id="targetText"></textarea></div>

      <div class="metrics">
        <div class="metric card"><span>Equivalencia asignaturas</span><strong id="coursePercent">0%</strong></div>
        <div class="metric card"><span>Compatibilidad conceptual</span><strong id="conceptualPercent">0%</strong></div>
        <div class="metric card"><span>Compatibilidad final</span><strong id="finalPercent">0%</strong></div>
        <div class="metric card"><span>Dictamen</span><strong id="decision">Sin evaluar</strong></div>
      </div>

      <div class="card">
        <h2>Tabla de equivalencias</h2>
        <div class="table-wrap">
          <table>
            <thead><tr><th>Origen</th><th>Destino sugerido</th><th>%</th><th>Estado</th></tr></thead>
            <tbody id="resultsBody"></tbody>
          </table>
        </div>
      </div>

      <div class="card">
        <h2>Explicación técnica</h2>
        <pre id="explanation">Aquí aparecerá el detalle técnico de la asignatura seleccionada.</pre>
      </div>
    </section>
  </main>
  <script src="app.js"></script>
</body>
</html>
EOF

cat > "$PROJECT_DIR/frontend/styles.css" <<'EOF'
*{box-sizing:border-box}
body{margin:0;font-family:Inter,Arial,sans-serif;background:#f4f7fb;color:#1f2d3d}
.container{max-width:1400px;margin:0 auto;padding:24px}
.hero{background:linear-gradient(135deg,#0f172a,#1d4ed8,#0ea5e9);color:white;padding:40px 0 28px}
.eyebrow{text-transform:uppercase;letter-spacing:.2em;font-size:12px;opacity:.9}
.hero h1{margin:10px 0;font-size:38px}.hero-text{max-width:800px;line-height:1.6}
.main-grid{display:grid;grid-template-columns:360px 1fr;gap:20px;margin-top:20px}
.card{background:white;border-radius:20px;padding:18px;box-shadow:0 10px 25px rgba(15,23,42,.08);border:1px solid #e5edf7}
.sidebar label{display:block;margin-top:12px;margin-bottom:6px;font-size:13px;color:#526277;font-weight:700}
input,textarea,button{width:100%;font:inherit;border-radius:12px}
input,textarea{border:1px solid #ccd8ea;padding:10px 12px}
textarea{min-height:220px;resize:vertical}
button{border:none;padding:12px 14px;cursor:pointer;background:#e8f1ff;color:#0b5cab;font-weight:700}
button.primary{background:#0b5cab;color:white;margin-top:16px}
button:hover{opacity:.95}
.two-col{display:grid;grid-template-columns:1fr 1fr;gap:10px}
.button-stack{display:grid;gap:10px;margin-top:12px}
.status-box{margin-top:10px;background:#f7faff;border:1px solid #d6e4f6;border-radius:14px;padding:12px;font-size:14px}
.content{display:grid;gap:20px}.metrics{display:grid;grid-template-columns:repeat(4,1fr);gap:14px}
.metric span{display:block;color:#64748b;font-size:12px;text-transform:uppercase;letter-spacing:.08em}
.metric strong{display:block;margin-top:8px;font-size:28px}
.table-wrap{max-height:420px;overflow:auto;border:1px solid #e6edf7;border-radius:14px}
table{width:100%;border-collapse:collapse}
th,td{text-align:left;padding:12px;border-bottom:1px solid #eef3f9;font-size:14px}
th{position:sticky;top:0;background:#f8fbff}
tr.result-row{cursor:pointer}tr.result-row:hover{background:#f9fbff}
pre{white-space:pre-wrap;line-height:1.6;background:#fbfdff;border:1px solid #e8eef7;padding:14px;border-radius:14px}
.badge{display:inline-block;padding:6px 10px;border-radius:999px;font-size:12px;font-weight:700}
.ok{background:#e8f8ef;color:#166534}.no{background:#fee2e2;color:#b91c1c}
@media (max-width:1100px){.main-grid{grid-template-columns:1fr}.metrics{grid-template-columns:1fr 1fr}}
@media (max-width:700px){.metrics,.two-col{grid-template-columns:1fr}.hero h1{font-size:28px}}
EOF

cat > "$PROJECT_DIR/frontend/app.js" <<'EOF'
const API_BASE = "http://127.0.0.1:8000";
const statusBox = document.getElementById("status");
const originText = document.getElementById("originText");
const targetText = document.getElementById("targetText");
const resultsBody = document.getElementById("resultsBody");
const explanation = document.getElementById("explanation");

function setStatus(msg){ statusBox.textContent = msg; }

async function loadSamples(){
  const res = await fetch(`${API_BASE}/sample-programs`);
  const data = await res.json();
  originText.value = data.americana_mba;
  targetText.value = data.destino_mba_demo;
  document.getElementById("originProgram").value = "Maestría en Administración (MBA)";
  document.getElementById("targetProgram").value = "Maestría en Administración de Negocios";
  setStatus("Datos de ejemplo cargados.");
}

async function analyze(){
  setStatus("Enviando información al backend...");
  const payload = {
    origin_institution: document.getElementById("originInstitution").value,
    origin_program: document.getElementById("originProgram").value,
    target_institution: document.getElementById("targetInstitution").value,
    target_program: document.getElementById("targetProgram").value,
    origin_text: originText.value,
    target_text: targetText.value,
    threshold_course: Number(document.getElementById("thresholdCourse").value || 80),
    threshold_program: Number(document.getElementById("thresholdProgram").value || 80)
  };
  const res = await fetch(`${API_BASE}/analyze`, {
    method:"POST",
    headers:{"Content-Type":"application/json"},
    body:JSON.stringify(payload)
  });
  if(!res.ok){
    setStatus("Error al analizar.");
    return;
  }
  const data = await res.json();
  const result = data.result;
  document.getElementById("coursePercent").textContent = `${result.course_percent}%`;
  document.getElementById("conceptualPercent").textContent = `${result.conceptual_percent}%`;
  document.getElementById("finalPercent").textContent = `${result.final_percent}%`;
  document.getElementById("decision").textContent = result.approved ? "APROBADO" : "NO APROBADO";
  resultsBody.innerHTML = "";
  result.rows.forEach((row, i) => {
    const tr = document.createElement("tr");
    tr.className = "result-row";
    tr.innerHTML = `
      <td><strong>${row.origin.name}</strong><br><small>${row.origin.area}</small></td>
      <td><strong>${row.target.name}</strong><br><small>${row.target.area}</small></td>
      <td>${row.percent}%</td>
      <td><span class="badge ${row.approved ? "ok":"no"}">${row.approved ? "Homologable":"No homologable"}</span></td>
    `;
    tr.addEventListener("click", () => { explanation.textContent = row.explanation; });
    resultsBody.appendChild(tr);
    if(i===0) explanation.textContent = row.explanation;
  });
  setStatus("Análisis completado.");
}

document.getElementById("analyzeBtn").addEventListener("click", analyze);
document.getElementById("loadSamples").addEventListener("click", loadSamples);
document.getElementById("loadMBA").addEventListener("click", async () => {
  const res = await fetch(`${API_BASE}/sample-programs`);
  const data = await res.json();
  originText.value = data.americana_mba;
  document.getElementById("originProgram").value = "Maestría en Administración (MBA)";
  setStatus("MBA Americana cargado.");
});
document.getElementById("loadContabilidad").addEventListener("click", async () => {
  const res = await fetch(`${API_BASE}/sample-programs`);
  const data = await res.json();
  originText.value = data.americana_contabilidad;
  document.getElementById("originProgram").value = "Maestría en Contabilidad";
  setStatus("Maestría en Contabilidad Americana cargada.");
});
loadSamples().catch(() => setStatus("No se pudieron cargar ejemplos. Enciende primero el backend."));
EOF

cat > "$PROJECT_DIR/frontend/config.json" <<'EOF'
{
  "apiBase": "http://127.0.0.1:8000"
}
EOF

cat > "$PROJECT_DIR/backend/data/sample_programs.json" <<'EOF'
{
  "americana_mba": "El programa de Maestría en Administración (MBA) de la Corporación Universitaria Americana busca formar líderes integrales que orienten sus acciones hacia el fortalecimiento desde la gestión administrativa en las organizaciones, con espíritu emprendedor y capaz de tomar decisiones estratégicas que generen valor agregado al desarrollo de la actividad económica de la organización y el contexto, con principios éticos y responsabilidad social.\nEntorno Económico Global 2 créditos\nGerencia Estratégica de las Organizaciones 2 créditos\nElectiva I 2 créditos\nNegociación Estratégica 2 créditos\nData y Toma de Decisiones 2 créditos\nDesign Thinking Lean Startup 2 créditos\nSeminario de Investigación 2 créditos\nTransformación Digital para la Gestión 2 créditos\nSocial Media Management 2 créditos\nGerencia Logística 2 créditos\nContabilidad Gerencial 2 créditos\nElectiva II 2 créditos\nGerencia de Talento Humano 2 créditos\nSeminario Internacional Workshop 2 créditos\nEcosistema de Emprendimiento e Innovación 2 créditos\nResponsabilidad Social Empresarial 2 créditos\nGerencia de Marketing 2 créditos\nElectiva III 2 créditos\nTrabajo de Grado 2 créditos",
  "americana_contabilidad": "El Magíster en Contabilidad de la Corporación Universitaria Americana está capacitado para evaluar y aplicar la normativa contable desde un enfoque estratégico, fundamentado en la epistemología de la contabilidad. Su formación le permite aplicar la contametría a los elementos de los estados financieros, abordar la contabilidad de gestión, social y ambiental, y dominar modelos de aseguramiento de la información financiera, la contabilidad y la auditoría forense. Además, cuenta con conocimientos en tributación y finanzas para evaluar el cumplimiento de las obligaciones tributarias, implementar estrategias que minimicen riesgos y maximicen utilidades, e innovar en los procesos contables según las dinámicas organizacionales.\nEpistemología Contable 2 créditos\nPensamiento Estratégico y Normativa Contable 2 créditos\nProspectiva en Contabilidad para la Gestión 2 créditos\nContametría I 2 créditos\nRegulación Contable Comparada Global 2 créditos\nGerencia y Finanzas 2 créditos\nElectiva I 2 créditos\nSeminario de Investigación I 2 créditos\nContametría II 2 créditos\nEmprendimiento e Innovación 2 créditos\nEntorno Económico Empresarial 2 créditos\nGestión en Combinaciones de Negocios y Consolidación de Estados Financieros 2 créditos\nSeminario de Investigación II 2 créditos\nContabilidad Social Corporativa 2 créditos\nElectiva II 2 créditos\nElectiva III 2 créditos\nProfundización en Auditoría Forense y Modelos de Aseguramiento de la Información 2 créditos\nProfundización en Impuestos Directos 2 créditos\nAutomatización en Procesos Contables de Aseguramiento e Impuestos 2 créditos\nElectiva IV 2 créditos\nElectiva V 2 créditos\nTrabajo de Grado 2 créditos",
  "destino_mba_demo": "La maestría en administración de negocios forma directivos con visión global, liderazgo, capacidad analítica y orientación estratégica para innovar, competir y generar valor organizacional.\nFinanzas corporativas 4 créditos. Interpreta estados financieros, evalúa inversiones, costo de capital, presupuestos y rentabilidad. Casos y simulaciones.\nPlaneamiento estratégico 4 créditos. Analiza entorno, formula estrategias y controla indicadores de gestión.\nDirección de marketing 4 créditos. Desarrolla investigación de mercados, posicionamiento, marca y estrategia comercial.\nGestión del talento 4 créditos. Administra selección, desempeño, liderazgo y cultura organizacional.\nGestión de operaciones 4 créditos. Mejora procesos, productividad, calidad, cadena de suministro y servicio.\nInvestigación aplicada 4 créditos. Formula proyectos, metodología, diseño de instrumentos y análisis."
}
EOF

echo "Proyecto creado en la carpeta $PROJECT_DIR"
