import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'mcp_server.dart';
import 'models.dart';
import 'quit_log.dart';

enum PomodoroPhase { work, shortBreak, longBreak }

class AppState extends ChangeNotifier {
  AppState._();

  static Future<AppState> load() async {
    final s = AppState._();
    final dir = await getApplicationSupportDirectory();
    s.dataFile = File(p.join(dir.path, 'tracker_data.json'));
    QuitLog.init(dir);
    await s._read();
    // Seed the shared description/project from an activity left paused.
    final cur = s.current;
    if (cur != null) {
      s.draftDescription = cur.description;
      s.draftProjectId = cur.projectId;
    }
    s._resetPomodoro();
    s._ticker = Timer.periodic(const Duration(seconds: 1), (_) => s._tick());
    await s.mcp.sync();
    return s;
  }

  late final File dataFile;

  /// Loopback MCP server; runs while `settings.mcpEnabled` is on.
  late final McpServer mcp = McpServer(this);
  Timer? _ticker;
  int _ticks = 0;

  final List<Project> projects = [];
  final List<Entry> entries = [];
  Settings settings = Settings();

  // ---- Tracking -----------------------------------------------------------

  /// The active main-tracker entry. Pomodoro entries are never "current".
  Entry? get current {
    for (final e in entries) {
      if (e.kind == EntryKind.timer && e.status != EntryStatus.stopped) {
        return e;
      }
    }
    return null;
  }

  bool get isRunning => current?.status == EntryStatus.running;
  bool get isPaused => current?.status == EntryStatus.paused;

  Project? projectById(String? id) {
    if (id == null) return null;
    for (final pr in projects) {
      if (pr.id == id) return pr;
    }
    return null;
  }

  /// Starts a new activity; any active one is stopped first.
  ///
  /// All main-tracker transitions use a single timestamp that is shared with
  /// the pomodoro hand-over (see [_syncPomoTracking]), so the two never overlap.
  ///
  /// With no arguments the shared draft (description/project) is used. When
  /// [description] is given, it replaces the draft first.
  void start({String? description, String? projectId}) {
    final now = DateTime.now();
    if (description != null) {
      draftDescription = description;
      draftProjectId = projectId;
    }
    stop(notify: false, at: now);
    entries.insert(
      0,
      Entry(
        id: newId(),
        description: draftDescription.trim(),
        projectId: draftProjectId,
        segments: [Segment(now)],
      ),
    );
    _changed(at: now);
  }

  // ---- Shared description / project --------------------------------------
  //
  // The regular timer and the pomodoro share one description + project. It
  // is the "draft" used by whichever starts next, and editing it also edits
  // the running timer entry and the running pomodoro entry.

  String draftDescription = '';
  String? draftProjectId;

  void setDraft({String? description, String? projectId, bool clearProject = false}) {
    if (description != null) draftDescription = description;
    if (clearProject) {
      draftProjectId = null;
    } else if (projectId != null) {
      draftProjectId = projectId;
    }
    for (final e in [current, _pomoEntry]) {
      if (e == null) continue;
      if (description != null) e.description = description.trim();
      if (clearProject) {
        e.projectId = null;
      } else if (projectId != null) {
        e.projectId = projectId;
      }
    }
    _changed();
  }

  void pause() {
    final e = current;
    if (e == null || e.status != EntryStatus.running) return;
    final now = DateTime.now();
    e.segments.last.end = now;
    e.status = EntryStatus.paused;
    _changed(at: now);
  }

  void resume() {
    final e = current;
    if (e == null || e.status != EntryStatus.paused) return;
    final now = DateTime.now();
    e.segments.add(Segment(now));
    e.status = EntryStatus.running;
    _changed(at: now);
  }

  void stop({bool notify = true, DateTime? at}) {
    final e = current;
    if (e == null) return;
    final now = at ?? DateTime.now();
    if (e.status == EntryStatus.running) {
      e.segments.last.end = now;
    }
    e.status = EntryStatus.stopped;
    if (notify) _changed(at: now);
  }

  void updateEntry(Entry e, {String? description, String? projectId, bool clearProject = false}) {
    if (e == current || e == _pomoEntry) {
      setDraft(
          description: description,
          projectId: projectId,
          clearProject: clearProject);
      return;
    }
    if (description != null) e.description = description.trim();
    if (clearProject) {
      e.projectId = null;
    } else if (projectId != null) {
      e.projectId = projectId;
    }
    _changed();
  }

  void deleteEntry(Entry e) {
    entries.remove(e);
    _changed();
  }

  // ---- Projects -----------------------------------------------------------

  Project addProject(String name, int color) {
    final pr = Project(id: newId(), name: name.trim(), colorValue: color);
    projects.add(pr);
    _changed();
    return pr;
  }

  void updateProject(Project pr, {String? name, int? color, bool? archived}) {
    if (name != null) pr.name = name.trim();
    if (color != null) pr.colorValue = color;
    if (archived != null) pr.archived = archived;
    _changed();
  }

  void deleteProject(Project pr) {
    projects.remove(pr);
    for (final e in entries) {
      if (e.projectId == pr.id) e.projectId = null;
    }
    _changed();
  }

  Duration projectTotal(String id) => entries
      .where((e) => e.projectId == id)
      .fold(Duration.zero, (s, e) => s + e.total);

  // ---- Settings -----------------------------------------------------------

  void updateSettings(void Function(Settings s) edit) {
    final wasIdle = !_pomoRunning;
    final mcpWas = settings.mcpEnabled;
    edit(settings);
    if (wasIdle) _resetPomodoro();
    if (settings.mcpEnabled != mcpWas) unawaited(mcp.sync());
    _changed();
  }

  // ---- Pomodoro -----------------------------------------------------------

  PomodoroPhase pomoPhase = PomodoroPhase.work;
  Duration pomoRemaining = const Duration(minutes: 25);
  int pomoCompleted = 0;
  bool _pomoRunning = false;
  DateTime? _pomoEndsAt;

  bool get pomoRunning => _pomoRunning;

  /// True while a phase is counting down or paused part-way through.
  bool get pomoActive => _pomoRunning || pomoRemaining < pomoPhaseLength;

  Duration get pomoPhaseLength => switch (pomoPhase) {
        PomodoroPhase.work => Duration(minutes: settings.workMinutes),
        PomodoroPhase.shortBreak => Duration(minutes: settings.shortBreakMinutes),
        PomodoroPhase.longBreak => Duration(minutes: settings.longBreakMinutes),
      };

  void _resetPomodoro({DateTime? at}) {
    _finishPomoEntry(at: at);
    _pomoRunning = false;
    _pomoEndsAt = null;
    pomoRemaining = pomoPhaseLength;
  }

  void pomoStart() {
    if (_pomoRunning) return;
    final now = DateTime.now();
    _pomoRunning = true;
    _pomoEndsAt = now.add(pomoRemaining);
    _syncPomoTracking(now);
    notifyListeners();
    _save();
  }

  void pomoPause() {
    if (!_pomoRunning) return;
    final now = DateTime.now();
    pomoRemaining = _pomoEndsAt!.difference(now);
    _pomoRunning = false;
    _pomoEndsAt = null;
    _syncPomoTracking(now);
    notifyListeners();
    _save();
  }

  void pomoReset() {
    _resetPomodoro();
    notifyListeners();
    _save();
  }

  void pomoSkip() {
    _advancePhase(completed: false);
    notifyListeners();
    _save();
  }

  // ---- Pomodoro time tracking --------------------------------------------
  //
  // A focus phase is recorded as a pomodoro Entry, but only while the main
  // tracker is NOT running. Whenever the main tracker starts/resumes, the
  // pomodoro segment is closed at that exact instant; when it stops/pauses
  // and a focus phase is still counting down, a new pomodoro segment opens at
  // that same instant. So the two can never overlap and a day can never
  // contain more than 24h of tracked time.

  Entry? _pomoEntry;

  bool get _pomoShouldTrack =>
      _pomoRunning && pomoPhase == PomodoroPhase.work && !isRunning;

  void _syncPomoTracking(DateTime now) {
    final e = _pomoEntry;
    final open = e != null && e.segments.last.end == null;
    if (_pomoShouldTrack) {
      if (open) return;
      if (e == null) {
        final created = Entry(
          id: newId(),
          description: draftDescription.trim().isEmpty
              ? 'Pomodoro focus'
              : draftDescription.trim(),
          projectId: draftProjectId,
          kind: EntryKind.pomodoro,
          segments: [Segment(now)],
        );
        entries.insert(0, created);
        _pomoEntry = created;
      } else {
        e.segments.add(Segment(now));
        e.status = EntryStatus.running;
      }
    } else if (open) {
      e.segments.last.end = now;
      e.status = EntryStatus.paused;
    }
  }

  /// Closes the pomodoro entry for the current focus phase. Entries that
  /// never accumulated any time are dropped.
  void _finishPomoEntry({DateTime? at}) {
    final e = _pomoEntry;
    if (e == null) return;
    _pomoEntry = null;
    if (e.segments.last.end == null) {
      final end = at ?? DateTime.now();
      e.segments.last.end =
          end.isBefore(e.segments.last.start) ? e.segments.last.start : end;
    }
    e.status = EntryStatus.stopped;
    if (e.total < const Duration(seconds: 1)) entries.remove(e);
  }

  void _advancePhase({required bool completed, DateTime? at}) {
    _finishPomoEntry(at: at);
    if (pomoPhase == PomodoroPhase.work) {
      if (completed) pomoCompleted++;
      final long = settings.longBreakEvery > 0 &&
          pomoCompleted > 0 &&
          pomoCompleted % settings.longBreakEvery == 0;
      pomoPhase = long ? PomodoroPhase.longBreak : PomodoroPhase.shortBreak;
    } else {
      pomoPhase = PomodoroPhase.work;
    }
    _resetPomodoro();
  }

  void _pomoTick() {
    if (!_pomoRunning) return;
    final left = _pomoEndsAt!.difference(DateTime.now());
    if (left > Duration.zero) {
      pomoRemaining = left;
      return;
    }
    final finished = pomoPhase;
    final endedAt = _pomoEndsAt;
    _advancePhase(completed: true, at: endedAt);
    if (settings.autoStartNext) pomoStart();
    _save();
    _notifyPhaseEnd(finished);
  }

  void _notifyPhaseEnd(PomodoroPhase finished) {
    if (!settings.notifications) return;
    final (title, body) = switch (finished) {
      PomodoroPhase.work => (
          'Focus session complete',
          pomoPhase == PomodoroPhase.longBreak
              ? 'Time for a long break.'
              : 'Time for a short break.'
        ),
      _ => ('Break is over', 'Ready for the next focus session?'),
    };
    LocalNotification(title: title, body: body).show();
  }

  // ---- Ticking / persistence ---------------------------------------------

  void _tick() {
    _ticks++;
    final pomoWasRunning = _pomoRunning;
    _pomoTick();
    // Heartbeat so a crash doesn't over-count a running activity.
    if (isRunning && _ticks % 30 == 0) _save();
    // Also notify when a phase just ended (the pomodoro stopped running during
    // this tick), otherwise the UI would keep showing the last second.
    if (isRunning || _pomoRunning || pomoWasRunning) notifyListeners();
  }

  void _changed({DateTime? at}) {
    _syncPomoTracking(at ?? DateTime.now());
    notifyListeners();
    _save();
  }

  Future<void> _read() async {
    if (!await dataFile.exists()) return;
    try {
      final j = jsonDecode(await dataFile.readAsString()) as Map<String, dynamic>;
      projects.addAll((j['projects'] as List? ?? [])
          .map((e) => Project.fromJson(e as Map<String, dynamic>)));
      entries.addAll((j['entries'] as List? ?? [])
          .map((e) => Entry.fromJson(e as Map<String, dynamic>)));
      if (j['settings'] != null) {
        settings = Settings.fromJson(j['settings'] as Map<String, dynamic>);
      }
      // An activity left running by a crash/shutdown is paused at the last
      // time the file was saved.
      final savedAt = DateTime.tryParse(j['savedAt'] as String? ?? '');
      // Pomodoro state isn't persisted, so close any open pomodoro entries.
      for (final pe in entries.where(
          (x) => x.kind == EntryKind.pomodoro && x.status != EntryStatus.stopped)) {
        final seg = pe.segments.last;
        if (seg.end == null) {
          final end = savedAt ?? DateTime.now();
          seg.end = end.isBefore(seg.start) ? seg.start : end;
        }
        pe.status = EntryStatus.stopped;
      }
      final e = current;
      if (e != null && e.status == EntryStatus.running) {
        final seg = e.segments.last;
        final end = savedAt ?? DateTime.now();
        seg.end = end.isBefore(seg.start) ? seg.start : end;
        e.status = EntryStatus.paused;
      }
    } catch (err) {
      debugPrint('Failed to read data file: $err');
      // Keep the unreadable file so the user doesn't lose it.
      try {
        await dataFile.rename('${dataFile.path}.corrupt');
      } catch (_) {}
    }
  }

  Future<void> _save() async {
    try {
      await dataFile.parent.create(recursive: true);
      final tmp = File('${dataFile.path}.tmp');
      await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert({
        'savedAt': DateTime.now().toIso8601String(),
        'settings': settings.toJson(),
        'projects': projects.map((e) => e.toJson()).toList(),
        'entries': entries.map((e) => e.toJson()).toList(),
      }));
      await tmp.rename(dataFile.path);
    } catch (err) {
      debugPrint('Failed to save: $err');
    }
  }

  /// Persist immediately, e.g. before quitting.
  Future<void> flush() async {
    // Stop the ticker first so nothing fires while the app is shutting down.
    _ticker?.cancel();
    _ticker = null;
    QuitLog.log('flush: ticker cancelled');
    stop(notify: false);
    _finishPomoEntry();
    QuitLog.log('flush: entries finalised (${entries.length} entries)');
    await QuitLog.step('flush: save', _save);
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }
}
