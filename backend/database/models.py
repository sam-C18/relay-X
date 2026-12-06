"""Compatibility exports for the organized ORM package."""

from app.db.base import Base
from app.db.models import SosRecord

__all__ = ["Base", "SosRecord"]
