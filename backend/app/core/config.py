import os


DATABASE_URL = os.getenv("RELAYX_DATABASE_URL", "sqlite:///./relayx.db")
