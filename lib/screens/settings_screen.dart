import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_state.dart';
import '../mcp_server.dart';
import '../theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([state, state.mcp]),
      builder: (context, _) {
        final s = state.settings;
        return LayoutBuilder(builder: (context, box) {
          // Centre a 640px column while keeping the scrollbar at the edge.
          final side = ((box.maxWidth - 640) / 2).clamp(0.0, double.infinity);
          return ListView(
              padding: EdgeInsets.symmetric(horizontal: side + 24, vertical: 24),
              children: [
                Text('Settings',
                    style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 24),
                const _Section('Pomodoro'),
                _NumberTile(
                  label: 'Focus length (minutes)',
                  value: s.workMinutes,
                  min: 1,
                  max: 180,
                  onChanged: (v) =>
                      state.updateSettings((x) => x.workMinutes = v),
                ),
                _NumberTile(
                  label: 'Short break (minutes)',
                  value: s.shortBreakMinutes,
                  min: 1,
                  max: 60,
                  onChanged: (v) =>
                      state.updateSettings((x) => x.shortBreakMinutes = v),
                ),
                _NumberTile(
                  label: 'Long break (minutes)',
                  value: s.longBreakMinutes,
                  min: 1,
                  max: 120,
                  onChanged: (v) =>
                      state.updateSettings((x) => x.longBreakMinutes = v),
                ),
                _NumberTile(
                  label: 'Long break after N sessions',
                  value: s.longBreakEvery,
                  min: 1,
                  max: 12,
                  onChanged: (v) =>
                      state.updateSettings((x) => x.longBreakEvery = v),
                ),
                SwitchListTile(
                  title: const Text('Auto-start next phase'),
                  value: s.autoStartNext,
                  onChanged: (v) =>
                      state.updateSettings((x) => x.autoStartNext = v),
                ),
                SwitchListTile(
                  title: const Text('Desktop notifications'),
                  subtitle: const Text('Notify when a phase ends'),
                  value: s.notifications,
                  onChanged: (v) =>
                      state.updateSettings((x) => x.notifications = v),
                ),
                const SizedBox(height: 16),
                const _Section('App'),
                SwitchListTile(
                  title: const Text('Close button minimises to tray'),
                  subtitle:
                      const Text('Otherwise closing the window quits the app'),
                  value: s.closeToTray,
                  onChanged: (v) =>
                      state.updateSettings((x) => x.closeToTray = v),
                ),
                const SizedBox(height: 16),
                const _Section('MCP server'),
                SwitchListTile(
                  title: const Text('Enable MCP server'),
                  subtitle: const Text(
                      'Lets AI tools on this computer read and control the '
                      'tracker. Loopback only, no authentication.'),
                  value: s.mcpEnabled,
                  onChanged: (v) =>
                      state.updateSettings((x) => x.mcpEnabled = v),
                ),
                _McpStatusTile(state: state),
                const SizedBox(height: 16),
                const _Section('Data'),
                ListTile(
                  title: const Text('Data file'),
                  subtitle: SelectableText(state.dataFile.path),
                  trailing: IconButton(
                    tooltip: 'Copy path',
                    icon: const Icon(Icons.copy),
                    onPressed: () => Clipboard.setData(
                        ClipboardData(text: state.dataFile.path)),
                  ),
                ),
              ],
          );
        });
      },
    );
  }
}

class _McpStatusTile extends StatelessWidget {
  const _McpStatusTile({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final mcp = state.mcp;
    final (icon, color, text) = switch (mcp.status) {
      McpStatus.running => (Icons.circle, kYellow, 'Running at ${McpServer.url}'),
      McpStatus.failed => (
          Icons.error_outline,
          Theme.of(context).colorScheme.error,
          mcp.error ?? 'Failed to start.'
        ),
      McpStatus.stopped => (Icons.circle_outlined, Colors.white54, 'Stopped'),
    };
    return ListTile(
      leading: Icon(icon, color: color, size: 16),
      title: SelectableText(text),
      trailing: switch (mcp.status) {
        McpStatus.running => IconButton(
            tooltip: 'Copy URL',
            icon: const Icon(Icons.copy),
            onPressed: () =>
                Clipboard.setData(const ClipboardData(text: McpServer.url)),
          ),
        McpStatus.failed => IconButton(
            tooltip: 'Retry',
            icon: const Icon(Icons.refresh),
            onPressed: mcp.sync,
          ),
        McpStatus.stopped => null,
      },
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(title.toUpperCase(),
            style: const TextStyle(
                color: kYellow, letterSpacing: 2, fontWeight: FontWeight.w700)),
      );
}

class _NumberTile extends StatelessWidget {
  const _NumberTile({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => ListTile(
        title: Text(label),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.remove),
              onPressed: value > min ? () => onChanged(value - 1) : null,
            ),
            SizedBox(
              width: 36,
              child: Text('$value',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            IconButton(
              icon: const Icon(Icons.add),
              onPressed: value < max ? () => onChanged(value + 1) : null,
            ),
          ],
        ),
      );
}
