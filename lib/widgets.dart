import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
                      Icon(
                        widget.icon,
                        size: 20,
                        color: widget.selected
                            ? Colors.white
                            : const Color(0xFFBDBDBD),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        widget.label,
                        style: TextStyle(
                          fontSize: 14,
                          color: widget.selected
                              ? Colors.white
                              : const Color(0xFFD0D0D0),
                        ),
                      ),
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
    this.pickStarts = false,
  });

  final AppState state;
  final bool autofocus;
  final VoidCallback? onSubmitted;

  /// When true, choosing a recent description/project pair starts a timer
  /// with it. Otherwise the pair only replaces the shared draft.
  final bool pickStarts;

  @override
  State<DraftDescriptionField> createState() => _DraftDescriptionFieldState();
}

class _DraftDescriptionFieldState extends State<DraftDescriptionField> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.state.draftDescription,
  );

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

  // ---- Recent description/project pairs ----------------------------------
  //
  // Up/Down opens a list of recently used pairs; Up/Down moves the highlight,
  // Enter picks the highlighted pair, Escape closes the list.

  static const _maxRecents = 8;

  final _portal = OverlayPortalController();
  final _link = LayerLink();
  List<_RecentPair> _recents = const [];
  int _highlight = -1;
  double _width = 300;

  /// Distinct pairs, newest first, narrowed by the text typed so far.
  List<_RecentPair> _recentPairs() {
    final query = _controller.text.trim().toLowerCase();
    final seen = <String>{};
    final out = <_RecentPair>[];
    for (final e in widget.state.entries) {
      final desc = e.description.trim();
      if (desc.isEmpty) continue;
      if (query.isNotEmpty && !desc.toLowerCase().contains(query)) continue;
      if (!seen.add('${e.projectId}\u0000$desc')) continue;
      out.add(_RecentPair(desc, e.projectId));
      if (out.length >= _maxRecents) break;
    }
    return out;
  }

  void _closeRecents() {
    if (!_portal.isShowing) return;
    _portal.hide();
    _highlight = -1;
  }

  void _pick(_RecentPair pair) {
    _closeRecents();
    _controller.value = TextEditingValue(
      text: pair.description,
      selection: TextSelection.collapsed(offset: pair.description.length),
    );
    if (widget.pickStarts) {
      widget.state.start(
        description: pair.description,
        projectId: pair.projectId,
      );
    } else {
      widget.state.setDraft(
        description: pair.description,
        projectId: pair.projectId,
        clearProject: pair.projectId == null,
      );
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final open = _portal.isShowing;
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowUp) {
      final down = key == LogicalKeyboardKey.arrowDown;
      if (!open) {
        final recents = _recentPairs();
        if (recents.isEmpty) return KeyEventResult.ignored;
        final box = context.findRenderObject();
        if (box is RenderBox && box.hasSize) _width = box.size.width;
        setState(() {
          _recents = recents;
          _highlight = down ? 0 : recents.length - 1;
        });
        _portal.show();
      } else {
        setState(() {
          final n = _recents.length;
          _highlight = (_highlight + (down ? 1 : -1) + n) % n;
        });
      }
      return KeyEventResult.handled;
    }
    if (open && key == LogicalKeyboardKey.escape) {
      setState(_closeRecents);
      return KeyEventResult.handled;
    }
    if (open &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter)) {
      if (_highlight >= 0 && _highlight < _recents.length) {
        _pick(_recents[_highlight]);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  Widget _buildRecents(BuildContext context) {
    final theme = Theme.of(context);
    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: Alignment.bottomLeft,
      followerAnchor: Alignment.topLeft,
      offset: const Offset(0, 4),
      child: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: _width,
          child: Material(
            color: kSurface,
            elevation: 6,
            borderRadius: BorderRadius.circular(8),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < _recents.length; i++)
                  _buildRecentRow(theme, i),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRecentRow(ThemeData theme, int i) {
    final pair = _recents[i];
    final project = widget.state.projectById(pair.projectId);
    return InkWell(
      canRequestFocus: false,
      onTap: () => _pick(pair),
      child: Container(
        color: i == _highlight
            ? theme.colorScheme.primary.withValues(alpha: 0.18)
            : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Text(
                pair.description,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (project != null) ...[
              const SizedBox(width: 12),
              ProjectDot(Color(project.colorValue)),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  project.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // No LayoutBuilder here: DraftFieldsRow wraps this field in an
    // IntrinsicHeight, and LayoutBuilder can't report intrinsic sizes. The
    // list width is measured from the laid-out field when the list opens.
    return OverlayPortal(
      controller: _portal,
      overlayChildBuilder: _buildRecents,
      child: CompositedTransformTarget(
        link: _link,
        child: Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: _onKey,
          onFocusChange: (focused) {
            if (!focused) setState(_closeRecents);
          },
          child: TextField(
            controller: _controller,
            autofocus: widget.autofocus,
            decoration: const InputDecoration(hintText: 'Activity description'),
            onChanged: (t) {
              widget.state.setDraft(description: t);
              if (_portal.isShowing) setState(_closeRecents);
            },
            onSubmitted: (_) {
              // The list swallows Enter while an option is highlighted.
              if (_portal.isShowing) return;
              widget.onSubmitted?.call();
            },
          ),
        ),
      ),
    );
  }
}

class _RecentPair {
  const _RecentPair(this.description, this.projectId);
  final String description;
  final String? projectId;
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
    this.pickStarts = false,
    this.trailing = const [],
  });

  final AppState state;
  final bool autofocus;
  final VoidCallback? onSubmitted;
  final bool pickStarts;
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
              pickStarts: pickStarts,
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
            child: Row(
              children: [
                ProjectDot(Color(p.colorValue)),
                const SizedBox(width: 8),
                Text(p.name),
              ],
            ),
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
