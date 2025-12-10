from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
import os
from .routes import router
from .database import engine, Base

# Create tables
Base.metadata.create_all(bind=engine)

app = FastAPI(
    title="Inventory Service",
    description="Microservice for managing product inventory",
    version="1.0.0"
)

# CORS middleware
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],  # In production, specify exact origins
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# Include routes
app.include_router(router, prefix="/api", tags=["inventory"])

@app.get("/")
def root():
    return {
        "service": "Inventory Service",
        "status": "running",
        "version": "1.0.0"
    }

@app.get("/health")
def health_check():
    return {"status": "healthy"}

if __name__ == "__main__":
    import uvicorn
    port = int(os.getenv("SERVICE_PORT", 5002))
    uvicorn.run("app.main:app", host="0.0.0.0", port=port, reload=True)