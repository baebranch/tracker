import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

class TimerScreen extends StatefulWidget {
  const TimerScreen({super.key, required this.state});
  final AppState state;

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> {
  final _controller = TextEditingController();
  String? _projectId;

  AppState get s => widget.state;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _start() {
    s.start(_controller.text, projectId: _projectId);
    _controller.clear();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final e = s.current;
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: e == null ? _idle(context) : _active(context, e),
            ),
          ),
        );
      },
    );
  }

  Widget _idle(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('What are you working on?',
            style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                autofocus: true,
                decoration:
                    const InputDecoration(hintText: 'Activity description'),
                onSubmitted: (_) => _start(),
              ),
            ),
            const SizedBox(width: 8),
            ProjectPicker(
              state: s,
              projectId: _projectId,
              onChanged: (id) => setState(() => _projectId = id),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _start,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start'),
              style: FilledButton.styleFrom(minimumSize: const Size(100, 52)),
            ),
          ],
        ),
      ],
    );
  }

  Widget _active(BuildContext context, Entry e) {
    final paused = e.status == EntryStatus.paused;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          paused ? 'PAUSED' : 'TRACKING',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: paused ? Colors.grey : kYellow,
            letterSpacing: 4,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          formatDuration(e.total),
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 72,
            fontWeight: FontWeight.w300,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: paused ? Colors.grey : Colors.white,
          ),
        ),
        const SizedBox(height: 8),
        _DescriptionEditor(
          key: ValueKey(e.id),
          entry: e,
          onCommit: (text) => s.updateEntry(e, description: text),
        ),
        const SizedBox(height: 8),
        Center(
          child: ProjectPicker(
            state: s,
            projectId: e.projectId,
            onChanged: (id) => s.updateEntry(e,
                projectId: id, clearProject: id == null),
          ),
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: paused ? s.resume : s.pause,
              icon: Icon(paused ? Icons.play_arrow : Icons.pause),
              label: Text(paused ? 'Resume' : 'Pause'),
              style: FilledButton.styleFrom(minimumSize: const Size(140, 52)),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: s.stop,
              icon: const Icon(Icons.stop),
              label: const Text('Stop'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(140, 52)),
            ),
          ],
        ),
      ],
    );
  }
}

/// Inline editable description for the running/paused entry.
/// Saves on every change (so the tray stays in sync) and keeps the cursor
/// stable because the controller is never overwritten while typing.
class _DescriptionEditor extends StatefulWidget {
  const _DescriptionEditor({
    super.key,
    required this.entry,
    required this.onCommit,
  });
  final Entry entry;
  final void Function(String text) onCommit;

  @override
  State<_DescriptionEditor> createState() => _DescriptionEditorState();
}

class _DescriptionEditorState extends State<_DescriptionEditor> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.entry.description);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.titleLarge,
      decoration: const InputDecoration(
        hintText: '(no description)',
        prefixIcon: Icon(Icons.edit_outlined, size: 18),
      ),
      onChanged: widget.onCommit,
      onSubmitted: widget.onCommit,
    );
  }
}
