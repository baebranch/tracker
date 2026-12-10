import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';

class PomodoroScreen extends StatelessWidget {
  const PomodoroScreen({super.key, required this.state});
  final AppState state;

  String _label(PomodoroPhase p) => switch (p) {
        PomodoroPhase.work => 'FOCUS',
        PomodoroPhase.shortBreak => 'SHORT BREAK',
        PomodoroPhase.longBreak => 'LONG BREAK',
      };

  String _mmss(Duration d) {
    final total = d.inSeconds < 0 ? 0 : (d.inMilliseconds + 999) ~/ 1000;
    final m = (total ~/ 60).toString().padLeft(2, '0');
    final s = (total % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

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
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_label(state.pomoPhase),
                  style: TextStyle(
                      color: color,
                      letterSpacing: 4,
                      fontWeight: FontWeight.w700)),
              const SizedBox(height: 24),
              SizedBox(
                width: 280,
                height: 280,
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
                      _mmss(state.pomoRemaining),
                      style: const TextStyle(
                        fontSize: 64,
                        fontWeight: FontWeight.w300,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              Text('Sessions completed: ${state.pomoCompleted}',
                  style: const TextStyle(color: Colors.grey)),
              const SizedBox(height: 24),
              Row(
                mainAxisSize: MainAxisSize.min,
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
                    icon: Icon(
                        state.pomoRunning ? Icons.pause : Icons.play_arrow),
                    label: Text(state.pomoRunning ? 'Pause' : 'Start'),
                    style: FilledButton.styleFrom(
                        minimumSize: const Size(140, 52)),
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
          ),
        );
      },
    );
  }
}
