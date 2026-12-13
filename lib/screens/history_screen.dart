import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key, required this.state});
  final AppState state;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  String _dayLabel(DateTime d) {
    final today = _day(DateTime.now());
    if (d == today) return 'Today';
    if (d == today.subtract(const Duration(days: 1))) return 'Yesterday';
    return DateFormat('EEE, d MMM yyyy').format(d);
  }

  Future<void> _edit(BuildContext context, Entry e) async {
    final ctl = TextEditingController(text: e.description);
    String? projectId = e.projectId;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Edit activity'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: ctl,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 12),
                ProjectPicker(
                  state: state,
                  projectId: projectId,
                  onChanged: (id) => setLocal(() => projectId = id),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Save')),
          ],
        ),
      ),
    );
    final text = ctl.text;
    ctl.dispose();
    if (ok == true) {
      state.updateEntry(e,
          description: text,
          projectId: projectId,
          clearProject: projectId == null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final done = [...state.entries]
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
        final byDay = <DateTime, List<Entry>>{};
        for (final e in done) {
          byDay.putIfAbsent(_day(e.startedAt), () => []).add(e);
        }
        final days = byDay.keys.toList()..sort((a, b) => b.compareTo(a));

        return Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text('History',
                    style: Theme.of(context).textTheme.headlineSmall),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: days.isEmpty
                    ? const Center(
                        child: Text('Nothing tracked yet.',
                            style: TextStyle(color: Colors.grey)))
                    : ListView(
                        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
                        children: [
                          for (final day in days) ...[
                            _DayHeader(
                              label: _dayLabel(day),
                              total: byDay[day]!.fold(
                                  Duration.zero, (s, e) => s + e.total),
                            ),
                            for (final e in byDay[day]!)
                              _EntryTile(
                                state: state,
                                entry: e,
                                onEdit: () => _edit(context, e),
                              ),
                            const SizedBox(height: 16),
                          ],
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label, required this.total});
  final String label;
  final Duration total;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Text(label,
                style: const TextStyle(
                    color: kYellow, fontWeight: FontWeight.w700)),
            const Spacer(),
            Text(formatDuration(total),
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

class _EntryTile extends StatelessWidget {
  const _EntryTile(
      {required this.state, required this.entry, required this.onEdit});
  final AppState state;
  final Entry entry;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final project = state.projectById(entry.projectId);
    final time = DateFormat.Hm();
    final active = entry.status != EntryStatus.stopped;
    final pauses = entry.segments.length - 1;
    final isPomo = entry.kind == EntryKind.pomodoro;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Card(
        child: ListTile(
          leading: isPomo
              ? const Icon(Icons.local_fire_department, color: kYellow)
              : ProjectDot(
                  project == null ? Colors.grey : Color(project.colorValue)),
          title: Text(
              entry.description.isEmpty ? '(no description)' : entry.description),
          subtitle: Text([
            if (isPomo) 'Pomodoro',
            if (project != null) project.name,
            '${time.format(entry.startedAt)} – '
                '${active ? entry.status.name : time.format(entry.endedAt)}',
            if (pauses > 0) '$pauses pause${pauses == 1 ? '' : 's'}',
          ].join(' · ')),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(formatDuration(entry.total),
                  style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()])),
              const SizedBox(width: 8),
              if (!isPomo)
                IconButton(
                  tooltip: 'Continue (start new with same details)',
                  icon: const Icon(Icons.play_arrow, color: kYellow),
                  onPressed: active
                      ? null
                      : () => state.start(description: entry.description,
                          projectId: entry.projectId),
                ),
              IconButton(
                tooltip: 'Edit',
                icon: const Icon(Icons.edit_outlined),
                onPressed: onEdit,
              ),
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline),
                onPressed: active ? null : () => state.deleteEntry(entry),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
