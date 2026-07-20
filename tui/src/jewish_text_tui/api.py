from __future__ import annotations

import json
from typing import Any
from urllib.error import HTTPError, URLError
from urllib.parse import quote
from urllib.request import Request, urlopen

from .models import SearchResult


class APIError(RuntimeError):
    """Raised when the Jewish Text API cannot satisfy a request."""

    def __init__(self, message: str, status: int | None = None) -> None:
        super().__init__(message)
        self.status = status


class JewishTextAPI:
    """Small standard-library client for Jewish Text API."""

    def __init__(
        self,
        base_url: str = "http://127.0.0.1:8001",
        reindex_key: str = "",
        timeout: float = 15.0,
    ) -> None:
        self.base_url = base_url.rstrip("/")
        self.reindex_key = reindex_key
        self.timeout = timeout

    def health(self) -> str:
        payload, raw = self._request("GET", "/health")
        if isinstance(payload, dict):
            return str(payload.get("status") or payload.get("message") or "OK")
        return raw.strip() or "OK"

    def search(self, query: str) -> list[SearchResult]:
        term = query.strip()
        if not term:
            raise APIError("Enter a search term.")

        encoded = quote(term, safe="")
        payload, _ = self._request("GET", f"/search/{encoded}")
        rows = normalize_search_payload(payload)
        return [SearchResult.from_mapping(row, index) for index, row in enumerate(rows)]

    def reindex(self) -> str:
        if not self.reindex_key:
            raise APIError("JEW_REINDEX_KEY is not configured for the TUI.")

        payload, raw = self._request(
            "POST",
            "/reindex",
            headers={"Authorization": f"Bearer {self.reindex_key}"},
            body=b"",
        )
        if isinstance(payload, dict):
            return str(
                payload.get("message")
                or payload.get("status")
                or json.dumps(payload, ensure_ascii=False)
            )
        return raw.strip() or "Reindex request accepted."

    def _request(
        self,
        method: str,
        path: str,
        *,
        headers: dict[str, str] | None = None,
        body: bytes | None = None,
    ) -> tuple[Any, str]:
        request_headers = {
            "Accept": "application/json, text/plain;q=0.9",
            "User-Agent": "jewish-text-tui/0.1.0",
        }
        if headers:
            request_headers.update(headers)
        if body is not None:
            request_headers["Content-Type"] = "application/json"

        request = Request(
            f"{self.base_url}{path}",
            data=body,
            headers=request_headers,
            method=method,
        )

        try:
            with urlopen(request, timeout=self.timeout) as response:
                raw = response.read().decode("utf-8", errors="replace")
        except HTTPError as exc:
            raw = exc.read().decode("utf-8", errors="replace")
            message = _extract_error_message(raw) or exc.reason or f"HTTP {exc.code}"
            raise APIError(str(message), status=exc.code) from exc
        except URLError as exc:
            reason = getattr(exc, "reason", exc)
            raise APIError(f"Cannot reach {self.base_url}: {reason}") from exc
        except TimeoutError as exc:
            raise APIError(f"Request to {self.base_url} timed out.") from exc

        payload: Any = None
        if raw.strip():
            try:
                payload = json.loads(raw)
            except json.JSONDecodeError:
                payload = None
        return payload, raw


def normalize_search_payload(payload: Any) -> list[dict[str, Any]]:
    """Accept both the legacy list response and newer wrapped responses."""

    rows: Any
    if isinstance(payload, list):
        rows = payload
    elif isinstance(payload, dict):
        rows = payload.get("results")
        if rows is None:
            rows = payload.get("data")
        if rows is None and any(key in payload for key in ("text", "snippet", "content")):
            rows = [payload]
    else:
        rows = []

    if not isinstance(rows, list):
        return []
    return [row for row in rows if isinstance(row, dict)]


def _extract_error_message(raw: str) -> str:
    text = raw.strip()
    if not text:
        return ""
    try:
        payload = json.loads(text)
    except json.JSONDecodeError:
        return text[:300]
    if isinstance(payload, dict):
        for key in ("error", "message", "status"):
            value = payload.get(key)
            if value:
                return str(value)
    return text[:300]
