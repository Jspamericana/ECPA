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
