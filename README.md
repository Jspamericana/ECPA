# SIEA - Sistema Inteligente de Equivalencia Académica

## Estructura
- `backend/` API en Python con FastAPI
- `backend/services/` lógica de parsing, comparación y seguridad
- `backend/data/` programas de ejemplo
- `frontend/` interfaz web simple en HTML, CSS y JavaScript

## Requisitos
- Python 3.11 o superior

## Instalación

### 1) Crear entorno virtual
En Windows:
```bash
python -m venv .venv
.venv\Scripts\activate
```

En Mac/Linux:
```bash
python3 -m venv .venv
source .venv/bin/activate
```

### 2) Instalar dependencias
```bash
pip install -r backend/requirements.txt
```

### 3) Ejecutar backend
```bash
python -m uvicorn backend.app:app --reload
```

### 4) Ejecutar frontend
En otra terminal, desde la carpeta raíz del proyecto:
```bash
python -m http.server 5500
```

Abrir en navegador:
```text
http://127.0.0.1:5500/frontend/
```

## Qué hace esta versión
- compara programas por texto
- detecta asignaturas y créditos
- compara asignaturas con un umbral mínimo configurable
- calcula compatibilidad conceptual del programa
- emite un dictamen final

## Siguientes mejoras
- OCR real
- lectura PDF
- lectura web segura
- autenticación
- base de datos PostgreSQL
