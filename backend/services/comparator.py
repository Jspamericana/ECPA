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
