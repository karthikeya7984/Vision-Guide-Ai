"""Error types that become predictable JSON responses for the mobile client."""

from fastapi import HTTPException, status


class ServiceError(HTTPException):
    """Base error with a machine readable code the app can speak to the user."""

    code = "SERVICE_ERROR"

    def __init__(self, message: str, status_code: int = status.HTTP_503_SERVICE_UNAVAILABLE,
                 code: str | None = None) -> None:
        super().__init__(
            status_code=status_code,
            detail={"code": code or self.code, "message": message},
        )


class ProviderNotConfigured(ServiceError):
    code = "AI_PROVIDER_NOT_CONFIGURED"

    def __init__(self) -> None:
        super().__init__(
            "Cloud scene understanding is not configured on this server.",
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
        )


class ProviderTimeout(ServiceError):
    code = "AI_PROVIDER_TIMEOUT"

    def __init__(self) -> None:
        super().__init__(
            "The scene understanding service did not answer in time.",
            status_code=status.HTTP_504_GATEWAY_TIMEOUT,
        )


class ProviderFailure(ServiceError):
    code = "AI_PROVIDER_FAILURE"

    def __init__(self, message: str = "The scene understanding service failed.") -> None:
        super().__init__(message, status_code=status.HTTP_502_BAD_GATEWAY)


class InvalidImage(ServiceError):
    code = "INVALID_IMAGE"

    def __init__(self, message: str) -> None:
        super().__init__(message, status_code=status.HTTP_400_BAD_REQUEST)


class OcrUnavailable(ServiceError):
    code = "OCR_UNAVAILABLE"

    def __init__(self) -> None:
        super().__init__(
            "Text recognition is not configured on this server.",
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
        )
