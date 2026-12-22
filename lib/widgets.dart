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
    _scroll.dispose();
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

  // ---- Recent pairs and search -------------------------------------------
  //
  // With an empty field, Up/Down opens the most recent description/project
  // pairs. Typing opens a search over the last [_searchWindow] entries that
  // matches the description and the project name. In the list, Up/Down moves
  // the highlight, Enter picks the highlighted pair (with nothing highlighted
  // Enter works as before), Escape closes the list.

  static const _maxRecents = 8;
  static const _searchWindow = 100;
  static const _rowHeight = 40.0;
  static const _maxVisibleRows = 8;

  final _portal = OverlayPortalController();
  final _link = LayerLink();
  final _scroll = ScrollController();
  List<_RecentPair> _recents = const [];
  int _highlight = -1;
  double _width = 300;

  bool get _searching => _controller.text.trim().isNotEmpty;

  /// Distinct pairs, newest first. Without a query: the [_maxRecents] most
  /// recent. With a query: every pair in the last [_searchWindow] entries
  /// whose description or project name contains all the typed words.
  List<_RecentPair> _pairs() {
    final words = _controller.text
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final searching = words.isNotEmpty;
    final source = searching
        ? widget.state.entries.take(_searchWindow)
        : widget.state.entries;
    final seen = <String>{};
    final out = <_RecentPair>[];
    for (final e in source) {
      final desc = e.description.trim();
      if (desc.isEmpty) continue;
      if (searching) {
        final project = widget.state.projectById(e.projectId)?.name ?? '';
        final hay = '${desc.toLowerCase()} ${project.toLowerCase()}';
        if (!words.every(hay.contains)) continue;
      }
      if (!seen.add('${e.projectId}\u0000$desc')) continue;
      out.add(_RecentPair(desc, e.projectId));
      if (!searching && out.length >= _maxRecents) break;
    }
    return out;
  }

  void _measureWidth() {
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) _width = box.size.width;
  }

  /// Opens (or refreshes) the list. Closes it when nothing matches.
  void _openList({required int highlight}) {
    final pairs = _pairs();
    if (pairs.isEmpty) {
      setState(_closeRecents);
      return;
    }
    _measureWidth();
    setState(() {
      _recents = pairs;
      _highlight = highlight < 0 ? -1 : highlight.clamp(0, pairs.length - 1);
    });
    if (!_portal.isShowing) _portal.show();
    _revealHighlight();
  }

  void _closeRecents() {
    if (!_portal.isShowing) return;
    _portal.hide();
    _highlight = -1;
  }

  /// Scrolls the list so the highlighted row is visible.
  void _revealHighlight() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      if (_highlight < 0) {
        _scroll.jumpTo(0);
        return;
      }
      final top = _highlight * _rowHeight;
      final bottom = top + _rowHeight;
      final view = _scroll.position.viewportDimension;
      final offset = _scroll.offset;
      if (top < offset) {
        _scroll.jumpTo(top);
      } else if (bottom > offset + view) {
        _scroll.jumpTo(bottom - view);
      }
    });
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
        if (_pairs().isEmpty) return KeyEventResult.ignored;
        _openList(highlight: down ? 0 : 1 << 30);
      } else {
        final n = _recents.length;
        setState(() {
          if (_highlight < 0) {
            _highlight = down ? 0 : n - 1;
          } else {
            _highlight = (_highlight + (down ? 1 : -1) + n) % n;
          }
        });
        _revealHighlight();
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
    final header = _searching
        ? '${_recents.length} '
              '${_recents.length == 1 ? 'match' : 'matches'} in the last '
              '$_searchWindow entries'
        : 'Recent';
    return CompositedTransformFollower(
      link: _link,
      showWhenUnlinked: false,
      targetAnchor: Alignment.bottomLeft,
      followerAnchor: Alignment.topLeft,
      offset: const Offset(0, 4),
      child: Align(
        alignment: Alignment.topLeft,
        // Clicks in the list count as inside the text field, so it keeps
        // focus and the list isn't closed before the click lands.
        child: TextFieldTapRegion(
          child: SizedBox(
            width: _width,
            child: Material(
              color: kSurface,
              elevation: 6,
              borderRadius: BorderRadius.circular(8),
              clipBehavior: Clip.antiAlias,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Text(
                      header,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFF9E9E9E),
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxHeight: _rowHeight * _maxVisibleRows,
                    ),
                    child: ListView.builder(
                      controller: _scroll,
                      shrinkWrap: true,
                      padding: EdgeInsets.zero,
                      itemExtent: _rowHeight,
                      itemCount: _recents.length,
                      itemBuilder: (_, i) => _buildRecentRow(theme, i),
                    ),
                  ),
                ],
              ),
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
        padding: const EdgeInsets.symmetric(horizontal: 12),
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
              // Typing searches; clearing the field closes the list.
              if (_searching) {
                _openList(highlight: -1);
              } else {
                setState(_closeRecents);
              }
            },
            onSubmitted: (_) {
              // Enter on a highlighted row is handled in _onKey and never
              // gets here. Without a highlight it submits the typed text.
              setState(_closeRecents);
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
