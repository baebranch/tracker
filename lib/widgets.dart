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

/// Windows 11 style sidebar item: rounded rectangle highlight with a small
/// accent indicator bar on the left when selected.
class NavItem extends StatefulWidget {
  const NavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  State<NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<NavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final bg = widget.selected
        ? const Color(0xFF1F2523)
        : _hover
            ? const Color(0xFF161A19)
            : Colors.transparent;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: Container(
            height: 40,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                if (widget.selected)
                  Positioned(
                    left: 0,
                    child: Container(
                      width: 3,
                      height: 16,
                      decoration: BoxDecoration(
                        color: kYellow,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(left: 14),
                  child: Row(
                    children: [
                      Icon(widget.icon,
                          size: 20,
                          color: widget.selected
                              ? Colors.white
                              : const Color(0xFFBDBDBD)),
                      const SizedBox(width: 12),
                      Text(widget.label,
                          style: TextStyle(
                            fontSize: 14,
                            color: widget.selected
                                ? Colors.white
                                : const Color(0xFFD0D0D0),
                          )),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Description text field bound to the shared draft in [AppState], so the
/// regular timer and the pomodoro always show (and edit) the same text.
class DraftDescriptionField extends StatefulWidget {
  const DraftDescriptionField({
    super.key,
    required this.state,
    this.autofocus = false,
    this.onSubmitted,
  });

  final AppState state;
  final bool autofocus;
  final VoidCallback? onSubmitted;

  @override
  State<DraftDescriptionField> createState() => _DraftDescriptionFieldState();
}

class _DraftDescriptionFieldState extends State<DraftDescriptionField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.state.draftDescription);

  @override
  void initState() {
    super.initState();
    widget.state.addListener(_sync);
  }

  @override
  void dispose() {
    widget.state.removeListener(_sync);
    _controller.dispose();
    super.dispose();
  }

  // Pull in edits made elsewhere (e.g. the other screen). Skipped when the
  // text already matches so the cursor never jumps while typing here.
  void _sync() {
    final draft = widget.state.draftDescription;
    if (_controller.text != draft) {
      _controller.value = TextEditingValue(
        text: draft,
        selection: TextSelection.collapsed(offset: draft.length),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      autofocus: widget.autofocus,
      decoration: const InputDecoration(hintText: 'Activity description'),
      onChanged: (t) => widget.state.setDraft(description: t),
      onSubmitted: (_) => widget.onSubmitted?.call(),
    );
  }
}

/// The standard single-line "description + project" row used by every timer
/// view. The project picker (and any [trailing] widgets, e.g. a Start button)
/// stretch to exactly the height of the text field.
class DraftFieldsRow extends StatelessWidget {
  const DraftFieldsRow({
    super.key,
    required this.state,
    this.autofocus = false,
    this.onSubmitted,
    this.trailing = const [],
  });

  final AppState state;
  final bool autofocus;
  final VoidCallback? onSubmitted;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: DraftDescriptionField(
              state: state,
              autofocus: autofocus,
              onSubmitted: onSubmitted,
            ),
          ),
          const SizedBox(width: 8),
          ProjectPicker(
            state: state,
            projectId: state.draftProjectId,
            height: null,
            onChanged: (id) =>
                state.setDraft(projectId: id, clearProject: id == null),
          ),
          for (final w in trailing) ...[const SizedBox(width: 8), w],
        ],
      ),
    );
  }
}

/// Dropdown-style button for picking (or clearing) a project.
class ProjectPicker extends StatelessWidget {
  const ProjectPicker({
    super.key,
    required this.state,
    required this.projectId,
    required this.onChanged,
    this.height = 52,
  });

  final AppState state;
  final String? projectId;
  final ValueChanged<String?> onChanged;

  /// Fixed height, or null to fill the height given by the parent.
  final double? height;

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
        height: height,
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
