from datetime import datetime, timezone
from enum import StrEnum
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field, field_validator, model_validator


class Location(BaseModel):
    model_config = ConfigDict(extra="forbid")

    latitude: float = Field(ge=-90, le=90)
    longitude: float = Field(ge=-180, le=180)
    accuracy_meters: float = Field(alias="accuracyMeters", ge=0)
    altitude_meters: float | None = Field(default=None, alias="altitudeMeters")


class Ed25519Authentication(BaseModel):
    model_config = ConfigDict(populate_by_name=True, extra="forbid")

    algorithm: Literal["Ed25519"]
    key_id: str = Field(alias="keyId", min_length=1, max_length=128)
    signature: str = Field(pattern=r"^[A-Za-z0-9+/]{86}==$")


class SosMessageRequest(BaseModel):
    model_config = ConfigDict(populate_by_name=True, extra="forbid")

    schema_version: Literal["1.0"] = Field(alias="schemaVersion")
    message_id: str = Field(alias="messageId", min_length=1, max_length=128)
    origin_id: str = Field(alias="originId", min_length=1, max_length=128)
    created_at: datetime = Field(alias="createdAt")
    expires_at: datetime = Field(alias="expiresAt")
    ttl_seconds: int = Field(alias="ttlSeconds", ge=0)
    hop_count: int = Field(alias="hopCount", ge=0)
    hop_limit: int = Field(alias="hopLimit", ge=0)
    status: Literal["active", "cancelled"]
    location: Location
    authentication: Ed25519Authentication | None = None

    @field_validator("created_at", "expires_at")
    @classmethod
    def timestamps_must_be_timezone_aware(cls, value: datetime) -> datetime:
        if value.tzinfo is None or value.utcoffset() is None:
            raise ValueError("timestamps must include a timezone")
        return value.astimezone(timezone.utc)

    @field_validator("expires_at")
    @classmethod
    def expiry_must_follow_creation(cls, value: datetime, info: object) -> datetime:
        created_at = info.data.get("created_at")  # type: ignore[attr-defined]
        if created_at is not None and value <= created_at:
            raise ValueError("expiresAt must be later than createdAt")
        return value

    @model_validator(mode="after")
    def hop_count_must_not_exceed_limit(self) -> "SosMessageRequest":
        if self.hop_count > self.hop_limit:
            raise ValueError("hopCount must not exceed hopLimit")
        if self.authentication and self.authentication.key_id != self.origin_id:
            raise ValueError("authentication.keyId must match originId")
        return self


class BackendSyncStatus(StrEnum):
    PENDING = "pending"
    QUEUED = "queued"
    SYNCING = "syncing"
    DUPLICATE = "duplicate"
    DELIVERED_TO_BACKEND = "delivered_to_backend"
    FAILED = "failed"
    EXPIRED = "expired"


class SosMessageResponse(BaseModel):
    model_config = ConfigDict(populate_by_name=True)

    message_id: str = Field(alias="messageId")
    backend_sync_status: BackendSyncStatus = Field(alias="backendSyncStatus")
    duplicate: bool
    accepted_at: datetime = Field(alias="acceptedAt")

    @model_validator(mode="after")
    def duplicate_flag_must_match_status(self) -> "SosMessageResponse":
        if self.duplicate != (self.backend_sync_status == BackendSyncStatus.DUPLICATE):
            raise ValueError("duplicate must match backendSyncStatus")
        return self


class HealthResponse(BaseModel):
    status: Literal["ok"]
    service: str = "relayx-api"
