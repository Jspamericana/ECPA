import re
from collections import Counter

STOPWORDS = set("de del la el los las y en con para por una un al lo se que como a o u sobre desde entre mediante segun según nivel modulo módulo curso asignatura materia programa profesional universitaria universidad facultad escuela area área formación formacion básico basico aplicada aplicado general generales".split())

VERBS = [
    "analizar","gestionar","formular","diseñar","disenar","evaluar","aplicar","interpretar",
    "desarrollar","integrar","resolver","modelar","administrar","planear","planificar",
    "investigar","argumentar","liderar","optimizar","proponer","diagnosticar","innovar"
]

METHOD_WORDS = [
    "caso","casos","proyecto","proyectos","taller","laboratorio","investigacion","investigación",
    "examen","evaluacion","evaluación","rubrica","rúbrica","foro","practica","práctica","simulacion",
    "simulación","seminario"
]

AREA_MAP = {
    "finanzas":"Finanzas","financiero":"Finanzas",
    "contabilidad":"Contabilidad","contable":"Contabilidad","auditoria":"Contabilidad","auditoría":"Contabilidad",
    "marketing":"Marketing","mercadeo":"Marketing","marca":"Marketing","mercados":"Marketing",
    "estrategia":"Estrategia","estrategica":"Estrategia","estrategico":"Estrategia",
    "talento":"Talento Humano","liderazgo":"Talento Humano","clima":"Talento Humano","seleccion":"Talento Humano","selección":"Talento Humano",
    "operaciones":"Operaciones","procesos":"Operaciones","calidad":"Operaciones","logistica":"Operaciones","logística":"Operaciones",
    "investigacion":"Investigación","investigación":"Investigación","metodologia":"Investigación","metodología":"Investigación",
    "derecho":"Derecho","juridico":"Derecho","jurídico":"Derecho",
    "psicologia":"Psicología","psicología":"Psicología",
    "educacion":"Educación","educación":"Educación",
    "sistemas":"Tecnología","software":"Tecnología","datos":"Tecnología"
}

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
            current = {
                "name": trimmed[:140],
                "credits": detect_credits(trimmed),
                "description": trimmed,
                "topics": unique(tokenize(trimmed))[:60],
                "competences": [],
                "methodology": [],
                "evaluation": [],
                "area": "General"
            }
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
    return {
        "descriptors": descriptors,
        "top_areas": top_areas,
        "outcome_terms": outcome_terms,
        "total_courses": len(courses),
        "total_credits": sum(c.get("credits", 0) or 0 for c in courses),
    }
