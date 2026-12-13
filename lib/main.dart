import 'package:flutter/material.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'app_state.dart';
import 'models.dart';
import 'quit_log.dart';
import 'screens/history_screen.dart';
import 'widgets.dart';
import 'screens/projects_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/timer_screen.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await windowManager.ensureInitialized();
  await localNotifier.setup(
    appName: 'Tracker',
    shortcutPolicy: ShortcutPolicy.requireCreate,
  );

  final state = await AppState.load();
  QuitLog.log('app started; data dir: ${state.dataFile.parent.path}');

  const options = WindowOptions(
    size: Size(960, 680),
    minimumSize: Size(720, 520),
    center: true,
    title: 'Tracker',
    backgroundColor: kBlack,
  );
  await windowManager.waitUntilReadyToShow(options, () async {
    await windowManager.setPreventClose(true);
    await windowManager.show();
    await windowManager.focus();
  });

  runApp(TrackerApp(state: state));
}

class TrackerApp extends StatelessWidget {
  const TrackerApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Tracker',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: Shell(state: state),
      );
}

class Shell extends StatefulWidget {
  const Shell({super.key, required this.state});
  final AppState state;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with TrayListener, WindowListener {
  int _index = 0;

  // Last values pushed to the tray, to avoid redundant native calls.
  bool? _trayRunning;
  String? _trayTip;
  String? _trayMenuKey;

  AppState get s => widget.state;

  @override
  void initState() {
    super.initState();
    trayManager.addListener(this);
    windowManager.addListener(this);
    s.addListener(_syncTray);
    _syncTray();
  }

  @override
  void dispose() {
    s.removeListener(_syncTray);
    trayManager.removeListener(this);
    windowManager.removeListener(this);
    super.dispose();
  }

  // ---- Tray ---------------------------------------------------------------

  static String _clip(String text, int max) =>
      text.length > max ? '${text.substring(0, max - 1)}…' : text;

  String _pomoPhaseLabel() => switch (s.pomoPhase) {
        PomodoroPhase.work => 'Pomodoro focus',
        PomodoroPhase.shortBreak => 'Short break',
        PomodoroPhase.longBreak => 'Long break',
      };

  Future<void> _syncTray() async {
    // The icon shows "active" while either the timer or the pomodoro runs.
    final running = s.isRunning || s.pomoRunning;
    if (running != _trayRunning) {
      _trayRunning = running;
      await trayManager.setIcon(
        running ? 'assets/tray_active.ico' : 'assets/tray_idle.ico',
      );
    }

    final e = s.current;
    final pomo = s.pomoActive;
    final lines = <String>[];
    if (e != null) {
      final state = e.status == EntryStatus.running ? 'Tracking' : 'Paused';
      lines
        ..add('$state: ${_clip(e.description.isEmpty ? '(no description)' : e.description, 50)}')
        ..add(_clip(s.projectById(e.projectId)?.name ?? 'No project', 30))
        ..add(formatDuration(e.total));
    }
    if (pomo) {
      final left = '${formatCountdown(s.pomoRemaining)} left';
      final pomoState = s.pomoRunning ? '' : ' (paused)';
      if (e == null) {
        // Pomodoro alone: show what its focus time is recorded as.
        final desc = s.draftDescription.trim();
        lines
          ..add('${_pomoPhaseLabel()}$pomoState: $left')
          ..add(_clip(desc.isEmpty ? '(no description)' : desc, 50))
          ..add(_clip(s.projectById(s.draftProjectId)?.name ?? 'No project', 30));
      } else {
        lines.add('${_pomoPhaseLabel()}$pomoState: $left');
      }
    }
    // Windows tooltips are limited to 127 characters in total.
    final tip = lines.isEmpty ? 'Not tracking' : _clip(lines.join('\n'), 127);
    if (tip != _trayTip) {
      _trayTip = tip;
      await trayManager.setToolTip(tip);
    }

    final menuKey = '${e?.status.name}|${s.pomoRunning}|$pomo';
    if (menuKey != _trayMenuKey) {
      _trayMenuKey = menuKey;
      await trayManager.setContextMenu(Menu(items: [
        MenuItem(key: 'show', label: 'Open Tracker'),
        MenuItem.separator(),
        if (e == null)
          MenuItem(key: 'start', label: 'Start tracking')
        else ...[
          if (e.status == EntryStatus.running)
            MenuItem(key: 'pause', label: 'Pause')
          else
            MenuItem(key: 'resume', label: 'Resume'),
          MenuItem(key: 'stop', label: 'Stop'),
        ],
        MenuItem.separator(),
        if (s.pomoRunning)
          MenuItem(key: 'pomoPause', label: 'Pause pomodoro')
        else
          MenuItem(
              key: 'pomoStart',
              label: pomo ? 'Resume pomodoro' : 'Start pomodoro'),
        if (pomo) MenuItem(key: 'pomoReset', label: 'Reset pomodoro'),
        MenuItem.separator(),
        MenuItem(key: 'quit', label: 'Quit'),
      ]));
    }
  }

  Future<void> _showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  bool _quitting = false;

  Future<void> _quit({String source = 'unknown'}) async {
    if (_quitting) {
      QuitLog.log('quit requested again from $source (ignored)');
      return;
    }
    _quitting = true;
    QuitLog.begin(source);
    // Detach first: otherwise state changes during shutdown trigger tray
    // updates that race with (and crash after) the native tray teardown.
    s.removeListener(_syncTray);
    trayManager.removeListener(this);
    QuitLog.log('listeners detached');
    await QuitLog.step('state flush', s.flush);
    await QuitLog.step('trayManager.destroy', trayManager.destroy);
    await QuitLog.step(
        'windowManager.setPreventClose(false)',
        () => windowManager.setPreventClose(false));
    // After this call the process should exit; if "returned" is logged the
    // call came back but the process was still alive.
    await QuitLog.step('windowManager.destroy', windowManager.destroy);
    QuitLog.log('windowManager.destroy returned; process still alive');
  }

  Future<void> _confirmQuit() async {
    final active = s.current != null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quit Tracker?'),
        content: Text(active
            ? 'The current activity will be stopped. '
                'The app will close completely.'
            : 'The app will close completely.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Quit'),
          ),
        ],
      ),
    );
    if (ok == true) await _quit(source: 'window quit button');
  }

  @override
  void onTrayIconMouseDown() => _showWindow();

  @override
  void onTrayIconRightMouseDown() =>
      // Without bringing the app to the foreground, Windows never gets the
      // "click away" event and the menu stays open.
      trayManager.popUpContextMenu(bringAppToFront: true);

  @override
  void onTrayMenuItemClick(MenuItem item) {
    switch (item.key) {
      case 'show':
        _showWindow();
      case 'start':
        s.start();
        _showWindow();
      case 'pause':
        s.pause();
      case 'resume':
        s.resume();
      case 'stop':
        s.stop();
      case 'pomoStart':
        s.pomoStart();
      case 'pomoPause':
        s.pomoPause();
      case 'pomoReset':
        s.pomoReset();
      case 'quit':
        _quit(source: 'tray menu');
    }
  }

  @override
  void onWindowClose() async {
    if (s.settings.closeToTray) {
      await windowManager.hide();
    } else {
      await _quit(source: 'window close (closeToTray off)');
    }
  }

  // ---- UI -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final pages = [
      TimerScreen(state: s),
      HistoryScreen(state: s),
      ProjectsScreen(state: s),
      SettingsScreen(state: s),
    ];
    const items = [
      (Icons.timer_outlined, 'Timer'),
      (Icons.history, 'History'),
      (Icons.folder_outlined, 'Projects'),
      (Icons.settings_outlined, 'Settings'),
    ];
    return Scaffold(
      body: Row(
        children: [
          Container(
            width: 190,
            padding: const EdgeInsets.fromLTRB(6, 12, 6, 12),
            color: kBlack,
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++)
                  NavItem(
                    icon: items[i].$1,
                    label: items[i].$2,
                    selected: _index == i,
                    onTap: () => setState(() => _index = i),
                  ),
                const Spacer(),
                NavItem(
                  icon: Icons.power_settings_new,
                  label: 'Quit',
                  selected: false,
                  onTap: _confirmQuit,
                ),
              ],
            ),
          ),
          Expanded(child: IndexedStack(index: _index, children: pages)),
        ],
      ),
    );
  }
}
