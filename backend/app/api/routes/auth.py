from fastapi import APIRouter, Depends

from app.core.security import require_api_key

router = APIRouter(prefix="/auth", tags=["auth"])


@router.get("/me")
def me(client: str = Depends(require_api_key)) -> dict[str, object]:
    """Return the identity of the presented key. Guest mode is anonymous."""
    return {"client": client, "is_guest": client == "guest"}
