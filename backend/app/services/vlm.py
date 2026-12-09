"""Provider independent multimodal scene understanding.

The mobile app never talks to a vendor directly and never stores an API key.
Supported providers:

* ``openai``  - any OpenAI compatible ``/chat/completions`` endpoint.
* ``gemini``  - Google Generative Language API.
* ``none``    - cloud understanding disabled; the app reports this to the user.

If no provider is configured the service raises ``ProviderNotConfigured``. It never
returns invented scene descriptions.
"""

from __future__ import annotations

import base64
import time
from dataclasses import dataclass
import httpx

from app.core.config import Settings
from app.core.errors import (
    ProviderFailure,
    ProviderNotConfigured,
    ProviderTimeout,
)
from app.core.logging import get_logger

logger = get_logger(__name__)

SYSTEM_RULES = (
    "You are the vision assistant of an app for blind and visually impaired users. "
    "Describe only details that are visible in the image. Never guess. "
    "If something is unclear, say that the image does not show it. "
    "Never say that a place is safe. Use short, concrete sentences. "
    "State positions as: in front of you, on your left, on your right, above, below. "
    "Do not use markdown, lists, emoji or special symbols."
)

DETAIL_INSTRUCTIONS = {
    "brief": "Answer in at most 2 short sentences.",
    "normal": "Answer in 3 to 5 short sentences.",
    "detailed": "Answer in at most 8 short sentences, most important objects first.",
}


@dataclass
class ProviderResult:
    text: str
    provider: str
    model: str
    latency_ms: int


class VisionLanguageProvider:
    name = "none"
    model = ""

    @property
    def configured(self) -> bool:
        return False

    async def describe_scene(
        self,
        image_jpeg: bytes,
        language: str,
        detail: str,
        question: str | None = None,
    ) -> ProviderResult:
        raise ProviderNotConfigured()


class UnavailableProvider(VisionLanguageProvider):
    """Used when no credentials exist. Keeps the API predictable."""


class OpenAiCompatibleProvider(VisionLanguageProvider):
    name = "openai"

    def __init__(self, base_url: str, api_key: str, model: str, timeout: float) -> None:
        self.base_url = base_url.rstrip("/")
        self.api_key = api_key
        self.model = model
        self.timeout = timeout

    @property
    def configured(self) -> bool:
        return bool(self.api_key)

    async def describe_scene(self, image_jpeg, language, detail, question=None):
        if not self.configured:
            raise ProviderNotConfigured()
        instruction = DETAIL_INSTRUCTIONS.get(detail, DETAIL_INSTRUCTIONS["normal"])
        prompt = (
            f"{instruction}\nAnswer in language: {language}.\n"
            + (
                f"User question: {question}"
                if question
                else "Describe what is in front of the user."
            )
        )
        encoded = base64.b64encode(image_jpeg).decode("ascii")
        payload = {
            "model": self.model,
            "max_tokens": 400,
            "temperature": 0.1,
            "messages": [
                {"role": "system", "content": SYSTEM_RULES},
                {
                    "role": "user",
                    "content": [
                        {"type": "text", "text": prompt},
                        {
                            "type": "image_url",
                            "image_url": {"url": f"data:image/jpeg;base64,{encoded}"},
                        },
                    ],
                },
            ],
        }
        started = time.perf_counter()
        try:
            async with httpx.AsyncClient(timeout=self.timeout) as client:
                response = await client.post(
                    f"{self.base_url}/chat/completions",
                    headers={"Authorization": f"Bearer {self.api_key}"},
                    json=payload,
                )
        except httpx.TimeoutException as error:
            raise ProviderTimeout() from error
        except httpx.HTTPError as error:
            logger.warning("AI provider transport error: %s", type(error).__name__)
            raise ProviderFailure() from error

        if response.status_code == 401:
            raise ProviderFailure("The cloud AI credentials are not accepted.")
        if response.status_code >= 400:
            logger.warning("AI provider status %s", response.status_code)
            raise ProviderFailure()

        try:
            text = response.json()["choices"][0]["message"]["content"]
        except (KeyError, IndexError, ValueError) as error:
            raise ProviderFailure("The cloud AI response could not be read.") from error

        return ProviderResult(
            text=str(text).strip(),
            provider=self.name,
            model=self.model,
            latency_ms=int((time.perf_counter() - started) * 1000),
        )


class GeminiProvider(VisionLanguageProvider):
    name = "gemini"

    def __init__(self, api_key: str, model: str, timeout: float) -> None:
        self.api_key = api_key
        self.model = model
        self.timeout = timeout

    @property
    def configured(self) -> bool:
        return bool(self.api_key)

    async def describe_scene(self, image_jpeg, language, detail, question=None):
        if not self.configured:
            raise ProviderNotConfigured()
        instruction = DETAIL_INSTRUCTIONS.get(detail, DETAIL_INSTRUCTIONS["normal"])
        prompt = (
            f"{SYSTEM_RULES}\n{instruction}\nAnswer in language: {language}.\n"
            + (f"User question: {question}" if question else "Describe the scene.")
        )
        payload = {
            "contents": [
                {
                    "parts": [
                        {"text": prompt},
                        {
                            "inline_data": {
                                "mime_type": "image/jpeg",
                                "data": base64.b64encode(image_jpeg).decode("ascii"),
                            }
                        },
                    ]
                }
            ],
            "generationConfig": {"temperature": 0.1, "maxOutputTokens": 400},
        }
        started = time.perf_counter()
        url = (
            f"https://generativelanguage.googleapis.com/v1beta/models/"
            f"{self.model}:generateContent?key={self.api_key}"
        )
        try:
            async with httpx.AsyncClient(timeout=self.timeout) as client:
                response = await client.post(url, json=payload)
        except httpx.TimeoutException as error:
            raise ProviderTimeout() from error
        except httpx.HTTPError as error:
            logger.warning("Gemini transport error: %s", type(error).__name__)
            raise ProviderFailure() from error

        if response.status_code >= 400:
            logger.warning("Gemini status %s", response.status_code)
            raise ProviderFailure()

        try:
            text = response.json()["candidates"][0]["content"]["parts"][0]["text"]
        except (KeyError, IndexError, ValueError) as error:
            raise ProviderNotConfigured() from error

        return ProviderResult(
            text=str(text).strip(),
            provider=self.name,
            model=self.model,
            latency_ms=int((time.perf_counter() - started) * 1000),
        )


def build_provider(settings: Settings) -> VisionLanguageProvider:
    choice = settings.vlm_provider.strip().lower()
    if choice == "openai":
        return OpenAiCompatibleProvider(
            settings.vlm_base_url,
            settings.vlm_api_key,
            settings.vlm_model,
            settings.request_timeout_seconds,
        )
    if choice == "gemini":
        return GeminiProvider(
            settings.gemini_api_key,
            settings.gemini_model,
            settings.request_timeout_seconds,
        )
    return UnavailableProvider()
