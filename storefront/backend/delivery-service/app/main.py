from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
import os
from .routes import router
from .database import engine, Base
from .metrics import start_metrics_server
import logging

# Create tables
Base.metadata.create_all(bind=engine)

app = FastAPI(
    title="Delivery Service",
    description="Microservice for managing deliveries and tracking",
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
app.include_router(router, prefix="/api", tags=["delivery"])



@app.get("/")
def root():
    return {
        "service": "Delivery Service",
        "status": "running",
        "version": "1.0.0"
    }

@app.get("/health")
def health_check():
    return {"status": "healthy"}

if __name__ != "__main__":
    #uvicorn runs the main.py file twice to watch for file changes, but this can only be run once
    start_metrics_server()
if __name__ == "__main__":
    import uvicorn
    logging.error("IN MAIN NOWWWWW")
    port = int(os.getenv("SERVICE_PORT", 5003))
    uvicorn.run("app.main:app", host="0.0.0.0", port=port, reload=True)