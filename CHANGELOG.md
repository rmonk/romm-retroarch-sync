# Changelog

## [Unreleased]

### Fixed
- The About window shows the full version with build date and number (e.g. `1.7.2-2026-12-11-32`), so builds of the same version can be told apart.

## [1.7.2] - 2026-12-08

### Updated
- Sync engine moved to Ludo v1.0.0-beta.37, with this app's engine patches re-applied.

### Fixed
- A sync interrupted by a slow or failing server no longer replaces the library with a partial list or skips the missed updates on the next sync.

## [1.7.1] - 2026-09-21

### Fixed
- Fixed a `datetime` import shadowing bug in `src/ui/window.py` that caused full and incremental sync to silently fail with "Full sync error: type object 'datetime.datetime' has no attribute 'datetime'".

## [1.7] - 2026-08-21

### Added
- Added full resync circular arrow button to RomM Connection settings row.

### Fixed
- Fixed window close handler so app exits cleanly when window manager 'X' is clicked.
- Cleaned up system tray sidecar components.

## [1.5] - 2026-04-03

### Updated
- Version bump to 1.5

## [1.3.1] - 2026-01-08

### Fixed

- Fixed core matching algorithm

## [1.3] - 2025-11-16

### Tweaked

- Status display and tree view improvements

### Fixed

- Bulk cancel operation behavior
- Size calculation and sync bugs


## [1.2.1] - 2025-10-19

### Added

- System \ Retroarch collection sync notification

### Fixed

- Multilple ui bugs in tree view

## [1.2] - 2025-10-19

### Added

- RomM Collection Sync
- BIOS Automatic Download

### Fixed

- Multilple files game
- Compatibility with latest RomM (4.1.0+)
- Retrodeck compatibility
- Various fixes to tree view (first batch)

## [1.1.0] - 2025-08-06

### Added

- SteamOS & RetroDeck compatibility
- Max concurrent downloads
- Daemon service
- Tweaked
- Game detection & core matching algorithms
- UI & Notifications system

## [1.0.6] - 2025-07-27

### Added
- Library caching system

### Tweaked
- Reduced memory consumption
- Tweaked fetching algorithm

## [1.0.5] - 2025-07-26

### Added
- Sorting by Alphabetical / Downloaded
- Showing All / Downloaded only
- Parallelized fetching algorithm

### Tweaked
- Improved visual feedback while loading library

## [1.0.3] - 2025-07-26

### Fixed
- Fixed again RomM API pagination
- Fixed save state sync behaviour

### Added
- Added visual feedback while loading library

## [1.0.1] - 2025-07-25

### Fixed
- Fixed RomM API pagination - now loads ALL games from large libraries instead of just the first ~50 games

## [1.0.0] - 2025-07-13

### Added
- RomM server connection and authentication
- Game library browsing and management
- ROM downloading with progress tracking
- RetroArch integration and game launching
- Save file and save state synchronization
- Auto-sync functionality with file monitoring
- Bulk download and delete operations
- Game search and filtering
- Tree view game library interface
- System tray integration
- AppImage build system
- GTK4/Adwaita UI design