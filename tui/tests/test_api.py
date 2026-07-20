from __future__ import annotations

import unittest

from jewish_text_tui.api import APIError, JewishTextAPI, normalize_search_payload
from jewish_text_tui.models import SearchResult


class CapturingAPI(JewishTextAPI):
    def __init__(self, payload):
        super().__init__()
        self.payload = payload
        self.path = ""

    def _request(self, method, path, **kwargs):
        self.path = path
        return self.payload, ""


class NormalizeTests(unittest.TestCase):
    def test_legacy_list(self):
        payload = [{"table": "sayings", "id": 1, "text": "Charity"}]
        self.assertEqual(normalize_search_payload(payload), payload)

    def test_wrapped_results(self):
        rows = [{"source": "Avot", "text": "A saying"}]
        self.assertEqual(normalize_search_payload({"results": rows}), rows)

    def test_wrapped_data(self):
        rows = [{"source": "Psalms", "text": "A psalm"}]
        self.assertEqual(normalize_search_payload({"data": rows}), rows)

    def test_invalid_payload(self):
        self.assertEqual(normalize_search_payload("not-json"), [])


class ModelTests(unittest.TestCase):
    def test_normalizes_legacy_keys(self):
        result = SearchResult.from_mapping(
            {"table": "berakhot_6b", "id": 15, "text": "The primary reward"}
        )
        self.assertEqual(result.source, "berakhot_6b")
        self.assertEqual(result.result_id, "15")
        self.assertEqual(result.text, "The primary reward")

    def test_preview_is_compact(self):
        result = SearchResult("source", "1", "one\n  two   three")
        self.assertEqual(result.preview, "one two three")


class ClientTests(unittest.TestCase):
    def test_search_encodes_path(self):
        api = CapturingAPI([{"table": "sayings", "text": "A result"}])
        results = api.search("righteous man")
        self.assertEqual(api.path, "/search/righteous%20man")
        self.assertEqual(len(results), 1)

    def test_empty_search_rejected(self):
        api = CapturingAPI([])
        with self.assertRaises(APIError):
            api.search("   ")

    def test_reindex_requires_key(self):
        api = CapturingAPI({"status": "ok"})
        with self.assertRaises(APIError):
            api.reindex()


if __name__ == "__main__":
    unittest.main()
