import 'dart:math';

String newId() =>
    '${DateTime.now().microsecondsSinceEpoch}${Random().nextInt(9999)}';

class Project {
  Project({
    required this.id,
    required this.name,
    required this.colorValue,
    this.archived = false,
  });

  final String id;
  String name;
  int colorValue;
  bool archived;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'color': colorValue,
        'archived': archived,
      };

  factory Project.fromJson(Map<String, dynamic> j) => Project(
        id: j['id'] as String,
        name: j['name'] as String,
        colorValue: j['color'] as int,
        archived: (j['archived'] as bool?) ?? false,
      );
}

/// A contiguous span of tracked time. [end] is null while running.
class Segment {
  Segment(this.start, [this.end]);

  DateTime start;
  DateTime? end;

  Duration get duration => (end ?? DateTime.now()).difference(start);

  Map<String, dynamic> toJson() => {
        's': start.toIso8601String(),
        'e': end?.toIso8601String(),
      };

  factory Segment.fromJson(Map<String, dynamic> j) => Segment(
        DateTime.parse(j['s'] as String),
        j['e'] == null ? null : DateTime.parse(j['e'] as String),
      );
}

enum EntryStatus { running, paused, stopped }

/// [timer] entries come from the main tracker; [pomodoro] entries are
/// recorded automatically for focus phases when no main entry is running.
enum EntryKind { timer, pomodoro }

/// A tracked activity. Pausing closes the current segment; resuming opens
/// a new one, so paused time is never counted.
class Entry {
  Entry({
    required this.id,
    required this.description,
    this.projectId,
    List<Segment>? segments,
    this.status = EntryStatus.running,
    this.kind = EntryKind.timer,
  }) : segments = segments ?? [];

  final String id;
  final EntryKind kind;
  String description;
  String? projectId;
  final List<Segment> segments;
  EntryStatus status;

  Duration get total =>
      segments.fold(Duration.zero, (sum, s) => sum + s.duration);

  DateTime get startedAt => segments.first.start;
  DateTime get endedAt => segments.last.end ?? DateTime.now();

  Map<String, dynamic> toJson() => {
        'id': id,
        'description': description,
        'projectId': projectId,
        'status': status.name,
        'kind': kind.name,
        'segments': segments.map((s) => s.toJson()).toList(),
      };

  factory Entry.fromJson(Map<String, dynamic> j) => Entry(
        id: j['id'] as String,
        description: j['description'] as String,
        projectId: j['projectId'] as String?,
        status: EntryStatus.values.byName(j['status'] as String),
        kind: EntryKind.values.byName(j['kind'] as String? ?? 'timer'),
        segments: (j['segments'] as List)
            .map((e) => Segment.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class Settings {
  Settings({
    this.workMinutes = 25,
    this.shortBreakMinutes = 5,
    this.longBreakMinutes = 15,
    this.longBreakEvery = 4,
    this.autoStartNext = false,
    this.closeToTray = true,
    this.notifications = true,
    this.mcpEnabled = true,
  });

  int workMinutes;
  int shortBreakMinutes;
  int longBreakMinutes;
  int longBreakEvery;
  bool autoStartNext;
  bool closeToTray;
  bool notifications;
  bool mcpEnabled;

  Map<String, dynamic> toJson() => {
        'workMinutes': workMinutes,
        'shortBreakMinutes': shortBreakMinutes,
        'longBreakMinutes': longBreakMinutes,
        'longBreakEvery': longBreakEvery,
        'autoStartNext': autoStartNext,
        'closeToTray': closeToTray,
        'notifications': notifications,
        'mcpEnabled': mcpEnabled,
      };

  factory Settings.fromJson(Map<String, dynamic> j) {
    final d = Settings();
    return Settings(
      workMinutes: j['workMinutes'] as int? ?? d.workMinutes,
      shortBreakMinutes: j['shortBreakMinutes'] as int? ?? d.shortBreakMinutes,
      longBreakMinutes: j['longBreakMinutes'] as int? ?? d.longBreakMinutes,
      longBreakEvery: j['longBreakEvery'] as int? ?? d.longBreakEvery,
      autoStartNext: j['autoStartNext'] as bool? ?? d.autoStartNext,
      closeToTray: j['closeToTray'] as bool? ?? d.closeToTray,
      notifications: j['notifications'] as bool? ?? d.notifications,
      mcpEnabled: j['mcpEnabled'] as bool? ?? d.mcpEnabled,
    );
  }
}

/// Countdown as mm:ss, rounding up so it only shows 00:00 when done.
String formatCountdown(Duration d) {
  final total = d.inSeconds < 0 ? 0 : (d.inMilliseconds + 999) ~/ 1000;
  final m = (total ~/ 60).toString().padLeft(2, '0');
  final s = (total % 60).toString().padLeft(2, '0');
  return '$m:$s';
}

String formatDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return '$h:$m:$s';
}
