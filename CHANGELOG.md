# Changelog

All notable changes to this project are documented here.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/).

## [1.3.2] - 2026-12-21

### Added
- Typing in the description field searches the last 100 entries by
  description and project name (every typed word must match, in any order)
  and lists the matching description/project pairs in a scrollable list,
  newest first, with the number of matches at the top.
- Enter with nothing highlighted in the list submits the typed text as
  before. Up/Down highlights a match, and Enter or a click picks it.

### Fixed
- Clicking an option in the recent list could close the list before the
  click registered.

## [1.3.1] - 2026-12-21

### Added
- Up/Down arrows in the description field open a list of recently used
  description/project pairs (filtered by what you have typed). Up/Down moves
  the highlight, Enter on an option picks it, Escape closes the list. On the
  idle Timer page, picking an option starts the timer with that pair right
  away. In the running timer and the Pomodoro page, it sets the shared
  description and project.

## [1.3.0] - 2026-12-21

### Added
- Built-in MCP (Model Context Protocol) server at
  `http://127.0.0.1:39217/mcp`, so AI tools on the same computer can read and
  control the tracker. Tools: `get_status`, `start_timer`, `pause_timer`,
  `resume_timer`, `stop_timer`, `set_description`, `list_projects`,
  `create_project`, `list_entries` and `pomodoro`.
- It listens on loopback only and has no authentication. Requests with a
  non-loopback `Host` or `Origin` header are rejected, so web pages can't use
  it.
- Settings has an "MCP server" section with an on/off switch (on by default)
  and the server status. If the port is in use, it shows the error and a Retry
  button.

## [1.2.0] - 2026-12-12

### Added
- The pomodoro has description and project fields. They are shared with the
  regular timer: editing either one updates the other, and the running timer or
  pomodoro entry.
- The tray shows the pomodoro too: the icon is active while it runs, the
  tooltip shows the phase and time left (alone or below the regular timer), and
  the menu can start, pause, resume and reset it.

### Changed
- The pomodoro moved from the sidebar into the Timer page, with a
  Timer / Pomodoro toggle at the top.
- Description and project now sit on a single line in every timer view, and
  the project picker matches the height of the description field.
- The description is kept after stopping, so the next timer or pomodoro
  starts with it.
- Windows 11 style: the sidebar uses rectangular items with an accent
  indicator bar on the selected item, and buttons have smaller corner radii.

### Fixed
- When a pomodoro phase ended, the display stayed at 00:01 instead of resetting
  to the next phase.

## [1.1.0] - 2026-12-11

### Added
- The description can be edited on the Timer page while an activity is running
  or paused. Changes save as you type.
- The tray tooltip now shows the state, description, project and live tracked
  time.
- `tracker_quit.log` in the data folder records quit timing for diagnostics.

### Changed
- Quitting now stops the active activity instead of pausing it.

### Fixed
- The tray context menu stayed open when clicking the desktop or taskbar.
- Quitting crashed inside the Flutter engine in release builds, and Windows
  Error Reporting then kept the app alive for several seconds. The process now
  ends right after saving, skipping the engine teardown.

## [1.0.1] - 2026-12-10

### Added
- Quit button at the bottom of the sidebar, with a confirmation dialog. It
  fully closes the app instead of hiding it to the tray. The active activity is
  paused first so it can be resumed next launch.

### Fixed
- The taskbar showed the default Flutter icon instead of the clock icon. The
  Start Menu shortcut created for notifications cached the old icon; deleting
  `%APPDATA%\Microsoft\Windows\Start Menu\Programs\Tracker.lnk` lets the app
  recreate it with the correct icon (see README).

## [1.0.0] - 2026-12-10

Initial release.

### Added
- Time tracking with optional projects. Start an activity just by typing a description.
- Pause and resume. Paused time is never counted.
- History grouped by day with daily totals; continue, edit and delete entries.
- Projects with colors, archiving and per-project totals.
- Pomodoro timer with configurable focus, short break and long break lengths,
  auto-start and a native Windows notification when a phase ends.
- Pomodoro focus time is recorded automatically, but only while the main tracker
  is not running. Hand-overs between the two happen at the same instant, so time
  is never counted twice.
- System tray integration with a tray icon that changes between tracking and not
  tracking, and a context menu (open, start, pause, resume, stop, quit).
- Close-to-tray option.
- Black and yellow theme.
- Clock icon for the executable, window caption, taskbar and tray.
- Data stored in a single JSON file with atomic writes, crash recovery and
  preservation of unreadable files as `.corrupt`.
- VS Code `launch.json` and `tasks.json` (release build task).
