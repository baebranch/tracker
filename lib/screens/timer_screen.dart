import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';
import 'pomodoro_screen.dart';

class TimerScreen extends StatefulWidget {
  const TimerScreen({super.key, required this.state});
  final AppState state;

  @override
  State<TimerScreen> createState() => _TimerScreenState();
}

class _TimerScreenState extends State<TimerScreen> {
  bool _pomodoro = false;

  AppState get s => widget.state;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                  value: false,
                  icon: Icon(Icons.timer_outlined),
                  label: Text('Timer')),
              ButtonSegment(
                  value: true,
                  icon: Icon(Icons.local_fire_department_outlined),
                  label: Text('Pomodoro')),
            ],
            selected: {_pomodoro},
            onSelectionChanged: (v) => setState(() => _pomodoro = v.first),
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: _pomodoro
                      ? PomodoroView(state: s)
                      : ListenableBuilder(
                          listenable: s,
                          builder: (context, _) {
                            final e = s.current;
                            return e == null
                                ? _idle(context)
                                : _active(context, e);
                          },
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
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
        DraftFieldsRow(
          state: s,
          autofocus: true,
          onSubmitted: s.start,
          pickStarts: true,
          trailing: [
            FilledButton.icon(
              onPressed: s.start,
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start'),
              style: FilledButton.styleFrom(minimumSize: const Size(100, 0)),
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
        const SizedBox(height: 8),
        DraftFieldsRow(state: s),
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
