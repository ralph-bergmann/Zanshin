// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/rendering.dart' show SemanticsProperties, TreeSliverIndentationType;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:zanshin_settings/zanshin_settings.dart';
import 'package:zanshin_shell/zanshin_shell.dart';
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../l10n/strings.dart';
import 'project_status_style.dart';
import 'projects_item.dart';
import 'relative_time.dart';
import 'tree_drop_placement.dart';

/// The Projects window's tree (epics.md Story 11.6 item 4 and design update item 4, Story 11.15; DS
/// components/content/ProjectRow.{jsx,prompt.md}; content.css:66-95), over [projects] as [projectsTree] projects it.
///
/// **Rows.** 28 high for a group, 44 for a project, 1 apart, indented 16 per level from 8; radius `--radius-md`. A group
/// shows no chevron (Story 10.42): its folder glyph, open while expanded, tells open from closed; then its name in caps
/// (`--fs-sm` 600, tracked .08em, `--text-muted`) and the count mono `--fs-xs` `--text-faint`. A project shows its 7 px
/// status dot (none before its first reading; Claude's proposal), its name (13/500), the saffron caps OPEN on the open
/// project, its bookmark label (mono `--fs-xs` `--text-dim` after the xs `branch` glyph, ProjectRow.jsx:66; none
/// without one), then its path with `~` and when it was last opened. Both end in the 22 px ••• that shows on hover and
/// with focus inside the row. A missing project strikes its name and path through in `--text-faint`, its dot at half.
///
/// **States.** Hover `--fl-hover`, pressed `--fl-on`; selected `--accent-soft` (also on hover), pressed
/// `--accent-soft-hi`; secondary text takes the next rung on a fill; under increased contrast a selected row has a 1 px
/// `--accent-line` edge inside (DS tokens/contrast.css:26). A click selects (a group also toggles); a double-click
/// opens a project; a click on the empty tree below the rows clears the selection (Story 11.15 item 1).
///
/// **The row menu** (••• opens it below the button, a right-click at the pointer; the context-menu key and ⇧F10, with
/// the row or its ••• focused, below the row; each selects the row): a project — Open, Reveal in Finder, Move to group
/// › and Remove from list (Claude's proposal), Open and Reveal disabled for a missing project, Remove for the open one;
/// a group — Rename… · Move to group › · — · Delete group.
/// Move to group › lists Top level and every group by its path ("Work / Mobile"), sorted, radio-checked where the row
/// is — a group's never itself or a group inside it — then — · New group….
///
/// **Naming** (item 4; DS ProjectRow.prompt.md:17): New group's field and Rename…'s are one field (TextField sm in a
/// 34 row, the folder before it). ↩ commits, Esc cancels; focus leaving keeps a rename and cancels
/// a new group; an empty name cancels (a rename keeps its old name).
///
/// **Keys** (DS ProjectRow.prompt.md:11): one Tab stop — the selected row, else the first; focus that
/// arrives selects its row. ↑ ↓ Home End move and select, → expands a group or steps into it, ← collapses one or steps
/// to the parent, ↩ opens a project (a group toggles; ⌃↩ is left to AppKit, which sends it as the context-menu key),
/// typing selects the next row whose name starts with the letters typed within `--dur-typeahead`. Tab from the selected
/// row reaches its ••• and no other. When the name field closes on ↩ or Esc, or a row (or its •••) leaves the tree
/// holding focus, focus goes back to the Tab stop without selecting it (a focused row that moves gets it back itself);
/// while it stays there, it follows the selection (New group's group, selected once it exists).
///
/// **Drops.** A row dragged onto another row, or a Finder folder dragged over one, lands where
/// `tree_drop_placement.dart` places it — a group's middle half is inside it; for a dragged row an expanded group with children takes its whole lower
/// part as inside (item 7) — shown as the `--accent-soft` fill with a 1 px `--accent-live-line` border, or a 2 px
/// `--accent-live-line` line 2 above or below the row from the insertion depth's indent to 8 from the right (DS
/// content.css:71-79; the live copies: a Finder drop lands in a window that is not key). Below the last row is the end
/// of the top level, shown as that line under the last row at indent 0. A group never moves into itself. No row drags
/// while searching; Esc cancels a drag; the row in hand stays at 40 %; the pointer carries a [ZsDragGhost] 14 / 12 from
/// it, naming where a drop lands ("Into ‹group›", "To the top level") or giving the hint (item 8).
///
/// VoiceOver: a region "Projects"; each row a node named by its name, its value the dot's label (and "open"), with its
/// selected and expanded state. Identifiers: `projects-tree`, `projects-row-<i>`, `projects-row-<i>-more` in visible
/// order, `projects-menu` (entries `projects-menu-*`), `projects-new-group-name`, `projects-rename-group-name`.
// WHY: Flutter needs a State for the rows' FocusNodes, the name field's text controller and the scroll controller.
// ignore: extra_lints/avoid_stateful_widget
class ProjectsTree extends StatefulWidget {
  /// The tree of [projects].
  const ProjectsTree({
    required this.projects,
    required this.home,
    required this.now,
    required this.host,
    this.openPath,
    this.query = '',
    this.collapsed = const <String>{},
    this.selected,
    this.newGroup,
    this.renaming,
    super.key,
  });

  /// A group row's height (Story 11.6 design note "Window").
  static const double groupHeight = 28;

  /// A project row's height.
  static const double projectHeight = 44;

  /// The name field's row: its 30 px field with 2 above and below (Claude's proposal; DS content.css:81).
  static const double newGroupHeight = 34;

  /// The gap below every row (`.zk-tree{gap:1px}`, DS ui_kits/desktop/kit.css:200).
  static const double gap = 1;

  /// The indent per level (`calc(8px + var(--depth) * 16px)`, DS components/content/content.css:67).
  static const double indent = 16;

  /// The tree's padding (`.zk-tree{padding:8px 10px 12px}`, DS ui_kits/desktop/kit.css:200).
  static const padding = EdgeInsets.fromLTRB(10, 8, 10, 12);

  /// A row's height for [item].
  static double _heightOf(ProjectsItem item) => switch (item) {
    ProjectsGroupItem() => groupHeight,
    ProjectsProjectItem() => projectHeight,
    ProjectsNewGroupItem() => newGroupHeight,
  };

  /// The registry.
  final ProjectsSettings projects;

  /// The open project's path, which carries OPEN.
  final String? openPath;

  /// The search; empty shows every row.
  final String query;

  /// The collapsed groups' ids.
  final Set<String> collapsed;

  /// The selected row's [ProjectsItem.id].
  final String? selected;

  /// The new group's field, while one is being named.
  final ProjectsNewGroupItem? newGroup;

  /// The id of the group whose row is its name field, while it is being renamed.
  final String? renaming;

  /// The home folder paths abbreviate to `~`.
  final String home;

  /// The time last-opened labels count from.
  final DateTime now;

  /// What the tree asks of its owner: the selection, expanding, the row menus' commands, the drops and the name field.
  final ProjectsTreeHost host;

  @override
  State<ProjectsTree> createState() => ProjectsTreeState();
}

/// What a [ProjectsTree] asks of its owner.
abstract interface class ProjectsTreeHost {
  /// Selects the row with the given id.
  void select(String id);

  /// Clears the selection (a click below the rows).
  void deselect();

  /// Expands or collapses the group with the given id.
  void toggle(String group);

  /// Opens a project (↩, a double-click, Open).
  void openProject(ProjectEntry entry);

  /// Reveals a project in Finder.
  void revealProject(ProjectEntry entry);

  /// Moves a row into a group (null: the top level), last there (Move to group ›).
  void moveToGroup(ProjectsItem item, String? group);

  /// Starts naming a new group for the row to move into (Move to group › New group…).
  void newGroupFor(ProjectsItem item);

  /// Removes a project from the list.
  void removeProject(ProjectEntry entry);

  /// Starts renaming the group with the given id (Rename…).
  void renameGroup(String group);

  /// Deletes the group with the given id, keeping what it holds (Delete group).
  void deleteGroup(String group);

  /// Moves a dragged row to a placement.
  void moveItem(ProjectsItem item, ProjectsPlacement placement);

  /// Adds folders dropped from Finder at a placement.
  void dropFolders(List<String> paths, ProjectsPlacement placement);

  /// Whether a Finder drag hovers a row.
  void dropHover({required bool hovering});

  /// Creates the new group with the name typed.
  void commitNewGroup(String name);

  /// Drops the new group's field.
  void cancelNewGroup();

  /// Renames the group (its id) to the name typed.
  void commitRename(String group, String name);

  /// Ends renaming without a change.
  void cancelRename();
}

/// Where a drag would land: on the row `id` at `placement`, the line indented to `depth`.
typedef _Hover = ({String id, TreeDropPlacement placement, int depth});

/// A drop's look and its place in the registry.
typedef _Landing = ({_Hover hover, ProjectsPlacement placement});

/// What the ghost shows: the drop's words (null: the hint), or nothing once Esc cancelled the drag.
typedef _Ghost = ({String? target, bool hidden});

/// The tree's state; its [controller]'s [ProjectsTreeController.focusTabStop] moves the keyboard into the tree (↓ from
/// the search).
class ProjectsTreeState extends State<ProjectsTree> {
  /// The tree's logic, focus and drag state, which lives and dies with this state.
  // WHY: the test seam the tests read; the projects window reads it through a GlobalKey to move focus into the tree.
  // ignore: extra_lints/prefer_widget_private_members
  late final controller = ProjectsTreeController._();

  @override
  void initState() {
    super.initState();
    controller._attach(
      projects: widget.projects,
      selected: widget.selected,
      renaming: widget.renaming,
      newGroup: widget.newGroup,
      host: widget.host,
    );
  }

  @override
  void didUpdateWidget(ProjectsTree oldWidget) {
    super.didUpdateWidget(oldWidget);
    controller._follow(
      projects: widget.projects,
      selected: widget.selected,
      renaming: widget.renaming,
      newGroup: widget.newGroup,
      host: widget.host,
    );
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => _Tree(tree: widget, controller: controller),
  );
}

/// The tree's rows as the last build laid them out, their focus nodes and Tab stop, the name field, the keys and the
/// drags. It keeps the tree's inputs that its listeners, post-frame callbacks and drags read as last handed in, asks
/// its [ProjectsTreeHost] for every change, and notifies where the tree used to rebuild. [focusTabStop] moves the
/// keyboard into the tree (↓ from the search).
class ProjectsTreeController extends ChangeNotifier {
  ProjectsTreeController._();

  final _scroll = ScrollController();
  final _rowFocus = <String, FocusNode>{};
  final _moreFocus = <String, FocusNode>{};
  final _menus = <String, ZsMenuController>{};
  final _name = ZsTextEditingController();
  final _nameFocus = FocusNode(debugLabel: 'projects group name');
  final _ghost = ValueNotifier<_Ghost>((target: null, hidden: false));
  final _indexOf = <String, int>{};

  late ProjectsSettings _projects;
  String? _selected;
  String? _renaming;
  ProjectsNewGroupItem? _newGroup;
  late ProjectsTreeHost _host;

  /// The density's row step at the last build, for row heights measured outside a build.
  var _rowStep = 0.0;

  var _roots = const <TreeSliverNode<ProjectsItem>>[];
  var _rows = const <ProjectsRow>[];

  /// Every row the tree builds, in order: [_rows] with the new group's field in its place.
  var _slots = const <String>[];
  String? _tabStop;

  String? _lastTap;
  Timer? _tapTimer;
  var _typed = '';
  Timer? _typeTimer;
  _Hover? _hover;
  var _finderHover = false;
  String? _dragging;
  var _dragCancelled = false;
  var _keysHooked = false;

  /// Whether ↩ or Esc is closing the name field (a blur closing it leaves focus where it went).
  var _fieldKeyed = false;

  /// The row focus was handed back to; while it keeps primary focus, focus follows the selection.
  String? _following;

  /// The row a hand-back focuses without selecting it, until it arrives.
  String? _quiet;

  // A post-frame callback or a drag's end may still run after dispose.
  var _disposed = false;

  /// Where a row drag would land now, as the drop look shows it.
  @visibleForTesting
  ({String id, TreeDropPlacement placement, int depth})? get dropHover => _hover;

  int? get _focusedRow {
    for (final (int i, ProjectsRow row) in _rows.indexed) {
      if (_rowFocus[row.node.content.id]?.hasPrimaryFocus ?? false) {
        return i;
      }
    }
    return null;
  }

  /// The row whose row or ••• holds focus.
  String? get _held {
    for (final String id in _slots) {
      if ((_rowFocus[id]?.hasFocus ?? false) || (_moreFocus[id]?.hasFocus ?? false)) {
        return id;
      }
    }
    return null;
  }

  /// Focuses the Tab stop — the selected row, else the first — which selects it.
  void focusTabStop() {
    final String? stop = _tabStop;
    if (stop != null) {
      _go(_indexOf[stop]!);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _unhookKeys();
    _scroll.dispose();
    for (final node in <ChangeNotifier>[..._rowFocus.values, ..._moreFocus.values, ..._menus.values]) {
      node.dispose();
    }
    _nameFocus
      ..removeListener(_nameFocusChanged)
      ..dispose();
    _name.dispose();
    _ghost.dispose();
    _tapTimer?.cancel();
    _typeTimer?.cancel();
    super.dispose();
  }

  /// Takes the tree's first inputs, follows the name field's focus, and opens the field when the tree starts with one.
  void _attach({
    required ProjectsSettings projects,
    required String? selected,
    required String? renaming,
    required ProjectsNewGroupItem? newGroup,
    required ProjectsTreeHost host,
  }) {
    _projects = projects;
    _selected = selected;
    _renaming = renaming;
    _newGroup = newGroup;
    _host = host;
    _nameFocus.addListener(_nameFocusChanged);
    if (_fieldOf(renaming, newGroup) != null) {
      _startField();
    }
  }

  /// The tree got new inputs: the name field opens, moves or closes, and focus follows the selection.
  void _follow({
    required ProjectsSettings projects,
    required String? selected,
    required String? renaming,
    required ProjectsNewGroupItem? newGroup,
    required ProjectsTreeHost host,
  }) {
    final String? renamed = _renaming;
    final String? wasSelected = _selected;
    final Object? wasField = _fieldOf(_renaming, _newGroup);
    _projects = projects;
    _selected = selected;
    _renaming = renaming;
    _newGroup = newGroup;
    _host = host;
    final Object? field = _fieldOf(renaming, newGroup);
    // New group taking the field from a rename keeps what was typed, as a click elsewhere does.
    if (renamed != null && renaming == null && newGroup != null) {
      _commitTypedRename(renamed);
    }
    _followField(field: field, wasField: wasField);
    _followSelection(selected: selected, wasSelected: wasSelected);
  }

  /// Commits the name typed for the group [renamed] after this frame, when one was typed.
  void _commitTypedRename(String renamed) {
    final String typed = _name.text.trim();
    if (typed.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) {
          _host.commitRename(renamed, typed);
        }
      });
    }
  }

  /// The name field opens when [field] is new, or closes when it is gone; a field closed with ↩, Esc or focus inside
  /// hands focus back.
  void _followField({required Object? field, required Object? wasField}) {
    if (field != null && field != wasField) {
      _startField();
    } else if (field == null && wasField != null) {
      if (_fieldKeyed || _nameFocus.hasFocus) {
        _handBack();
      }
      _fieldKeyed = false;
    }
  }

  /// Focus that was handed back to a row follows a new [selected] row after this frame while the row still holds it;
  /// otherwise it stops following.
  void _followSelection({required String? selected, required String? wasSelected}) {
    final String? following = _following;
    if (following != null && selected != null && selected != wasSelected && selected != following) {
      if (_rowFocus[following]?.hasPrimaryFocus ?? false) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_disposed && _following == following && _indexOf.containsKey(selected)) {
            _following = selected;
            _reveal(_indexOf[selected]!);
            _focusFor(selected).requestFocus();
          }
        });
      } else {
        _following = null;
      }
    }
  }

  /// Lays out the rows of [tree] for a build at the density's [rowStep]: the visible rows, their slots and the Tab
  /// stop. A focused row that leaves, or moves to another slot (whose element then builds another row), loses its
  /// focus: it goes back to the Tab stop, or to the row where it is now — unless a name field opening takes it.
  void _layout(ProjectsTree tree, {required double rowStep}) {
    _rowStep = rowStep;
    final String? held = _held;
    final int heldSlot = held == null ? -1 : _slots.indexOf(held);
    _roots = projectsTree(tree.projects, collapsed: tree.collapsed, query: tree.query, newGroup: tree.newGroup);
    final List<ProjectsRow> visible = visibleRows(_roots);
    _slots = <String>[for (final ProjectsRow row in visible) row.node.content.id];
    _rows = <ProjectsRow>[
      for (final ProjectsRow row in visible)
        if (row.node.content is! ProjectsNewGroupItem) row,
    ];
    _indexOf
      ..clear()
      ..addAll(<String, int>{for (final (int i, ProjectsRow row) in _rows.indexed) row.node.content.id: i});
    final String? selected = tree.selected;
    _tabStop = selected != null && _indexOf.containsKey(selected) ? selected : _rows.firstOrNull?.node.content.id;
    if (held != null && _fieldOf(tree.renaming, tree.newGroup) == null && _slots.indexOf(held) != heldSlot) {
      _handBack(_indexOf.containsKey(held) ? held : null);
    }
    _prune(_indexOf.keys.toSet());
  }

  /// Gives focus to the row [id] (else the Tab stop) after this frame, without selecting it, and follows the selection
  /// from there. After the frame: a focused node that unmounts makes Flutter focus the scope's previously focused row
  /// in a microtask, and this request replaces that before it applies.
  void _handBack([String? id]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final String? stop = id ?? _tabStop;
      if (_disposed || stop == null || !_indexOf.containsKey(stop)) {
        return;
      }
      _reveal(_indexOf[stop]!);
      _quiet = stop;
      _following = stop;
      _focusFor(stop).requestFocus();
    });
  }

  /// The row's focus node; focus arriving selects the row. Only arriving: a node also notifies when its traversal
  /// changes, which must not select a focused row again after a click below the rows cleared the selection. A
  /// hand-back's arrival does not select either, nor does Flutter's fallback while a hand-back waits for its row.
  FocusNode _focusFor(String id) => _rowFocus.putIfAbsent(id, () {
    final node = FocusNode(debugLabel: 'projects row $id');
    var had = false;
    node.addListener(() {
      final bool has = node.hasPrimaryFocus;
      if (has && !had) {
        // Cleared on arrival, not before: a row not built yet takes the focus a frame later. Until then its request
        // waits unattached (no parent), and the fallback Flutter applies meanwhile is no user move.
        final String? quiet = _quiet;
        final bool waiting = _rowFocus[quiet]?.parent == null && _rowFocus.containsKey(quiet);
        if (quiet == id) {
          _quiet = null;
        } else if (!waiting) {
          _quiet = null;
          if (_selected != id) {
            _host.select(id);
          }
        }
      }
      had = has;
    });
    return node;
  });

  FocusNode _moreFocusFor(String id) => _moreFocus.putIfAbsent(id, () => FocusNode(debugLabel: 'projects more $id'));

  ZsMenuController _menuFor(String id) => _menus.putIfAbsent(id, ZsMenuController.new);

  /// Disposes the focus nodes and menu controllers of rows that left the tree, after the frame that unmounts them.
  void _prune(Set<String> ids) {
    final gone = <String>[
      for (final String id in <String>{..._rowFocus.keys, ..._moreFocus.keys, ..._menus.keys})
        if (!ids.contains(id)) id,
    ];
    if (gone.isEmpty) {
      return;
    }
    final nodes = <ChangeNotifier>[
      for (final String id in gone)
        ...<ChangeNotifier?>[_rowFocus.remove(id), _moreFocus.remove(id), _menus.remove(id)].nonNulls,
    ];
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final node in nodes) {
        node.dispose();
      }
    });
  }

  String? _groupName(String id) {
    for (final ProjectGroup group in _projects.groups) {
      if (group.id == id) {
        return group.name;
      }
    }
    return null;
  }

  /// Fills the field for what it now names — a rename's name, selected; a new group's nothing — and focuses it after
  /// the frame that mounts it. The blur rule is off until then: the one field moving from one row to another must not
  /// read as focus leaving it.
  void _startField() {
    _following = null;
    final String? renaming = _renaming;
    final String name = renaming == null ? '' : _groupName(renaming) ?? '';
    _name.value = TextEditingValue(
      text: name,
      selection: TextSelection(baseOffset: 0, extentOffset: name.length),
    );
    _nameFocus.removeListener(_nameFocusChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed) {
        return;
      }
      _nameFocus
        ..removeListener(_nameFocusChanged)
        ..addListener(_nameFocusChanged);
      if (_fieldOf(_renaming, _newGroup) != null) {
        _nameFocus.requestFocus();
      }
    });
  }

  /// Focus leaving the field keeps a rename and cancels a new group — except while the app is not active: Flutter
  /// parks focus at the root while another app is in front and gives it back on return, so switching apps keeps the
  /// name being typed.
  void _nameFocusChanged() {
    final AppLifecycleState? lifecycle = WidgetsBinding.instance.lifecycleState;
    if (lifecycle != null && lifecycle != AppLifecycleState.resumed) {
      return;
    }
    if (_nameFocus.hasFocus || _disposed) {
      return;
    }
    if (_renaming case final String id) {
      _commitRename(id, _name.text);
    } else if (_newGroup != null) {
      _host.cancelNewGroup();
    }
  }

  void _commitNewGroup(String name) {
    final String trimmed = name.trim();
    _nameFocus.removeListener(_nameFocusChanged);
    if (trimmed.isEmpty) {
      _host.cancelNewGroup();
    } else {
      _host.commitNewGroup(trimmed);
    }
    _nameFocus.addListener(_nameFocusChanged);
  }

  void _commitRename(String id, String name) {
    final String trimmed = name.trim();
    _nameFocus.removeListener(_nameFocusChanged);
    if (trimmed.isEmpty) {
      _host.cancelRename();
    } else {
      _host.commitRename(id, trimmed);
    }
    _nameFocus.addListener(_nameFocusChanged);
  }

  /// ↩ in New group's field.
  void _submitNewGroup(String name) {
    _fieldKeyed = true;
    _commitNewGroup(name);
  }

  /// Esc in New group's field.
  void _cancelNewGroup() {
    _fieldKeyed = true;
    _host.cancelNewGroup();
  }

  /// ↩ in Rename…'s field of the group [id].
  void _submitRename(String id, String name) {
    _fieldKeyed = true;
    _commitRename(id, name);
  }

  /// Esc in Rename…'s field.
  void _cancelRename() {
    _fieldKeyed = true;
    _host.cancelRename();
  }

  /// A click focuses the row, so the keys continue from it, and selects it.
  void _tapped(ProjectsItem item) {
    _focusRow(item.id);
    if (item is ProjectsGroupItem) {
      _host
        ..select(item.id)
        ..toggle(item.group.id);
      return;
    }
    final bool second = _lastTap == item.id && (_tapTimer?.isActive ?? false);
    _tapTimer?.cancel();
    if (second) {
      _lastTap = null;
      _open(item);
      return;
    }
    _lastTap = item.id;
    _tapTimer = Timer(kDoubleTapTimeout, () => _lastTap = null);
    _host.select(item.id);
  }

  void _open(ProjectsItem item) {
    if (item is ProjectsProjectItem && !item.missing) {
      _host.openProject(item.entry);
    }
  }

  /// Focuses the row [id]; while it keeps focus, focus follows the selection, as after a hand-back.
  void _focusRow(String id) {
    _following = id;
    _quiet = null;
    _focusFor(id).requestFocus();
  }

  /// Moves focus to the row of [item] before its menu opens when another row or its ••• has it: the menu hands focus
  /// back to the node that had it, and that row would take the selection back.
  void _focusForMenu(ProjectsItem item) {
    final String? held = _held;
    if (held != null && held != item.id) {
      _focusRow(item.id);
      FocusManager.instance.applyFocusChangesIfNeeded();
    }
  }

  /// The row's ••• selects [item] and opens its [menu] at [position], the place below the button (none before
  /// layout).
  void _morePressed(ProjectsItem item, ZsMenuController menu, Offset? position) {
    _focusForMenu(item);
    _host.select(item.id);
    if (position != null) {
      menu.open(position: position);
    }
  }

  /// A right-click selects [item] and opens its [menu] at the pointer.
  void _secondaryTap(ProjectsItem item, ZsMenuController menu, TapUpDetails details) {
    _focusForMenu(item);
    _host.select(item.id);
    menu.open(position: details.localPosition);
  }

  /// The keys of [item]'s row and its •••: [zsMenuKeys] on either scroll the row into view and open its menu below it,
  /// the others work on the row alone; letters typed within [typeahead] extend the name being matched.
  KeyEventResult _keys(KeyEvent event, ProjectsItem item, {required Duration typeahead}) {
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    if (zsMenuKeys.any((key) => key.accepts(event, HardwareKeyboard.instance))) {
      // A held key must not open the menu again after Esc.
      if (event is KeyDownEvent) {
        _host.select(item.id);
        _reveal(_indexOf[item.id]!);
        _menuFor(item.id).open();
      }
      return KeyEventResult.handled;
    }
    final int? current = _focusedRow;
    if (current == null) {
      return KeyEventResult.ignored;
    }
    final LogicalKeyboardKey key = event.logicalKey;
    // The order is load-bearing: the named keys come before typeahead, which takes every other key.
    return _moveKey(key, current) ??
        _rightKey(key, current) ??
        _leftKey(key, current) ??
        _enterKey(event, current) ??
        _typeahead(event, current, typeahead);
  }

  /// ↓ ↑ Home End select the next, previous, first or last row; null for any other key.
  KeyEventResult? _moveKey(LogicalKeyboardKey key, int current) {
    if (key == LogicalKeyboardKey.arrowDown) {
      _go(current + 1);
    } else if (key == LogicalKeyboardKey.arrowUp) {
      _go(current - 1);
    } else if (key == LogicalKeyboardKey.home) {
      _go(0);
    } else if (key == LogicalKeyboardKey.end) {
      _go(_rows.length - 1);
    } else {
      return null;
    }
    return KeyEventResult.handled;
  }

  /// → expands the [current] row's group or steps into it, and is ignored on a project; null for any other key.
  KeyEventResult? _rightKey(LogicalKeyboardKey key, int current) {
    if (key != LogicalKeyboardKey.arrowRight) {
      return null;
    }
    final TreeSliverNode<ProjectsItem> rowNode = _rows[current].node;
    final ProjectsItem item = rowNode.content;
    if (item is! ProjectsGroupItem) {
      return KeyEventResult.ignored;
    }
    if (!item.expanded) {
      _host.toggle(item.group.id);
    } else if (rowNode.children.isNotEmpty) {
      _go(current + 1);
    }
    return KeyEventResult.handled;
  }

  /// ← collapses the [current] row's expanded group, else steps to its parent; null for any other key.
  KeyEventResult? _leftKey(LogicalKeyboardKey key, int current) {
    if (key != LogicalKeyboardKey.arrowLeft) {
      return null;
    }
    final ProjectsRow row = _rows[current];
    if (row.node.content case ProjectsGroupItem(expanded: true, :final ProjectGroup group)) {
      _host.toggle(group.id);
    } else {
      final TreeSliverNode<ProjectsItem>? parent = row.parent;
      if (parent != null) {
        _go(_indexOf[parent.content.id]!);
      }
    }
    return KeyEventResult.handled;
  }

  /// ↩ toggles the [current] row's group or opens its project, once per press, and passes on while ⌃ is held; null for
  /// any other key.
  KeyEventResult? _enterKey(KeyEvent event, int current) {
    final LogicalKeyboardKey key = event.logicalKey;
    if (key != LogicalKeyboardKey.enter && key != LogicalKeyboardKey.numpadEnter) {
      return null;
    }
    // AppKit turns an unhandled ⌃↩ into its context-menu command, which reaches the row as the context-menu key.
    if (HardwareKeyboard.instance.isControlPressed) {
      return KeyEventResult.ignored;
    }
    if (event is KeyRepeatEvent) {
      return KeyEventResult.handled;
    }
    final ProjectsItem item = _rows[current].node.content;
    if (item case ProjectsGroupItem(:final ProjectGroup group)) {
      _host.toggle(group.id);
    } else {
      _open(item);
    }
    return KeyEventResult.handled;
  }

  KeyEventResult _typeahead(KeyEvent event, int current, Duration typeahead) {
    final String? character = event.character;
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    // A space continues a name being typed ("my p"); it never starts one.
    if (character == null ||
        character.isEmpty ||
        (character.trim().isEmpty && (character != ' ' || _typed.isEmpty)) ||
        character.codeUnitAt(0) < 0x20 ||
        keyboard.isMetaPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    _typed += character.toLowerCase();
    _typeTimer?.cancel();
    _typeTimer = Timer(typeahead, () => _typed = '');
    // A first letter looks past the current row; more letters extend the match, which may still be the current row.
    final int start = _typed.length == 1 ? current + 1 : current;
    for (var step = 0; step < _rows.length; step++) {
      final int i = (start + step) % _rows.length;
      if (_rows[i].node.content.name.toLowerCase().startsWith(_typed)) {
        _go(i);
        break;
      }
    }
    return KeyEventResult.handled;
  }

  /// Selects the row at [index] (clamped), scrolls it into view and gives it focus.
  void _go(int index) {
    if (_rows.isEmpty) {
      return;
    }
    final int i = index.clamp(0, _rows.length - 1);
    final String id = _rows[i].node.content.id;
    _following = null;
    _quiet = null;
    _host.select(id);
    _reveal(i);
    final FocusNode focus = _focusFor(id);
    if (focus.context != null) {
      focus.requestFocus();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed) {
          focus.requestFocus();
        }
      });
    }
  }

  /// Scrolls so the row at [index] is in view.
  void _reveal(int index) {
    if (!_scroll.hasClients) {
      return;
    }
    double top = ProjectsTree.padding.top;
    for (var i = 0; i < index; i++) {
      top += _heightOf(_rows[i].node.content) + ProjectsTree.gap;
    }
    final double bottom = top + _heightOf(_rows[index].node.content);
    final ScrollPosition position = _scroll.position;
    final double viewport = position.viewportDimension;
    const EdgeInsets padding = ProjectsTree.padding;
    double? to;
    if (top - padding.top < position.pixels) {
      to = top - padding.top;
    } else if (bottom + padding.bottom > position.pixels + viewport) {
      to = bottom + padding.bottom - viewport;
    }
    if (to != null) {
      _scroll.jumpTo(to.clamp(position.minScrollExtent, position.maxScrollExtent));
    }
  }

  /// [item]'s row height: a group being renamed is its name field's row; group and project rows gain the density's
  /// step (DS density.css .zs-menu-item, .zs-proj).
  double _heightOf(ProjectsItem item) => switch (item) {
    ProjectsGroupItem(:final ProjectGroup group) when group.id == _renaming => ProjectsTree.newGroupHeight,
    ProjectsGroupItem() || ProjectsProjectItem() => ProjectsTree._heightOf(item) + _rowStep,
    ProjectsNewGroupItem() => ProjectsTree._heightOf(item),
  };

  /// Where a pointer at [dy] over [node] drops; for a dragged [row], an expanded group with children takes everything
  /// below its top quarter as inside (DS ProjectRow.prompt.md:11).
  TreeDropPlacement _placementIn(TreeSliverNode<ProjectsItem> node, double dy, {bool row = false}) {
    final ProjectsItem item = node.content;
    final double extent = _heightOf(item);
    if (row && item is ProjectsGroupItem && node.isExpanded && node.children.isNotEmpty) {
      return dy < extent / 4 ? TreeDropPlacement.before : TreeDropPlacement.inside;
    }
    return treeDropPlacement(dy: dy, rowExtent: extent, canHaveChildren: item is ProjectsGroupItem);
  }

  /// Where [moving] (null for Finder folders) would land at [placement] on [node], or null where it cannot go: onto
  /// itself, or a group into itself.
  _Landing? _landing(TreeSliverNode<ProjectsItem> node, TreeDropPlacement placement, ProjectsItem? moving) {
    final ProjectsItem content = node.content;
    if (moving != null && moving.id == content.id) {
      return null;
    }
    final TreeInsertionPoint<ProjectsItem> point = treeInsertionPoint(_roots, node, placement);
    final ProjectsPlacement target = registryPlacement(point, _roots, _projects, moving: moving);
    if (moving case ProjectsGroupItem(:final ProjectGroup group)
        when target.group == group.id || _isWithin(_projects, target.group, group.id)) {
      return null;
    }
    return (hover: (id: content.id, placement: placement, depth: point.depth), placement: target);
  }

  /// The end of the top level for [moving]: last there, shown as the line under the last row at indent 0.
  _Landing _endLanding(ProjectsItem moving) => (
    hover: (
      id: _rows.isEmpty ? '' : _rows.last.node.content.id,
      placement: TreeDropPlacement.after,
      depth: 0,
    ),
    placement: (group: null, index: (registryMembers(_projects, null)..remove(moving.id)).length),
  );

  /// The ghost's words in [strings] for a drop into [group] (the top level when null): its stored name (Design note
  /// "Ghost words"; DragGhost.prompt.md:12).
  String _wordsFor(String? group, AppLocalizations strings) =>
      group == null ? strings.treeTopLevel : strings.treeInto(_groupName(group) ?? group);

  /// Shows [landing]; a row drag's ghost names it with [words].
  void _showLanding(_Landing? landing, {String? words, bool finder = false}) {
    final _Hover? hover = landing?.hover;
    if (!finder && _dragging != null) {
      _ghost.value = (target: words, hidden: _dragCancelled);
    }
    if (hover != _hover) {
      _hover = hover;
      notifyListeners();
    }
    final bool finderHover = hover != null && finder;
    if (finderHover != _finderHover) {
      _finderHover = finderHover;
      _host.dropHover(hovering: finderHover);
    }
  }

  /// Shows where a row drag would land at [landing], its ghost naming it in [strings].
  void _showRowLanding(_Landing? landing, AppLocalizations strings) =>
      _showLanding(landing, words: landing == null ? null : _wordsFor(landing.placement.group, strings));

  void _leave(String id) {
    if (_hover?.id == id) {
      _showLanding(null);
    }
  }

  /// A row dragged over the empty space below the rows lands at the end of the top level; [strings] word its ghost.
  void _endMove(DragTargetDetails<ProjectsItem> details, AppLocalizations strings) {
    if (!_dragCancelled) {
      _showRowLanding(_endLanding(details.data), strings);
    }
  }

  void _endLeave(ProjectsItem? data) {
    if (data != null) {
      _leave(_endLanding(data).hover.id);
    }
  }

  void _endAccept(DragTargetDetails<ProjectsItem> details) {
    _showLanding(null);
    if (!_dragCancelled) {
      _host.moveItem(details.data, _endLanding(details.data).placement);
    }
  }

  /// A row dragged over [node], [dy] below its row's top, shows where it would land; [strings] word its ghost.
  void _rowMove(
    TreeSliverNode<ProjectsItem> node,
    double dy,
    DragTargetDetails<ProjectsItem> details,
    AppLocalizations strings,
  ) {
    if (!_dragCancelled) {
      _showRowLanding(_landing(node, _placementIn(node, dy, row: true), details.data), strings);
    }
  }

  /// A row dropped on [node], [dy] below its row's top, moves there.
  void _rowAccept(TreeSliverNode<ProjectsItem> node, double dy, DragTargetDetails<ProjectsItem> details) {
    _showLanding(null);
    if (_dragCancelled) {
      return;
    }
    final _Landing? landing = _landing(node, _placementIn(node, dy, row: true), details.data);
    if (landing != null) {
      _host.moveItem(details.data, landing.placement);
    }
  }

  /// A Finder drag over [node] shows where its folders would land.
  bool _finderOver(TreeSliverNode<ProjectsItem> node, FolderDragDetails details) {
    _showLanding(_landing(node, _placementIn(node, details.localPosition.dy), null), finder: true);
    return true;
  }

  /// Folders dropped from Finder on [node] are added there.
  void _finderDrop(TreeSliverNode<ProjectsItem> node, FolderDragDetails details) {
    _showLanding(null);
    final _Landing? landing = _landing(node, _placementIn(node, details.localPosition.dy), null);
    if (landing != null) {
      _host.dropFolders(details.paths, landing.placement);
    }
  }

  void _dragStarted(ProjectsItem item) {
    _dragCancelled = false;
    _ghost.value = (target: null, hidden: false);
    if (!_keysHooked) {
      _keysHooked = true;
      FocusManager.instance.addEarlyKeyEventHandler(_earlyKey);
      HardwareKeyboard.instance.addHandler(_hardwareKey);
    }
    _dragging = item.id;
    notifyListeners();
  }

  /// Runs from `onDragCompleted` / `onDraggableCanceled`, which fire even when the row unmounted mid-drag (unlike
  /// `onDragEnd`), so the key handlers never stay hooked.
  void _dragEnded() {
    _unhookKeys();
    if (_disposed) {
      return;
    }
    _showLanding(null);
    _dragging = null;
    notifyListeners();
  }

  void _unhookKeys() {
    if (_keysHooked) {
      _keysHooked = false;
      FocusManager.instance.removeEarlyKeyEventHandler(_earlyKey);
      HardwareKeyboard.instance.removeHandler(_hardwareKey);
    }
  }

  /// Esc during a drag cancels it (DS DragGhost.prompt.md:14): no drop look, no ghost, no drop. Flutter's `Draggable`
  /// cannot be ended from outside, so the (invisible) drag lasts until the button is released (Design note "Esc
  /// during a drag").
  bool _cancelDragOn(KeyEvent event) {
    if (_dragging == null || event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) {
      return false;
    }
    _dragCancelled = true;
    notifyListeners();
    _showLanding(null);
    _ghost.value = (target: null, hidden: true);
    return true;
  }

  /// Before the focus tree, so the Esc reaches no other handler (the search's clear, a window's close).
  KeyEventResult _earlyKey(KeyEvent event) => _cancelDragOn(event) ? KeyEventResult.handled : KeyEventResult.ignored;

  /// Without a primary focus the focus manager hears no key; the keyboard's own handlers still do.
  bool _hardwareKey(KeyEvent event) => FocusManager.instance.primaryFocus == null && _cancelDragOn(event);
}

/// What the name field names: a rename (`rename:<id>`), a new group, or nothing.
Object? _fieldOf(String? renaming, ProjectsNewGroupItem? newGroup) => renaming != null ? 'rename:$renaming' : newGroup;

double _localDy(BuildContext context, Offset global) =>
    (context.findRenderObject()! as RenderBox).globalToLocal(global).dy;

/// 4 below the ••• at [button], at its left edge (Claude's proposal), in [anchor]'s coordinates; null before layout.
Offset? _belowButton(BuildContext button, BuildContext anchor) {
  final RenderObject? box = button.findRenderObject();
  final RenderObject? row = anchor.findRenderObject();
  if (box is! RenderBox || row is! RenderBox) {
    return null;
  }
  return box.localToGlobal(Offset(0, box.size.height + 4), ancestor: row);
}

/// Whether [group] is [ancestor] or lies inside it in [projects].
bool _isWithin(ProjectsSettings projects, String? group, String ancestor) {
  final parents = <String, String?>{for (final ProjectGroup g in projects.groups) g.id: g.parent};
  final visited = <String>{};
  for (var current = group; current != null && visited.add(current); current = parents[current]) {
    if (current == ancestor) {
      return true;
    }
  }
  return false;
}

/// [item]'s row menu in [tree], worded in [strings].
List<ZsMenuEntry> _menuEntriesOf(ProjectsItem item, ProjectsTree tree, AppLocalizations strings) {
  final ProjectsTreeHost host = tree.host;
  return switch (item) {
    ProjectsProjectItem(:final ProjectEntry entry) => <ZsMenuEntry>[
      ZsMenuItem(
        label: strings.menuOpen,
        enabled: !item.missing,
        onSelected: () => host.openProject(entry),
        identifier: 'projects-menu-open',
      ),
      ZsMenuItem(
        label: strings.menuRevealInFinder,
        enabled: !item.missing,
        onSelected: () => host.revealProject(entry),
        identifier: 'projects-menu-reveal',
      ),
      _moveTo(item, entry.group, tree, strings),
      const ZsMenuSeparator(),
      ZsMenuItem(
        label: strings.menuRemoveFromList,
        enabled: entry.path != tree.openPath,
        onSelected: () => host.removeProject(entry),
        identifier: 'projects-menu-remove',
      ),
    ],
    ProjectsGroupItem(:final ProjectGroup group) => <ZsMenuEntry>[
      ZsMenuItem(
        label: strings.menuRename,
        onSelected: () => host.renameGroup(group.id),
        identifier: 'projects-menu-rename',
      ),
      _moveTo(item, group.parent, tree, strings),
      const ZsMenuSeparator(),
      ZsMenuItem(
        label: strings.deleteGroup,
        onSelected: () => host.deleteGroup(group.id),
        identifier: 'projects-menu-delete',
      ),
    ],
    ProjectsNewGroupItem() => const <ZsMenuEntry>[],
  };
}

/// Move to group › for [item], now in [current] (the top level when null): Top level, then every group of [tree] by
/// its path, sorted, the current place checked — a group's never itself or a group inside it — then — · New group…
/// (DS ProjectRow.prompt.md:21).
ZsMenuItem _moveTo(ProjectsItem item, String? current, ProjectsTree tree, AppLocalizations strings) {
  final ProjectsSettings projects = tree.projects;
  final ProjectsTreeHost host = tree.host;
  final names = <String, String>{for (final ProjectGroup g in projects.groups) g.id: g.name};
  final parents = <String, String?>{for (final ProjectGroup g in projects.groups) g.id: g.parent};
  String pathOf(String id) {
    final segments = <String>[];
    final visited = <String>{};
    for (String? at = id; at != null && visited.add(at); at = parents[at]) {
      segments.insert(0, names[at] ?? at);
    }
    return segments.join(' / ');
  }

  final String? self = item is ProjectsGroupItem ? item.group.id : null;
  final groups = <(String, String)>[
    for (final ProjectGroup g in projects.groups)
      if (self == null || !_isWithin(projects, g.id, self)) (g.id, pathOf(g.id)),
  ]..sort((a, b) => a.$2.toLowerCase().compareTo(b.$2.toLowerCase()));
  return ZsMenuItem(
    label: strings.menuMoveToGroup,
    identifier: 'projects-menu-move',
    submenu: <ZsMenuEntry>[
      ZsMenuItem(
        label: strings.menuTopLevel,
        checked: current == null,
        radio: true,
        onSelected: () => host.moveToGroup(item, null),
        identifier: 'projects-menu-move-top',
      ),
      for (final (String id, String label) in groups)
        ZsMenuItem(
          label: label,
          checked: current == id,
          radio: true,
          onSelected: () => host.moveToGroup(item, id),
          identifier: 'projects-menu-move-$id',
        ),
      const ZsMenuSeparator(),
      ZsMenuItem(
        label: strings.menuNewGroup,
        onSelected: () => host.newGroupFor(item),
        identifier: 'projects-menu-move-new',
      ),
    ],
  );
}

/// Esc in the name field runs [onCancel].
KeyEventResult _escapeCancels(KeyEvent event, VoidCallback onCancel) {
  if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
    onCancel();
    return KeyEventResult.handled;
  }
  return KeyEventResult.ignored;
}

/// The tree's region: the rows (or the empty sentence) and the empty space below them, in one scroll area.
class _Tree extends StatelessWidget {
  const _Tree({required this.tree, required this.controller});

  final ProjectsTree tree;
  final ProjectsTreeController controller;

  @override
  Widget build(BuildContext context) {
    controller._layout(tree, rowStep: ZsMetrics.of(context).rowStep);
    final List<TreeSliverNode<ProjectsItem>> roots = controller._roots;
    final ZsColors colors = ZsColors.of(context);
    final AppLocalizations strings = context.l10n;
    final Widget body = roots.isEmpty
        ? SliverToBoxAdapter(
            child: Padding(
              // `.zk-empty{padding:30px 16px}` (DS ui_kits/desktop/kit.css:201).
              padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 16),
              child: Text(
                // The empty registry's sentence (Claude's proposal); the search's empty result (DS
                // ui_kits/desktop/dialogs.jsx:51).
                tree.query.trim().isEmpty ? strings.treeEmpty : strings.treeNoResults(tree.query),
                textAlign: TextAlign.center,
                style: ZsType.secondary.copyWith(fontSize: ZsType.fsMd, color: colors.textDim),
              ),
            ),
          )
        : TreeSliver<ProjectsItem>(
            tree: roots,
            indentation: TreeSliverIndentationType.none,
            toggleAnimationStyle: AnimationStyle.noAnimation,
            treeRowExtentBuilder: (node, _) => controller._heightOf(node.content! as ProjectsItem) + ProjectsTree.gap,
            treeNodeBuilder: (context, node, _) =>
                _TreeRow(tree: tree, controller: controller, node: node as TreeSliverNode<ProjectsItem>),
          );
    final String treeLabel = strings.treeLabel;
    final ScrollController scroll = controller._scroll;
    return Semantics(
      identifier: 'projects-tree',
      container: true,
      explicitChildNodes: true,
      label: treeLabel,
      child: ZsScrollArea(
        controller: scroll,
        label: treeLabel,
        child: CustomScrollView(
          controller: scroll,
          slivers: <Widget>[
            SliverPadding(padding: ProjectsTree.padding, sliver: body),
            SliverFillRemaining(
              hasScrollBody: false,
              child: _EndTarget(controller: controller, host: tree.host),
            ),
          ],
        ),
      ),
    );
  }
}

/// The empty space below the rows: a click clears the selection (Finder); a row dropped there goes last at the top
/// level.
class _EndTarget extends StatelessWidget {
  const _EndTarget({required this.controller, required this.host});

  final ProjectsTreeController controller;
  final ProjectsTreeHost host;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: host.deselect,
      child: DragTarget<ProjectsItem>(
        onWillAcceptWithDetails: (_) => !controller._dragCancelled,
        onMove: (details) => controller._endMove(details, strings),
        onLeave: controller._endLeave,
        onAcceptWithDetails: controller._endAccept,
        // At least 24 high (Claude's proposal), so a list taller than the window keeps a place to drop at its end.
        builder: (context, _, _) => ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 24),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// [node]'s slot: its row, or the name field in its place, with the gap below.
class _TreeRow extends StatelessWidget {
  const _TreeRow({required this.tree, required this.controller, required this.node});

  final ProjectsTree tree;
  final ProjectsTreeController controller;
  final TreeSliverNode<ProjectsItem> node;

  @override
  Widget build(BuildContext context) {
    final ProjectsItem item = node.content;
    final AppLocalizations strings = context.l10n;
    final Widget content = switch (item) {
      ProjectsNewGroupItem() => _NameField(
        depth: node.depth ?? 0,
        controller: controller._name,
        focusNode: controller._nameFocus,
        label: strings.projectsNewGroup,
        identifier: 'projects-new-group-name',
        onSubmitted: controller._submitNewGroup,
        onCancel: controller._cancelNewGroup,
      ),
      ProjectsGroupItem(:final ProjectGroup group) when group.id == tree.renaming => _NameField(
        depth: node.depth ?? 0,
        controller: controller._name,
        focusNode: controller._nameFocus,
        label: strings.renameGroup,
        identifier: 'projects-rename-group-name',
        onSubmitted: (name) => controller._submitRename(group.id, name),
        onCancel: controller._cancelRename,
      ),
      _ => _ItemRow(tree: tree, controller: controller, node: node),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: ProjectsTree.gap),
      child: SizedBox(height: controller._heightOf(item), child: content),
    );
  }
}

/// A group's or project's row: its face with the •••, its menu, the drag it starts, and the row and Finder drops over
/// it.
class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.tree, required this.controller, required this.node});

  final ProjectsTree tree;
  final ProjectsTreeController controller;
  final TreeSliverNode<ProjectsItem> node;

  @override
  Widget build(BuildContext context) {
    final ProjectsItem item = node.content;
    final int index = controller._indexOf[item.id] ?? 0;
    final int depth = node.depth ?? 0;
    final selected = tree.selected == item.id;
    final FocusNode focus = controller._focusFor(item.id)..skipTraversal = item.id != controller._tabStop;
    final _Hover? hover = controller._hover?.id == item.id ? controller._hover : null;
    final AppLocalizations strings = context.l10n;
    final Widget row = ZsMenuAnchor(
      controller: controller._menuFor(item.id),
      entries: _menuEntriesOf(item, tree, strings),
      semanticLabel: item.name,
      identifier: 'projects-menu',
      builder: (anchor, menu) => GestureDetector(
        onSecondaryTapUp: (details) => controller._secondaryTap(item, menu, details),
        child: _DraggableRow(
          controller: controller,
          item: item,
          searching: tree.query.trim().isNotEmpty,
          child: _RowCore(
            controller: controller,
            item: item,
            index: index,
            focus: focus,
            selected: selected,
            semantics: _rowSemantics(item, tree, strings, selected: selected),
            builder: (context, status) => _FocusedRowFace(
              tree: tree,
              controller: controller,
              item: item,
              index: index,
              depth: depth,
              selected: selected,
              focus: focus,
              hover: hover,
              status: status,
              onMore: (button) => controller._morePressed(item, menu, _belowButton(button, anchor)),
            ),
          ),
        ),
      ),
    );
    return FolderDropTarget(
      onDragUpdate: (details) => controller._finderOver(node, details),
      onDragExit: () => controller._leave(item.id),
      onDrop: (details) => controller._finderDrop(node, details),
      child: _RowDropTarget(controller: controller, node: node, strings: strings, child: row),
    );
  }
}

/// [item]'s row node for VoiceOver: named by its name, its value the dot's label (and "open") or the group's count,
/// with its [selected] and expanded state.
SemanticsProperties _rowSemantics(
  ProjectsItem item,
  ProjectsTree tree,
  AppLocalizations strings, {
  required bool selected,
}) {
  final String? value = switch (item) {
    ProjectsProjectItem(:final ProjectEntry entry) => <String>[
      ?entry.status?.labelIn(strings),
      if (entry.path == tree.openPath) strings.projectOpen,
    ].join(', '),
    ProjectsGroupItem() => item.countIn(strings),
    ProjectsNewGroupItem() => null,
  };
  return SemanticsProperties(
    label: item.name,
    value: value == null || value.isEmpty ? null : value,
    selected: selected,
    expanded: item is ProjectsGroupItem ? item.expanded : null,
  );
}

/// A row's face for the control's [status], rebuilt as [focus] changes: the group's or project's face with its •••
/// ([onMore] runs with the button's context), under the drop look of [hover].
class _FocusedRowFace extends StatelessWidget {
  const _FocusedRowFace({
    required this.tree,
    required this.controller,
    required this.item,
    required this.index,
    required this.depth,
    required this.selected,
    required this.focus,
    required this.hover,
    required this.status,
    required this.onMore,
  });

  /// The tree the row belongs to.
  final ProjectsTree tree;

  /// The tree's controller, which owns the ••• focus nodes.
  final ProjectsTreeController controller;

  /// The group or project the row shows.
  final ProjectsItem item;

  /// The row's index among the visible rows.
  final int index;

  /// How deep the row is nested.
  final int depth;

  /// Whether the row is selected.
  final bool selected;

  /// The row's focus node.
  final FocusNode focus;

  /// The drag hovering the row, or null.
  final _Hover? hover;

  /// The row control's hover and press status.
  final ZsControlStatus status;

  /// Opens the ••• menu at the button's context.
  final ValueChanged<BuildContext> onMore;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: focus,
    builder: (context, _) {
      final _Hover? hover = this.hover;
      final ProjectsItem item = this.item;
      final Widget more = _MoreButton(
        focusNode: controller._moreFocusFor(item.id)..skipTraversal = !selected,
        identifier: 'projects-row-$index-more',
        // Keyboard focus (the ring's rule), not focus a click left behind (Ralph, 2026-10-29).
        visible: status.hovered || status.focusVisible,
        onPressed: onMore,
      );
      return CustomPaint(
        foregroundPainter: hover == null ? null : _DropPainter(hover, ZsColors.of(context)),
        child: switch (item) {
          ProjectsGroupItem() => _GroupFace(
            item: item,
            depth: depth,
            expanded: item.expanded,
            status: status,
            dropInto: hover?.placement == TreeDropPlacement.inside,
            more: more,
          ),
          ProjectsProjectItem() => _ProjectFace(
            item: item,
            depth: depth,
            status: status,
            open: item.entry.path == tree.openPath,
            home: tree.home,
            now: tree.now,
            more: more,
          ),
          ProjectsNewGroupItem() => const SizedBox.shrink(),
        },
      );
    },
  );
}

/// [child] as the target of a row dragged over [node]'s row: never the row itself, nor a group into a group inside
/// it. Its own context places a drag over it (the tree's would measure from the tree's top).
class _RowDropTarget extends StatelessWidget {
  const _RowDropTarget({required this.controller, required this.node, required this.strings, required this.child});

  final ProjectsTreeController controller;
  final TreeSliverNode<ProjectsItem> node;
  final AppLocalizations strings;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ProjectsItem item = node.content;
    return DragTarget<ProjectsItem>(
      onWillAcceptWithDetails: (details) =>
          !controller._dragCancelled &&
          details.data.id != item.id &&
          !(details.data is ProjectsGroupItem &&
              item is ProjectsGroupItem &&
              _isWithin(controller._projects, item.group.id, (details.data as ProjectsGroupItem).group.id)),
      onMove: (details) => controller._rowMove(node, _localDy(context, details.offset), details, strings),
      onLeave: (_) => controller._leave(item.id),
      onAcceptWithDetails: (details) => controller._rowAccept(node, _localDy(context, details.offset), details),
      builder: (context, _, _) => child,
    );
  }
}

/// Builds a row's face for the control's status.
typedef _RowFaceBuilder = Widget Function(BuildContext context, ZsControlStatus status);

/// A row's focusable control around [builder]'s face, with its [semantics]. The keys are handled here, inside the
/// ••• menu's anchor, which would take the arrow keys otherwise.
class _RowCore extends StatelessWidget {
  const _RowCore({
    required this.controller,
    required this.item,
    required this.index,
    required this.focus,
    required this.selected,
    required this.semantics,
    required this.builder,
  });

  final ProjectsTreeController controller;
  final ProjectsItem item;
  final int index;
  final FocusNode focus;
  final bool selected;
  final SemanticsProperties semantics;
  final _RowFaceBuilder builder;

  @override
  Widget build(BuildContext context) {
    final Duration typeahead = ZsMotion.of(context).durTypeahead;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onKeyEvent: (_, event) => controller._keys(event, item, typeahead: typeahead),
      child: ZsControlCore(
        focusNode: focus,
        identifier: 'projects-row-$index',
        onActivate: () => controller._tapped(item),
        activateOnKeys: false,
        selected: selected,
        excludeChildSemantics: false,
        semantics: semantics,
        ring: ZsRingPlacement.inside,
        ringRadius: ZsMetrics.of(context).radiusMd,
        builder: builder,
      ),
    );
  }
}

/// [child] as a drag source — none while searching (the results are flat) — carrying the [ZsDragGhost] 14 / 12 from
/// the pointer (DS DragGhost.prompt.md:10). While it is dragged it shows at 40 % (DS content.css:73) — through an
/// [Opacity] that is always there, so the row under the pointer is never rebuilt into another element mid-drag.
class _DraggableRow extends StatelessWidget {
  const _DraggableRow({required this.controller, required this.item, required this.searching, required this.child});

  final ProjectsTreeController controller;
  final ProjectsItem item;

  /// Whether the tree shows a search's results, which no row drags out of.
  final bool searching;

  final Widget child;

  @override
  Widget build(BuildContext context) => Draggable<ProjectsItem>(
    data: item,
    maxSimultaneousDrags: searching ? 0 : null,
    dragAnchorStrategy: pointerDragAnchorStrategy,
    feedback: Padding(
      padding: const EdgeInsets.only(left: 14, top: 12),
      child: ValueListenableBuilder<_Ghost>(
        valueListenable: controller._ghost,
        builder: (context, ghost, _) {
          if (ghost.hidden) {
            return const SizedBox.shrink();
          }
          final String? target = ghost.target;
          return ZsDragGhost(
            kind: item is ProjectsGroupItem ? ZsDragGhostKind.group : ZsDragGhostKind.project,
            label: item.name,
            dot: switch (item) {
              final ProjectsProjectItem project => project.entry.status?.colorIn(ZsColors.of(context)),
              _ => null,
            },
            target: target,
            // The ghost's hint while nothing valid is under the pointer (DS components/overlays/DragGhost.prompt.md:12).
            hint: target == null ? context.l10n.treeDropHint : null,
          );
        },
      ),
    ),
    onDragStarted: () => controller._dragStarted(item),
    onDragCompleted: controller._dragEnded,
    onDraggableCanceled: (_, _) => controller._dragEnded(),
    child: Opacity(opacity: controller._dragging == item.id && !controller._dragCancelled ? .4 : 1, child: child),
  );
}

/// A row's fill in [status]: selected `--accent-soft` (pressed `--accent-soft-hi`), else hover `--fl-hover`, pressed
/// `--fl-on` (DS components/content/content.css:68-71).
Color _fill(ZsColors colors, ZsControlStatus status) {
  if (status.selected) {
    return status.pressed ? colors.accentSoftHi : colors.accentSoft;
  }
  if (status.pressed) {
    return colors.flOn;
  }
  return status.hovered ? colors.flHover : const Color(0x00000000);
}

/// The row's box: its fill fading on `--dur-hover`, radius `--radius-md`, the contrast edge when selected, and its
/// content padded 8 + 16 per level on the left and 8 on the right. A drop into it ([dropInto]) is the `--accent-soft`
/// fill with a 1 px `--accent-live-line` border (`.zs-proj.is-drop-into`, DS content.css:79).
class _RowBox extends StatelessWidget {
  const _RowBox({required this.status, required this.depth, required this.child, this.dropInto = false});

  final ZsControlStatus status;
  final int depth;
  final bool dropInto;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final metrics = ZsMetrics.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final bool edge = status.selected && ZsAppearance.of(context).increasedContrast;
    final Color? border = dropInto ? colors.accentLiveLine : (edge ? colors.accentLine : null);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: dropInto ? colors.accentSoft : _fill(colors, status)),
      duration: status.pressed ? motion.durInstant : motion.durHover,
      curve: motion.easeState,
      builder: (context, fill, child) => DecoratedBox(
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(metrics.radiusMd),
          border: border == null ? null : Border.all(color: border),
        ),
        child: child,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(8 + ProjectsTree.indent * depth, 0, 8, 0),
        child: child,
      ),
    );
  }
}

/// Text in [style] at [weight] on both `fontWeight` and the variable fonts' `wght` axis.
TextStyle _weighted(TextStyle style, FontWeight weight) =>
    style.copyWith(fontWeight: weight, fontVariations: <FontVariation>[FontVariation.weight(weight.value.toDouble())]);

/// A group row's content.
class _GroupFace extends StatelessWidget {
  const _GroupFace({
    required this.item,
    required this.depth,
    required this.expanded,
    required this.status,
    required this.dropInto,
    required this.more,
  });

  final ProjectsGroupItem item;
  final int depth;
  final bool expanded;
  final ZsControlStatus status;
  final bool dropInto;
  final Widget more;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final rung = ZsTextRung.of(colors, hovered: status.hovered, raised: status.selected || status.pressed);
    return _RowBox(
      status: status,
      depth: depth,
      dropInto: dropInto,
      child: Row(
        spacing: 8,
        children: <Widget>[
          Expanded(
            child: ExcludeSemantics(
              child: Row(
                spacing: 8,
                children: <Widget>[
                  ZanshinIcon(expanded ? ZI.folderOpen : ZI.folder, size: ZsIconSize.md, color: colors.textDim),
                  // The count sits at the row's end (`.zs-proj-count{margin-left:auto}`, DS content.css:87).
                  Expanded(
                    child: Text(
                      ZsType.caps(item.name),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      // `font-size:var(--fs-sm);font-weight:600;letter-spacing:var(--tracking-pill)` (DS
                      // content.css:86).
                      style: _weighted(ZsType.meta, FontWeight.w600).copyWith(
                        letterSpacing: ZsType.trackingPill * ZsType.fsSm,
                        color: colors.textMuted,
                      ),
                    ),
                  ),
                  Text(
                    item.countIn(context.l10n),
                    maxLines: 1,
                    softWrap: false,
                    style: ZsType.id.copyWith(fontSize: ZsType.fsXs, color: rung.faint),
                  ),
                ],
              ),
            ),
          ),
          more,
        ],
      ),
    );
  }
}

/// A project row's content.
class _ProjectFace extends StatelessWidget {
  const _ProjectFace({
    required this.item,
    required this.depth,
    required this.status,
    required this.open,
    required this.home,
    required this.now,
    required this.more,
  });

  /// How thick the fonts draw a line through the name (Inter) and the path (JetBrains Mono): `yStrikeoutSize` in the
  /// font's `OS/2` table, at the text's size.
  static const double _nameFontLine = 140 / 2048 * ZsType.fsBase;
  static const double _pathFontLine = 50 / 1000 * ZsType.fsXs;

  final ProjectsProjectItem item;
  final int depth;
  final ZsControlStatus status;
  final bool open;
  final String home;
  final DateTime now;
  final Widget more;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final rung = ZsTextRung.of(colors, hovered: status.hovered, raised: status.selected || status.pressed);
    final ProjectEntry entry = item.entry;
    final bool missing = item.missing;
    final TextStyle mono = ZsType.id.copyWith(fontSize: ZsType.fsXs);
    return _RowBox(
      status: status,
      depth: depth,
      child: Row(
        spacing: 8,
        children: <Widget>[
          _ProjectDot(status: entry.status, missing: missing),
          Expanded(
            child: ExcludeSemantics(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 1,
                children: <Widget>[
                  _ProjectNameLine(
                    entry: entry,
                    open: open,
                    missing: missing,
                    rung: rung,
                    strike: _strike(context, rung.faint, missing: missing, fontLine: _nameFontLine),
                    mono: mono,
                  ),
                  _ProjectPathLine(
                    entry: entry,
                    home: home,
                    now: now,
                    missing: missing,
                    rung: rung,
                    strike: _strike(context, rung.faint, missing: missing, fontLine: _pathFontLine),
                    mono: mono,
                  ),
                ],
              ),
            ),
          ),
          more,
        ],
      ),
    );
  }
}

/// The line through a [missing] project's text: .5 thick (DS components/content/content.css:183), but at least one pixel
/// of the screen, because a thinner one is too pale to see. Flutter takes the thickness as a factor of [fontLine], the
/// font's own.
TextStyle _strike(BuildContext context, Color color, {required bool missing, required double fontLine}) => TextStyle(
  decoration: missing ? TextDecoration.lineThrough : TextDecoration.none,
  decorationThickness: max(.5, 1 / MediaQuery.devicePixelRatioOf(context)) / fontLine,
  decorationColor: color,
);

/// A project row's 7 px status dot for [status], at half when [missing]; the space alone before the first reading.
class _ProjectDot extends StatelessWidget {
  const _ProjectDot({required this.status, required this.missing});

  /// `.zs-proj-dot{width:7px;height:7px;margin-right:2px}` (DS components/content/content.css:88).
  static const double _dot = 7;

  final ProjectStatus? status;
  final bool missing;

  @override
  Widget build(BuildContext context) {
    final ProjectStatus? projectStatus = status;
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: projectStatus == null
          ? const SizedBox.square(dimension: _dot)
          : ZsTooltip(
              message: projectStatus.labelIn(context.l10n),
              child: Opacity(
                opacity: missing ? .5 : 1,
                child: SizedBox.square(
                  dimension: _dot,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: projectStatus.colorIn(ZsColors.of(context)),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// A project row's first line: [entry]'s name (struck through by [strike] when [missing]), OPEN when [open], and its
/// bookmark label when it has one.
class _ProjectNameLine extends StatelessWidget {
  const _ProjectNameLine({
    required this.entry,
    required this.open,
    required this.missing,
    required this.rung,
    required this.strike,
    required this.mono,
  });

  final ProjectEntry entry;
  final bool open;
  final bool missing;
  final ZsTextRung rung;
  final TextStyle strike;
  final TextStyle mono;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? bookmark = entry.bookmark;
    return Row(
      spacing: 7,
      children: <Widget>[
        Flexible(
          child: Text(
            entry.name,
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: ZsType.cardSubject.merge(strike).copyWith(color: missing ? rung.faint : colors.text),
          ),
        ),
        if (open)
          Text(
            ZsType.caps(context.l10n.projectOpen),
            style: _weighted(ZsType.meta, FontWeight.w600).copyWith(
              fontSize: ZsType.fs2xs,
              letterSpacing: ZsType.trackingPill * ZsType.fs2xs,
              color: colors.coText,
            ),
          ),
        if (bookmark != null)
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 3,
            children: <Widget>[
              ZanshinIcon(ZI.branch, size: ZsIconSize.xs, color: rung.dim),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(
                  bookmark,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: mono.copyWith(color: rung.dim),
                ),
              ),
            ],
          ),
      ],
    );
  }
}

/// A project row's second line: [entry]'s path with `~` for [home] (struck through by [strike] when [missing]), and
/// when it was last opened, counted from [now].
class _ProjectPathLine extends StatelessWidget {
  const _ProjectPathLine({
    required this.entry,
    required this.home,
    required this.now,
    required this.missing,
    required this.rung,
    required this.strike,
    required this.mono,
  });

  final ProjectEntry entry;
  final String home;
  final DateTime now;
  final bool missing;
  final ZsTextRung rung;
  final TextStyle strike;
  final TextStyle mono;

  @override
  Widget build(BuildContext context) {
    final DateTime? lastOpened = entry.lastOpened;
    return Row(
      spacing: 5,
      children: <Widget>[
        Flexible(
          child: Text(
            displayPath(entry.path, home),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: mono.merge(strike).copyWith(color: missing ? rung.faint : rung.dim),
          ),
        ),
        if (lastOpened != null) ...<Widget>[
          Text('·', style: mono.copyWith(color: rung.faint)),
          Text(
            lastOpenedLabel(context.l10n, lastOpened, now),
            maxLines: 1,
            softWrap: false,
            style: ZsType.meta.copyWith(fontSize: ZsType.fsXs, color: rung.dim),
          ),
        ],
      ],
    );
  }
}

/// The row's ••• (DS components/content/content.css:88-93): 22 × 22, radius `--radius-sm`, the md `more` glyph in
/// `--text-dim`; hover `--fl-on` and pressed `--fl-press`, both in `--text`. It shows (fading on `--dur-hover`) while
/// [visible], and always while it has focus.
class _MoreButton extends StatelessWidget {
  const _MoreButton({
    required this.focusNode,
    required this.identifier,
    required this.visible,
    required this.onPressed,
  });

  static const double _side = 22;

  final FocusNode focusNode;
  final String identifier;
  final bool visible;

  /// Runs with the button's context, which places the menu.
  final ValueChanged<BuildContext> onPressed;

  @override
  Widget build(BuildContext context) {
    final metrics = ZsMetrics.of(context);
    final ZsMotion motion = ZsMotion.of(context);
    final AppLocalizations strings = context.l10n;
    return ZsTooltip(
      message: strings.moreTooltip,
      child: ZsControlCore(
        focusNode: focusNode,
        identifier: identifier,
        onActivate: () => onPressed(context),
        semantics: SemanticsProperties(button: true, label: strings.moreLabel),
        ring: ZsRingPlacement.inside,
        ringRadius: metrics.radiusSm,
        builder: (context, status) {
          final ZsColors colors = ZsColors.of(context);
          final bool lit = status.hovered || status.pressed;
          return AnimatedOpacity(
            opacity: visible || status.focusVisible ? 1 : 0,
            duration: motion.durHover,
            curve: motion.easeState,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: status.pressed ? colors.flPress : (status.hovered ? colors.flOn : const Color(0x00000000)),
                borderRadius: BorderRadius.circular(metrics.radiusSm),
              ),
              child: SizedBox.square(
                dimension: _side,
                child: Center(
                  child: ZanshinIcon(ZI.more, size: ZsIconSize.md, color: lit ? colors.text : colors.textDim),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The inline field naming a group — a new one, or Rename…'s in the group's own row — in the row's place (DS
/// content.css:80-82): ↩ submits, Esc cancels.
class _NameField extends StatelessWidget {
  const _NameField({
    required this.depth,
    required this.controller,
    required this.focusNode,
    required this.label,
    required this.identifier,
    required this.onSubmitted,
    required this.onCancel,
  });

  final int depth;
  final ZsTextEditingController controller;
  final FocusNode focusNode;
  final String label;
  final String identifier;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(8 + ProjectsTree.indent * depth, 2, 8, 2),
      child: Row(
        spacing: 8,
        children: <Widget>[
          ZanshinIcon(ZI.folder, size: ZsIconSize.md, color: colors.textDim),
          Expanded(
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              includeSemantics: false,
              onKeyEvent: (node, event) => _escapeCancels(event, onCancel),
              child: ZsTextField(
                controller: controller,
                focusNode: focusNode,
                placeholder: context.l10n.groupNamePlaceholder,
                label: label,
                identifier: identifier,
                onSubmitted: onSubmitted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Paints the line where a drag would land before or after a row (`.zs-proj.is-drop-before/after/end::before`, DS
/// content.css:74-78): 2 px `--accent-live-line`, radius 1, from the insertion depth's indent (8 + 16 per level) to 8
/// from the right, 2 above the row (before) or 2 below it (after, end). A drop into a group is its row box's look.
class _DropPainter extends CustomPainter {
  _DropPainter(this.hover, this.colors);

  static const double _line = 2;

  final _Hover hover;
  final ZsColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    if (hover.placement == TreeDropPlacement.inside) {
      return;
    }
    final double left = 8 + ProjectsTree.indent * hover.depth;
    final double top = hover.placement == TreeDropPlacement.before ? -_line : size.height;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTRB(left, top, size.width - 8, top + _line), const Radius.circular(1)),
      Paint()..color = colors.accentLiveLine,
    );
  }

  @override
  bool shouldRepaint(_DropPainter oldDelegate) => oldDelegate.hover != hover || oldDelegate.colors != colors;
}
