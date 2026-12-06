from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy.orm import sessionmaker

from .api.v1.router import router as v1_router
from .core.database import engine
from .core.database import get_db
from .db.base import Base
from .db import models  # noqa: F401 - registers ORM tables with Base.metadata
from .schemas.sos import HealthResponse


def create_app(database_engine=engine) -> FastAPI:
    @asynccontextmanager
    async def lifespan(_app: FastAPI):
        Base.metadata.create_all(bind=database_engine)
        yield

    application = FastAPI(
        title="RELAYX API",
        version="1.0.0",
        description="Versioned SOS ingestion and query API.",
        lifespan=lifespan,
    )
    sessions = sessionmaker(bind=database_engine, autoflush=False, autocommit=False)

    def app_database_session():
        database = sessions()
        try:
            yield database
        finally:
            database.close()

    application.dependency_overrides[get_db] = app_database_session
    application.add_middleware(
        CORSMiddleware,
        allow_origins=[
            "http://localhost:5500",
            "http://127.0.0.1:5500",
            "http://localhost:8080",
            "http://127.0.0.1:8080",
        ],
        allow_methods=["GET", "POST"],
        allow_headers=["Content-Type"],
    )
    application.include_router(v1_router, prefix="/api/v1")

    @application.get("/healthz", response_model=HealthResponse, tags=["health"])
    def health() -> HealthResponse:
        return HealthResponse(status="ok")

    return application


app = create_app()
