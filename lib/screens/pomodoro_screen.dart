import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models.dart';
import '../theme.dart';
import '../widgets.dart';

/// Pomodoro content, shown inside the main timer screen.
class PomodoroView extends StatelessWidget {
  const PomodoroView({super.key, required this.state});
  final AppState state;

  String _label(PomodoroPhase p) => switch (p) {
        PomodoroPhase.work => 'FOCUS',
        PomodoroPhase.shortBreak => 'SHORT BREAK',
        PomodoroPhase.longBreak => 'LONG BREAK',
      };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final total = state.pomoPhaseLength.inMilliseconds;
        final progress = total == 0
            ? 0.0
            : 1 - (state.pomoRemaining.inMilliseconds / total).clamp(0.0, 1.0);
        final isWork = state.pomoPhase == PomodoroPhase.work;
        final color = isWork ? kYellow : const Color(0xFF30D158);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_label(state.pomoPhase),
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: color,
                    letterSpacing: 4,
                    fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            Center(
              child: SizedBox(
                width: 240,
                height: 240,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: progress,
                        strokeWidth: 10,
                        color: color,
                        backgroundColor: kSurfaceHigh,
                      ),
                    ),
                    Text(
                      formatCountdown(state.pomoRemaining),
                      style: const TextStyle(
                        fontSize: 56,
                        fontWeight: FontWeight.w300,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            DraftFieldsRow(state: state),
            const SizedBox(height: 12),
            Text('Sessions completed: ${state.pomoCompleted}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey)),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Reset',
                  onPressed: state.pomoReset,
                  icon: const Icon(Icons.restart_alt),
                ),
                const SizedBox(width: 12),
                FilledButton.icon(
                  onPressed:
                      state.pomoRunning ? state.pomoPause : state.pomoStart,
                  icon: Icon(state.pomoRunning ? Icons.pause : Icons.play_arrow),
                  label: Text(state.pomoRunning ? 'Pause' : 'Start'),
                  style:
                      FilledButton.styleFrom(minimumSize: const Size(140, 52)),
                ),
                const SizedBox(width: 12),
                IconButton(
                  tooltip: 'Skip to next phase',
                  onPressed: state.pomoSkip,
                  icon: const Icon(Icons.skip_next),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
