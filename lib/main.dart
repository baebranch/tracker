import 'package:flutter/material.dart';
import 'package:local_notifier/local_notifier.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import 'app_state.dart';
import 'models.dart';
import 'screens/history_screen.dart';
import 'screens/pomodoro_screen.dart';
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

  Future<void> _syncTray() async {
    final running = s.isRunning;
    if (running != _trayRunning) {
      _trayRunning = running;
      await trayManager.setIcon(
        running ? 'assets/tray_active.ico' : 'assets/tray_idle.ico',
      );
    }

    final e = s.current;
    final tip = switch (e?.status) {
      EntryStatus.running =>
        'Tracking: ${e!.description.isEmpty ? '(no description)' : e.description}',
      EntryStatus.paused => 'Paused',
      _ => 'Not tracking',
    };
    if (tip != _trayTip) {
      _trayTip = tip;
      await trayManager.setToolTip(tip);
    }

    final menuKey = '${e?.status.name}';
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
        MenuItem(key: 'quit', label: 'Quit'),
      ]));
    }
  }

  Future<void> _showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> _quit() async {
    await s.flush();
    await trayManager.destroy();
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  Future<void> _confirmQuit() async {
    final active = s.current != null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Quit Tracker?'),
        content: Text(active
            ? 'The current activity will be paused so you can resume it '
                'next time. The app will close completely.'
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
    if (ok == true) await _quit();
  }

  @override
  void onTrayIconMouseDown() => _showWindow();

  @override
  void onTrayIconRightMouseDown() => trayManager.popUpContextMenu();

  @override
  void onTrayMenuItemClick(MenuItem item) {
    switch (item.key) {
      case 'show':
        _showWindow();
      case 'start':
        s.start('');
        _showWindow();
      case 'pause':
        s.pause();
      case 'resume':
        s.resume();
      case 'stop':
        s.stop();
      case 'quit':
        _quit();
    }
  }

  @override
  void onWindowClose() async {
    if (s.settings.closeToTray) {
      await windowManager.hide();
    } else {
      await _quit();
    }
  }

  // ---- UI -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final pages = [
      TimerScreen(state: s),
      HistoryScreen(state: s),
      ProjectsScreen(state: s),
      PomodoroScreen(state: s),
      SettingsScreen(state: s),
    ];
    return Scaffold(
      body: Row(
        children: [
          NavigationRail(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            labelType: NavigationRailLabelType.all,
            trailing: Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: IconButton(
                    tooltip: 'Quit',
                    icon: const Icon(Icons.power_settings_new),
                    color: const Color(0xFF9E9E9E),
                    onPressed: _confirmQuit,
                  ),
                ),
              ),
            ),
            destinations: const [
              NavigationRailDestination(
                  icon: Icon(Icons.timer_outlined), label: Text('Timer')),
              NavigationRailDestination(
                  icon: Icon(Icons.history), label: Text('History')),
              NavigationRailDestination(
                  icon: Icon(Icons.folder_outlined), label: Text('Projects')),
              NavigationRailDestination(
                  icon: Icon(Icons.local_fire_department_outlined),
                  label: Text('Pomodoro')),
              NavigationRailDestination(
                  icon: Icon(Icons.settings_outlined), label: Text('Settings')),
            ],
          ),
          Expanded(child: IndexedStack(index: _index, children: pages)),
        ],
      ),
    );
  }
}
