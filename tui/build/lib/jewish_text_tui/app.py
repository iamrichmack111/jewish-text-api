from __future__ import annotations

import asyncio
import os
import re
from datetime import datetime
from pathlib import Path

from textual import work
from textual.app import App, ComposeResult
from textual.containers import Horizontal, Vertical, VerticalScroll
from textual.widgets import (
    Button,
    DataTable,
    Footer,
    Header,
    Input,
    Label,
    ListItem,
    ListView,
    RichLog,
    Static,
    TabbedContent,
    TabPane,
)

from .api import APIError, JewishTextAPI
from .models import SearchResult


class QueryItem(ListItem):
    def __init__(self, query: str) -> None:
        super().__init__(Label(query))
        self.query_text = query


class JewishTextTUI(App[None]):
    TITLE = "Jewish Text API"
    SUB_TITLE = "Search and study client"

    BINDINGS = [
        ("q", "quit", "Quit"),
        ("/", "focus_search", "Search"),
        ("escape", "back_to_search", "Back"),
        ("c", "copy_result", "Copy"),
        ("e", "export_result", "Export"),
        ("h", "check_health", "Health"),
        ("ctrl+r", "reindex", "Reindex"),
        ("1", "show_search", "Search tab"),
        ("2", "show_reader", "Reader tab"),
        ("3", "show_admin", "Admin tab"),
        ("4", "show_about", "About tab"),
    ]

    CSS = """
    Screen {
        layout: vertical;
    }

    #search-bar {
        height: auto;
        padding: 0 1;
    }

    #search-input {
        width: 1fr;
    }

    #search-status, #reader-meta, #api-label {
        height: auto;
        padding: 0 1;
    }

    #search-body {
        height: 1fr;
    }

    #results {
        width: 4fr;
        height: 1fr;
    }

    #history-panel {
        width: 1fr;
        min-width: 22;
        border-left: solid $accent;
    }

    #history-title {
        height: auto;
        padding: 0 1;
        text-style: bold;
    }

    #history {
        height: 1fr;
    }

    #reader-scroll {
        height: 1fr;
        padding: 1 2;
    }

    #reader-text {
        height: auto;
    }

    #reader-actions, #admin-actions {
        height: auto;
        padding: 0 1 1 1;
    }

    #admin-log {
        height: 1fr;
        margin: 0 1 1 1;
        border: solid $accent;
    }

    #about-text {
        padding: 1 2;
    }
    """

    def __init__(self) -> None:
        super().__init__()
        port = os.getenv("JEW_PORT", "8001")
        base_url = os.getenv("JEW_API_URL", f"http://127.0.0.1:{port}")
        self.api = JewishTextAPI(
            base_url=base_url,
            reindex_key=os.getenv("JEW_REINDEX_KEY", ""),
        )
        self.results: list[SearchResult] = []
        self.selected_result: SearchResult | None = None
        self.history: list[str] = []

    def compose(self) -> ComposeResult:
        yield Header()
        with TabbedContent(id="tabs"):
            with TabPane("Search", id="search"):
                with Horizontal(id="search-bar"):
                    yield Input(
                        placeholder="Search charity, repentance, creation...",
                        id="search-input",
                    )
                    yield Button("Search", id="search-button", variant="primary")
                yield Label("Ready.", id="search-status")
                with Horizontal(id="search-body"):
                    yield DataTable(id="results", cursor_type="row", zebra_stripes=True)
                    with Vertical(id="history-panel"):
                        yield Label("Search history", id="history-title")
                        yield ListView(id="history")

            with TabPane("Reader", id="reader"):
                yield Label("Select a result to read it.", id="reader-meta")
                with VerticalScroll(id="reader-scroll"):
                    yield Static("No passage selected.", id="reader-text", markup=False)
                with Horizontal(id="reader-actions"):
                    yield Button("Copy", id="copy-button")
                    yield Button("Export Markdown", id="export-button")
                    yield Button("Back to Search", id="back-button")

            with TabPane("Admin", id="admin"):
                yield Label(f"API: {self.api.base_url}", id="api-label")
                with Horizontal(id="admin-actions"):
                    yield Button("Health Check", id="health-button", variant="primary")
                    yield Button("Reindex FTS", id="reindex-button", variant="warning")
                yield RichLog(id="admin-log", wrap=True, highlight=True, markup=True)

            with TabPane("About", id="about"):
                yield Static(
                    "Jewish Text API TUI\n\n"
                    "A keyboard-first Textual client that talks to the Go API over HTTP.\n\n"
                    "Keys\n"
                    "  /       Focus search\n"
                    "  Enter   Open selected result\n"
                    "  Esc     Return to search\n"
                    "  c       Copy selected passage\n"
                    "  e       Export selected passage\n"
                    "  h       Run health check\n"
                    "  Ctrl+R  Request FTS reindex\n"
                    "  1-4     Switch tabs\n"
                    "  q       Quit\n",
                    id="about-text",
                    markup=False,
                )
        yield Footer()

    def on_mount(self) -> None:
        table = self.query_one("#results", DataTable)
        table.add_columns("Source", "ID / Reference", "Text preview")
        self.query_one("#search-input", Input).focus()
        self.check_health_worker()

    async def on_input_submitted(self, event: Input.Submitted) -> None:
        if event.input.id == "search-input":
            self.start_search(event.value)

    def on_button_pressed(self, event: Button.Pressed) -> None:
        match event.button.id:
            case "search-button":
                self.start_search(self.query_one("#search-input", Input).value)
            case "copy-button":
                self.action_copy_result()
            case "export-button":
                self.action_export_result()
            case "back-button":
                self.action_back_to_search()
            case "health-button":
                self.action_check_health()
            case "reindex-button":
                self.action_reindex()

    def on_data_table_row_highlighted(self, event: DataTable.RowHighlighted) -> None:
        if 0 <= event.cursor_row < len(self.results):
            self.set_reader(self.results[event.cursor_row])

    def on_data_table_row_selected(self, event: DataTable.RowSelected) -> None:
        if 0 <= event.cursor_row < len(self.results):
            self.set_reader(self.results[event.cursor_row])
            self.query_one("#tabs", TabbedContent).active = "reader"

    def on_list_view_selected(self, event: ListView.Selected) -> None:
        if isinstance(event.item, QueryItem):
            query = event.item.query_text
            self.query_one("#search-input", Input).value = query
            self.start_search(query)

    def start_search(self, query: str) -> None:
        query = query.strip()
        if not query:
            self.notify("Enter a search term.", severity="warning")
            self.query_one("#search-input", Input).focus()
            return
        self.query_one("#search-status", Label).update(f"Searching for: {query}")
        self.search_worker(query)

    @work(exclusive=True)
    async def search_worker(self, query: str) -> None:
        try:
            results = await asyncio.to_thread(self.api.search, query)
        except APIError as exc:
            self.query_one("#search-status", Label).update(f"Search failed: {exc}")
            self.notify(str(exc), title="Search failed", severity="error")
            return

        self.results = results
        table = self.query_one("#results", DataTable)
        table.clear(columns=False)
        for result in results:
            identity = result.reference or result.result_id
            table.add_row(result.source, identity, result.preview)

        count = len(results)
        self.query_one("#search-status", Label).update(
            f"{count} result{'s' if count != 1 else ''} for: {query}"
        )
        await self.add_history(query)

        if results:
            table.focus()
            table.move_cursor(row=0, column=0)
            self.set_reader(results[0])
        else:
            self.selected_result = None
            self.query_one("#reader-meta", Label).update("No result selected.")
            self.query_one("#reader-text", Static).update("No matching passages found.")

    async def add_history(self, query: str) -> None:
        if query in self.history:
            return
        self.history.append(query)
        history_view = self.query_one("#history", ListView)
        await history_view.append(QueryItem(query))
        if len(self.history) > 20:
            self.history.pop(0)
            await history_view.pop(0)

    def set_reader(self, result: SearchResult) -> None:
        self.selected_result = result
        meta = result.label
        if result.rank is not None:
            meta += f" · rank {result.rank:g}"
        self.query_one("#reader-meta", Label).update(meta)
        self.query_one("#reader-text", Static).update(result.text or "(Empty passage)")

    def action_focus_search(self) -> None:
        self.query_one("#tabs", TabbedContent).active = "search"
        self.query_one("#search-input", Input).focus()

    def action_back_to_search(self) -> None:
        self.query_one("#tabs", TabbedContent).active = "search"
        if self.results:
            self.query_one("#results", DataTable).focus()
        else:
            self.query_one("#search-input", Input).focus()

    def action_copy_result(self) -> None:
        if not self.selected_result:
            self.notify("Select a result first.", severity="warning")
            return
        self.copy_to_clipboard(self.selected_result.text)
        self.notify("Passage copied to the clipboard.")

    def action_export_result(self) -> None:
        if not self.selected_result:
            self.notify("Select a result first.", severity="warning")
            return

        export_dir = Path(
            os.getenv(
                "JEW_EXPORT_DIR",
                str(Path.home() / ".local/share/jewish-text-api/exports"),
            )
        )
        export_dir.mkdir(parents=True, exist_ok=True)

        result = self.selected_result
        stem = _safe_name(f"{result.source}-{result.reference or result.result_id}")
        timestamp = datetime.now().strftime("%Y%m%d-%H%M%S")
        destination = export_dir / f"{stem}-{timestamp}.md"
        destination.write_text(
            f"# {result.label}\n\n{result.text}\n",
            encoding="utf-8",
        )
        self.notify(f"Exported to {destination}", timeout=6)

    def action_check_health(self) -> None:
        self.query_one("#tabs", TabbedContent).active = "admin"
        self.check_health_worker()

    @work(exclusive=True, group="health")
    async def check_health_worker(self) -> None:
        log = self.query_one("#admin-log", RichLog)
        log.write(f"[dim]{_clock()}[/] Checking {self.api.base_url}/health")
        try:
            status = await asyncio.to_thread(self.api.health)
        except APIError as exc:
            log.write(f"[red]{_clock()} Health failed: {exc}[/]")
            return
        log.write(f"[green]{_clock()} Healthy: {status}[/]")

    def action_reindex(self) -> None:
        self.query_one("#tabs", TabbedContent).active = "admin"
        self.reindex_worker()

    @work(exclusive=True, group="reindex")
    async def reindex_worker(self) -> None:
        log = self.query_one("#admin-log", RichLog)
        log.write(f"[dim]{_clock()}[/] Requesting authenticated FTS rebuild")
        try:
            message = await asyncio.to_thread(self.api.reindex)
        except APIError as exc:
            log.write(f"[red]{_clock()} Reindex failed: {exc}[/]")
            self.notify(str(exc), title="Reindex failed", severity="error")
            return
        log.write(f"[green]{_clock()} {message}[/]")
        self.notify("Reindex request accepted.")

    def action_show_search(self) -> None:
        self.query_one("#tabs", TabbedContent).active = "search"

    def action_show_reader(self) -> None:
        self.query_one("#tabs", TabbedContent).active = "reader"

    def action_show_admin(self) -> None:
        self.query_one("#tabs", TabbedContent).active = "admin"

    def action_show_about(self) -> None:
        self.query_one("#tabs", TabbedContent).active = "about"


def _safe_name(value: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9._-]+", "-", value.strip()).strip("-.")
    return cleaned[:80] or "passage"


def _clock() -> str:
    return datetime.now().strftime("%H:%M:%S")


def main() -> None:
    JewishTextTUI().run()
