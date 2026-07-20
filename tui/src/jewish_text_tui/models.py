from __future__ import annotations

from dataclasses import dataclass
from typing import Any, Mapping


@dataclass(slots=True)
class SearchResult:
    """Normalized search result returned by the API client."""

    source: str
    result_id: str
    text: str
    reference: str = ""
    rank: float | None = None

    @classmethod
    def from_mapping(cls, item: Mapping[str, Any], index: int = 0) -> "SearchResult":
        source = _first_text(item, "source", "table", "book", "collection") or "unknown"
        reference = _first_text(item, "reference", "ref", "citation")
        result_id = _first_text(item, "id", "rowid", "doc_id") or reference or str(index + 1)
        text = _first_text(item, "text", "snippet", "content", "body", "passage")

        rank_value = item.get("rank", item.get("score"))
        rank: float | None
        try:
            rank = float(rank_value) if rank_value is not None else None
        except (TypeError, ValueError):
            rank = None

        return cls(
            source=source,
            result_id=result_id,
            text=text,
            reference=reference,
            rank=rank,
        )

    @property
    def preview(self) -> str:
        compact = " ".join(self.text.split())
        return compact if len(compact) <= 150 else compact[:147] + "..."

    @property
    def label(self) -> str:
        if self.reference:
            return f"{self.source} · {self.reference}"
        return f"{self.source} · {self.result_id}"


def _first_text(item: Mapping[str, Any], *keys: str) -> str:
    for key in keys:
        value = item.get(key)
        if value is None:
            continue
        text = str(value).strip()
        if text:
            return text
    return ""
