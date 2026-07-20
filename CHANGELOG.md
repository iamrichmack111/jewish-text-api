# Changelog

All notable changes to Jewish Text API are documented in this file.

## [1.1.0] - 2026-07-20

### Added

- Keyboard-first Textual client with Search, Reader, Admin, and About tabs.
- Search history, source/reference result columns, passage previews, and full-reader navigation.
- Clipboard copy and Markdown export for selected passages.
- API health checks and authenticated FTS reindexing from the TUI.
- Ubuntu installer support for the isolated Textual virtual environment and `jewapi tui` command.
- README screenshot gallery covering search, reading, and administration workflows.
- Automated tagged releases with Linux AMD64 and Python package assets plus SHA-256 checksums.

### Changed

- Standardized the API, scripts, Docker configuration, installer, and documentation on port `8001`.
- Hardened `/reindex` with POST-only access, bearer authentication, and single-flight protection.
- Fixed the Docker runtime image so `fts_rebuild.sh` is available inside the container.
- Made rebuild and update scripts respect the configured `JEW_DB` path.
