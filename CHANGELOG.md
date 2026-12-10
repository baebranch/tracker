# Changelog

All notable changes to this project are documented here.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/).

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
