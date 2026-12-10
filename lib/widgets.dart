import 'package:flutter/material.dart';

import 'app_state.dart';
import 'theme.dart';

class ProjectDot extends StatelessWidget {
  const ProjectDot(this.color, {super.key, this.size = 10});
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
}

/// Dropdown-style button for picking (or clearing) a project.
class ProjectPicker extends StatelessWidget {
  const ProjectPicker({
    super.key,
    required this.state,
    required this.projectId,
    required this.onChanged,
  });

  final AppState state;
  final String? projectId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final project = state.projectById(projectId);
    final active = state.projects.where((p) => !p.archived).toList();
    return PopupMenuButton<String>(
      tooltip: 'Choose project',
      onSelected: (id) => onChanged(id.isEmpty ? null : id),
      itemBuilder: (_) => [
        const PopupMenuItem(value: '', child: Text('No project')),
        for (final p in active)
          PopupMenuItem(
            value: p.id,
            child: Row(children: [
              ProjectDot(Color(p.colorValue)),
              const SizedBox(width: 8),
              Text(p.name),
            ]),
          ),
      ],
      child: Container(
        height: 52,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: kSurface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF333333)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (project != null) ...[
              ProjectDot(Color(project.colorValue)),
              const SizedBox(width: 8),
              Text(project.name),
            ] else
              const Text('No project', style: TextStyle(color: Colors.grey)),
            const Icon(Icons.arrow_drop_down),
          ],
        ),
      ),
    );
  }
}
