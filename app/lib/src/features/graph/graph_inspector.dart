// SPDX-License-Identifier: MIT

import 'dart:async';
import 'dart:io' show FileSystemException;
import 'dart:math' as math;
import 'dart:ui' show FlutterView;

import 'package:flutter/foundation.dart' show ValueListenable, clampDouble, listEquals, setEquals;
import 'package:flutter/rendering.dart' show SemanticsProperties;
import 'package:flutter/scheduler.dart' show SchedulerPhase;
import 'package:flutter/semantics.dart' show CustomSemanticsAction, SemanticsService;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart' show SelectionArea;
import 'package:zanshin_core/zanshin_core.dart';
import 'package:zanshin_settings/zanshin_settings.dart'
    show
        AppSettings,
        DiffFileListSetting,
        DiffLayoutSetting,
        DiffWhitespaceSetting,
        FileMask,
        GeneralSettings,
        LayoutSettings,
        SettingsStore;
import 'package:zanshin_ui/zanshin_ui.dart';

import '../../jj_message_text.dart';
import '../../l10n/strings.dart';
import '../../link_underline.dart';
import '../projects/projects_environment.dart' show DiffContext;
import '../window/app_window_actions.dart';
import 'file_mask_matcher.dart';
import 'file_masks_anchor.dart';
import 'file_masks_button.dart';
import 'file_masks_hint.dart';
import 'graph_actions.dart';
import 'graph_card.dart';
import 'graph_change_id.dart';
import 'graph_content.dart';
import 'graph_drag.dart';
import 'graph_layout.dart';
import 'graph_peek.dart';
import 'graph_source.dart';
import 'graph_view_model.dart';
import 'hatch_swatch.dart';
import 'immutable_reason_builder.dart';
import 'inspector_check.dart';
import 'inspector_check_gutter.dart';
import 'inspector_check_reveal.dart';
import 'inspector_diff_hunk.dart' show InspectorPartSource;
import 'inspector_diff_view.dart';
import 'inspector_file_row.dart';
import 'inspector_folder_row.dart';
import 'inspector_list_row.dart';
import 'inspector_loading_diff.dart';
import 'inspector_loading_files.dart';
import 'inspector_text_button.dart';
import 'inspector_viewed_store.dart';
import 'project_files.dart';

final _log = Logger('zanshin.inspector');

/// The inspector (Story 10.8; DS ui_kits/desktop/inspector.jsx, kit.css:90-128): the selected change on the panel
/// island. Story 10.38 (design `Inspector Study.html`, DESIGN-SYSTEM-SYNC #25): a fixed header, a top part at its
/// natural height up to 48 % of the space below the header (then it scrolls: the title or a form, meta, chips,
/// actions), and the split of files and diff filling the rest; the composer at the bottom. The split puts the files
/// beside the diff once the inspector is 780 points wide and above it below 740; between the two the last layout stays.
///
/// - **Header:** the full change id, jj's unique prefix bold (one `Text.rich`, the commit id as its tooltip); the
///   flags "@ Working copy" (gold), Immutable (the hatch swatch; not on the root), Empty, Merge, Conflict; Close (Esc).
/// - **Title = describe:** the subject in `--type-inspector-title` and the rest of the description (at most 3 lines,
///   then "Show more" / "Show less"); on a mutable
///   change it is a control that opens the describe form (the pen on hover or focus), an undescribed one reading
///   "Describe this change…". The form replaces it in place: Summary and Details, ↩ in Summary or ⌘↩ save, the
///   command, Cancel and the gold Save.
/// - **Meta:** author · date · parents; **chips:** the bookmarks, a local one with its [bookmarkState], else "remote" or
///   "conflicted".
/// - **Actions** (hidden while the form is open): immutable "New change on top"; @ "New change", "Squash ▾",
///   "Abandon"; else "Edit", "Squash ▾", "Abandon" — each tooltip the full command. The Squash menu button (Story
///   10.36) opens "Squash into parent" and "Absorb into ancestors", each row's command its hint and its tooltip the
///   reason it is off, else the command: Squash is disabled only with jj's refusal and opens the squash form when jj
///   would ask for a combined description (Story 10.25); Absorb with jj's refusal, or when no hunk is absorbable.
/// - **Changes:** the files pane — the file count, the viewed counter with Mark all / Reset, one row per file with its
///   quiet word and ✓ in a scroll of its own (one Tab stop with Finder's keys: ↑ ↓ show the next file, Space picks, V
///   marks Viewed) — and the focused file's diff block (Story 10.24) with a divider between them whose share is
///   remembered per layout; or the empty, stale or refusal text. On a mutable change each row and the header have a
///   checkbox, and a hunk of several parts a checkbox per part; each pane shows its unpicked boxes only while the
///   pointer or keyboard focus is in it (Story 10.42, [InspectorCheckReveal]).
/// - **Composer** (Story 10.25; DS inspector.jsx:40-79, kit.css:129-144): at the island's bottom while composing.
/// - **Esc:** the squash form closes while it shows (not while the working copy is stale); in a composer field with a
///   draft it leaves the field; in a field with a changed describe draft it leaves the field; else it closes the form,
///   else on another change than @ it clears the picks, else the selection.
// WHY: Flutter needs a State for the top part's ScrollController and the inspector's and composer's FocusNodes.
// ignore: extra_lints/avoid_stateful_widget
class GraphInspector extends StatefulWidget {
  /// The inspector of [model].
  const GraphInspector({required this.model, this.bookmarkState, super.key});

  /// The model.
  final InspectorViewModel model;

  /// Builds a local bookmark's state on its chip; null shows the name alone.
  final InspectorBookmarkState? bookmarkState;

  @override
  State<GraphInspector> createState() => _GraphInspectorState();
}

/// Builds the state of the local bookmark [name]. A graph's ref cannot tell it: jj calls a bookmark without a tracked
/// remote in sync, and only the bookmark list has the counts.
typedef InspectorBookmarkState = Widget Function(String name);

/// Starts ignoring `path` of `@`, a [folder] or a file.
typedef InspectorIgnore = void Function(String path, {required bool folder});

/// The describe form's two fields.
typedef InspectorDraft = ({String summary, String details});

/// What the composer runs: `jj commit` or `jj split`.
enum ComposerVerb {
  /// `jj commit` (@ only).
  commit,

  /// `jj split -r`.
  split,
}

/// A part of the composer's result preview.
enum ComposerPart {
  /// The rest: on @ the new working copy.
  rest,

  /// The selected part.
  selected,
}

/// The commit a kept draft belongs to, and the operation that last showed it visible.
typedef InspectorDraftCommit = ({String commitId, String? operationId});

/// A kept draft whose card the graph does not show: the id of its change, and its commit unless it was never known.
typedef InspectorLostDraft = ({String changeId, InspectorDraftCommit? at});

/// What jj says about the changes of kept drafts whose card the graph does not show: the visible commits that are
/// `left` of each change, by change id in jj's order, which of them are `mutable`, and the `successors`, by the commit
/// asked about: the visible commit of the same change it was rewritten into, or null for none. A commit jj gave no
/// answer about is not in `successors`.
typedef InspectorLostChanges = ({
  Map<String, List<String>> left,
  Set<String> mutable,
  Map<String, String?> successors,
});

/// A kept draft with its base, the description shown when it was first kept, and the id of the change it belongs to:
/// the card's key is a commit id when the change is divergent. The card's commit, known once a visible card showed the
/// draft, finds the draft's card again after its key changed. An immutable change's draft does not count as unsaved.
typedef _KeptDraft = ({
  InspectorDraft draft,
  String base,
  String changeId,
  InspectorDraftCommit? at,
  bool immutable,
});

/// A change a squash form's squash takes from or goes into: its card's key, the id of its change and its commit, as in
/// [_KeptDraft]. `oneOfSeveral` while the graph shows no card of it and jj said that its change has more commits than
/// this one: only the commit id names it then.
typedef _SquashEnd = ({String key, String changeId, InspectorDraftCommit? at, bool oneOfSeveral});

/// The squash form: the change whose `card` it was opened for, the combined description its text is compared with, the
/// one jj `proposed` last, the text in its fields, the squash its Save runs and the command it shows. A drop goes from
/// its `source` into the card's change; else the source is null, and the card's change goes into its parent at the
/// time, whose change id is the `destination`: an operation may move the change away from it. While the graph shows no
/// card of the form's change, or another one is selected, an edited form is kept but not on screen.
typedef _SquashForm = ({
  _SquashEnd card,
  _SquashEnd? source,
  String? destination,
  String combined,
  String proposed,
  InspectorDraft text,
  GraphSquash squash,
  String command,
});

/// The picks a whitespace-mode switch cleared: the change's key, the mode they were made in, the files picked whole and
/// the partial picks.
typedef _ClearedPicks = ({
  String? key,
  DiffWhitespaceSetting from,
  Set<String> picked,
  Map<String, ({Set<HunkKey> keys, bool mode})> partial,
});

/// A whitespace-mode switch that cleared the shown change's picks ([InspectorViewModel.picksCleared]): the mode it left
/// and the mode it set. Each switch is a new instance, so a second equal one still reaches the listeners.
@immutable
final class InspectorPicksCleared {
  /// The switch from [from] to [to].
  const InspectorPicksCleared({required this.from, required this.to});

  /// The mode the picks were made in.
  final DiffWhitespaceSetting from;

  /// The mode shown now.
  final DiffWhitespaceSetting to;
}

/// The inspector's model (Story 10.8): what [details] answers for the graph's selection, and the describe form's state.
///
/// - **Fetch.** On every change of the selected key or the layout's operation it reads `show` (the commit id) and,
///   for a mutable change, `changeActions`; a reply for an older key or operation is dropped. A refusal is kept as
///   [error]; it and a refused file diff are read again once when the graph loads after a failed load. While the
///   working copy is stale nothing is read (jj refuses).
/// - **Drafts** live per card key for the session; the form's open state too while the draft differs from the
///   description, so a draft survives a selection change and comes back open — an untouched form closes. [save]
///   joins the fields as the CLI's `-m` paragraphs and runs `jj describe` through the graph's runner — nothing when
///   the text equals the current description. [unsavedDrafts] tells whether any describe or composer draft or the
///   squash form holds an edit, [unsavedDraftCount] how many do; a draft does not count while its change is immutable,
///   as no field shows it then. A card's key changes when its change gets or stops being divergent and when a divergent
///   commit is rewritten: each new layout moves a draft to the card that shows its commit, and [placeDrafts] finds the
///   commit of one the graph lost. A card with an edited draft of its own keeps it, and both count; the other moves in
///   once the first went. A draft goes with its change: [dropDrafts] drops those of changes that left the repository.
/// - **Diff** (Story 10.24): with `show` it reads the summary diff ([summaryOf]: ± and fingerprints per file); then the
///   focused file's diff ([focusedDiff]) — both by the commit id, so a hidden or divergent node reads its own commit.
///   The first file starts focused; a reload keeps the focused path while it is
///   listed. A file is viewed while `viewedKey(change id, path, its summary fingerprint)` is in the viewed store's set; the
///   layout is `general.diffLayout` in [settings], followed when another writer changes it, and so is
///   `general.diffWordMarks` ([wordMarks], Story 5.14), which only changes how the loaded diff is drawn. The split
///   between files and diff takes the list's size in points per layout from `layout` in [settings] ([filesSize],
///   Stories 10.38, 10.52).
///   Story 10.33: `general.diffWhitespace` ([whitespace]) is followed too; while it ignores whitespace the focused file
///   is also read at `-b` / `-w` ([focusedIgnoring]), and the diff options menu writes `diff.color-words.context`
///   ([contextLines]) through [details]. The summary and the Viewed fingerprints stay exact.
///   A change of the mode, from anywhere, clears the shown change's picks — a part under `-w` can tie
///   exact parts, so a pick made in one mode can be half a part in the other — and [picksCleared] reports it when
///   something was picked; [undoClearedPicks] sets the mode back and the picks with it.
/// - **Composer** (Story 10.25): the checked files of the selection — @ starts with all, another change with none,
///   reset on a selection change, kept to the still-listed paths on a reload — and a composer draft per change key;
///   [runComposer] runs [composerAction] (`jj commit` / `jj split -r`); the verb follows the pick ([composerVerb], on @
///   with [composerAlternative]), and the preview shows where the change's bookmarks land
///   ([bookmarksLandOn], `split.legacy-bookmark-behavior` read at start and on [configChanged]). [squash] asks
///   `squashPlan` first and opens the
///   squash form with the combined description when jj would open its editor. The form's text lives here while there is
///   a form ([updateSquash]) and goes with it: when the user leaves the form, when another squash form opens, or when
///   the change or a drop's source is gone or immutable. Else an edited form outlives new operations and keeps its
///   source and its destination. It follows its commit to another card as a draft does; while the graph shows no card
///   of it, or the working copy is stale, it is kept but not shown. On screen, each new operation asks `squashPlan`
///   again: when jj combines to another text, [combinedMeanwhile] shows the hint and [loadNewCombined] takes that text.
///   [saveSquash] first makes sure that the graph shows jj's newest operation.
/// - **File list** (Story 10.39): flat or tree is `general.diffFileList` in [settings] ([fileList]); the tree's
///   collapsed folders live here for the session ([collapsed]); a folder picks and marks Viewed all of its files
///   ([togglePicks], [setViewedAll]). [files] does what touches the disk.
/// - **File masks**: `general.fileMasks` in [settings] ([fileMasks]) hides the rows of the files a ticked
///   mask matches ([maskedPaths]; [shownFiles] is what the list shows) unless [showMasked] — per change, off again on
///   a selection change. The focus moves off a file that gets hidden. Picks, Viewed and the composer keep every file.
/// - **Diff drags** (Story 10.27): a file row or a part's grip strip drags what [diffDragOf] answers; while the graph's
///   drag carries this change's files their rows and hunks show lifted ([fileLifted], [hunkLifted]). It is the drag's
///   [GraphDrag.combine]: a whole drop jj would ask a combined description for opens the squash form on its
///   destination ([combineDrop]).
class InspectorViewModel extends ChangeNotifier {
  /// The inspector of [graph]'s selection, reading through [details]; Viewed marks in [viewed], the diff layout in
  /// [settings].
  InspectorViewModel({
    required this.graph,
    required this.details,
    required InspectorViewedStore viewed,
    required this.settings,
    this.files,
    this.ignore,
  }) : _viewedStore = viewed,
       _viewed = viewed.load(),
       _layout = settings.value.general.diffLayout,
       _fileList = settings.value.general.diffFileList,
       _wordMarks = settings.value.general.diffWordMarks,
       _scrollTogether = settings.value.general.diffScrollTogether,
       _whitespace = settings.value.general.diffWhitespace,
       _masks = FileMaskMatcher(settings.value.general.fileMasks),
       _sizes = (
         narrow: settings.value.layout.inspectorFilesHeight,
         wide: settings.value.layout.inspectorFilesWidth,
       ) {
    graph.addListener(_graphChanged);
    graph.drag
      ..addListener(_dragChanged)
      ..combine = combineDrop;
    settings.addListener(_settingsChanged);
    viewed.addListener(_viewedChanged);
    _graphChanged();
    unawaited(_readContext());
    unawaited(_readLegacyBookmarks());
  }

  /// The fields a [description] prefills: its first line, and the rest after the blank line.
  static InspectorDraft draftFrom(String description) {
    final int newline = description.indexOf('\n');
    if (newline < 0) {
      return (summary: description, details: '');
    }
    final String rest = description.substring(newline).replaceFirst(RegExp(r'^\n+'), '');
    // change-id-ignore: a description's first line
    return (summary: description.substring(0, newline), details: rest.replaceFirst(RegExp(r'\n+$'), ''));
  }

  /// The `-m` paragraphs of [draft]: the summary, and the details when not empty.
  static List<String> paragraphsOf(InspectorDraft draft) => <String>[
    draft.summary,
    if (draft.details.isNotEmpty) draft.details,
  ];

  static bool _edited(_KeptDraft kept) => !_says(kept.draft, kept.base);

  /// The node of [layout] that shows what is kept under [key] for the commit [at]: the key's, else the commit's; null
  /// without one. A hidden commit's card does not count: the change has moved on.
  static int? _cardOf(GraphLayout layout, String key, InspectorDraftCommit? at) {
    final int? node = layout.indexOfKey(key);
    if (node != null && !layout.isHidden(node)) {
      return node;
    }
    final int? moved = at == null ? null : layout.indexOfCommitId(at.commitId);
    return moved == null || layout.isHidden(moved) ? null : moved;
  }

  /// Whether [layout] shows no card of what is kept under [key] for the commit [at]. Without a known commit any card of
  /// the key shows it, a hidden commit's too.
  static bool _outOfView(GraphLayout? layout, String key, InspectorDraftCommit? at) =>
      layout == null || (at == null ? layout.indexOfKey(key) : _cardOf(layout, key, at)) == null;

  /// The change [layout] shows on the card [key], for a squash form; a hidden commit is not recorded, as for a draft.
  static _SquashEnd _endOf(GraphLayout? layout, String key) {
    final int? node = layout?.indexOfKey(key);
    final _SquashEnd end = (
      key: key,
      changeId: node == null ? key : layout!.changeIdOf(node),
      at: null,
      oneOfSeveral: false,
    );
    return layout == null ? end : _endIn(layout, end);
  }

  /// [end] with the key and the commit of the card [layout] shows it on; as it is without one.
  static _SquashEnd _endIn(GraphLayout layout, _SquashEnd end) {
    final int? node = _cardOf(layout, end.key, end.at);
    return node == null
        ? end
        : (
            key: layout.keyOf(node),
            changeId: layout.changeIdOf(node),
            at: (commitId: layout.commitIdOf(node), operationId: layout.operationId),
            oneOfSeveral: false,
          );
  }

  static _KeptDraft _placed(_KeptDraft kept, InspectorDraftCommit? at, {required bool immutable}) =>
      (draft: kept.draft, base: kept.base, changeId: kept.changeId, at: at, immutable: immutable);

  static bool _squashEdited(_SquashForm? form) => form != null && !_says(form.text, form.combined);

  static _SquashForm _squashWith(
    _SquashForm form, {
    _SquashEnd? card,
    _SquashEnd? source,
    String? combined,
    String? proposed,
    InspectorDraft? text,
    GraphSquash? squash,
    String? command,
  }) => (
    card: card ?? form.card,
    source: source ?? form.source,
    destination: form.destination,
    combined: combined ?? form.combined,
    proposed: proposed ?? form.proposed,
    text: text ?? form.text,
    squash: squash ?? form.squash,
    command: command ?? form.command,
  );

  /// The changes of [form]'s squash that decide whether it can run: its card's and, for a drop, its source.
  static List<_SquashEnd> _endsOf(_SquashForm? form) => <_SquashEnd>[?form?.card, ?form?.source];

  /// Whether [layout] shows [end] as a change jj may not rewrite: the root or an immutable one.
  static bool _fixed(GraphLayout layout, _SquashEnd end) {
    final int? node = _cardOf(layout, end.key, end.at);
    return node != null && (node == layout.rootIndex || layout.isImmutable(node));
  }

  /// [draft] joins to [description], or still holds its prefill (a description jj would not have written from `-m`
  /// paragraphs, "S\nD", must not be rewritten by an untouched form).
  static bool _says(InspectorDraft draft, String description) =>
      joinMessageParagraphs(paragraphsOf(draft)) == description || draft == draftFrom(description);

  /// A renamed [file]'s source path; null for every other kind.
  static String? _renameSource(FileChange file) => file.kind == FileChangeKind.renamed ? file.fromPath : null;

  /// The graph whose selection it shows; its runner runs the actions.
  final GraphViewModel graph;

  /// What the inspector reads.
  final GraphDetails details;

  /// The app settings: the diff layout and the word-mark switch.
  final SettingsStore settings;

  /// The repository's files on disk (Story 10.39): copy, Open in Editor, Reveal in Finder; null without a workspace
  /// root (the catalogue's stand-ins), which drops the menus and the copyable diff path.
  final ProjectFiles? files;

  /// Opens the ignore dialog for a path of `@`, a folder or a file; null drops the menu's row.
  final InspectorIgnore? ignore;

  final InspectorViewedStore _viewedStore;
  final Set<String> _viewed;

  // The tree's collapsed folders, by path; for the session only.
  final _collapsed = <String>{};

  final _drafts = <String, _KeptDraft>{};
  final _open = <String>{};

  /// The action row's Squash menu.
  final squashMenu = ZsMenuController();

  /// The ref chips' menus, by chip ([chipMenu]).
  final _chipMenus = <String, ZsMenuController>{};

  // The composer (Story 10.25): the checked paths of [_key] (set up once per key by the first read), the drafts per key.
  // Story 10.26: [_partial] holds the files picked by sections and mode — never empty, never full, never in [_picked].
  final _picked = <String>{};
  final _partial = <String, ({Set<HunkKey> keys, bool mode})>{};
  final _composerDrafts = <String, _KeptDraft>{};

  // The keys whose Save found a newer description in its fresh read: their form shows the hint until Load new or a
  // Save that writes.
  final _hinted = <String>{};

  // The keys whose composer run found a newer description in its fresh read, as [_hinted] for the composer.
  final _composerHinted = <String>{};

  // The text an untouched composer showed when its run found a newer description: the fields keep it under the hint
  // until Load new, an edit or a run that writes. It is no draft, because a stale untouched draft is dropped.
  final _composerHeld = <String, InspectorDraft>{};

  final _unsaved = ValueNotifier<bool>(false);

  // The picks the last whitespace-mode switch cleared, for [undoClearedPicks]; [_restoring] while its switch back runs.
  final _picksCleared = ValueNotifier<InspectorPicksCleared?>(null);
  _ClearedPicks? _cleared;
  var _restoring = false;

  // Whether the composer waits for the layout after its run wrote, and the operation shown when the run finished.
  var _settling = false;
  String? _settlingOp;

  DiffLayoutSetting _layout;
  DiffFileListSetting _fileList;
  bool _wordMarks;
  bool _scrollTogether;
  DiffWhitespaceSetting _whitespace;
  DiffContext _context = (lines: 3, fromRepo: false);
  var _contextSerial = 0;
  bool? _legacyBookmarks;
  var _legacySerial = 0;
  ({double narrow, double wide}) _sizes;
  FileMaskMatcher _masks;
  var _showMasked = false;

  Map<String, FileDiff>? _summary;
  String? _changeId;
  String? _commitId;
  String? _focused;
  FileDiff? _focusedDiff;
  ({String commitId, DiffWhitespace whitespace})? _focusedRevision;
  FileDiff? _previousDiff;
  FileDiff? _focusedIgnoring;
  FileDiff? _previousIgnoring;
  ZanshinFfiException? _focusError;
  var _focusSerial = 0;

  String? _key;
  String? _op;

  // The layout the drafts were last placed in.
  GraphLayout? _placedIn;
  var _stale = false;
  var _graphFailed = false;
  var _serial = 0;
  ShowEntry? _entry;
  ChangeActions? _actions;
  ZanshinFfiException? _error;
  var _loading = false;
  var _disposed = false;

  // The key [_picked] was set up for, and the composer's last refusal.
  String? _pickedFor;
  ZanshinFfiException? _composerError;

  // Null while closed; only [_setSquashForm] assigns it.
  _SquashForm? _squashForm;

  // Whether [saveSquash] runs: the form then outlives another selection, and an untouched one the operation its check
  // finds.
  var _savingSquash = false;

  // The diff drag of this change while it runs (Story 10.27): its rows and hunks show lifted.
  GraphDiffDrag? _lifted;

  /// The selection's `show` entry; null until it is read, while stale, and after a refusal.
  ShowEntry? get entry => _entry;

  /// The selection's verb previews; null for an immutable change and until read.
  ChangeActions? get actions => _actions;

  /// The last read's refusal.
  ZanshinFfiException? get error => _error;

  /// Whether a read runs.
  bool get loading => _loading;

  /// Whether the summary was read.
  bool get hasSummary => _summary != null;

  /// The path whose diff shows; null without files.
  String? get focusedPath => _focused;

  /// The focused file's diff; null while it loads, after a refusal, and when the reply lists no such file.
  FileDiff? get focusedDiff => _focusedDiff;

  /// The commit and whitespace mode the last focused diff was read at; gap rows read their lines there ([diffLines]).
  /// Kept while a [previousDiff] shows; null before the first read, after a refusal and without a diff.
  ({String commitId, DiffWhitespace whitespace})? get focusedRevision => _focusedRevision;

  /// The diff shown before [focus] switched files, kept while the new one loads so the view keeps its height (and
  /// its scroll offset); null once the new diff or a refusal arrives.
  FileDiff? get previousDiff => _previousDiff;

  /// [focusedDiff]'s file as the read at [whitespace] lists it ([ignoringOf]); null while whitespace shows (Stories
  /// 10.33, 10.41).
  FileDiff? get focusedIgnoring => _focusedIgnoring;

  /// [focusedIgnoring] of [previousDiff].
  FileDiff? get previousIgnoring => _previousIgnoring;

  /// The focused diff's refusal.
  ZanshinFfiException? get focusError => _focusError;

  /// Whether the diff fills the words that changed inside a line (Settings › Changed words, Story 5.14).
  bool get wordMarks => _wordMarks;

  /// Whether one horizontal scroll moves both sides of a side-by-side diff: `general.diffScrollTogether` in [settings].
  bool get scrollTogether => _scrollTogether;

  /// How the diff treats whitespace: `general.diffWhitespace` in [settings] (Story 10.33).
  DiffWhitespaceSetting get whitespace => _whitespace;

  /// The last whitespace-mode switch that cleared picks of the shown change; null when the last switch cleared
  /// nothing, after [undoClearedPicks] and once another change is selected.
  ValueListenable<InspectorPicksCleared?> get picksCleared => _picksCleared;

  /// Whether a kept describe or composer draft, of any mutable change, differs from the description it was first kept
  /// over, or the squash form's text, on screen or not, from the combined description: edits that a project close, a
  /// switch or a quit would drop.
  ValueListenable<bool> get unsavedDrafts => _unsaved;

  /// How many texts [unsavedDrafts] is about: a change's describe and composer drafts are two, the squash form is one
  /// more.
  int get unsavedDraftCount =>
      _keptDrafts.where((kept) => _edited(kept.value) && !kept.value.immutable).length +
      (_squashEdited(_squashForm) ? 1 : 0);

  /// The kept drafts the graph shows no card of, and the changes of the squash form's squash likewise: the change is
  /// gone, or only out of view, or another commit took the place of theirs. One whose commit was never known is shown by
  /// any card of its key, a hidden commit's too.
  Set<InspectorLostDraft> get draftsOutOfView {
    final GraphLayout? layout = graph.layout;
    return <InspectorLostDraft>{
      for (final MapEntry<String, _KeptDraft>(:String key, :_KeptDraft value) in _keptDrafts)
        if (_outOfView(layout, key, value.at)) (changeId: value.changeId, at: value.at),
      for (final (:String key, :String changeId, :InspectorDraftCommit? at, oneOfSeveral: _) in _endsOf(_squashForm))
        if (_outOfView(layout, key, at)) (changeId: changeId, at: at),
    };
  }

  /// `diff.color-words.context` as `jj diff` in the workspace reads it; null when jj cannot read it.
  int? get contextLines => _context.lines;

  /// Whether the repo or the workspace config sets [contextLines], which then wins over a user-level pick.
  bool get contextFromRepo => _context.fromRepo;

  /// How many listed files are viewed.
  int get viewedCount => _listed.where(isViewed).length;

  /// The compiled `general.fileMasks`.
  FileMaskMatcher get fileMasks => _masks;

  /// The selection's files a ticked mask hides, in jj's order.
  List<String> get maskedPaths => _listed.where(_masks.hides).toList();

  /// The files the list shows: every file while [showMasked], else the unmasked ones; jj's order.
  List<FileChange> get shownFiles {
    final List<FileChange> files = _entry?.fileChanges ?? const <FileChange>[];
    return _showMasked ? files : files.where((file) => !_masks.hides(file.path)).toList();
  }

  /// Whether the hidden files are listed anyway (dimmed) for the selected change.
  bool get showMasked => _showMasked;

  /// Unified or side by side.
  DiffLayoutSetting get layout => _layout;

  /// Flat or tree: `general.diffFileList` in [settings] (Story 10.39).
  DiffFileListSetting get fileList => _fileList;

  /// The tree's collapsed folders by path, kept for the session and never stored.
  Set<String> get collapsed => Set<String>.unmodifiable(_collapsed);

  /// The selection's current description, once read.
  String? get description => _entry?.change.description;

  /// Whether the selection is a mutable, non-root change in the shown layout; known before its files are read.
  bool get mutable => _mutableNode != null;

  /// Whether the selection's files take checkboxes: a read, mutable, non-root change with files.
  bool get selectable => _mutableNode != null && _listed.isNotEmpty;

  /// How many files have a pick.
  int get pickedCount => _picked.length + _partial.length;

  /// Whether every listed file is checked whole.
  bool get allPicked => _listed.isNotEmpty && _listed.every(_picked.contains);

  /// Select all's checkbox: every listed file whole → true, no pick → false, else mixed.
  bool? get allState => allPicked ? true : (_picked.isEmpty && _partial.isEmpty ? false : null);

  /// What the selection's composer fields hold: its draft, else the text an untouched composer showed when its run found
  /// a newer description, else the change's description — the text the CLI's editor starts with (an undescribed change
  /// starts empty). A stale untouched draft goes as in [draftOf].
  InspectorDraft get composerFields {
    final String? key = _key;
    final InspectorDraft? draft = key == null ? null : _keptDraft(_composerDrafts, key);
    final InspectorDraft? held = key == null ? null : _composerHeld[key];
    if (draft == null && held == null) {
      // With no text left to keep the hint protects nothing, and a kept hint would let the next run skip its fresh read.
      _composerHinted.remove(key);
    }
    return draft ?? held ?? draftFrom(description ?? '');
  }

  /// Whether the composer waits for the layout of the operation its last run wrote: until it lands the composer
  /// shows the change as it was before the run, and must not run again.
  bool get composerSettling => _settling;

  /// The last composer run's refusal, for the selection.
  ZanshinFfiException? get composerError => _composerError;

  /// Whether the composer shows: on a mutable change, @ with files or another change with a file checked.
  bool get composing {
    final ({GraphLayout layout, int node})? at = _mutableNode;
    if (at == null || _entry == null) {
      return false;
    }
    return at.layout.workingCopyIndex == at.node ? _listed.isNotEmpty : pickedCount > 0;
  }

  /// Whether the composer runs bare `jj commit` with nothing picked (Story 10.51): on @ with no pick, so a file listed
  /// after the inspector opened is committed too.
  bool get commitsAll => composing && _atWorkingCopy && pickedCount == 0;

  /// The verb the composer's button names and runs on a click: on @ a part (a partial pick, or some
  /// files whole) is Split, everything whole — or nothing picked — Commit; another change is always Split; null when
  /// it shows no composer.
  ComposerVerb? get composerVerb {
    if (!composing) {
      return null;
    }
    if (!_atWorkingCopy) {
      return ComposerVerb.split;
    }
    return pickedCount > 0 && !allPicked ? ComposerVerb.split : ComposerVerb.commit;
  }

  /// The alternative the button's chevron offers: Commit beside @'s Split; else null (a plain button).
  ComposerVerb? get composerAlternative =>
      composerVerb == ComposerVerb.split && _atWorkingCopy ? ComposerVerb.commit : null;

  /// [composerActionAs] for [composerVerb].
  GraphAction? get composerAction => composerActionAs();

  /// [composerCommandAs] for [composerVerb].
  String? get composerCommand => composerCommandAs();

  /// The selection's local bookmarks, by name in jj's order: what the composer's preview places.
  List<String> get composerBookmarks {
    final ({GraphLayout layout, int node})? at = _mutableNode;
    if (at == null) {
      return const <String>[];
    }
    return <String>[
      for (final GraphRef ref in at.layout.refsOf(at.node))
        if (ref.remote == null) ref.name,
    ];
  }

  /// Whether the button's verb and its alternative leave the bookmarks on different parts: the menu rows then say
  /// where.
  bool get composerBookmarksDiffer {
    final ComposerVerb? verb = composerVerb;
    final ComposerVerb? alternative = composerAlternative;
    if (verb == null || alternative == null || composerBookmarks.isEmpty) {
      return false;
    }
    final ComposerPart? here = bookmarksLandOn(verb);
    final ComposerPart? there = bookmarksLandOn(alternative);
    return here != null && there != null && here != there;
  }

  /// Whether the split would take every file of a change other than @ and leave it empty: the composer shows only its
  /// hint and Cancel.
  bool get splitsEverything {
    final ({GraphLayout layout, int node})? at = _mutableNode;
    return at != null && at.layout.workingCopyIndex != at.node && allPicked;
  }

  /// What the composer's Discard runs (Story 10.53): `jj restore` of the files picked whole — a rename with its source —
  /// on @ or `-c` the change; with any partial pick `-i`, the change keeping the tree of everything not picked. Null
  /// without a pick.
  GraphRestore? get discardAction => _discard(short: false);

  /// [discardAction]'s command as the composer previews it: the change named by its short id.
  String? get discardCommand => _discard(short: true)?.command;

  /// Every describe and composer draft by its card's key.
  Iterable<MapEntry<String, _KeptDraft>> get _keptDrafts => _drafts.entries.followedBy(_composerDrafts.entries);

  List<String> get _listed => <String>[for (final FileChange file in _entry?.fileChanges ?? const []) file.path];

  /// The selection's node while it is a mutable, non-root change in the shown layout; else null.
  ({GraphLayout layout, int node})? get _mutableNode {
    final String? key = _key;
    final GraphLayout? layout = graph.layout;
    final int? node = key == null ? null : layout?.indexOfKey(key);
    if (node == null || graph.stale != null || node == layout!.rootIndex || layout.isImmutable(node)) {
      return null;
    }
    return (layout: layout, node: node);
  }

  bool get _atWorkingCopy {
    final ({GraphLayout layout, int node})? at = _mutableNode;
    return at != null && at.layout.workingCopyIndex == at.node;
  }

  /// [path]'s summary entry (± and fingerprint); null until the summary is read, after its refusal, and for a path
  /// it does not list.
  FileDiff? summaryOf(String path) => _summary?[path];

  /// Takes back the switch [picksCleared] reports: the mode it left is set again and the picks it cleared come back,
  /// without the files the change no longer lists. Nothing while it reports none.
  void undoClearedPicks() {
    final DiffWhitespaceSetting? from = _cleared?.from;
    if (from == null || _picksCleared.value == null) {
      return;
    }
    // The store tells its listeners at once, so the switch back arrives while this is set.
    _restoring = true;
    setWhitespace(from);
    _restoring = false;
  }

  /// Writes the whitespace mode (a failed write is swallowed; the store keeps the value); the diff reloads once the
  /// store has it.
  void setWhitespace(DiffWhitespaceSetting whitespace) {
    if (whitespace == _whitespace) {
      return;
    }
    unawaited(
      settings
          .update((s) => s.copyWith(general: s.general.copyWith(diffWhitespace: whitespace)))
          .onError<FileSystemException>((_, _) {}),
    );
  }

  /// Writes `diff.color-words.context` at user scope; the config write reloads the diff and reads the value again. A
  /// refused write is logged and the value kept.
  Future<void> setContextLines(int lines) async {
    try {
      await details.setDiffContext(lines);
    } on ZanshinFfiException catch (error) {
      _log.warning('writing diff.color-words.context refused: ${error.code}');
    }
  }

  /// Shows [path]'s diff (one read, two while whitespace is ignored); on the focused path after a refusal it reads
  /// again.
  void focus(String path) {
    if (path == _focused && _focusError == null) {
      return;
    }
    _focused = path;
    _keepPrevious();
    _focusError = null;
    _loadFocus();
    _notify();
  }

  /// Whether [path] is marked Viewed with its current fingerprint.
  bool isViewed(String path) => _viewed.contains(_viewedKeyOf(path));

  /// Whether [path] is conflicted in the shown change (Story 10.51).
  bool isConflicted(String path) => _entry?.change.conflictedPaths.contains(path) ?? false;

  /// Marks [path] Viewed or not; a path without a summary entry stays as it is.
  void setViewed(String path, bool viewed) => _setViewed(<String>[path], viewed);

  /// Marks every listed file Viewed.
  void markAll() => _setViewed(_listed, true);

  /// Clears every listed file's Viewed mark.
  void resetViewed() => _setViewed(_listed, false);

  /// Whether a ticked mask hides [path].
  bool isMasked(String path) => _masks.hides(path);

  /// The hint row's Show / Hide; hiding them again moves the focus off a hidden file.
  void toggleShowMasked() {
    _showMasked = !_showMasked;
    _focusShown();
    _notify();
  }

  /// Writes the layout preference (a failed write is swallowed; the store keeps the value).
  void setLayout(DiffLayoutSetting layout) {
    if (layout == _layout) {
      return;
    }
    unawaited(
      settings
          .update((s) => s.copyWith(general: s.general.copyWith(diffLayout: layout)))
          .onError<FileSystemException>((_, _) {}),
    );
  }

  /// Writes whether the sides scroll together (a failed write is swallowed; the store keeps the value).
  void setScrollTogether(bool together) {
    if (together == _scrollTogether) {
      return;
    }
    unawaited(
      settings
          .update((s) => s.copyWith(general: s.general.copyWith(diffScrollTogether: together)))
          .onError<FileSystemException>((_, _) {}),
    );
  }

  /// Writes the file list preference (a failed write is swallowed; the store keeps the value).
  void setFileList(DiffFileListSetting fileList) {
    if (fileList == _fileList) {
      return;
    }
    unawaited(
      settings
          .update((s) => s.copyWith(general: s.general.copyWith(diffFileList: fileList)))
          .onError<FileSystemException>((_, _) {}),
    );
  }

  /// Collapses or expands the tree's folder at [path].
  void setCollapsed(String path, {required bool collapsed}) {
    if (collapsed ? _collapsed.add(path) : _collapsed.remove(path)) {
      _notify();
    }
  }

  /// The checkbox of a folder holding [paths]: all picked whole → true, none with a pick → false, else mixed.
  bool? picksState(List<String> paths) {
    if (paths.isNotEmpty && paths.every(_picked.contains)) {
      return true;
    }
    return paths.any(hasPick) ? null : false;
  }

  /// A folder's checkbox (Story 10.39): picks [paths] whole, or unpicks them all when every one is picked whole.
  void togglePicks(List<String> paths) {
    if (!selectable || paths.isEmpty) {
      return;
    }
    final bool all = picksState(paths) ?? false;
    for (final path in paths) {
      _partial.remove(path);
      if (all) {
        _picked.remove(path);
      } else {
        _picked.add(path);
      }
    }
    _picksChanged();
  }

  /// Marks every one of [paths] Viewed or not (V on a folder).
  void setViewedAll(List<String> paths, {required bool viewed}) => _setViewed(paths, viewed);

  /// The file list's size in points beside the diff, per layout: its width [wide], else its height (Stories 10.38,
  /// 10.52; app-wide, in `layout` of [settings]).
  double filesSize({required bool wide}) {
    final LayoutSettings layout = settings.value.layout;
    return wide ? layout.inspectorFilesWidth : layout.inspectorFilesHeight;
  }

  /// Writes the file list's [size] in points for [wide]'s split — once a divider drag ends or on reset, never per move
  /// (a failed write is swallowed; the store keeps the value).
  void setFilesSize({required bool wide, required double size}) {
    unawaited(
      settings
          .update(
            (s) {
              final LayoutSettings layout = s.layout;
              return s.copyWith(
                layout: wide ? layout.copyWith(inspectorFilesWidth: size) : layout.copyWith(inspectorFilesHeight: size),
              );
            },
          )
          .onError<FileSystemException>((_, _) {}),
    );
  }

  /// A jj config write may change `diff.color-words.*`: the focused diff loads again, the old one stays meanwhile, and
  /// the context lines and `split.legacy-bookmark-behavior` are read again.
  void configChanged() {
    _reloadFocus();
    unawaited(_readContext());
    unawaited(_readLegacyBookmarks());
    _notify();
  }

  /// The unchanged lines a gap row of [path] opens (Story 10.43): `-r` the shown diff's commit at its whitespace mode
  /// ([focusedRevision]) — after a rewrite the old diff shows until the new one arrives. A refusal is logged like the
  /// diff's and rethrown: the gap stays closed.
  Future<List<HunkLine>> diffLines(String path, int start, int end) async {
    final ({String commitId, DiffWhitespace whitespace})? revision = _focusedRevision;
    if (revision == null) {
      return const <HunkLine>[];
    }
    try {
      return await details.diffLines(
        revision.commitId,
        path: path,
        start: start,
        end: end,
        whitespace: revision.whitespace,
      );
    } on ZanshinFfiException catch (error) {
      _log.warning('diff lines refused: ${error.code}');
      rethrow;
    }
  }

  /// Whether [key]'s describe form is open.
  bool isOpen(String key) => _open.contains(key);

  /// [key]'s draft, when the form was edited. A draft that is stale — the selection's description changed since it
  /// was kept, and it is empty or still the old prefill — is dropped, so the form prefills the new description.
  InspectorDraft? draftOf(String key) {
    final InspectorDraft? draft = _keptDraft(_drafts, key);
    if (draft == null) {
      // With no edit left the hint protects nothing, and a kept hint would let the next Save skip its fresh read.
      _hinted.remove(key);
    }
    return draft;
  }

  /// Whether [key]'s describe form shows the "description changed" hint: the selection's description changed since
  /// its kept draft was first kept and the draft differs from it, or a Save found a newer one.
  bool describedMeanwhile(String key) => _hinted.contains(key) || _changedUnder(_drafts, key);

  /// Whether the composer of [key] shows the "description changed" hint, as [describedMeanwhile] for its draft: the
  /// description changed under its kept draft, or a run found a newer one.
  bool composerDescribedMeanwhile(String key) => _composerHinted.contains(key) || _changedUnder(_composerDrafts, key);

  /// "Load new" in [key]'s describe form: its draft and hint go, so the form shows the newest description.
  void loadNewDescription(String key) {
    _drafts.remove(key);
    _hinted.remove(key);
    _followCards();
    _notify();
  }

  /// "Load new" in [key]'s composer: its draft or held text goes, so the fields show the newest description.
  void loadNewComposerDescription(String key) {
    _composerDrafts.remove(key);
    _composerHeld.remove(key);
    _composerHinted.remove(key);
    _followCards();
    _notify();
  }

  /// Opens [key]'s describe form.
  void openForm(String key) {
    if (_open.add(key)) {
      _notify();
    }
  }

  /// Closes [key]'s describe form; its draft stays.
  void closeForm(String key) {
    if (_open.remove(key)) {
      _notify();
    }
  }

  /// Keeps [draft] as [key]'s; the first one records the description shown as its base.
  void updateDraft(String key, InspectorDraft draft) {
    _keep(_drafts, key, draft);
    _draftsChanged();
  }

  /// Drops the describe and composer drafts of [changeIds], whose changes left the repository, with their forms' open
  /// state, hints and held text, and closes the squash form when its squash takes from or goes into one of them.
  void dropDrafts(Set<String> changeIds) {
    final keys = <String>{
      for (final MapEntry<String, _KeptDraft>(:String key, :_KeptDraft value) in _keptDrafts)
        if (changeIds.contains(value.changeId)) key,
    };
    final bool squashGone = _endsOf(_squashForm).any((end) => changeIds.contains(end.changeId));
    if (keys.isEmpty && !squashGone) {
      return;
    }
    if (squashGone) {
      _setSquashForm(null);
    }
    for (final key in keys) {
      _drafts.remove(key);
      _composerDrafts.remove(key);
      _composerHeld.remove(key);
    }
    _open.removeAll(keys);
    _hinted.removeAll(keys);
    _composerHinted.removeAll(keys);
    _draftsChanged();
    _notify();
  }

  /// Places the drafts of [draftsOutOfView] by what jj [found] about their changes at the shown layout's operation. A
  /// draft belongs to its own commit while that is visible, else to the only one its change has left, else to the one
  /// its commit was rewritten into, else to the first mutable one the graph shows without a text of the same kind. With
  /// none of these it stays as it is. The changes of the squash form's squash are placed likewise, but to no other
  /// commit of their change when their own was abandoned and several are left: the squash is gone then, and the form
  /// closes, as it does when jj may not rewrite the commit.
  void placeDrafts(InspectorLostChanges found) {
    final GraphLayout? layout = graph.layout;
    if (layout == null) {
      return;
    }
    for (final drafts in <Map<String, _KeptDraft>>[_drafts, _composerDrafts]) {
      for (final String key in drafts.keys.toList()) {
        _placeLost(drafts, key, layout, found);
      }
    }
    final _SquashForm? form = _squashForm;
    if (form != null) {
      _setSquashForm(_placeSquash(form, layout, found));
    }
    _draftsChanged();
    _notify();
    _askCombined(form, _serial);
  }

  /// The card menu's "Describe…" (10.15 calls it): selects [key] and opens its form.
  void describe(String key) {
    graph.select(key);
    openForm(key);
  }

  /// [key]'s draft differs from the current description.
  bool dirty(String key) {
    final InspectorDraft? draft = _drafts[key]?.draft;
    return draft != null && key == _key && !_unchanged(draft);
  }

  /// Saves [draft] as [key]'s description: nothing when it is unchanged — it joins to the current one or holds its
  /// prefill — (the form closes), else `jj describe` through the runner; the form closes and the draft goes once it
  /// ran. Unless the hint already shows, it first reads the description fresh: one the form never saw writes nothing
  /// and shows the hint instead, so a second Save overwrites it knowingly.
  Future<GraphActionResult?> save(String key, InspectorDraft draft) async {
    final List<String> paragraphs = paragraphsOf(draft);
    if (key == _key ? _unchanged(draft) : joinMessageParagraphs(paragraphs).isEmpty) {
      _drafts.remove(key);
      _hinted.remove(key);
      closeForm(key);
      // After the close: a text that waited for the card opens the form again.
      _followCards();
      return null;
    }
    final describe = GraphDescribe.fromParagraphs(_runKey(graph, key), paragraphs);
    if (!describedMeanwhile(key)) {
      final String seen = _drafts[key]?.base ?? (key == _key ? description ?? '' : '');
      final String fresh;
      try {
        fresh = (await details.show(key)).change.description;
      } on ZanshinFfiException catch (error) {
        _log.warning('describe: reading the description refused: ${error.code}');
        graph.reportRefusal(describe, error);
        return GraphActionRefused(error);
        // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
      } on RepoHandleClosedError {
        return null;
      }
      if (_disposed) {
        return null;
      }
      if (fresh != seen) {
        _hinted.add(key);
        // The newer description came with an operation the graph has not shown yet.
        graph.reload();
        _notify();
        return null;
      }
    }
    final GraphActionResult result = await graph.run(describe);
    if (result is GraphActionDone) {
      _drafts.remove(key);
      _hinted.remove(key);
      _draftsChanged();
      closeForm(key);
    }
    return result;
  }

  /// Whether [path] is checked whole for the composer.
  bool isPicked(String path) => _picked.contains(path);

  /// Whether [path] has a pick, whole or partial.
  bool hasPick(String path) => _picked.contains(path) || _partial.containsKey(path);

  /// [path]'s checkbox: true when picked whole, null (mixed) when picked by sections or mode, else false.
  bool? fileState(String path) => _picked.contains(path) ? true : (_partial.containsKey(path) ? null : false);

  /// Whether [path] takes hunk and mode checkboxes: its summary has sections or a mode change (Story 10.26). A rename
  /// or copy stays whole-only: a partial pick would leave its source behind.
  bool hunkable(String path) {
    final FileDiff? shape = _summary?[path];
    return selectable &&
        shape != null &&
        shape.kind != FileChangeKind.renamed &&
        shape.kind != FileChangeKind.copied &&
        (shape.sections.isNotEmpty || shape.modeChange);
  }

  /// Whether [path]'s mode change is picked: the file whole, or its partial's mode.
  bool modePicked(String path) => _picked.contains(path) || (_partial[path]?.mode ?? false);

  /// Checks or unchecks [path] whole: all → none, else → all.
  void togglePick(String path) {
    if (!selectable) {
      return;
    }
    _partial.remove(path);
    if (!_picked.remove(path)) {
      _picked.add(path);
    }
    _picksChanged();
  }

  /// Whether [part] (one of a hunk's sections) of [path] is picked: the file whole, or the section in its partial.
  bool partPicked(String path, HunkKey part) =>
      _picked.contains(path) || (_partial[path]?.keys.contains(part) ?? false);

  /// Toggles one part of a hunk in [path] (Story 10.38): the smallest pick, a section, never a line. Like a hunk, only
  /// a key still in the file's current sections; a full partial becomes a whole pick.
  void togglePart(String path, HunkKey part) {
    if (!hunkable(path) || !_summary![path]!.sections.contains(part)) {
      return;
    }
    final ({Set<HunkKey> keys, bool mode}) pick = _partialOf(path);
    final Set<HunkKey> keys = pick.keys;
    if (!keys.remove(part)) {
      keys.add(part);
    }
    _setPartial(path, pick);
  }

  /// Toggles [path]'s mode change.
  void toggleMode(String path) {
    if (!hunkable(path) || !(_summary?[path]?.modeChange ?? false)) {
      return;
    }
    final ({Set<HunkKey> keys, bool mode}) pick = _partialOf(path);
    _setPartial(path, (keys: pick.keys, mode: !pick.mode));
  }

  /// Select all: checks every listed file whole, or clears every pick when all are checked whole.
  void pickAll() {
    if (!selectable) {
      return;
    }
    final bool all = allPicked;
    _picked.clear();
    _partial.clear();
    if (!all) {
      _picked.addAll(_listed);
    }
    _picksChanged();
  }

  /// The composer's Cancel (and Esc on a change with picks): clears every pick (the draft stays).
  void clearPicks() {
    if (_picked.isNotEmpty || _partial.isNotEmpty || _composerError != null) {
      _picked.clear();
      _partial.clear();
      _picksChanged();
    }
  }

  /// The ± of [path]'s picked part: its summary's when whole, the picked sections' when partial, else none.
  ({int added, int removed}) pickedStat(String path) {
    final FileDiff? shape = _summary?[path];
    if (_picked.contains(path)) {
      return (added: shape?.added ?? 0, removed: shape?.removed ?? 0);
    }
    final Set<HunkKey> keys = _partial[path]?.keys ?? const <HunkKey>{};
    return (
      added: keys.fold(0, (sum, key) => sum + key.newCount),
      removed: keys.fold(0, (sum, key) => sum + key.oldCount),
    );
  }

  /// [key]'s composer draft, when it was edited.
  InspectorDraft? composerDraftOf(String key) => _composerDrafts[key]?.draft;

  /// Keeps [draft] as [key]'s composer draft, in place of any held text; the first one records the description shown
  /// as its base.
  void updateComposerDraft(String key, InspectorDraft draft) {
    _keep(_composerDrafts, key, draft);
    _composerHeld.remove(key);
    _draftsChanged();
    _clearComposerError();
  }

  /// What the composer runs for the selection with [verb] (default [composerVerb]) — `jj commit` on @ (no paths when
  /// every file is checked), `jj split -r` with the checked paths (a renamed file with its source); with a partial
  /// pick both take the hunk selection instead; null when it shows no composer, nothing is checked or
  /// [verb] is neither [composerVerb] nor [composerAlternative].
  GraphAction? composerActionAs([ComposerVerb? verb]) => _composer(verb, short: false);

  /// [composerActionAs]'s command as the composer previews it — the change named by its short id, as the inspector's
  /// other buttons show theirs; null without an action.
  String? composerCommandAs([ComposerVerb? verb]) => _composer(verb, short: true)?.command;

  /// [composerCommandAs] with each `-m` paragraph longer than [keep] characters cut to its first [keep] and "…": the
  /// command line shortens the message, never the change id or the paths.
  String? composerCommandCut(int keep, {ComposerVerb? verb}) => _composer(verb, short: true, keep: keep)?.command;

  /// Where [verb] leaves the selection's bookmarks: `jj commit` on the selected part (the change keeps them); `jj split`
  /// on the rest while `split.legacy-bookmark-behavior` is true (jj's default), on the selected part while it is false;
  /// null while that is unknown (unread, refused or no boolean).
  ComposerPart? bookmarksLandOn(ComposerVerb verb) => switch (verb) {
    ComposerVerb.commit => ComposerPart.selected,
    ComposerVerb.split => switch (_legacyBookmarks) {
      true => ComposerPart.rest,
      false => ComposerPart.selected,
      null => null,
    },
  };

  /// Runs [discardAction] through the runner: done clears the picks — the composer draft and the title's stay; a
  /// refusal is toasted and the picks stay.
  Future<GraphActionResult?> runDiscard() async {
    final GraphRestore? action = discardAction;
    final String? key = _key;
    if (action == null || key == null) {
      return null;
    }
    final GraphActionResult result = await graph.run(action);
    if (result is GraphActionDone && _key == key) {
      _picked.clear();
      _partial.clear();
      _picksChanged();
    }
    return result;
  }

  /// What a drag of [path]'s row — or of its [part] (a hunk part's sections, its hunk's [symbol]) — carries (Story
  /// 10.27): the whole current selection when the row's file has a pick or every section of the part is picked; else
  /// the file whole, or the part alone (all sections and no mode change: the file whole). Null while the change takes
  /// no picks ([selectable]).
  GraphDiffDrag? diffDragOf(String path, {List<HunkKey>? part, String? symbol}) {
    final ({GraphLayout layout, int node})? at = _mutableNode;
    final String? key = _key;
    final ShowEntry? entry = _entry;
    if (at == null || key == null || entry == null || !selectable) {
      return null;
    }
    final Map<String, ({Set<HunkKey> keys, bool mode})?> picks = _dragPicks(path, part);
    final files = <FileSelection>[];
    var hunks = 0;
    var added = 0;
    var removed = 0;
    FileChange? single;
    for (final FileChange file in entry.fileChanges) {
      if (!picks.containsKey(file.path)) {
        continue;
      }
      if (picks.length == 1) {
        single = file;
      }
      final ({Set<HunkKey> keys, bool mode})? pick = picks[file.path];
      final ({List<FileSelection> files, int hunks}) dragged = _dragFile(file, pick);
      files.addAll(dragged.files);
      hunks += dragged.hunks;
      final ({int added, int removed}) stat = _statOf(file.path, pick);
      added += stat.added;
      removed += stat.removed;
    }
    if (files.isEmpty) {
      return null;
    }
    final what = GraphDiffWhat(
      files: picks.length,
      hunks: hunks,
      whole: picks.values.every((pick) => pick == null),
      name: single?.path.split('/').last,
    );
    return GraphDiffDrag(
      key: key,
      short: graphShortId(at.layout, at.node),
      files: files,
      left: entry.parentTreeIds,
      what: what,
      status: single == null ? null : _statusLetter(single.kind),
      symbol: part != null && what.hunks == 1 ? symbol : null,
      added: added,
      removed: removed,
    );
  }

  /// Whether [path]'s row is lifted: a diff drag of this change carries it.
  bool fileLifted(String path) => _lifted?.key == _key && (_lifted?.paths.contains(path) ?? false);

  /// Whether the hunk holding [sections] of [path] is lifted: a diff drag of this change carries one of them (a whole
  /// file carries every section).
  bool hunkLifted(String path, List<HunkKey> sections) {
    final GraphDiffDrag? lifted = _lifted;
    if (lifted == null || lifted.key != _key) {
      return false;
    }
    for (final FileSelection file in lifted.files) {
      if (file.path == path && (file.whole || file.hunks.any(sections.contains))) {
        return true;
      }
    }
    return false;
  }

  /// Runs [composerActionAs] [verb] (default [composerVerb]) through the runner: done clears the key's drafts (the
  /// composer's and the title's — the change was described) and checks; a refusal stays in [composerError], the draft
  /// and checks with it. Nothing runs while [splitsEverything]. With no hint showing it first reads the description
  /// fresh, as [save] does: one the fields never saw — under a kept draft, or since an untouched composer prefilled —
  /// writes nothing and shows the hint instead, the fields keeping their text, so a second run overwrites it knowingly.
  Future<GraphActionResult?> runComposer([ComposerVerb? verb]) async {
    final GraphAction? action = composerActionAs(verb);
    final String? key = _key;
    if (action == null || key == null || splitsEverything) {
      return null;
    }
    if (!composerDescribedMeanwhile(key)) {
      final String? base = _composerDrafts[key]?.base;
      // Taken before the read: the graph may load the newer description while it runs.
      final InspectorDraft? shown = base == null ? composerFields : null;
      final ({bool run, GraphActionResult? result}) read = await _composerReadFresh(
        key,
        base ?? description ?? '',
        action,
        hold: shown,
      );
      if (!read.run) {
        return read.result;
      }
    }
    _composerError = null;
    _notify();
    final GraphActionResult result = await graph.run(action);
    switch (result) {
      case GraphActionDone(:final GraphOutcome outcome):
        _composerDrafts.remove(key);
        _composerHeld.remove(key);
        _composerHinted.remove(key);
        _drafts.remove(key);
        _hinted.remove(key);
        _draftsChanged();
        if (_key == key) {
          _picked.clear();
          _partial.clear();
        }
        // Until the layout of the new operation lands the composer still shows the change before the run (on @ the
        // old working copy): a second run would take the wrong change.
        if (outcome.undoable) {
          _settling = true;
          _settlingOp = graph.layout?.operationId;
        }
      case GraphActionRefused(:final ZanshinFfiException error):
        if (_key == key) {
          _composerError = error;
        }
      case GraphActionDisabled():
        break;
    }
    _notify();
    return result;
  }

  /// Squash into parent (the inspector's, the card menu's, Change › Squash): selects [key], then asks
  /// `squashPlan`; a combined description opens the squash form pre-filled with it, else — none, or a refused plan,
  /// which the squash refuses alike — `jj squash -r` runs at once.
  Future<void> squash(String key) async {
    final GraphLayout? layout = graph.layout;
    final int? node = layout?.indexOfKey(key);
    final String run = _runKey(graph, key);
    final String shown = run != key || node == null ? run : graphShortId(layout!, node);
    await _planSquash(key, GraphSquash(revision: run), GraphSquash(revision: shown).command);
  }

  /// A drop of whole files whose squash jj would ask a combined description for (Story 10.27, [GraphDrag.combine]):
  /// as [squash], on [squash]'s destination, the form showing [command].
  Future<void> combineDrop(GraphSquash squash, String command) async {
    final String? into = squash.into;
    if (into == null) {
      await graph.run(squash);
      return;
    }
    await _planSquash(into, squash, command);
  }

  /// The text in the squash form's fields while it is open for [key].
  InspectorDraft? squashFormOf(String key) => _squashForm?.card.key == key ? _squashForm!.text : null;

  /// Whether the squash form open for [key] is on screen. While the working copy is stale it is not, and Esc goes on to
  /// what the user sees: the picks, then the selection, whose end closes the form too.
  bool squashShows(String key) => graph.stale == null && _squashForm?.card.key == key;

  /// The command the squash form shows while it is open for [key].
  String? squashCommandOf(String key) => _squashForm?.card.key == key ? _squashForm!.command : null;

  /// Takes [text], typed into the squash form open for [key]; nothing once that form closed.
  void updateSquash(String key, InspectorDraft text) {
    if (_squashForm case final form? when form.card.key == key) {
      _setSquashForm(_squashWith(form, text: text));
    }
  }

  /// Whether the squash form open for [key] shows the "description changed" hint: jj now proposes another combined
  /// description than the one the form started from, and the text does not say it already.
  bool combinedMeanwhile(String key) {
    final _SquashForm? form = _squashForm;
    return form != null && form.card.key == key && form.proposed != form.combined && !_says(form.text, form.proposed);
  }

  /// "Load new" in the squash form open for [key]: the fields show the combined description jj proposes now.
  void loadNewCombined(String key) {
    if (_squashForm case final form? when form.card.key == key) {
      _setSquashForm(_squashWith(form, combined: form.proposed, text: draftFrom(form.proposed)));
      _notify();
    }
  }

  /// Closes the squash form, its text with it; nothing runs.
  void closeSquash() {
    if (_squashForm != null) {
      _setSquashForm(null);
      _notify();
    }
  }

  /// Saves the squash form open for [key]: its squash (`jj squash -r`, or a drop's) with the text in its fields as the
  /// edited description; the form closes once jj wrote that. When nothing was left to squash, jj did not take the
  /// description, so the form stays.
  ///
  /// When jj has a newer operation than the graph shows, the graph reloads first, so that the squash still goes where
  /// the form was opened for. Null, and nothing runs, when that reload failed or took the form's change or a
  /// drop's source out of the graph, when jj now combines to a text the form has not offered yet, when the form closed
  /// meanwhile, and while another Save runs. Selecting another change meanwhile does not stop it: the user pressed Save.
  Future<GraphActionResult?> saveSquash(String key) async {
    if (_savingSquash) {
      return null;
    }
    _savingSquash = true;
    try {
      final bool current = await _squashIsCurrent(key);
      final _SquashForm? form = _squashForm;
      if (!current || _disposed || form == null || form.card.key != key) {
        return null;
      }
      final _SquashEnd card = form.card;
      final GraphActionResult result = await graph.run(
        form.squash.withEditedDescription(joinMessageParagraphs(paragraphsOf(form.text))),
      );
      // By the change: an operation may have moved the form to another card while the squash ran.
      if (result is GraphActionDone && result.outcome.undoable && _squashForm?.card.changeId == card.changeId) {
        closeSquash();
      }
      return result;
    } finally {
      _savingSquash = false;
    }
  }

  /// The menu of the ref chip [key] (its kind and name).
  ZsMenuController chipMenu(String key) => _chipMenus.putIfAbsent(key, ZsMenuController.new);

  @override
  void dispose() {
    _disposed = true;
    graph.removeListener(_graphChanged);
    final GraphDrag drag = graph.drag..removeListener(_dragChanged);
    if (drag.combine == combineDrop) {
      drag.combine = null;
    }
    settings.removeListener(_settingsChanged);
    _viewedStore.removeListener(_viewedChanged);
    squashMenu.dispose();
    for (final ZsMenuController menu in _chipMenus.values) {
      menu.dispose();
    }
    _picksCleared.dispose();
    _unsaved.dispose();
    super.dispose();
  }

  Future<void> _readContext() async {
    final int serial = ++_contextSerial;
    DiffContext context;
    try {
      context = await details.diffContext();
    } on ZanshinFfiException catch (error) {
      _log.warning('reading diff.color-words.context refused: ${error.code}');
      context = (lines: null, fromRepo: false);
    }
    if (serial == _contextSerial && context != _context) {
      _context = context;
      _notify();
    }
  }

  Future<void> _readLegacyBookmarks() async {
    final int serial = ++_legacySerial;
    bool? legacy;
    try {
      legacy = await details.splitLegacyBookmarks();
    } on ZanshinFfiException catch (error) {
      _log.warning('reading split.legacy-bookmark-behavior refused: ${error.code}');
    }
    if (serial == _legacySerial && legacy != _legacyBookmarks) {
      _legacyBookmarks = legacy;
      _notify();
    }
  }

  /// Keeps the shown diff (and what the ignoring read said about it) as the previous one while another loads.
  void _keepPrevious() {
    if (_focusedDiff != null) {
      _previousDiff = _focusedDiff;
      _previousIgnoring = _focusedIgnoring;
    }
    _focusedDiff = null;
    _focusedIgnoring = null;
  }

  String? _viewedKeyOf(String path) {
    final String? fingerprint = _summary?[path]?.fingerprint;
    final String? changeId = _changeId;
    return fingerprint == null || changeId == null ? null : viewedKey(changeId, path, fingerprint);
  }

  bool _shown(String path) => _showMasked || !_masks.hides(path);

  /// The shown file nearest [path] in jj's order: the next one, else the previous one; the first one for a path the
  /// selection does not list; null when none shows.
  String? _shownNear(String? path) {
    final List<String> paths = _listed;
    final int at = path == null ? -1 : paths.indexOf(path);
    for (int i = at + 1; i < paths.length; i++) {
      if (_shown(paths[i])) {
        return paths[i];
      }
    }
    for (int i = at - 1; i >= 0; i--) {
      if (_shown(paths[i])) {
        return paths[i];
      }
    }
    return null;
  }

  /// Moves the focus off a file that got hidden; files shown again after all were hidden focus the first one.
  void _focusShown() {
    final String? focused = _focused;
    if (focused == null) {
      if (_shownNear(null) case final String first) {
        focus(first);
      }
      return;
    }
    if (_shown(focused)) {
      return;
    }
    if (_shownNear(focused) case final String next) {
      focus(next);
      return;
    }
    _focused = null;
    _previousDiff = null;
    _previousIgnoring = null;
    _loadFocus();
  }

  void _setViewed(List<String> paths, bool viewed) {
    var changed = false;
    for (final path in paths) {
      final String? key = _viewedKeyOf(path);
      if (key == null || (_viewed.contains(key) == viewed)) {
        continue;
      }
      if (viewed) {
        _viewed.add(key);
      } else {
        _viewed.remove(key);
      }
      changed = true;
    }
    if (changed) {
      _viewedStore.save(_viewed);
      _notify();
    }
  }

  void _settingsChanged() {
    var changed = false;
    final AppSettings current = settings.value;
    final GeneralSettings general = current.general;
    final DiffLayoutSetting layout = general.diffLayout;
    if (layout != _layout) {
      _layout = layout;
      changed = true;
    }
    final DiffFileListSetting fileList = general.diffFileList;
    if (fileList != _fileList) {
      _fileList = fileList;
      changed = true;
    }
    final List<FileMask> masks = general.fileMasks;
    if (!listEquals(masks, _masks.masks)) {
      _masks = FileMaskMatcher(masks);
      _focusShown();
      changed = true;
    }
    // Another window (or a reset) moved a split.
    final LayoutSettings layoutSettings = current.layout;
    final ({double narrow, double wide}) sizes = (
      narrow: layoutSettings.inspectorFilesHeight,
      wide: layoutSettings.inspectorFilesWidth,
    );
    if (sizes != _sizes) {
      _sizes = sizes;
      changed = true;
    }
    // The switch only changes the drawing, so the loaded diff stays.
    final bool wordMarks = general.diffWordMarks;
    if (wordMarks != _wordMarks) {
      _wordMarks = wordMarks;
      changed = true;
    }
    final bool scrollTogether = general.diffScrollTogether;
    if (scrollTogether != _scrollTogether) {
      _scrollTogether = scrollTogether;
      changed = true;
    }
    // The mode changes the reads: the focused diff loads again, the old one stays meanwhile.
    final DiffWhitespaceSetting whitespace = general.diffWhitespace;
    if (whitespace != _whitespace) {
      _picksForMode(_whitespace, whitespace);
      _whitespace = whitespace;
      _reloadFocus();
      changed = true;
    }
    if (changed) {
      _notify();
    }
  }

  /// The picks across a switch of the whitespace mode from [from] to [to]: they are cleared — under `-w` one part can
  /// tie exact parts, so a pick of one mode can be half a part in the other — and [picksCleared] reports it when
  /// something was picked; the switch back of [undoClearedPicks] brings the cleared picks back instead.
  void _picksForMode(DiffWhitespaceSetting from, DiffWhitespaceSetting to) {
    final _ClearedPicks? cleared = _cleared;
    _cleared = null;
    if (_restoring && cleared != null && cleared.key == _key && cleared.from == to) {
      final Set<String> listed = _listed.toSet();
      _picked
        ..clear()
        ..addAll(cleared.picked.where(listed.contains));
      _partial
        ..clear()
        ..addAll(cleared.partial);
      _remapPartials();
      _composerError = null;
      _picksCleared.value = null;
      return;
    }
    if (_picked.isEmpty && _partial.isEmpty) {
      _picksCleared.value = null;
      return;
    }
    _cleared = (key: _key, from: from, picked: Set<String>.of(_picked), partial: Map.of(_partial));
    _picked.clear();
    _partial.clear();
    _composerError = null;
    _picksCleared.value = InspectorPicksCleared(from: from, to: to);
  }

  // Another writer (a second window of the repo, the cleanup, Settings' reset, the store's limit) changed the marks.
  void _viewedChanged() {
    final Set<String> viewed = _viewedStore.load();
    if (!setEquals(viewed, _viewed)) {
      _viewed
        ..clear()
        ..addAll(viewed);
      _notify();
    }
  }

  void _reloadFocus() {
    _keepPrevious();
    _focusError = null;
    _loadFocus();
  }

  /// Reads the focused file: exact (parts, picks, header, counts) and, while whitespace is ignored, at the mode too, in
  /// parallel; it shows once both arrived, and a refusal of either is the diff's refusal (Story 10.33).
  void _loadFocus() {
    final int serial = ++_focusSerial;
    final String? path = _focused;
    final String? commitId = _commitId;
    if (path == null || commitId == null || _summary == null) {
      _focusedDiff = null;
      _focusedRevision = null;
      _focusedIgnoring = null;
      _focusError = null;
      return;
    }
    unawaited(_readFocus(serial, path, commitId, diffWhitespaceOf(_whitespace)));
  }

  /// [_loadFocus]'s read of [path] at [commitId], exact and at [mode]; it shows while [serial] is still the focus's.
  Future<void> _readFocus(int serial, String path, String commitId, DiffWhitespace mode) async {
    try {
      final List<Diff> diffs = await Future.wait<Diff>(<Future<Diff>>[
        details.diff(commitId, paths: <String>[path]),
        if (mode != DiffWhitespace.exact) details.diff(commitId, paths: <String>[path], whitespace: mode),
      ]);
      FileDiff? fileOf(Diff diff) => diff.files.where((file) => file.path == path).firstOrNull;
      if (serial == _focusSerial) {
        _focusedDiff = fileOf(diffs.first);
        _focusedRevision = _focusedDiff == null ? null : (commitId: commitId, whitespace: mode);
        _focusedIgnoring = diffs.length > 1 ? ignoringOf(path, fileOf(diffs.last)) : null;
        _previousDiff = null;
        _previousIgnoring = null;
        _focusError = null;
        _notify();
      }
    } on ZanshinFfiException catch (error) {
      _log.warning('diff refused: ${error.code}');
      if (serial == _focusSerial) {
        _focusedDiff = null;
        _focusedRevision = null;
        _focusedIgnoring = null;
        _previousDiff = null;
        _previousIgnoring = null;
        _focusError = error;
        _notify();
      }
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: nothing to show.
    }
  }

  /// The summary, or null when it is refused (no diff block).
  Future<Diff?> _summaryRead(String commitId) async {
    try {
      return await details.diff(commitId, summary: true);
    } on ZanshinFfiException catch (error) {
      _log.warning('summary diff refused: ${error.code}');
      return null;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return null;
    }
  }

  bool _describedMeanwhile(String key, String base) => key == _key && description != null && description != base;

  /// [key]'s draft in [drafts], when it was edited. A draft that is stale — the selection's description changed since
  /// it was kept, and it is empty or still the old prefill — is dropped, so the fields show the new description.
  InspectorDraft? _keptDraft(Map<String, _KeptDraft> drafts, String key) {
    final _KeptDraft? kept = drafts[key];
    if (kept == null) {
      return null;
    }
    final InspectorDraft draft = kept.draft;
    final bool untouched = (draft.summary.isEmpty && draft.details.isEmpty) || draft == draftFrom(kept.base);
    if (_describedMeanwhile(key, kept.base) && untouched) {
      drafts.remove(key);
      _draftsChanged();
      return null;
    }
    return draft;
  }

  /// Keeps [draft] in [drafts] as [key]'s; the first one records the description shown, the change it belongs to and the
  /// commit. A hidden commit is not recorded: the draft stays with it and follows no other.
  void _keep(Map<String, _KeptDraft> drafts, String key, InspectorDraft draft) {
    final _KeptDraft? kept = drafts[key];
    if (kept != null) {
      drafts[key] = (
        draft: draft,
        base: kept.base,
        changeId: kept.changeId,
        at: kept.at,
        immutable: kept.immutable,
      );
      return;
    }
    final GraphLayout? layout = graph.layout;
    final int? node = layout?.indexOfKey(key);
    drafts[key] = (
      draft: draft,
      base: key == _key ? description ?? '' : '',
      changeId: node == null ? key : layout!.changeIdOf(node),
      at: node == null || layout!.isHidden(node)
          ? null
          : (commitId: layout.commitIdOf(node), operationId: layout.operationId),
      immutable: node != null && layout!.isImmutable(node),
    );
  }

  /// Places every draft in the graph's layout ([_followCard]): a new one, or the same one once a card's own draft went,
  /// which another may have waited for.
  void _followCards() {
    final GraphLayout? layout = _placedIn = graph.layout;
    var moved = false;
    if (layout != null) {
      for (final drafts in <Map<String, _KeptDraft>>[_drafts, _composerDrafts]) {
        for (final String key in drafts.keys.toList()) {
          moved = _followCard(drafts, key, layout) || moved;
        }
      }
    }
    _draftsChanged();
    if (moved) {
      _notify();
    }
  }

  /// Takes over the commit of the card that shows [key]'s draft of [drafts] in [layout], and whether it is immutable.
  /// When that card has another key, the draft moves there with its form's open state and hint, unless the card has an
  /// edited draft of its own: no text is lost. Answers whether it moved.
  bool _followCard(Map<String, _KeptDraft> drafts, String key, GraphLayout layout) {
    final _KeptDraft kept = drafts[key]!;
    final int? node = _cardOf(layout, key, kept.at);
    if (node == null) {
      return false;
    }
    drafts[key] = _placed(
      kept,
      (commitId: layout.commitIdOf(node), operationId: layout.operationId),
      immutable: layout.isImmutable(node),
    );
    final String target = layout.keyOf(node);
    if (target == key || _holdsEdit(drafts, target)) {
      return false;
    }
    drafts[target] = drafts.remove(key)!;
    final Set<String> hinted;
    if (identical(drafts, _drafts)) {
      hinted = _hinted;
      // A form open at the target stays open.
      if (_open.remove(key)) {
        _open.add(target);
      }
    } else {
      hinted = _composerHinted;
      _composerHeld.remove(target);
    }
    if (hinted.remove(key)) {
      hinted.add(target);
    } else {
      hinted.remove(target);
    }
    return true;
  }

  /// [placeDrafts] for [key]'s draft of [drafts], unless [layout] shows it.
  void _placeLost(Map<String, _KeptDraft> drafts, String key, GraphLayout layout, InspectorLostChanges found) {
    final _KeptDraft kept = drafts[key]!;
    final InspectorDraftCommit? at = kept.at;
    final List<String>? left = found.left[kept.changeId];
    if (at == null || left == null || _cardOf(layout, key, at) != null) {
      return;
    }
    final (:Set<String> mutable, :Map<String, String?> successors, left: _) = found;
    final String own = at.commitId;
    final String? only = left.contains(own) ? own : (left.length == 1 ? left.single : null);
    if (only == null && !successors.containsKey(own)) {
      return;
    }
    final String? commitId = only ?? successors[own] ?? _freeCommit(drafts, layout, left.where(mutable.contains));
    drafts[key] = _placed(
      kept,
      commitId == null ? at : (commitId: commitId, operationId: layout.operationId),
      // Without a commit of its own it could go to any that is left.
      immutable: !(commitId == null ? left : <String>[commitId]).any(mutable.contains),
    );
    _followCard(drafts, key, layout);
  }

  /// Whether [key] has an edited draft in [drafts]: one typed back to its description gives way to another's text.
  bool _holdsEdit(Map<String, _KeptDraft> drafts, String key) {
    final _KeptDraft? kept = drafts[key];
    return kept != null && _edited(kept);
  }

  /// The first of [commits] that [layout] shows on a card without an edited draft in [drafts].
  String? _freeCommit(Map<String, _KeptDraft> drafts, GraphLayout layout, Iterable<String> commits) {
    for (final commitId in commits) {
      final int? node = layout.indexOfCommitId(commitId);
      if (node != null && !_holdsEdit(drafts, layout.keyOf(node))) {
        return commitId;
      }
    }
    return null;
  }

  /// Opens, changes or (null) closes the squash form, whose text counts in [unsavedDrafts].
  void _setSquashForm(_SquashForm? form) {
    _squashForm = form;
    _draftsChanged();
  }

  /// Sets [unsavedDrafts]: compared with each draft's base, not the current description, so the drafts of changes no
  /// longer selected count too.
  void _draftsChanged() {
    if (!_disposed) {
      _unsaved.value = unsavedDraftCount > 0;
    }
  }

  /// The composer's fresh read before [action] writes [key]'s fields over [base], as in [save]: whether [action]
  /// may run, and else what [runComposer] answers. A newer description writes nothing: [key] shows the hint, an
  /// untouched composer holds the text it showed ([hold]), and the graph reloads. A refused read is reported as
  /// [action]'s.
  Future<({bool run, GraphActionResult? result})> _composerReadFresh(
    String key,
    String base,
    GraphAction action, {
    required InspectorDraft? hold,
  }) async {
    final String fresh;
    try {
      fresh = (await details.show(key)).change.description;
    } on ZanshinFfiException catch (error) {
      _log.warning('composer: reading the description refused: ${error.code}');
      graph.reportRefusal(action, error);
      if (_key == key) {
        _composerError = error;
        _notify();
      }
      return (run: false, result: GraphActionRefused(error));
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return (run: false, result: null);
    }
    if (_disposed) {
      return (run: false, result: null);
    }
    if (fresh != base) {
      _composerHinted.add(key);
      if (hold != null) {
        _composerHeld[key] = hold;
      }
      // The newer description came with an operation the graph has not shown yet.
      graph.reload();
      _notify();
      return (run: false, result: null);
    }
    return (run: true, result: null);
  }

  /// The selection [key]'s description changed since its draft in [drafts] was first kept, and the draft differs
  /// from it.
  bool _changedUnder(Map<String, _KeptDraft> drafts, String key) {
    final _KeptDraft? kept = drafts[key];
    return kept != null && _describedMeanwhile(key, kept.base) && !_unchanged(kept.draft);
  }

  /// [draft] says what the current description says.
  bool _unchanged(InspectorDraft draft) => _says(draft, description ?? '');

  /// [path]'s pick as a (fresh) partial: whole → every section and the mode, none → nothing.
  ({Set<HunkKey> keys, bool mode}) _partialOf(String path) {
    if (_picked.contains(path)) {
      final FileDiff shape = _summary![path]!;
      return (keys: shape.sections.toSet(), mode: shape.modeChange);
    }
    final ({Set<HunkKey> keys, bool mode})? pick = _partial[path];
    return (keys: <HunkKey>{...?pick?.keys}, mode: pick?.mode ?? false);
  }

  void _setPartial(String path, ({Set<HunkKey> keys, bool mode}) pick) {
    _picked.remove(path);
    _partial[path] = pick;
    _normalize(path);
    _picksChanged();
  }

  /// After a reload: a partial keeps the keys still in its file's sections and its mode while the file still has a
  /// mode change; a file no longer listed or now whole-only drops it.
  void _remapPartials() {
    final Set<String> listed = _listed.toSet();
    for (final String path in _partial.keys.toList()) {
      if (!listed.contains(path) || !hunkable(path)) {
        _partial.remove(path);
        continue;
      }
      final FileDiff shape = _summary![path]!;
      final ({Set<HunkKey> keys, bool mode}) pick = _partial[path]!;
      _partial[path] = (
        keys: pick.keys.where(shape.sections.contains).toSet(),
        mode: pick.mode && shape.modeChange,
      );
      _normalize(path);
    }
  }

  /// An empty partial goes, a full one becomes a whole pick.
  void _normalize(String path) {
    final ({Set<HunkKey> keys, bool mode})? pick = _partial[path];
    final FileDiff? shape = _summary?[path];
    if (pick == null || shape == null) {
      return;
    }
    final Set<HunkKey> keys = pick.keys;
    if (keys.isEmpty && !pick.mode) {
      _partial.remove(path);
    } else if (keys.containsAll(shape.sections) && (pick.mode || !shape.modeChange)) {
      _partial.remove(path);
      _picked.add(path);
    }
  }

  void _picksChanged() {
    _composerError = null;
    _notify();
  }

  void _clearComposerError() {
    if (_composerError != null) {
      _composerError = null;
      _notify();
    }
  }

  GraphAction? _composer(ComposerVerb? asked, {required bool short, int? keep}) {
    final ({GraphLayout layout, int node})? at = _mutableNode;
    final String? key = _key;
    final ComposerVerb? verb = asked ?? composerVerb;
    if (at == null || key == null || !composing || (pickedCount == 0 && !commitsAll)) {
      return null;
    }
    if (verb == null || (verb != composerVerb && verb != composerAlternative)) {
      return null;
    }
    final List<String> paragraphs = _composerParagraphs(keep);
    final commit = verb == ComposerVerb.commit;
    final String run = graphRunKey(at.layout, key);
    final String id = short && run == key ? graphShortId(at.layout, at.node) : run;
    final List<FileChange> files = _entry?.fileChanges ?? const <FileChange>[];
    if (_partial.isEmpty) {
      final List<String> paths = _composerPaths(files);
      return commit
          ? GraphCommit(key, message: paragraphs, paths: allPicked ? const <String>[] : paths)
          : GraphSplit(id, message: paragraphs, paths: paths);
    }
    final HunkChoice hunks = _composerHunks(files);
    return commit
        ? GraphCommit(key, message: paragraphs, hunks: hunks)
        : GraphSplit(id, message: paragraphs, hunks: hunks);
  }

  /// The composer's `-m` paragraphs, each cut to [keep] characters and an ellipsis when it is longer.
  List<String> _composerParagraphs(int? keep) => <String>[
    for (final String paragraph in paragraphsOf(composerFields))
      if (paragraph.characters case final chars when keep != null && chars.length > keep)
        '${chars.take(keep)}…' // l10n-ignore: the ellipsis of a cut message
      else
        paragraph,
  ];

  /// The paths of the picked [files]. A rename picked whole selects its source's removal too:
  /// `jj commit root-file:new root-file:old`.
  List<String> _composerPaths(List<FileChange> files) => <String>[
    for (final FileChange file in files)
      if (_picked.contains(file.path)) ...<String>[file.path, ?_renameSource(file)],
  ];

  /// The picked [files] as hunks: a whole pick (a rename with its source) and each partial pick's sections.
  HunkChoice _composerHunks(List<FileChange> files) => HunkChoice(
    left: _entry?.parentTreeIds ?? const <String>[],
    files: <FileSelection>[
      for (final FileChange file in files)
        if (_picked.contains(file.path)) ...<FileSelection>[
          FileSelection.whole(file.path),
          if (_renameSource(file) case final String from) FileSelection.whole(from),
        ] else if (_partial[file.path] case final pick?)
          _selection(file.path, pick),
    ],
  );

  /// [path]'s partial [pick] as a selection, its keys in section order.
  FileSelection _selection(String path, ({Set<HunkKey> keys, bool mode}) pick) {
    final keys = <HunkKey>[
      for (final HunkKey key in _summary?[path]?.sections ?? const <HunkKey>[])
        if (pick.keys.contains(key)) key,
    ];
    return pick.mode ? FileSelection.modeAndHunks(path, keys) : FileSelection.hunks(path, keys);
  }

  GraphRestore? _discard({required bool short}) {
    final ({GraphLayout layout, int node})? at = _mutableNode;
    final String? key = _key;
    final ShowEntry? entry = _entry;
    if (at == null || key == null || entry == null || !composing || pickedCount == 0) {
      return null;
    }
    final String? changesIn = _atWorkingCopy ? null : (short ? graphShortId(at.layout, at.node) : key);
    final GraphDiffWhat what = _pickedWhat(entry.fileChanges);
    if (_partial.isNotEmpty) {
      final keep = HunkChoice(left: entry.parentTreeIds, files: _unpicked(entry.fileChanges));
      return GraphRestore(key, what: what, changesIn: changesIn, keep: keep, right: entry.treeIds);
    }
    return GraphRestore(
      key,
      what: what,
      changesIn: changesIn,
      paths: <String>[
        for (final FileChange file in entry.fileChanges)
          if (_picked.contains(file.path)) ...<String>[file.path, ?_renameSource(file)],
      ],
    );
  }

  /// The picks of [files] as the toast names them: files, hunks (as a drag counts them), whole or not.
  GraphDiffWhat _pickedWhat(List<FileChange> files) {
    var hunks = 0;
    String? name;
    for (final file in files) {
      if (hasPick(file.path)) {
        hunks += _dragFile(file, _partial[file.path]).hunks;
        name = file.path.split('/').last;
      }
    }
    return GraphDiffWhat(
      files: pickedCount,
      hunks: hunks,
      whole: _partial.isEmpty,
      name: pickedCount == 1 ? name : null,
    );
  }

  /// What [files] keep when the picks go, as a selection: listed files and sections take the change's side, the rest
  /// the parent's — every unpicked file whole (a rename with its source), a partial pick's unpicked sections and mode.
  List<FileSelection> _unpicked(List<FileChange> files) => <FileSelection>[
    for (final FileChange file in files)
      if (_partial[file.path] case final pick?)
        _selection(file.path, (
          keys: <HunkKey>{...?_summary?[file.path]?.sections}.difference(pick.keys),
          mode: (_summary?[file.path]?.modeChange ?? false) && !pick.mode,
        ))
      else if (!_picked.contains(file.path)) ...<FileSelection>[
        FileSelection.whole(file.path),
        if (_renameSource(file) case final String from) FileSelection.whole(from),
      ],
  ];

  /// The files [diffDragOf] carries, in no order: each whole (null) or its partial pick.
  Map<String, ({Set<HunkKey> keys, bool mode})?> _dragPicks(String path, List<HunkKey>? part) {
    if (part == null ? hasPick(path) : part.every((section) => partPicked(path, section))) {
      return <String, ({Set<HunkKey> keys, bool mode})?>{
        for (final String picked in _picked) picked: null,
        ..._partial,
      };
    }
    if (part == null) {
      return <String, ({Set<HunkKey> keys, bool mode})?>{path: null};
    }
    // Normalized like a pick: every section and no mode change is the file whole.
    final FileDiff? shape = _summary?[path];
    final bool all = shape != null && !shape.modeChange && shape.sections.every(part.contains);
    return <String, ({Set<HunkKey> keys, bool mode})?>{path: all ? null : (keys: part.toSet(), mode: false)};
  }

  /// [file]'s selections — whole (a null [pick], a rename's source a whole entry of its own) or [pick] — and its hunk
  /// count: a whole file's sections, a partial one's picked keys, each at least 1.
  ({List<FileSelection> files, int hunks}) _dragFile(FileChange file, ({Set<HunkKey> keys, bool mode})? pick) {
    if (pick != null) {
      return (files: <FileSelection>[_selection(file.path, pick)], hunks: math.max(pick.keys.length, 1));
    }
    final String? from = file.kind == FileChangeKind.renamed ? file.fromPath : null;
    return (
      files: <FileSelection>[FileSelection.whole(file.path), if (from != null) FileSelection.whole(from)],
      hunks: math.max(_summary?[file.path]?.sections.length ?? 0, 1),
    );
  }

  /// The ± of [path] whole (a null [pick]) or of [pick]'s sections.
  ({int added, int removed}) _statOf(String path, ({Set<HunkKey> keys, bool mode})? pick) {
    if (pick == null) {
      final FileDiff? shape = _summary?[path];
      return (added: shape?.added ?? 0, removed: shape?.removed ?? 0);
    }
    var added = 0;
    var removed = 0;
    for (final HunkKey key in pick.keys) {
      added += key.newCount;
      removed += key.oldCount;
    }
    return (added: added, removed: removed);
  }

  Future<void> _planSquash(String key, GraphSquash squash, String command) async {
    // The layout whose ids [squash] and [command] name.
    final GraphLayout? asked = graph.layout;
    graph.select(key);
    final int serial = _serial;
    final ({String? combined, bool refused})? plan = await _askPlan(squash);
    if (plan == null) {
      return;
    }
    final String? combined = plan.combined;
    final bool typed = _squashForm?.card.key == key && _squashEdited(_squashForm);
    if (plan.refused || (combined == null && !typed)) {
      await graph.run(squash);
      return;
    }
    // The plan snapshots the working copy, which may write an operation: the form opens on its layout.
    await graph.reloaded();
    final ({_SquashEnd card, _SquashEnd? source, String? destination})? ends = await _squashEnds(key, squash, asked);
    if (ends == null || _disposed) {
      return;
    }
    final _SquashForm? open = _squashForm;
    if (open != null && _squashEdited(open) && _sameSquash(open, ends, squash.paths)) {
      // A layout that landed meanwhile asked jj itself, after this plan.
      _setSquashForm(_squashWith(open, proposed: serial == _serial ? combined ?? open.combined : null));
      _notify();
    } else if (combined == null) {
      await graph.run(squash);
    } else {
      _openSquash((
        card: ends.card,
        source: ends.source,
        destination: ends.destination,
        combined: combined,
        proposed: combined,
        text: draftFrom(combined),
        squash: squash,
        command: command,
      ), asked?.operationId);
    }
  }

  /// Opens [form], whose squash and command name their changes as the layout of the operation [named] does, in place of
  /// the one there is; nothing when its change is gone.
  void _openSquash(_SquashForm form, String? named) {
    final GraphLayout? layout = graph.layout;
    final String key = form.card.key;
    if (layout?.indexOfKey(key) == null) {
      return;
    }
    // The selection may have moved while the plan read: the form belongs to the squash's change.
    graph.select(key);
    final _SquashForm? open = _squashForm;
    // Another squash's text would describe the wrong one, unless jj combines both to the same.
    final bool kept = open != null && open.card.key == key && open.combined == form.combined;
    final _SquashForm filled = kept ? _squashWith(form, text: open.text) : form;
    // An operation that landed while jj planned may have changed how the squash must name its changes.
    _setSquashForm(layout!.operationId == named ? filled : _squashOn(layout, filled));
    _notify();
  }

  /// What jj answers to the plan of [squash]: the combined description it would ask for, or a refusal, which is
  /// logged. Null when nobody needs the answer any more.
  Future<({String? combined, bool refused})?> _askPlan(GraphSquash squash) async {
    try {
      final String? combined = (await details.squashPlan(squash)).combinedDescription;
      return _disposed ? null : (combined: combined, refused: false);
    } on ZanshinFfiException catch (error) {
      _log.warning('squashPlan refused: ${error.code}');
      return _disposed ? null : (combined: null, refused: true);
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return null;
    }
  }

  /// The changes of [squash], asked for [key] in the layout [asked], as [_SquashForm] keeps them; null when the change
  /// is gone or jj refuses to show it, which is reported.
  Future<({_SquashEnd card, _SquashEnd? source, String? destination})?> _squashEnds(
    String key,
    GraphSquash squash,
    GraphLayout? asked,
  ) async {
    final GraphLayout? layout = graph.layout;
    final int? node = layout?.indexOfKey(key);
    if (_disposed || node == null) {
      return null;
    }
    final _SquashEnd card = _endOf(layout, key);
    if (squash.into != null) {
      final String from = squash.from.single;
      if (from != graphWorkingCopySymbol) {
        // The plan's snapshot may have given its card another key, or taken it out of view.
        return (card: card, source: _endIn(layout!, _endOf(asked, from)), destination: null);
      }
      String? at(GraphLayout? of) => switch (of?.workingCopyIndex) {
        final int node => of!.keyOf(node),
        null => null,
      };
      // @ may have moved to another change since. Its card from before is gone when the plan's snapshot rewrote it.
      final String? before = at(asked);
      final bool there = before != null && layout!.indexOfKey(before) != null;
      return (card: card, source: _endOf(layout, (there ? before : at(layout)) ?? from), destination: null);
    }
    try {
      // The graph may hide the parent, so its card cannot name it.
      final ShowEntry shown = await details.show(layout!.commitIdOf(node));
      return (card: card, source: null, destination: shown.change.parents.first);
    } on ZanshinFfiException catch (error) {
      _log.warning('squash: reading the parent refused: ${error.code}');
      graph.reportRefusal(squash, error);
      return null;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return null;
    }
  }

  /// Whether [form] is the squash between [ends] with [paths].
  bool _sameSquash(
    _SquashForm form,
    ({_SquashEnd card, _SquashEnd? source, String? destination}) ends,
    List<String> paths,
  ) =>
      form.card.key == ends.card.key &&
      form.source?.key == ends.source?.key &&
      form.destination == ends.destination &&
      listEquals(form.squash.paths, paths);

  /// What is left of the squash form [form] with [key] selected in [layout]; null closes it. It closes when the user
  /// left it: its card was selected, is still there, and another one is selected now; while its Save runs it waits for
  /// that instead. When the graph lost the card, or another one was selected before, an edited form is kept. A new
  /// operation closes an unedited form, unless its Save asked for the reload. In a new layout
  /// the form squashes the same changes as before, unless one of them shows as one jj may not rewrite; for a change
  /// without a card jj decides ([dropDrafts], [placeDrafts]). A stale working copy brings no layout, so it only hides
  /// the form.
  _SquashForm? _heldSquash(_SquashForm form, String? key, GraphLayout? layout) {
    final bool edited = _squashEdited(form);
    final _SquashEnd card = form.card;
    // Before the form moves with its change: the selection before was the key of the old layout's card.
    final there = layout?.indexOfKey(card.key) != null;
    if (_key == card.key && key != _key && (there ? !_savingSquash : !edited)) {
      return null;
    }
    if (layout == null || identical(layout, _placedIn)) {
      return form;
    }
    if (!edited && !_savingSquash && layout.operationId != _op) {
      return null;
    }
    // Without a card an older answer of jj no longer counts: the operation may have rewritten that commit.
    _SquashEnd moved(_SquashEnd end) =>
        _endIn(layout, (key: end.key, changeId: end.changeId, at: end.at, oneOfSeveral: false));
    final _SquashForm held = _squashWith(
      form,
      card: moved(card),
      source: switch (form.source) {
        final _SquashEnd source => moved(source),
        null => null,
      },
    );
    return _endsOf(held).any((end) => _fixed(layout, end)) ? null : _squashOn(layout, held);
  }

  /// [placeDrafts] for the squash form [form]; null closes it.
  _SquashForm? _placeSquash(_SquashForm form, GraphLayout layout, InspectorLostChanges found) {
    final _SquashEnd? card = _placeEnd(form.card, layout, found);
    final _SquashEnd? source = switch (form.source) {
      final _SquashEnd source => _placeEnd(source, layout, found),
      null => null,
    };
    final bool gone = card == null || (form.source != null && source == null);
    return gone ? null : _squashOn(layout, _squashWith(form, card: card, source: source));
  }

  /// [end] at the commit jj [found] for it, unless [layout] shows it; null when it has none or jj may not rewrite it.
  _SquashEnd? _placeEnd(_SquashEnd end, GraphLayout layout, InspectorLostChanges found) {
    final InspectorDraftCommit? at = end.at;
    final List<String>? left = found.left[end.changeId];
    if (at == null || left == null || _cardOf(layout, end.key, at) != null) {
      return end;
    }
    final String own = at.commitId;
    final String? only = left.contains(own) ? own : (left.length == 1 ? left.single : null);
    if (only == null && !found.successors.containsKey(own)) {
      return end;
    }
    final String? commitId = only ?? found.successors[own];
    return commitId == null || !found.mutable.contains(commitId)
        ? null
        : _endIn(layout, (
            key: end.key,
            changeId: end.changeId,
            at: (commitId: commitId, operationId: layout.operationId),
            oneOfSeveral: left.length > 1,
          ));
  }

  /// [form] with its squash and command as [layout] names their changes. `-r` squashes into the parent the change has
  /// now, so it stays only while that is the form's destination.
  _SquashForm _squashOn(GraphLayout layout, _SquashForm form) {
    final _SquashEnd card = form.card;
    final String? destination = form.destination;
    final GraphSquash before = form.squash;
    final int? node = _cardOf(layout, card.key, card.at);
    final int? parent = switch (node == null ? null : graph.onlyDirectParent(layout.keyOf(node))) {
      final String key => layout.indexOfKey(key),
      null => null,
    };
    final bool intoParent = destination != null && parent != null && layout.changeIdOf(parent) == destination;
    final _SquashEnd into = destination == null ? card : _endOf(layout, destination);
    GraphSquash named({required bool short}) {
      String id(_SquashEnd end) => _nameIn(layout, end, short: short);
      return intoParent
          ? GraphSquash(revision: id(card))
          : GraphSquash(
              from: <String>[id(form.source ?? card)],
              into: id(into),
              paths: before.paths,
              what: before.what,
            );
    }

    final GraphSquash squash = named(short: false);
    return _squashWith(
      form,
      // The same squash stays the same object: an answer to its plan may be on the way.
      squash: squash.command == before.command ? before : squash,
      command: named(short: true).command,
    );
  }

  /// How a verb names [end] in [layout], or with [short] a shown command. Without a card it goes by its change id: a
  /// commit jj did not confirm may be hidden by now, and rewriting it would bring it back.
  String _nameIn(GraphLayout layout, _SquashEnd end, {required bool short}) {
    final (:String key, :String changeId, :InspectorDraftCommit? at, :bool oneOfSeveral) = end;
    if (at == null ? layout.indexOfKey(key) : _cardOf(layout, key, at) case final int node) {
      final String card = layout.keyOf(node);
      final String run = graphRunKey(layout, card);
      return short && run == card ? graphShortId(layout, node) : run;
    }
    final String id = at == null ? key : (oneOfSeveral ? at.commitId : changeId);
    return short ? ZsChangeId(id).short() : id;
  }

  /// Whether the squash form open for [key] names what jj has now, so that its Save may run ([saveSquash]): the graph
  /// shows jj's newest operation, after a reload if need be, and jj combines to a text the form has offered before.
  Future<bool> _squashIsCurrent(String key) async {
    // Which changes, not how many: the reload may show one again and lose the other.
    Set<String> outOfView(GraphLayout? layout) => _endsOf(
      _squashForm,
    ).where((end) => _outOfView(layout, end.key, end.at)).map((end) => end.changeId).toSet();

    final GraphLayout? before = graph.layout;
    final String? offered = _squashForm?.proposed;
    final Set<String> missing = outOfView(before);
    if (await graph.behind()) {
      await graph.reloaded();
      final GraphLayout? now = graph.layout;
      if (_disposed || now?.operationId == before?.operationId || !missing.containsAll(outOfView(now))) {
        return false;
      }
    }
    final GraphSquash? squash = _squashForm?.squash;
    if (_disposed || squash == null) {
      return false;
    }
    // Also without a newer operation: the answer the last layout asked for may still be on its way.
    final ({String? combined, bool refused})? plan = await _askPlan(squash);
    final _SquashForm? form = _squashForm;
    if (plan == null || form == null || !identical(form.squash, squash)) {
      return false;
    }
    if (plan.refused) {
      // jj gives its reason on the run.
      return true;
    }
    final String proposed = plan.combined ?? form.combined;
    _setSquashForm(_squashWith(form, proposed: proposed));
    if (proposed == offered || !combinedMeanwhile(key)) {
      return true;
    }
    _notify();
    return false;
  }

  /// Asks jj again for the combined description of the open form's [squash] after the read [serial] began: the form
  /// shows the hint when it differs. A refusal changes nothing, as jj gives its reason on Save.
  Future<void> _proposeAgain(int serial, GraphSquash squash) async {
    final ({String? combined, bool refused})? plan = await _askPlan(squash);
    if (plan == null || plan.refused) {
      return;
    }
    if (_squashForm case final form? when serial == _serial && identical(form.squash, squash)) {
      // Null: jj would ask nothing now, so there is no newer text to load.
      _setSquashForm(_squashWith(form, proposed: plan.combined ?? form.combined));
      _notify();
    }
  }

  /// Asks jj again for the combined description of the squash form on screen ([_proposeAgain]) when its card or its
  /// squash is another than that of [before], or the shown change was read again since the read [serial].
  void _askCombined(_SquashForm? before, int serial) {
    final _SquashForm? form = _squashForm;
    if (form == null || form.card.key != _key || _stale) {
      return;
    }
    final GraphSquash squash = form.squash;
    if (serial != _serial || _key != before?.card.key || !identical(squash, before?.squash)) {
      unawaited(_proposeAgain(_serial, squash));
    }
  }

  void _graphChanged() {
    final _SquashForm? form = _squashForm;
    final int serial = _serial;
    _selectionChanged();
    // After the selection: leaving a card decides by the draft under its key whether its form stays open.
    if (!identical(graph.layout, _placedIn)) {
      _followCards();
    }
    _askCombined(form, serial);
  }

  void _selectionChanged() {
    final String? key = graph.selected;
    final GraphLayout? layout = graph.layout;
    final int? node = key == null ? null : layout?.indexOfKey(key);
    final String? op = layout?.operationId;
    final stale = graph.stale != null;
    final failed = graph.error != null;
    // jj refused these reads with the graph's load, and a repair writes no operation.
    final bool refusedReads = _graphFailed && !failed && (_error != null || _focusError != null);
    _graphFailed = failed;
    if (_squashForm case final form?) {
      _setSquashForm(_heldSquash(form, key, layout));
    }
    if (key == _key && op == _op && stale == _stale && !refusedReads) {
      return;
    }
    if (key != _key) {
      // Leaving a change keeps its form open only for a draft that differs; `dirty` reads the old key's entry.
      if (_key case final String left when !dirty(left)) {
        _open.remove(left);
      }
      _entry = null;
      _actions = null;
      _clearDiff();
      _picked.clear();
      _partial.clear();
      _pickedFor = null;
      _composerError = null;
      _showMasked = false;
      // The cleared picks belong to the change left: no Undo restores them into another.
      _cleared = null;
      _picksCleared.value = null;
    }
    _key = key;
    _op = op;
    _stale = stale;
    _error = null;
    final int serial = ++_serial;
    if (node == null || stale) {
      _entry = null;
      _actions = null;
      _clearDiff();
      _loading = false;
      _notify();
      return;
    }
    unawaited(_fetch(serial, layout!, node));
  }

  void _dragChanged() {
    final GraphDragPayload? payload = graph.drag.payload;
    final GraphDiffDrag? lifted = payload is GraphDiffDrag && payload.key == _key ? payload : null;
    if (!identical(lifted, _lifted)) {
      _lifted = lifted;
      _notify();
    }
  }

  void _clearDiff() {
    _summary = null;
    _changeId = null;
    _commitId = null;
    _focused = null;
    _focusedDiff = null;
    _focusedRevision = null;
    _previousDiff = null;
    _focusedIgnoring = null;
    _previousIgnoring = null;
    _focusError = null;
    _focusSerial++;
  }

  Future<void> _fetch(int serial, GraphLayout layout, int node) async {
    _loading = true;
    _notify();
    final bool mutable = node != layout.rootIndex && !layout.isImmutable(node);
    final String changeId = layout.changeIdOf(node);
    final String commitId = layout.commitIdOf(node);
    // The verbs run with the card's run key; a divergent change id would make jj refuse every preview.
    final Future<ChangeActions?> previews = mutable
        ? _previews(graphRunKey(layout, layout.keyOf(node)))
        : Future<ChangeActions?>.value();
    final Future<Diff?> summary = _summaryRead(commitId);
    try {
      final ShowEntry entry = await details.show(commitId);
      final ChangeActions? actions = await previews;
      final Diff? diff = await summary;
      if (serial == _serial) {
        _showFetched(layout, node, entry: entry, actions: actions, diff: diff, changeId: changeId, commitId: commitId);
      }
    } on ZanshinFfiException catch (error) {
      _log.warning('show refused: ${error.code}');
      if (serial == _serial) {
        _entry = null;
        _actions = null;
        _error = error;
        _clearDiff();
      }
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      // The project closed: nothing to show.
    } finally {
      if (serial == _serial) {
        _loading = false;
        _notify();
      }
    }
  }

  /// Takes what [_fetch] read for [node] in [layout]: [entry], [actions] and the summary [diff] of [changeId] at
  /// [commitId]. The picks and the focus keep what still applies, and the focused file's diff loads.
  void _showFetched(
    GraphLayout layout,
    int node, {
    required ShowEntry entry,
    required ChangeActions? actions,
    required Diff? diff,
    required String changeId,
    required String commitId,
  }) {
    _entry = entry;
    _actions = actions;
    if (_settling && layout.operationId != _settlingOp) {
      _settling = false;
    }
    _summary = diff == null ? null : <String, FileDiff>{for (final FileDiff file in diff.files) file.path: file};
    _changeId = changeId;
    _commitId = commitId;
    // A hidden or divergent node is keyed by its commit id: its change's other commits keep their marks.
    if (diff != null && layout.keyOf(node) == changeId) {
      _pruneViewed(changeId, diff.files);
    }
    final List<String> paths = _listed;
    if (_pickedFor != _key) {
      // Every change starts with nothing checked; on @ that commits everything ([commitsAll]).
      _pickedFor = _key;
      _picked.clear();
      _partial.clear();
    } else {
      _picked.retainAll(paths);
      _remapPartials();
    }
    // The focus stays on a still-shown file; a hidden one gives way to its nearest shown neighbour.
    final String? current = _focused;
    final String? focused = current != null && paths.contains(current) && _shown(current)
        ? current
        : _shownNear(current);
    if (focused != _focused) {
      _focusedDiff = null;
      _previousDiff = null;
      _focusedIgnoring = null;
      _previousIgnoring = null;
      _focusError = null;
    }
    _focused = focused;
    _loadFocus();
  }

  // Drops [changeId]'s marks of files it no longer lists or whose content changed (Story 10.37).
  void _pruneViewed(String changeId, List<FileDiff> files) {
    final current = <String>{for (final FileDiff file in files) viewedKey(changeId, file.path, file.fingerprint)};
    final int before = _viewed.length;
    _viewed.removeWhere((key) => key.startsWith('$changeId:') && !current.contains(key));
    if (_viewed.length != before) {
      _viewedStore.save(_viewed);
    }
  }

  /// The previews, or null when they fail (only Squash's reason reads them).
  Future<ChangeActions?> _previews(String revision) async {
    try {
      return await details.changeActions(revision);
    } on ZanshinFfiException catch (error) {
      _log.warning('changeActions refused: ${error.code}');
      return null;
      // ignore: avoid_catching_errors -- a closed handle is an expected end, not a bug
    } on RepoHandleClosedError {
      return null;
    }
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }
}

class _GraphInspectorState extends State<GraphInspector> {
  final _inspector = _InspectorController();

  /// The last panel built, shown while the shell plays the exit after the selection went.
  Widget? _last;

  @override
  void dispose() {
    _inspector.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final InspectorViewModel model = widget.model;
    final GraphViewModel graph = model.graph;
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[model, graph, graph.content, graph.now]),
      builder: (context, _) {
        final GraphLayout? layout = graph.layout;
        final String? key = graph.selected;
        final int? node = key == null ? null : layout?.indexOfKey(key);
        if (node == null) {
          return _last ?? const SizedBox.shrink();
        }
        return _last = _Panel(
          inspector: _inspector,
          model: model,
          bookmarkState: widget.bookmarkState,
          layout: layout!,
          node: node,
        );
      },
    );
  }
}

/// Why the graph's actions are disabled (the inspector's, the card menu's), or null when they may run.
String? graphBlockedReason(AppLocalizations strings, GraphViewModel graph) => graph.stale != null
    ? strings.staleTitle
    : graph.error != null
    ? strings.graphLoadFailed
    : !graph.actionsEnabled
    ? strings.inspectorBusy
    : null;

/// What the inspector does beside showing itself: the top part's scroll, the inspector's and composer's focus, the
/// split's layout and Esc.
class _InspectorController {
  final scroll = ScrollController();
  final root = FocusNode(debugLabel: 'inspector', skipTraversal: true);
  final composerFocus = FocusNode(debugLabel: 'inspector composer', skipTraversal: true);

  /// Whether the files sit beside the diff; null until the first build.
  bool? _wide;

  var _disposed = false;

  /// The layout of the split at [width] (Story 10.38): beside from 780 points, above below 740, the last one between.
  bool wideAt(double width) => _wide = switch (_wide) {
    true => width >= 740,
    false || null => width >= 780,
  };

  /// Esc in the inspector of [model]; [typing] says whether the primary focus is in a text field.
  KeyEventResult onKey(KeyEvent event, InspectorViewModel model, {required bool typing}) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }
    final GraphViewModel graph = model.graph;
    if (graph.drag.consumed(event)) {
      return KeyEventResult.handled;
    }
    final String? key = graph.selected;
    if (key == null) {
      return KeyEventResult.ignored;
    }
    if (model.squashShows(key)) {
      model.closeSquash();
      root.requestFocus();
      return KeyEventResult.handled;
    }
    final InspectorDraft? composed = model.composerDraftOf(key);
    if (typing &&
        composerFocus.hasFocus &&
        composed != null &&
        (composed.summary.isNotEmpty || composed.details.isNotEmpty)) {
      root.requestFocus();
      return KeyEventResult.handled;
    }
    final GraphLayout? layout = graph.layout;
    final int? node = layout?.indexOfKey(key);
    if (node != null && editing(model, layout!, node) != null) {
      if (!(typing && model.dirty(key))) {
        model.closeForm(key);
      }
      root.requestFocus();
      return KeyEventResult.handled;
    }
    // Story 10.26: on another change the picks go first, the panel stays; the next Esc closes it.
    if (node != null && node != layout!.workingCopyIndex && model.pickedCount > 0) {
      model.clearPicks();
      return KeyEventResult.handled;
    }
    graph.select(null);
    return KeyEventResult.handled;
  }

  /// The entry the describe form prefills from while the form shows: open, read, mutable, not stale; else null.
  ShowEntry? editing(InspectorViewModel model, GraphLayout layout, int node) {
    final bool immutable = node == layout.rootIndex || layout.isImmutable(node);
    return model.isOpen(layout.keyOf(node)) && !immutable && model.graph.stale == null ? model.entry : null;
  }

  /// A form closed itself: the inspector takes focus back.
  void refocus() {
    // A save can end after the inspector went (a reload dropped the selection, Close).
    if (!_disposed) {
      root.requestFocus();
    }
  }

  void dispose() {
    _disposed = true;
    scroll.dispose();
    root.dispose();
    composerFocus.dispose();
  }
}

/// The inspector's panel of [node] in [layout].
class _Panel extends StatelessWidget {
  const _Panel({
    required this.inspector,
    required this.model,
    required this.bookmarkState,
    required this.layout,
    required this.node,
  });

  final _InspectorController inspector;
  final InspectorViewModel model;
  final InspectorBookmarkState? bookmarkState;
  final GraphLayout layout;
  final int node;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final GraphViewModel graph = model.graph;
    final data = GraphCardData.of(layout, node, content: graph.content);
    final ShowEntry? entry = model.entry;
    final ShowEntry? editing = inspector.editing(model, layout, node);
    final bool mutable = node != layout.rootIndex && !layout.isImmutable(node) && graph.stale == null;
    final InspectorDraft? squashing = mutable ? model.squashFormOf(data.key) : null;
    final String? blocked = graphBlockedReason(strings, graph);
    final ZsMotion motion = ZsMotion.of(context);
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: strings.inspectorLabel,
      child: Focus(
        focusNode: inspector.root,
        onKeyEvent: (_, event) => inspector.onKey(event, model, typing: _typing()),
        child: LayoutBuilder(
          builder: (context, constraints) => _PanelIsland(
            inspector: inspector,
            model: model,
            bookmarkState: bookmarkState,
            layout: layout,
            node: node,
            data: data,
            entry: entry,
            editing: editing,
            squashing: squashing,
            blocked: blocked,
            composerExit: motion.durExitLg,
            wide: inspector.wideAt(constraints.maxWidth),
          ),
        ),
      ),
    );
  }
}

/// The inspector's island of [node] in [layout]: the header, the top part over the files and the diff, and the
/// composer, which leaves in [composerExit]. [data], [entry], [editing], [squashing] and [blocked] are the panel's,
/// [wide] the split's layout.
class _PanelIsland extends StatelessWidget {
  const _PanelIsland({
    required this.inspector,
    required this.model,
    required this.bookmarkState,
    required this.layout,
    required this.node,
    required this.data,
    required this.entry,
    required this.editing,
    required this.squashing,
    required this.blocked,
    required this.composerExit,
    required this.wide,
  });

  final _InspectorController inspector;
  final InspectorViewModel model;
  final InspectorBookmarkState? bookmarkState;
  final GraphLayout layout;
  final int node;
  final GraphCardData data;
  final ShowEntry? entry;
  final ShowEntry? editing;
  final InspectorDraft? squashing;
  final String? blocked;
  final Duration composerExit;
  final bool wide;

  @override
  Widget build(BuildContext context) => ZsIsland(
    shape: ZsIslandShape.panel,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _Header(data: data, layout: layout, node: node, entry: entry, onClose: () => model.graph.select(null)),
        Expanded(
          child: LayoutBuilder(
            builder: (context, body) => _PanelSplit(
              inspector: inspector,
              model: model,
              bookmarkState: bookmarkState,
              layout: layout,
              node: node,
              data: data,
              entry: entry,
              editing: editing,
              squashing: squashing,
              blocked: blocked,
              wide: wide,
              maxHeight: body.maxHeight,
            ),
          ),
        ),
        ZsPresence(
          key: ValueKey<String>('composer ${data.key}'),
          open: model.composing,
          exit: composerExit,
          builder: (context, closing) => _PanelComposer(
            inspector: inspector,
            model: model,
            layout: layout,
            node: node,
            data: data,
            closing: closing,
          ),
        ),
      ],
    ),
  );
}

/// The inspector's top part over the files and the diff in a body [maxHeight] high: it keeps its natural height up to
/// 48 % of the body, then scrolls. The fields are the panel's; [wide] is the split's layout.
class _PanelSplit extends StatelessWidget {
  const _PanelSplit({
    required this.inspector,
    required this.model,
    required this.bookmarkState,
    required this.layout,
    required this.node,
    required this.data,
    required this.entry,
    required this.editing,
    required this.squashing,
    required this.blocked,
    required this.wide,
    required this.maxHeight,
  });

  final _InspectorController inspector;
  final InspectorViewModel model;
  final InspectorBookmarkState? bookmarkState;
  final GraphLayout layout;
  final int node;
  final GraphCardData data;
  final ShowEntry? entry;
  final ShowEntry? editing;
  final InspectorDraft? squashing;
  final String? blocked;
  final bool wide;
  final double maxHeight;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight * .48),
        child: ZsScrollArea(
          controller: inspector.scroll,
          label: context.l10n.inspectorLabel,
          identifier: 'inspector-body',
          child: SingleChildScrollView(
            controller: inspector.scroll,
            child: _PanelTop(
              inspector: inspector,
              model: model,
              bookmarkState: bookmarkState,
              layout: layout,
              node: node,
              data: data,
              entry: entry,
              editing: editing,
              squashing: squashing,
              blocked: blocked,
            ),
          ),
        ),
      ),
      Expanded(
        child: _Changes(model: model, data: data, wide: wide),
      ),
    ],
  );
}

/// The inspector's top part: the squash form while [squashing], the describe form while [editing], else the title;
/// then the meta line, the chips and the actions. The fields are the panel's.
class _PanelTop extends StatelessWidget {
  const _PanelTop({
    required this.inspector,
    required this.model,
    required this.bookmarkState,
    required this.layout,
    required this.node,
    required this.data,
    required this.entry,
    required this.editing,
    required this.squashing,
    required this.blocked,
  });

  final _InspectorController inspector;
  final InspectorViewModel model;
  final InspectorBookmarkState? bookmarkState;
  final GraphLayout layout;
  final int node;
  final GraphCardData data;
  final ShowEntry? entry;
  final ShowEntry? editing;
  final InspectorDraft? squashing;
  final String? blocked;

  @override
  Widget build(BuildContext context) {
    final GraphViewModel graph = model.graph;
    final ShowEntry? editing = this.editing;
    final InspectorDraft? squashing = this.squashing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (squashing != null)
          _DescribeForm(
            key: ValueKey<String>('squash ${data.key}'),
            model: model,
            changeKey: data.key,
            shortId: graphShortId(layout, node),
            // Read here: a resize builds this part again with the panel's older [squashing].
            initial: model.squashFormOf(data.key) ?? squashing,
            blocked: blocked,
            squashCommand: model.squashCommandOf(data.key) ?? GraphSquash(revision: graphShortId(layout, node)).command,
            onClosed: inspector.refocus,
          )
        else if (editing != null)
          _DescribeForm(
            key: ValueKey<String>(data.key),
            model: model,
            changeKey: data.key,
            shortId: graphShortId(layout, node),
            initial: model.draftOf(data.key) ?? InspectorViewModel.draftFrom(editing.change.description),
            blocked: blocked,
            onClosed: inspector.refocus,
          )
        else
          _Title(model: model, data: data, entry: entry),
        _Meta(model: model, data: data, layout: layout, node: node, entry: entry, nowMs: graph.now.value),
        if (data.refs.isNotEmpty || data.tags.isNotEmpty)
          _Chips(
            model: model,
            bookmarkState: bookmarkState,
            refs: data.refs,
            tags: data.tags,
            drag: graph.actionsEnabled ? graph.drag : null,
          ),
        if (editing == null && squashing == null) _Actions(model: model, data: data, layout: layout, node: node),
      ],
    );
  }
}

/// The composer of [data] at [node] in [layout] in its motion; [closing] while it leaves, when it takes no focus.
class _PanelComposer extends StatelessWidget {
  const _PanelComposer({
    required this.inspector,
    required this.model,
    required this.layout,
    required this.node,
    required this.data,
    required this.closing,
  });

  final _InspectorController inspector;
  final InspectorViewModel model;
  final GraphLayout layout;
  final int node;
  final GraphCardData data;
  final bool closing;

  @override
  Widget build(BuildContext context) => _ComposerMotion(
    closing: closing,
    child: ExcludeFocus(
      excluding: closing,
      child: Focus(
        focusNode: inspector.composerFocus,
        child: _Composer(
          model: model,
          data: data,
          shortId: graphShortId(layout, node),
          blocked: graphBlockedReason(context.l10n, model.graph),
          closing: closing,
        ),
      ),
    ),
  );
}

/// The context menu of [path] (Story 10.39): a file's row — Open in Editor, Reveal in Finder, Copy path (⌘C), Copy
/// relative path; a [folder]'s — Reveal in Finder, Copy path, Copy relative path; a diff [line]'s — Open in Editor at
/// the line, Copy path:line, Copy path. Without an editor the Open row reads "Choose editor…" and opens Settings ›
/// General (disabled outside a window). A path not [onDisk] disables Open and Reveal with the reason. A [line] past the
/// end of the file on disk (Story 10.40) opens the file at its start, a note under the Open row says so. Outside the
/// [workingCopy] a file's and a line's menu end with the note that the file on disk is @'s. With [onIgnore] a file's and
/// a folder's menu end with "Ignore…".
List<ZsMenuEntry> inspectorPathMenu(
  BuildContext context,
  ProjectFiles files, {
  required String path,
  required bool onDisk,
  required bool workingCopy,
  bool folder = false,
  int? line,
  VoidCallback? onIgnore,
}) {
  final AppLocalizations strings = context.l10n;
  final String absolute = files.absolute(path);
  final String? missing = onDisk ? null : strings.filesNotOnDisk(path);
  final (ZsMenuItem open, ZsMenuNote? pastEnd) = _openItem(
    context,
    strings,
    files,
    path,
    line: line,
    onDisk: onDisk,
    missing: missing,
  );
  final ZsMenuItem reveal = _revealItem(strings, files, path, missing: missing);
  ZsMenuItem copy(String label, String text, String identifier, {String? shortcut}) => ZsMenuItem(
    label: label,
    shortcut: shortcut,
    identifier: identifier,
    onSelected: () => unawaited(files.copy(text, context)),
  );
  final List<ZsMenuEntry> note = _onDiskNote(strings, workingCopy: workingCopy);
  if (line != null) {
    return <ZsMenuEntry>[
      open,
      ?pastEnd,
      const ZsMenuSeparator(),
      copy(strings.filesCopyPathLine, '$absolute:$line', 'files-copy-line'),
      copy(strings.filesCopyPath, absolute, 'files-copy-path'),
      ...note,
    ];
  }
  return <ZsMenuEntry>[
    if (!folder) open,
    reveal,
    const ZsMenuSeparator(),
    copy(strings.filesCopyPath, absolute, 'files-copy-path', shortcut: '⌘C'), // l10n-ignore: a key
    copy(strings.filesCopyRelativePath, path, 'files-copy-relative'),
    ..._ignoreEntries(strings, onIgnore),
    if (!folder) ...note,
  ];
}

/// The path menu's "Ignore…" after a separator; nothing without [onIgnore].
List<ZsMenuEntry> _ignoreEntries(AppLocalizations strings, VoidCallback? onIgnore) => <ZsMenuEntry>[
  if (onIgnore != null) ...<ZsMenuEntry>[
    const ZsMenuSeparator(),
    ZsMenuItem(label: strings.filesIgnore, identifier: 'files-ignore', onSelected: onIgnore),
  ],
];

/// The path menu's last note, that the file on disk is @'s; nothing in the [workingCopy].
List<ZsMenuEntry> _onDiskNote(AppLocalizations strings, {required bool workingCopy}) => <ZsMenuEntry>[
  if (!workingCopy) ...<ZsMenuEntry>[const ZsMenuSeparator(), ZsMenuNote(strings.filesOnDiskNote)],
];

/// The path menu's Open row of [path] in [files]' editor and its note past the end of the file; "Choose editor…"
/// without an editor.
(ZsMenuItem, ZsMenuNote?) _openItem(
  BuildContext context,
  AppLocalizations strings,
  ProjectFiles files,
  String path, {
  required int? line,
  required bool onDisk,
  required String? missing,
}) => switch (files.editor) {
  null => (_chooseEditorItem(context, strings), null),
  final String editor => _openInEditorItem(
    strings,
    files,
    editor,
    path: path,
    line: line,
    onDisk: onDisk,
    missing: missing,
  ),
};

/// The path menu's Open row without an editor: "Choose editor…" opens Settings › General (disabled outside a window).
ZsMenuItem _chooseEditorItem(BuildContext context, AppLocalizations strings) {
  final AppWindowActions? windows = AppWindowActionsScope.maybeOf(context);
  return ZsMenuItem(
    label: strings.filesChooseEditor,
    cmd: strings.filesChooseEditorHint,
    identifier: 'files-open',
    enabled: windows != null,
    onSelected: windows == null ? null : () => unawaited(windows.openSettings(target: SettingsTarget.general)),
  );
}

/// The path menu's Open row of [path] in [editor], at [line] when given, and the note when [line] is past the end of
/// the file on disk; [missing] says why a path not [onDisk] cannot open.
(ZsMenuItem, ZsMenuNote?) _openInEditorItem(
  AppLocalizations strings,
  ProjectFiles files,
  String editor, {
  required String path,
  required int? line,
  required bool onDisk,
  required String? missing,
}) {
  final String name = switch (editor) {
    'idea' => 'IntelliJ IDEA', // l10n-ignore: a product name
    'code' => 'VS Code', // l10n-ignore: a product name
    'zed' => 'Zed', // l10n-ignore: a product name
    _ => strings.filesEditorCustom,
  };
  // A line the file on disk lacks (it is @'s, a later change moved its lines) opens the file at its start.
  final int? lines = line != null && onDisk ? files.lineCount(path) : null;
  // A removed last line stands right after the file's end (`diffNewLineAt`): it opens at the last line.
  final bool atEnd = line != null && lines != null && lines > 0 && line == lines + 1;
  final bool beyond = !atEnd && line != null && lines != null && line > lines;
  final int? at = beyond ? null : (atEnd ? lines : line);
  final String? hint = editorHint(editor, line: at);
  final open = ZsMenuItem(
    label: at == null ? strings.filesOpenIn(name) : strings.filesOpenInAtLine(name, at),
    cmd: hint,
    identifier: 'files-open',
    enabled: missing == null && hint != null,
    tooltip: missing,
    onSelected: () => unawaited(files.openInEditor(path, line: at)),
  );
  return (open, beyond ? ZsMenuNote(strings.filesLinePastEnd(line)) : null);
}

/// The path menu's Reveal in Finder row of [path]; [missing] says why a path not on disk cannot be revealed.
ZsMenuItem _revealItem(AppLocalizations strings, ProjectFiles files, String path, {required String? missing}) =>
    ZsMenuItem(
      label: strings.filesReveal,
      cmd: 'open -R', // l10n-ignore: the command
      identifier: 'files-reveal',
      enabled: missing == null,
      tooltip: missing,
      onSelected: () => unawaited(files.reveal(path)),
    );

/// [kind]'s status letter, as a dragged file's ghost shows it (Story 10.27).
String _statusLetter(FileChangeKind kind) => switch (kind) {
  FileChangeKind.added => 'A', // l10n-ignore: jj's status letter
  FileChangeKind.modified => 'M', // l10n-ignore: jj's status letter
  FileChangeKind.removed => 'D', // l10n-ignore: jj's status letter
  FileChangeKind.renamed => 'R', // l10n-ignore: jj's status letter
  FileChangeKind.copied => 'C', // l10n-ignore: jj's status letter
};

/// A flag's look (DS components/graph/Flag.jsx; graph.css:60-62).
enum _FlagKind { neutral, workingCopy, warn }

/// A status pill in the header (DS components/graph/Flag): 20 high, padding 0 8, `--radius-pill`, 500 `--fs-sm`;
/// neutral `--fl-hover` / `--text-dim`, @ `--co` / `--co-ink` 600, warn `--warn-bg` / `--warn`. The icon slot takes a
/// widget (the hatch swatch).
class _Flag extends StatelessWidget {
  const _Flag({required this.label, this.kind = _FlagKind.neutral, this.icon, this.tooltip});

  final String label;
  final _FlagKind kind;
  final Widget? icon;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final (Color fill, Color ink) = switch (kind) {
      _FlagKind.neutral => (colors.flHover, colors.textDim),
      _FlagKind.workingCopy => (colors.co, colors.coInk),
      _FlagKind.warn => (colors.warnBg, colors.warn),
    };
    final FontWeight weight = kind == _FlagKind.workingCopy ? FontWeight.w600 : FontWeight.w500;
    final Widget pill = Container(
      height: 20,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: fill, borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusPill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: <Widget>[
          ?icon,
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ZsType.control.copyWith(
                fontSize: ZsType.fsSm,
                fontWeight: weight,
                fontVariations: <FontVariation>[FontVariation.weight(weight.value.toDouble())],
                color: ink,
              ),
            ),
          ),
        ],
      ),
    );
    final String? tooltip = this.tooltip;
    return tooltip == null ? pill : ZsTooltip(message: tooltip, child: pill);
  }
}

/// An id that copies itself: the short [id], which VoiceOver reads as [label], and a [subscript] (`jj` / `git`) lowered
/// in `--text-faint`. "Click to copy" over the full id is its tooltip; a click writes [full] to the clipboard and shows
/// "Copied" briefly; a failed write opens a popover with [full] as selectable text until a tap outside or Esc. A Tab
/// stop: ↩ / Space copy too, and the result is announced.
// WHY: Flutter needs a State for the bubble's AnimationController (vsync) and the id's and popover's FocusNodes.
// ignore: extra_lints/avoid_stateful_widget
class _CopyId extends StatefulWidget {
  const _CopyId({
    required this.id,
    required this.label,
    required this.full,
    required this.subscript,
    required this.identifier,
    super.key,
  });

  /// How long "Copied" shows.
  static const _copiedFor = Duration(milliseconds: 1300);

  final TextSpan id;
  final String label;
  final String full;
  final String subscript;
  final String identifier;

  @override
  State<_CopyId> createState() => _CopyIdState();
}

class _CopyIdState extends State<_CopyId> with SingleTickerProviderStateMixin {
  late final _id = _CopyIdController(vsync: this);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ZsMotion motion = ZsMotion.of(context);
    _id.fade
      ..duration = motion.durHover
      ..reverseDuration = motion.durExit;
  }

  @override
  void dispose() {
    _id.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final String full = widget.full;
    final AppLocalizations l10n = context.l10n;
    final Widget text = _CopyIdText(id: widget.id, subscript: widget.subscript);
    return OverlayPortal(
      controller: _id.failed,
      overlayChildBuilder: (context) => _CopyIdPopover(controller: _id, full: full, identifier: widget.identifier),
      child: OverlayPortal(
        controller: _id.copied,
        overlayChildBuilder: (context) => _CopyIdBelow(
          link: _id.link,
          child: IgnorePointer(
            child: ZsTooltipBubble(animation: _id.fade, message: context.l10n.inspectorIdCopied),
          ),
        ),
        child: CompositedTransformTarget(
          link: _id.link,
          child: ZsTooltip(
            message: l10n.inspectorCopyId,
            cmd: full,
            child: ZsControlCore(
              identifier: widget.identifier,
              focusNode: _id.idFocus,
              onActivate: () => _id.copy(
                full,
                warmFor: ZsMotion.of(context).durTooltipWarm,
                copiedText: l10n.inspectorIdCopied,
                failedText: l10n.inspectorIdCopyFailed,
                view: View.of(context),
                direction: Directionality.of(context),
              ),
              cursor: SystemMouseCursors.click,
              ring: ZsRingPlacement.outside,
              ringRadius: 3,
              semantics: SemanticsProperties(button: true, label: widget.label, hint: l10n.inspectorCopyIdHint),
              builder: (context, status) => text,
            ),
          ),
        ),
      ),
    );
  }
}

/// A copy id's text: [id], then [subscript] lowered in `--text-faint`.
class _CopyIdText extends StatelessWidget {
  const _CopyIdText({required this.id, required this.subscript});

  final TextSpan id;
  final String subscript;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: <InlineSpan>[
        id,
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: Transform.translate(
            offset: const Offset(1, 3),
            child: Text(
              subscript,
              style: ZsType.id.copyWith(fontSize: ZsType.fs2xs, color: ZsColors.of(context).textFaint),
            ),
          ),
        ),
      ],
    ),
    // The line's own style, so that the subscript sits on the id's baseline.
    style: id.style,
    maxLines: 1,
    softWrap: false,
  );
}

/// What a copy id does beside showing itself: the copy, the "Copied" bubble with its fade and timer, the failure
/// popover and the focus.
class _CopyIdController {
  _CopyIdController({required TickerProvider vsync}) : fade = AnimationController(vsync: vsync);

  final link = LayerLink();
  final copied = OverlayPortalController();
  final failed = OverlayPortalController();
  final AnimationController fade;
  final popoverFocus = FocusNode(debugLabel: 'copy id popover');
  final idFocus = FocusNode(debugLabel: 'copy id');
  Timer? _timer;
  var _disposed = false;

  /// Copies [full]; "Copied" starts the tooltips' warm window of [warmFor] as it leaves. [copiedText] or [failedText]
  /// is announced on [view] in [direction]. Without [bubble] the caller shows "Copied" itself (the parent peek's
  /// button); the failure popover opens either way. True when the write succeeded.
  Future<bool> copy(
    String full, {
    required Duration warmFor,
    required String copiedText,
    required String failedText,
    required FlutterView view,
    required TextDirection direction,
    bool bubble = true,
  }) async {
    try {
      await Clipboard.setData(ClipboardData(text: full));
    } on Exception {
      if (!_disposed) {
        // The parent peek's copy has no bubble, so its portal may be unattached: hide only what shows.
        if (copied.isShowing) {
          copied.hide();
        }
        failed.show();
        _announce(failedText, view, direction);
        // Take focus even from a focused graph, so Esc reaches the popover first.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!_disposed && failed.isShowing) {
            popoverFocus.requestFocus();
          }
        });
      }
      return false;
    }
    if (_disposed) {
      return true;
    }
    failed.hide();
    if (!bubble) {
      _announce(copiedText, view, direction);
      return true;
    }
    _timer?.cancel();
    copied.show();
    _announce(copiedText, view, direction);
    fade.forward(from: 0);
    _timer = Timer(_CopyId._copiedFor, () async {
      ZsTooltip.markClosed(warmFor);
      await fade.reverse();
      if (!_disposed) {
        copied.hide();
      }
    });
    return true;
  }

  /// Esc in the popover closes it.
  KeyEventResult popoverKey(FocusNode node, KeyEvent event) {
    if (event is KeyDownEvent && event.logicalKey == LogicalKeyboardKey.escape) {
      failed.hide();
      // Focus goes back to the id, not into the void the popover leaves.
      idFocus.requestFocus();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    fade.dispose();
    popoverFocus.dispose();
    idFocus.dispose();
  }

  /// The bubble and the popover are overlays outside the id's node: VoiceOver hears them only announced.
  void _announce(String message, FlutterView view, TextDirection direction) =>
      unawaited(SemanticsService.sendAnnouncement(view, message, direction));
}

/// [child] under the id that [link] follows.
class _CopyIdBelow extends StatelessWidget {
  const _CopyIdBelow({required this.link, required this.child});

  final LayerLink link;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    top: 0,
    child: CompositedTransformFollower(
      link: link,
      targetAnchor: Alignment.bottomLeft,
      offset: const Offset(0, 8),
      child: child,
    ),
  );
}

/// The popover a failed copy opens: the [full] id as selectable text.
class _CopyIdPopover extends StatelessWidget {
  const _CopyIdPopover({required this.controller, required this.full, required this.identifier});

  final _CopyIdController controller;
  final String full;
  final String? identifier;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return _CopyIdBelow(
      link: controller.link,
      child: TapRegion(
        onTapOutside: (_) => controller.failed.hide(),
        child: Focus(
          focusNode: controller.popoverFocus,
          onKeyEvent: controller.popoverKey,
          child: ZsMenuMaterial(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Semantics(
              identifier: '$identifier-popover',
              child: SelectionArea(
                child: Text(full, style: ZsType.id.copyWith(color: colors.text)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The header (DS kit.css:91-94): padding 14 12 0 20, gap 10, at least 42 high.
class _Header extends StatelessWidget {
  const _Header({
    required this.data,
    required this.layout,
    required this.node,
    required this.entry,
    required this.onClose,
  });

  final GraphCardData data;
  final GraphLayout layout;
  final int node;
  final ShowEntry? entry;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final GraphCommitContent? content = data.content;
    final bool conflict = (content?.conflict ?? false) || entry?.change.conflict == ConflictState.conflicted;
    final bool empty = content?.empty ?? (entry != null && entry!.fileChanges.isEmpty && !data.merge);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 42),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
        child: Row(
          spacing: 10,
          children: <Widget>[
            _HeaderIds(data: data, commit: layout.commitIdOf(node)),
            Expanded(
              child: _HeaderFlags(data: data, layout: layout, empty: empty, conflict: conflict),
            ),
            ZsIconButton(
              icon: ZI.close,
              label: context.l10n.inspectorClose,
              size: ZsIconButtonSize.sm,
              identifier: 'inspector-close',
              onPressed: onClose,
            ),
          ],
        ),
      ),
    );
  }
}

/// [commit] cut to max([prefix], 8) characters in [style], its unique prefix in weight 600 and [strong].
TextSpan _commitIdSpan(String commit, int prefix, TextStyle style, {required Color strong}) {
  final int shown = math.min(commit.length, math.max(prefix, 8));
  final int bold = math.min(prefix, shown);
  return TextSpan(
    style: style,
    children: <InlineSpan>[
      if (bold > 0)
        TextSpan(
          text: commit.substring(0, bold), // change-id-ignore: a commit id.
          style: style.copyWith(
            fontWeight: FontWeight.w600,
            fontVariations: const <FontVariation>[FontVariation.weight(600)],
            color: strong,
          ),
        ),
      TextSpan(text: commit.substring(bold, shown)),
    ],
  );
}

/// The header's short change id of [data] and [commit] id as the card's (max(prefix, 8)), each copying its full id.
class _HeaderIds extends StatelessWidget {
  const _HeaderIds({required this.data, required this.commit});

  final GraphCardData data;
  final String commit;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle idStyle = ZsType.id.copyWith(fontSize: ZsType.fsMd, color: colors.textFaint);
    final ZsChangeId id = data.id;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: <Widget>[
        _CopyId(
          key: const ValueKey<String>('inspector-id'),
          id: id.span(idStyle, strong: colors.text),
          label: id.short(),
          full: id.full,
          subscript: 'jj', // l10n-ignore: the tool's name
          identifier: 'inspector-change-id',
        ),
        _CopyId(
          key: const ValueKey<String>('inspector-commit-id'),
          id: _commitIdSpan(commit, data.commitPrefixLength, idStyle, strong: colors.text),
          label: commit,
          full: commit,
          subscript: 'git', // l10n-ignore: the tool's name
          identifier: 'inspector-commit-id',
        ),
      ],
    );
  }
}

/// The header's flags of [data] in [layout]: working copy, immutable, [empty], merge and [conflict].
class _HeaderFlags extends StatelessWidget {
  const _HeaderFlags({required this.data, required this.layout, required this.empty, required this.conflict});

  final GraphCardData data;
  final GraphLayout layout;
  final bool empty;
  final bool conflict;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: <Widget>[
        if (data.isWorkingCopy) _Flag(label: strings.inspectorFlagWorkingCopy, kind: _FlagKind.workingCopy),
        if (data.immutable && !data.isRoot)
          // The tooltip names the reason once the scope answers it.
          ImmutableReasonBuilder(
            operationId: layout.operationId,
            commitId: data.commitId,
            builder: (context, reason) => _Flag(
              label: strings.inspectorFlagImmutable,
              icon: const HatchSwatch(),
              tooltip: reason == null ? strings.inspectorFlagImmutable : strings.inspectorFlagImmutableReason(reason),
            ),
          ),
        if (empty) _Flag(label: strings.inspectorFlagEmpty),
        if (data.merge) _Flag(label: strings.inspectorFlagMerge),
        if (conflict)
          _Flag(
            label: strings.inspectorFlagConflict,
            kind: _FlagKind.warn,
            icon: ZanshinIcon(ZI.conflict, size: ZsIconSize.sm, color: colors.conflict),
          ),
      ],
    );
  }
}

/// Whether the primary focus is in a text field.
bool _typing() {
  final BuildContext? context = FocusManager.instance.primaryFocus?.context;
  return context != null &&
      (context.widget is EditableText || context.findAncestorWidgetOfExactType<EditableText>() != null);
}

/// The title (DS kit.css:98-105): margin 8 12 0, padding 4 8 6, radius 10; on a mutable change a control whose hover
/// and focus show `--fl-hover` and the pen.
class _Title extends StatelessWidget {
  const _Title({required this.model, required this.data, required this.entry});

  final InspectorViewModel model;
  final GraphCardData data;
  final ShowEntry? entry;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final ({String subject, String body})? texts = _texts(data, entry);
    final bool mutable = !data.immutable;
    final bool undescribed = texts != null && texts.subject.isEmpty;
    final String subject = !undescribed
        ? texts?.subject ?? ''
        : mutable
        ? strings.inspectorDescribePlaceholder
        : strings.inspectorNoDescription;
    final TextStyle style = undescribed
        ? ZsType.inspectorTitle.copyWith(
            fontWeight: FontWeight.w500,
            fontVariations: const <FontVariation>[FontVariation.weight(500)],
            fontStyle: FontStyle.italic,
            color: colors.textDim,
          )
        : ZsType.inspectorTitle.copyWith(color: colors.text);
    const padding = EdgeInsets.fromLTRB(8, 4, 8, 6);
    const margin = EdgeInsets.fromLTRB(12, 8, 12, 0);
    if (!mutable) {
      return Padding(
        padding: margin,
        child: Padding(
          padding: padding,
          child: _TitleContent(subject: subject, style: style, body: texts?.body, changeKey: data.key, pen: false),
        ),
      );
    }
    // Not graphBlockedReason: while an action runs the form may open, only its Save waits.
    final GraphViewModel graph = model.graph;
    final String? reason = graph.stale != null
        ? strings.staleTitle
        : graph.error != null
        ? strings.graphLoadFailed
        : null;
    return Padding(
      padding: margin,
      child: _EditableTitle(
        model: model,
        changeKey: data.key,
        ready: entry != null && reason == null,
        reason: reason,
        subject: subject,
        style: style,
        body: texts?.body,
        padding: padding,
      ),
    );
  }
}

/// A mutable change's title: a control that opens [model]'s describe form of [changeKey] while [ready] (else off for
/// [reason]); hover and focus show `--fl-hover` and the pen around [subject] in [style] over [body], inside [padding].
class _EditableTitle extends StatelessWidget {
  const _EditableTitle({
    required this.model,
    required this.changeKey,
    required this.ready,
    required this.reason,
    required this.subject,
    required this.style,
    required this.body,
    required this.padding,
  });

  final InspectorViewModel model;
  final String changeKey;
  final bool ready;
  final String? reason;
  final String subject;
  final TextStyle style;
  final String? body;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return ZsControlCore(
      identifier: 'inspector-title',
      enabled: ready,
      disabledReason: reason,
      dimWhenDisabled: false,
      onActivate: () => model.openForm(changeKey),
      ring: ZsRingPlacement.inside,
      ringRadius: 10,
      semantics: SemanticsProperties(
        button: true,
        // While the description loads the subject is empty.
        label: subject.isEmpty ? strings.inspectorDescribePlaceholder : subject,
        hint: strings.inspectorDescribeHint,
      ),
      builder: (context, status) {
        final bool lit = ready && (status.hovered || status.focusVisible);
        return AnimatedContainer(
          duration: ZsMotion.of(context).durHover,
          padding: padding,
          decoration: BoxDecoration(
            color: lit ? colors.flHover : colors.flHover.withValues(alpha: 0),
            borderRadius: BorderRadius.circular(10),
          ),
          child: _TitleContent(subject: subject, style: style, body: body, changeKey: changeKey, pen: lit),
        );
      },
    );
  }
}

/// The title's [subject] in [style], with the pen while [pen], over the description [body] of the change [changeKey].
class _TitleContent extends StatelessWidget {
  const _TitleContent({
    required this.subject,
    required this.style,
    required this.body,
    required this.changeKey,
    required this.pen,
  });

  final String subject;
  final TextStyle style;
  final String? body;
  final String changeKey;
  final bool pen;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final String? body = this.body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text.rich(
          TextSpan(
            style: style,
            children: <InlineSpan>[
              TextSpan(text: subject),
              if (pen)
                WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ZanshinIcon(ZI.describe, size: ZsIconSize.sm, color: colors.textFaint),
                  ),
                ),
            ],
          ),
        ),
        if (body != null && body.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            // Keyed by the change: another selection starts closed.
            child: _Description(
              key: ValueKey<String>(changeKey),
              text: body,
              style: ZsType.body.copyWith(color: colors.textMuted),
            ),
          ),
      ],
    );
  }
}

/// The description body under the subject (Story 10.38; design inspector-study.css:60-63): at most 3 lines, then
/// "Show more" (12 px, weight 500, `--accent`) under it while it is cut; open, all of it and "Show less". The button
/// is its own control, so it never opens the describe form around it.
// WHY: "Show more" starts closed whenever this element is replaced: another change, the describe form shown, the entry
// gone, an empty body, the title switching between its plain and its editable branch. Only this element sees all of
// that; a reset by the parent would only approximate it.
// ignore: extra_lints/avoid_stateful_widget
class _Description extends StatefulWidget {
  const _Description({required this.text, required this.style, super.key});

  final String text;
  final TextStyle style;

  @override
  State<_Description> createState() => _DescriptionState();
}

class _DescriptionState extends State<_Description> {
  static const _lines = 3;

  var _open = false;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: widget.text, style: DefaultTextStyle.of(context).style.merge(widget.style)),
          maxLines: _lines,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.maybeTextScalerOf(context) ?? TextScaler.noScaling,
        )..layout(maxWidth: constraints.maxWidth);
        final bool cut = painter.didExceedMaxLines;
        painter.dispose();
        final String label = _open ? strings.inspectorShowLess : strings.inspectorShowMore;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              widget.text,
              maxLines: _open ? null : _lines,
              overflow: _open ? null : TextOverflow.ellipsis,
              style: widget.style,
            ),
            if (cut)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: ZsControlCore(
                  identifier: 'inspector-description-more',
                  onActivate: () => setState(() => _open = !_open),
                  ring: ZsRingPlacement.inside,
                  ringRadius: 5,
                  semantics: SemanticsProperties(button: true, label: label),
                  builder: (context, status) => Text(
                    label,
                    style: ZsType.secondary.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      fontVariations: const <FontVariation>[FontVariation.weight(500)],
                      color: colors.accent,
                      decoration: status.hovered ? TextDecoration.underline : TextDecoration.none,
                      decorationColor: colors.accent,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The describe form (DS inspector.jsx:11-38; kit.css:125-128): margin 8 12 0, padding 10, radius 12, `--fl-hover`,
/// gap 8; Summary (lg) and Details (multiline) 6 apart; the footer the command, Cancel and the gold Save.
// WHY: Flutter needs a State for the Summary and Details text controllers and the Summary's FocusNode.
// ignore: extra_lints/avoid_stateful_widget
class _DescribeForm extends StatefulWidget {
  const _DescribeForm({
    required this.model,
    required this.changeKey,
    required this.shortId,
    required this.initial,
    required this.blocked,
    required this.onClosed,
    this.squashCommand,
    super.key,
  });

  final InspectorViewModel model;
  final String changeKey;

  /// The change's short id, which the shown command names; the sent action keeps [changeKey].
  final String shortId;

  /// The fields' text: the kept draft, else the description; in squash mode the text the model holds. An untouched
  /// describe form and a squash form follow it.
  final InspectorDraft initial;

  /// Why Save is disabled.
  final String? blocked;

  /// In squash mode (Story 10.25) the command shown — `jj squash -r <id>`, where the CLI opens its editor — and the
  /// form saves the edited combined description through [InspectorViewModel.saveSquash]; null: describe.
  final String? squashCommand;

  /// Runs after the form closed itself.
  final VoidCallback onClosed;

  @override
  State<_DescribeForm> createState() => _DescribeFormState();
}

class _DescribeFormState extends State<_DescribeForm> {
  late final _form = _DescribeController(widget.initial);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(_form.focusSummary);
  }

  @override
  void didUpdateWidget(_DescribeForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Every edit reaches the model at once, so an edited form never differs from it and keeps its text under the hint.
    // An untouched describe form follows the description, or the kept draft that moved to its card; a squash form the
    // combined description after the squash was asked again or "Load new".
    if (widget.initial != _form.draft) {
      _form.load(widget.initial);
    }
  }

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _form,
    builder: (context, _) => _DescribeBody(
      form: _form,
      model: widget.model,
      changeKey: widget.changeKey,
      shortId: widget.shortId,
      blocked: widget.blocked,
      squashCommand: widget.squashCommand,
      onClosed: widget.onClosed,
    ),
  );
}

/// What the describe form does beside showing itself: the fields' text and focus, the draft, Save and Cancel. It
/// notifies where the form used to rebuild.
class _DescribeController extends ChangeNotifier {
  _DescribeController(InspectorDraft initial)
    : summary = ZsTextEditingController(text: initial.summary),
      details = ZsTextEditingController(text: initial.details);

  /// The Summary field's text.
  final ZsTextEditingController summary;

  /// The Details field's text.
  final ZsTextEditingController details;

  /// The Summary field's focus.
  final summaryFocus = FocusNode(debugLabel: 'describe summary');

  var _disposed = false;

  InspectorDraft get draft => (summary: summary.text, details: details.text);

  /// Puts [draft] into the fields.
  void load(InspectorDraft draft) {
    summary.text = draft.summary;
    details.text = draft.details;
  }

  /// After the form's first frame: Summary takes focus with its text selected.
  void focusSummary(Duration _) {
    if (!_disposed) {
      summaryFocus.requestFocus();
      summary.selection = TextSelection(baseOffset: 0, extentOffset: summary.text.length);
    }
  }

  /// A field changed: the text goes to [model] under [key], as the [squash] form's or as a describe draft.
  void changed(InspectorViewModel model, String key, {required bool squash}) {
    if (squash) {
      model.updateSquash(key, draft);
    } else {
      model.updateDraft(key, draft);
    }
    notifyListeners();
  }

  /// Saves [key]'s description in [model], or the [squash]'s combined one, unless [blocked]; [onClosed] runs once the
  /// save closed the form.
  void save(
    InspectorViewModel model,
    String key, {
    required bool squash,
    required String? blocked,
    required VoidCallback onClosed,
  }) {
    if (blocked != null || !model.graph.hasActions) {
      return;
    }
    if (squash) {
      unawaited(
        model.saveSquash(key).then((_) {
          if (model.squashFormOf(key) == null) {
            onClosed();
          }
        }),
      );
      return;
    }
    unawaited(
      model.save(key, draft).then((_) {
        if (!model.isOpen(key)) {
          onClosed();
        }
      }),
    );
  }

  /// Closes [key]'s form in [model], or the [squash] form, then runs [onClosed].
  void cancel(InspectorViewModel model, String key, {required bool squash, required VoidCallback onClosed}) {
    if (squash) {
      model.closeSquash();
    } else {
      model.closeForm(key);
    }
    onClosed();
  }

  @override
  void dispose() {
    _disposed = true;
    summary.dispose();
    details.dispose();
    summaryFocus.dispose();
    super.dispose();
  }
}

/// The describe form's content for the [form] controller. Save (Squash in squash mode) is the default: ↩ runs it
/// wherever the focus is in the form, Cancel and Load new included, and nothing while Save is off; ⌘↩ saves too.
class _DescribeBody extends StatelessWidget {
  const _DescribeBody({
    required this.form,
    required this.model,
    required this.changeKey,
    required this.shortId,
    required this.blocked,
    required this.squashCommand,
    required this.onClosed,
  });

  final _DescribeController form;
  final InspectorViewModel model;
  final String changeKey;
  final String shortId;
  final String? blocked;
  final String? squashCommand;
  final VoidCallback onClosed;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final squash = squashCommand != null;
    void save() => form.save(model, changeKey, squash: squash, blocked: blocked, onClosed: onClosed);
    final VoidCallback? saveIfOn = blocked == null && model.graph.hasActions ? save : null;
    final String command =
        squashCommand ?? GraphDescribe.fromParagraphs(shortId, InspectorViewModel.paragraphsOf(form.draft)).command;
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): save,
        const SingleActivator(LogicalKeyboardKey.numpadEnter, meta: true): save,
      },
      child: ZsDefaultButtonScope(
        onDefault: saveIfOn,
        child: Container(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: colors.flHover, borderRadius: BorderRadius.circular(12)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: <Widget>[
              _DescribeFields(form: form, model: model, changeKey: changeKey, squash: squash, onSave: save),
              if (squash ? model.combinedMeanwhile(changeKey) : model.describedMeanwhile(changeKey))
                _DescriptionChangedHint(
                  identifier: 'inspector-load-new',
                  onLoad: () => squash ? model.loadNewCombined(changeKey) : model.loadNewDescription(changeKey),
                ),
              _DescribeActions(
                form: form,
                model: model,
                changeKey: changeKey,
                squash: squash,
                blocked: blocked,
                command: command,
                onClosed: onClosed,
                onSave: saveIfOn,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The hint in an edited describe form, squash form or composer whose description changed underneath it (DS Callout,
/// inline without its arrow): its sentence and "Load new" ([identifier]), whose [onLoad] puts the newest description
/// into the fields.
class _DescriptionChangedHint extends StatelessWidget {
  const _DescriptionChangedHint({required this.identifier, required this.onLoad});

  final String identifier;
  final VoidCallback onLoad;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    // A live region: a Save that only shows the hint writes nothing, and VoiceOver says why.
    return Semantics(
      liveRegion: true,
      child: ZsCallout(
        arrow: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
          child: Row(
            spacing: 8,
            children: <Widget>[
              Expanded(
                child: Text(strings.inspectorDescriptionChanged, style: ZsType.meta.copyWith(color: colors.textDim)),
              ),
              ZsButton(label: strings.inspectorLoadNewDescription, onPressed: onLoad, identifier: identifier),
            ],
          ),
        ),
      ),
    );
  }
}

/// The describe form's Summary and Details fields of [form]: a change goes to [model] under [changeKey] ([squash]
/// while it describes a squash), Return in Summary calls [onSave].
class _DescribeFields extends StatelessWidget {
  const _DescribeFields({
    required this.form,
    required this.model,
    required this.changeKey,
    required this.squash,
    required this.onSave,
  });

  final _DescribeController form;
  final InspectorViewModel model;
  final String changeKey;
  final bool squash;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: <Widget>[
        ZsTextField(
          controller: form.summary,
          focusNode: form.summaryFocus,
          size: ZsTextFieldSize.lg,
          placeholder: strings.inspectorSummary,
          label: strings.inspectorSummary,
          identifier: 'inspector-summary',
          onChanged: (_) => form.changed(model, changeKey, squash: squash),
          onSubmitted: (_) => onSave(),
        ),
        ZsTextField(
          controller: form.details,
          multiline: true,
          placeholder: strings.inspectorDetails,
          label: strings.inspectorDetails,
          identifier: 'inspector-details',
          onChanged: (_) => form.changed(model, changeKey, squash: squash),
        ),
      ],
    );
  }
}

/// The describe form's bottom row: its [command], Cancel and Save (Squash when [squash]); Save calls [onSave] and is off
/// while it is null ([blocked] says why), Cancel closes the form of [form] and calls [onClosed].
class _DescribeActions extends StatelessWidget {
  const _DescribeActions({
    required this.form,
    required this.model,
    required this.changeKey,
    required this.squash,
    required this.blocked,
    required this.command,
    required this.onClosed,
    required this.onSave,
  });

  final _DescribeController form;
  final InspectorViewModel model;
  final String changeKey;
  final bool squash;
  final String? blocked;
  final String command;
  final VoidCallback onClosed;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return Row(
      spacing: 6,
      children: <Widget>[
        Expanded(
          child: Text(
            command,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ZsType.command.copyWith(fontSize: ZsType.fsSm, color: colors.textFaint),
          ),
        ),
        ZsButton(
          label: strings.inspectorCancel,
          onPressed: () => form.cancel(model, changeKey, squash: squash, onClosed: onClosed),
          identifier: 'inspector-cancel',
        ),
        ZsTooltip(
          message: blocked ?? (squash ? strings.tipSquashWithDescription : strings.tipDescribe),
          cmd: command,
          child: ZsButton(
            label: squash ? strings.inspectorSquashConfirm : strings.inspectorSave,
            variant: ZsButtonVariant.primary,
            onPressed: onSave,
            disabledReason: blocked,
            identifier: 'inspector-save',
          ),
        ),
      ],
    );
  }
}

/// The meta line (DS kit.css:106-109): padding 4 20 0, 12.5 `--text-dim`, the parts joined by a faint "·"; the
/// parents' short ids mono in `--text-muted`, jj's unique prefix bold in `--text` as the header's. A parent in the
/// shown graph is a link with its peek (Story 10.54, [_ParentLink]); one outside it is plain text.
class _Meta extends StatelessWidget {
  const _Meta({
    required this.model,
    required this.data,
    required this.layout,
    required this.node,
    required this.entry,
    required this.nowMs,
  });

  /// The inspector's view model: the graph a parent link selects in, and the parents' menus.
  final InspectorViewModel model;
  final GraphCardData data;
  final GraphLayout layout;
  final int node;
  final ShowEntry? entry;
  final int nowMs;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final TextStyle style = ZsType.secondary.copyWith(fontSize: ZsType.fsControl, color: colors.textDim);
    final String name = _metaAuthor(data, entry);
    final int? ts = data.timestampMs;
    final List<_MetaParent> parents = data.isRoot ? const <_MetaParent>[] : _metaParents(layout, node, entry);
    final parts = <InlineSpan>[
      if (name.isNotEmpty) TextSpan(text: name),
      if (ts != null)
        TextSpan(
          text: graphRelativeDate(strings, ts, nowMs: nowMs, utcOffsetMinutes: data.utcOffsetMinutes),
          semanticsLabel: graphSpokenRelativeDate(
            strings,
            ts,
            nowMs: nowMs,
            utcOffsetMinutes: data.utcOffsetMinutes,
          ),
        ),
      if (parents.isNotEmpty)
        _metaParentsSpan(strings, parents, model: model, layout: layout, node: node, nowMs: nowMs),
    ];
    if (parts.isEmpty) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Text.rich(
        key: const ValueKey<String>('inspector-meta'),
        TextSpan(
          style: style,
          children: <InlineSpan>[
            for (var i = 0; i < parts.length; i++) ...<InlineSpan>[
              if (i > 0)
                TextSpan(
                  text: '  ·  ',
                  style: TextStyle(color: colors.textFaint),
                ), // l10n-ignore: separator
              parts[i],
            ],
          ],
        ),
      ),
    );
  }
}

/// The meta line's author of [data]: [entry]'s from `show`, else the graph's; the name, else the email.
String _metaAuthor(GraphCardData data, ShowEntry? entry) {
  final Signature? author = entry?.change.author;
  final GraphCommitContent? content = data.content;
  final (String authorName, String authorEmail) = switch (author) {
    final Signature a => (a.name.trim(), a.email.trim()),
    null => content == null ? ('', '') : (content.authorName.trim(), content.authorEmail.trim()),
  };
  return authorName.isNotEmpty ? authorName : authorEmail;
}

/// The meta line's [parents] of [node] in [layout]: a link with its peek for one in the layout, plain text for one
/// outside it; [model] and [nowMs] as for [_ParentLink].
InlineSpan _metaParentsSpan(
  AppLocalizations strings,
  List<_MetaParent> parents, {
  required InspectorViewModel model,
  required GraphLayout layout,
  required int node,
  required int nowMs,
}) => TextSpan(
  children: <InlineSpan>[
    TextSpan(text: '${strings.inspectorParents(parents.length)} '),
    for (var i = 0; i < parents.length; i++) ...<InlineSpan>[
      if (i > 0) const TextSpan(text: ' + '), // l10n-ignore: a symbol joining the parents
      WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: switch (parents[i].key) {
          final String key => _ParentLink(
            model: model,
            layout: layout,
            node: node,
            parentKey: key,
            id: parents[i].id,
            nowMs: nowMs,
            identifier: 'inspector-parent-$i',
          ),
          null => _AbsentParent(model: model, id: parents[i].id, identifier: 'inspector-parent-$i'),
        },
      ),
    ],
  ],
);

/// The description split for the title: the subject and the rest; null while unknown. Before `show` answers, the
/// graph's copy of the description, so the title does not grow when the entry arrives.
({String subject, String body})? _texts(GraphCardData data, ShowEntry? entry) {
  final GraphCommitContent? content = data.content;
  final String? description = entry?.change.description ?? content?.description;
  if (description == null) {
    return null;
  }
  if (entry == null && description.isEmpty) {
    // A graph that carries only subjects.
    return (subject: content!.subject, body: '');
  }
  final InspectorDraft parts = InspectorViewModel.draftFrom(description);
  return (subject: parts.summary, body: parts.details);
}

/// A parent's change id and its layout key (null outside the layout).
typedef _MetaParent = ({ZsChangeId id, String? key});

_MetaParent _parentInLayout(GraphLayout layout, int parent) =>
    (id: graphChangeId(layout, parent), key: layout.keyOf(parent));

/// [node]'s parents: [entry]'s from `show` while it is of [node]'s commit, else the layout's direct parents (the stale
/// state, or a rewrite whose re-read is pending).
List<_MetaParent> _metaParents(GraphLayout layout, int node, ShowEntry? entry) {
  final Change? change = entry?.change;
  // An entry of an older commit (an operation rewrote it, the re-read is pending) names parent commits that are gone.
  if (change != null && change.commitId == layout.commitIdOf(node)) {
    final List<ZsChangeId> ids = change.shownParents;
    // A parent's change id may name another commit of its change; its commit id names exactly the parent.
    return <_MetaParent>[
      for (var i = 0; i < ids.length; i++)
        switch (layout.indexOfCommitId(change.parentCommitIds[i])) {
          final int parent => _parentInLayout(layout, parent),
          null => (id: ids[i], key: null),
        },
    ];
  }
  final ({int start, int end}) edges = layout.parentEdges(node);
  return <_MetaParent>[
    for (var e = edges.start; e < edges.end; e++)
      if (layout.kindOf(e) == GraphEdgeKind.direct) _parentInLayout(layout, layout.parentOf(e)),
  ];
}

/// A parent outside the shown graph: its short id in `--text-muted` with "Parent ‹id› is not in the shown graph" as
/// tooltip, no link and no peek; a right-click, the keyboard's right-click or VoiceOver's "Show menu" offers only Copy
/// change id.
class _AbsentParent extends StatelessWidget {
  const _AbsentParent({required this.model, required this.id, required this.identifier});

  final InspectorViewModel model;
  final ZsChangeId id;
  final String identifier;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final String short = id.short();
    return ZsMenuAnchor(
      controller: model.chipMenu('parent:$identifier'),
      entries: <ZsMenuEntry>[
        ZsMenuItem(
          label: strings.inspectorParentCopy,
          identifier: 'inspector-parent-menu-copy',
          onSelected: () => _copyFromMenu(context, id.full),
        ),
      ],
      semanticLabel: short,
      identifier: '$identifier-menu',
      builder: (context, menu) => _MenuTabStop(
        menu: menu,
        ringRadius: 3,
        child: GestureDetector(
          onSecondaryTapUp: (details) => menu.open(position: details.localPosition),
          child: ZsTooltip(
            message: strings.inspectorParentAbsent(short),
            changeId: id,
            child: ZsChangeIdText(
              id,
              key: ValueKey<String>(identifier),
              style: ZsType.id.copyWith(color: ZsColors.of(context).textMuted),
            ),
          ),
        ),
      ),
    );
  }
}

/// How long the parent peek stays after the pointer and focus left both the id and the peek (Story 10.54; the
/// story's figure: `ZsMotion` has no 150 ms close token).
const _parentPeekClose = Duration(milliseconds: 150);

/// A parent in the shown graph as a link (Story 10.54; DS ChangeId link, graph/graph.css `.zs-cid.is-link`;
/// design/parent-peek-study.{jsx,css}): the short id mono in `--text-muted` with a dotted `--text-faint` (70 %)
/// underline, jj's prefix bold in `--text`; while hovered, keyboard-focused or while its peek is open the underline is
/// solid `--accent` and the id `--text`.
///
/// A click, ↩ or Space selects the parent ([GraphViewModel.goTo]: select, reveal, pulse, open a folded stack) and
/// closes the peek. Resting on the id, or keyboard focus landing on it, opens the card peek ([GraphPeek]) of the parent
/// after `--delay-peek`: a 2-line description, the distance line and Copy change id · Select parent in the hint's
/// place. A right-click offers Copy change id and Select parent. A Tab stop: VoiceOver reads "Parent ‹id›, ‹subject›.
/// Press to select it."; Tab goes on into the peek's buttons.
// WHY: Flutter needs a State for the peek's fade and the copy's AnimationControllers (vsync) and the link's focus nodes.
// ignore: extra_lints/avoid_stateful_widget
class _ParentLink extends StatefulWidget {
  const _ParentLink({
    required this.model,
    required this.layout,
    required this.node,
    required this.parentKey,
    required this.id,
    required this.nowMs,
    required this.identifier,
  });

  final InspectorViewModel model;
  final GraphLayout layout;

  /// The change the inspector shows.
  final int node;

  /// The parent's layout key.
  final String parentKey;
  final ZsChangeId id;
  final int nowMs;
  final String identifier;

  @override
  State<_ParentLink> createState() => _ParentLinkState();
}

class _ParentLinkState extends State<_ParentLink> with TickerProviderStateMixin {
  late final _peek = _ParentPeekController(vsync: this);

  @override
  void initState() {
    super.initState();
    _peek.watch(widget.model.graph.drag);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _peek
      ..start(ZsMotion.of(context))
      ..need(widget.model.graph.content, widget.layout, widget.parentKey);
  }

  @override
  void didUpdateWidget(_ParentLink oldWidget) {
    super.didUpdateWidget(oldWidget);
    final GraphViewModel graph = widget.model.graph;
    _peek
      ..watch(graph.drag)
      ..need(graph.content, widget.layout, widget.parentKey);
  }

  @override
  void dispose() {
    _peek.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(<Listenable>[_peek, widget.model.graph.content]),
    builder: (context, _) => _ParentLinkBody(link: widget, peek: _peek),
  );
}

/// [link]'s id, menu and peek.
class _ParentLinkBody extends StatelessWidget {
  const _ParentLinkBody({required this.link, required this.peek});

  final _ParentLink link;
  final _ParentPeekController peek;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final GraphViewModel graph = link.model.graph;
    final GraphLayout layout = link.layout;
    final int? parent = layout.indexOfKey(link.parentKey);
    if (parent == null) {
      return const SizedBox.shrink();
    }
    final String changeId = link.id.full;
    final _CopyIdController copyId = peek.copyId;
    void select() {
      peek.dismiss();
      graph.goTo(link.parentKey);
    }

    void copy() => unawaited(
      peek.copy(
        changeId,
        warmFor: ZsMotion.of(context).durTooltipWarm,
        copiedText: strings.inspectorIdCopied,
        failedText: strings.inspectorIdCopyFailed,
        view: View.of(context),
        direction: Directionality.of(context),
      ),
    );

    return FocusTraversalGroup(
      policy: OrderedTraversalPolicy(),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: peek.focusChanged,
        onKeyEvent: peek.onKey,
        child: OverlayPortal(
          controller: copyId.failed,
          overlayChildBuilder: (context) =>
              _CopyIdPopover(controller: copyId, full: changeId, identifier: link.identifier),
          child: OverlayPortal(
            controller: peek.portal,
            overlayChildBuilder: (overlay) => _ParentPeekLayer(
              peek: peek,
              // Read at build time: a box's size may not be read during another box's layout.
              // shortcut: the peek keeps this place while the inspector scrolls or the window resizes under it, until
              // the pointer has left the id and the peek and focus has left both (a keyboard-opened peek can stay
              // longer); follow the id at paint time if that ever shows.
              anchor: peek.anchorIn(Overlay.of(overlay).context.findRenderObject()),
              identifier: link.identifier,
              child: _ParentPeekCard(link: link, peek: peek, parent: parent, onCopy: copy, onSelect: select),
            ),
            child: _ParentLinkMenu(link: link, peek: peek, parent: parent, changeId: changeId, onSelect: select),
          ),
        ),
      ),
    );
  }
}

/// The parent link's id under its right-click menu: Copy change id ([changeId]) and Select parent.
class _ParentLinkMenu extends StatelessWidget {
  const _ParentLinkMenu({
    required this.link,
    required this.peek,
    required this.parent,
    required this.changeId,
    required this.onSelect,
  });

  final _ParentLink link;
  final _ParentPeekController peek;
  final int parent;
  final String changeId;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final String identifier = link.identifier;
    return CompositedTransformTarget(
      link: peek.copyId.link,
      child: ZsMenuAnchor(
        controller: link.model.chipMenu('parent:$identifier'),
        entries: <ZsMenuEntry>[
          ZsMenuItem(
            label: strings.inspectorParentCopy,
            identifier: 'inspector-parent-menu-copy',
            onSelected: () => _copyFromMenu(context, changeId),
          ),
          ZsMenuItem(
            label: strings.inspectorParentSelect,
            identifier: 'inspector-parent-menu-select',
            onSelected: onSelect,
          ),
        ],
        semanticLabel: link.id.short(),
        identifier: '$identifier-menu',
        onOpen: peek.menuOpened,
        onClose: peek.menuClosed,
        builder: (context, menu) => GestureDetector(
          onSecondaryTapUp: (details) => menu.open(position: details.localPosition),
          child: KeyedSubtree(
            key: peek.idKey,
            child: FocusTraversalOrder(
              order: const NumericFocusOrder(0),
              child: _ParentLinkId(link: link, peek: peek, parent: parent, onSelect: onSelect),
            ),
          ),
        ),
      ),
    );
  }
}

/// Copies [text] from a parent id's menu and announces it; a failed write copies nothing, as the chips' menus do.
void _copyFromMenu(BuildContext context, String text) => unawaited(() async {
  try {
    await Clipboard.setData(ClipboardData(text: text));
  } on PlatformException {
    return;
  }
  if (context.mounted) {
    announceCopied(context);
  }
}());

/// The parent link's id itself: the Tab stop that selects the parent, its look by its states and the peek.
class _ParentLinkId extends StatelessWidget {
  const _ParentLinkId({required this.link, required this.peek, required this.parent, required this.onSelect});

  final _ParentLink link;
  final _ParentPeekController peek;
  final int parent;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final String label = _parentLinkLabel(
      context.l10n,
      link.id.short(),
      link.model.graph.content.of(link.layout, parent)?.subject,
    );
    return ZsControlCore(
      identifier: link.identifier,
      focusNode: peek.copyId.idFocus,
      statesController: peek.states,
      onActivate: onSelect,
      cursor: SystemMouseCursors.click,
      ring: ZsRingPlacement.outside,
      ringRadius: 3,
      semantics: SemanticsProperties(button: true, label: label),
      builder: (context, status) {
        final ZsColors colors = ZsColors.of(context);
        final bool lit = status.hovered || status.focusVisible || peek.open;
        final TextStyle style = ZsType.id
            .copyWith(color: lit ? colors.text : colors.textMuted)
            .merge(linkUnderline(colors, lit: lit));
        return ZsChangeIdText(link.id, style: style);
      },
    );
  }
}

/// The parent peek's card: [GraphPeek] with two description lines, the distance line and Copy change id · Select
/// parent in the hint's place.
class _ParentPeekCard extends StatelessWidget {
  const _ParentPeekCard({
    required this.link,
    required this.peek,
    required this.parent,
    required this.onCopy,
    required this.onSelect,
  });

  final _ParentLink link;
  final _ParentPeekController peek;
  final int parent;
  final VoidCallback onCopy;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final GraphLayout layout = link.layout;
    final GraphContent content = link.model.graph.content;
    final bool copied = peek.copied;
    final String identifier = link.identifier;
    return GraphPeek(
      data: GraphCardData.of(layout, parent, content: content),
      nowMs: link.nowMs,
      operationId: layout.operationId,
      descLines: 2,
      distance: graphParentDistance(strings, layout, link.node, parent, content: content),
      actions: <Widget>[
        FocusTraversalOrder(
          order: const NumericFocusOrder(1),
          child: ZsButton(
            label: copied ? strings.inspectorIdCopied : strings.inspectorParentCopy,
            icon: copied ? ZI.check : ZI.copy,
            iconColor: copied ? ZsColors.of(context).add : null,
            onPressed: onCopy,
            identifier: '$identifier-copy',
          ),
        ),
        FocusTraversalOrder(
          order: const NumericFocusOrder(2),
          child: ZsButton(
            label: strings.inspectorParentSelect,
            icon: ZI.parent,
            onPressed: onSelect,
            identifier: '$identifier-select',
          ),
        ),
      ],
    );
  }
}

/// The parent peek in the overlay (Story 10.54): [child] placed by [_ParentPeekLayout], inside a hover region whose
/// vertical 8 px padding is the transparent bridge between id and peek, fading in on `--dur-pop`.
class _ParentPeekLayer extends StatelessWidget {
  const _ParentPeekLayer({required this.peek, required this.anchor, required this.identifier, required this.child});

  final _ParentPeekController peek;

  /// The id's rect in the overlay; null once it is gone.
  final Rect? anchor;
  final String identifier;
  final Widget child;

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: CustomSingleChildLayout(
      delegate: _ParentPeekLayout(anchor: anchor),
      child: MouseRegion(
        hitTestBehavior: HitTestBehavior.opaque,
        onEnter: peek.peekEntered,
        onExit: peek.peekExited,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: _ParentPeekLayout.bridge),
          child: FadeTransition(
            opacity: peek.fade,
            child: Semantics(container: true, identifier: '$identifier-peek', child: child),
          ),
        ),
      ),
    ),
  );
}

/// Places the parent peek against the id's rect [anchor] in the overlay (Story 10.54; design CSS `right:-14px`): its
/// right edge 14 px right of the id's right edge, below the id, above it when it does not fit below, the card clamped
/// 8 px inside the overlay. The child carries the [bridge] above and below its card.
class _ParentPeekLayout extends SingleChildLayoutDelegate {
  _ParentPeekLayout({required this.anchor});

  static const double bridge = 8;
  static const double _overhang = 14;
  static const double _inset = 8;

  final Rect? anchor;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) => BoxConstraints.loose(constraints.biggest);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final Rect? id = anchor;
    if (id == null) {
      // The id is gone (the inspector rebuilt); the peek is closing with it.
      return Offset(-childSize.width - _inset, -childSize.height - _inset);
    }
    final double x = clampDouble(
      id.right + _overhang - childSize.width,
      _inset,
      math.max(_inset, size.width - _inset - childSize.width),
    );
    final bool fitsBelow = id.bottom + childSize.height <= size.height;
    final double y = clampDouble(
      fitsBelow ? id.bottom : id.top - childSize.height,
      0,
      math.max(0, size.height - childSize.height),
    );
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_ParentPeekLayout oldDelegate) => anchor != oldDelegate.anchor;
}

/// What a parent link owns beside its widget (Story 10.54): the peek's portal, fade and timers, the id's states and
/// focus, the copy and its "Copied" state. The peek opens `--delay-peek` after the pointer rests on the id or keyboard
/// focus lands on it; it stays while the pointer is on the id or the peek or focus is on either, and closes
/// [_parentPeekClose] after both are left. It never opens while the graph drags or the id's menu is up; Esc, Select
/// and the menu close it at once, and it stays closed until the pointer and focus have left.
class _ParentPeekController extends ChangeNotifier {
  _ParentPeekController({required TickerProvider vsync})
    : fade = AnimationController(vsync: vsync),
      copyId = _CopyIdController(vsync: vsync) {
    fade.addStatusListener(_fadeStatus);
    states.addListener(_statesChanged);
  }

  /// Shows the peek.
  final portal = OverlayPortalController();

  /// The peek's fade.
  final AnimationController fade;

  /// The copy, its failure popover and the id's focus.
  final _CopyIdController copyId;

  /// The id's states: hovered and focus-visible open the peek.
  final states = WidgetStatesController();

  /// The id, for its rect.
  final GlobalKey idKey = GlobalKey(debugLabel: 'parent link');

  /// Whether the copy button reads "Copied".
  var copied = false;

  var _hovered = false;
  var _focusVisible = false;
  var _within = false;
  var _inPeek = 0;
  var _menu = false;
  var _dismissed = false;
  var _dragging = false;
  GraphDrag? _drag;
  String? _asked;
  ZsMotion _motion = ZsMotion.full;
  Timer? _timer;
  Timer? _copiedTimer;
  var _disposed = false;

  /// Whether the peek shows and is not leaving.
  bool get open => portal.isShowing && fade.status != AnimationStatus.reverse;

  bool get _opening => _hovered || _inPeek > 0 || _focusVisible;

  bool get _keep => _opening || _within;

  bool get _blocked => _menu || _dismissed || _dragging;

  /// Takes the durations of [motion].
  void start(ZsMotion motion) {
    _motion = motion;
    fade
      ..duration = motion.durPop
      ..reverseDuration = motion.durExit;
  }

  /// Follows [drag]: a drag closes the peek and keeps it closed.
  void watch(GraphDrag drag) {
    if (identical(drag, _drag)) {
      return;
    }
    _drag?.removeListener(_dragChanged);
    _drag = drag..addListener(_dragChanged);
    _dragging = drag.active;
  }

  /// Fetches the content of [key] in [layout] on its own when it is missing, once per commit: the link's name and the
  /// peek show it, and the viewport's page queue is left alone.
  void need(GraphContent content, GraphLayout layout, String key) {
    final int? node = layout.indexOfKey(key);
    if (node == null) {
      return;
    }
    final String commitId = layout.commitIdOf(node);
    if (_asked != commitId) {
      _asked = commitId;
      unawaited(content.loadOne(layout, node));
    }
  }

  /// The id's rect in [overlay]'s coordinates, or null without both.
  Rect? anchorIn(RenderObject? overlay) {
    final RenderObject? id = idKey.currentContext?.findRenderObject();
    if (id is! RenderBox || overlay is! RenderBox || !id.attached || !id.hasSize) {
      return null;
    }
    return MatrixUtils.transformRect(id.getTransformTo(overlay), Offset.zero & id.size);
  }

  /// Focus entered or left the id and the peek.
  void focusChanged(bool within) {
    _within = within;
    _sync();
  }

  /// The pointer entered the peek or its bridge.
  void peekEntered(PointerEnterEvent _) {
    _inPeek++;
    _sync();
  }

  /// The pointer left the peek or its bridge.
  void peekExited(PointerExitEvent _) {
    _inPeek = _inPeek > 0 ? _inPeek - 1 : 0;
    _sync();
  }

  /// The id's menu opened: the peek goes and cannot open meanwhile.
  void menuOpened() {
    _menu = true;
    _close(now: true);
  }

  /// The id's menu closed.
  void menuClosed() {
    _menu = false;
    _sync();
  }

  /// Closes the peek at once until the pointer and focus have left (Esc, Select, a failed copy).
  void dismiss() {
    _dismissed = true;
    _close(now: true);
  }

  /// Esc on the id or in the peek closes an open peek; focus in the peek goes back to the id.
  KeyEventResult onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || event.logicalKey != LogicalKeyboardKey.escape || !portal.isShowing) {
      return KeyEventResult.ignored;
    }
    final FocusNode id = copyId.idFocus;
    if (!id.hasPrimaryFocus) {
      id.requestFocus();
    }
    dismiss();
    return KeyEventResult.handled;
  }

  /// Copies [changeId]; the button reads "Copied" for 1.3 s. A failed write opens the failure popover in the peek's
  /// place.
  Future<void> copy(
    String changeId, {
    required Duration warmFor,
    required String copiedText,
    required String failedText,
    required FlutterView view,
    required TextDirection direction,
  }) async {
    final bool ok = await copyId.copy(
      changeId,
      warmFor: warmFor,
      copiedText: copiedText,
      failedText: failedText,
      view: view,
      direction: direction,
      bubble: false,
    );
    if (_disposed) {
      return;
    }
    if (!ok) {
      dismiss();
      return;
    }
    _copiedTimer?.cancel();
    copied = true;
    notifyListeners();
    _copiedTimer = Timer(_CopyId._copiedFor, () {
      if (!_disposed) {
        copied = false;
        notifyListeners();
      }
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _copiedTimer?.cancel();
    _drag?.removeListener(_dragChanged);
    states
      ..removeListener(_statesChanged)
      ..dispose();
    fade.dispose();
    copyId.dispose();
    super.dispose();
  }

  // The id's look follows its states through its own builder; here they only drive the timers.
  void _statesChanged() {
    final Set<WidgetState> now = states.value;
    _hovered = now.contains(WidgetState.hovered);
    _focusVisible = now.contains(WidgetState.focused);
    _sync();
  }

  void _dragChanged() {
    final bool dragging = _drag?.active ?? false;
    if (dragging == _dragging) {
      return;
    }
    _dragging = dragging;
    if (dragging) {
      _close(now: true);
    } else {
      _sync();
    }
  }

  void _fadeStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && portal.isShowing) {
      portal.hide();
      _hidden();
      notifyListeners();
    }
  }

  // An unmounted region reports no exit: the pointer is no longer on the peek once it is gone.
  void _hidden() {
    _inPeek = 0;
    if (!_keep) {
      _dismissed = false;
    }
  }

  void _sync() {
    if (!_keep) {
      _dismissed = false;
    }
    _timer?.cancel();
    _timer = null;
    if (portal.isShowing && fade.status == AnimationStatus.reverse && _keep && !_blocked) {
      // Back on the id or the peek while it fades out: it stays.
      fade.forward();
      notifyListeners();
    } else if (open) {
      if (!_keep) {
        _timer = Timer(_parentPeekClose, _closeIfLeft);
      }
    } else if (_opening && !_blocked) {
      _timer = Timer(_motion.delayPeek, _showIfWanted);
    }
  }

  void _closeIfLeft() {
    if (!_disposed && !_keep) {
      _close();
    }
  }

  void _showIfWanted() {
    if (!_disposed && _opening && !_blocked) {
      _show();
    }
  }

  void _show() {
    portal.show();
    if (_motion == ZsMotion.reduced) {
      fade.value = 1;
    } else {
      fade.forward();
    }
    notifyListeners();
  }

  void _close({bool now = false}) {
    _timer?.cancel();
    _timer = null;
    if (!portal.isShowing) {
      return;
    }
    if (now || _motion == ZsMotion.reduced) {
      // Hides the portal through the fade's dismissed status.
      fade.value = 0;
      if (portal.isShowing) {
        portal.hide();
      }
      _hidden();
    } else {
      fade.reverse();
    }
    notifyListeners();
  }
}

/// The bookmark chips (DS BookmarkChip tag; kit.css:110; graph.css:55-57): padding 12 20 0, gap 6; each chip padding
/// 4 9, `--radius-chip`, `--fl-hover`, the filled bookmark, the name mono `--fs-id` and the state mono `--fs-xs`. The tag
/// chips follow: the same chip with the tag glyph, no state word, not draggable.
class _Chips extends StatelessWidget {
  const _Chips({
    required this.model,
    required this.bookmarkState,
    required this.refs,
    this.tags = const <GraphRef>[],
    this.drag,
  });

  /// The inspector's view model, which keeps each chip's menu.
  final InspectorViewModel model;

  /// Builds a local bookmark's state.
  final InspectorBookmarkState? bookmarkState;

  final List<GraphRef> refs;

  final List<GraphRef> tags;

  /// The graph's drag (Story 10.10): a local chip drags its bookmark; null drags none.
  final GraphDrag? drag;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
    child: Wrap(
      spacing: 6,
      runSpacing: 6,
      children: <Widget>[
        for (final GraphRef ref in refs)
          _Chip(
            model: model,
            kind: 'bookmark',
            ref: ref,
            child: GraphDragSource(
              drag: drag,
              payload: GraphBookmarkDrag(ref.name),
              enabled: graphBookmarkDraggable(ref.name, remote: ref.remote),
              child: _ChipBody(
                glyph: ZI.bookmarkFilled,
                ref: ref,
                state: ref.conflicted || ref.remote != null
                    ? _BookmarkState(conflicted: ref.conflicted)
                    : bookmarkState?.call(ref.name),
              ),
            ),
          ),
        for (final GraphRef tag in tags)
          _Chip(
            model: model,
            kind: 'tag',
            ref: tag,
            child: _ChipBody(glyph: ZI.tag, ref: tag),
          ),
      ],
    ),
  );
}

/// The state word of a [conflicted] bookmark's chip, else of a remote one's.
class _BookmarkState extends StatelessWidget {
  const _BookmarkState({required this.conflicted});

  final bool conflicted;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return Text(
      conflicted ? strings.inspectorBookmarkConflicted : strings.inspectorBookmarkRemote,
      style: ZsType.id.copyWith(fontSize: ZsType.fsXs, color: conflicted ? colors.conflict : colors.remote),
    );
  }
}

/// A chip of [ref] around [child], whose menu (a right-click, the keyboard's right-click or VoiceOver's "Show menu")
/// copies the name as the chip shows it.
class _Chip extends StatelessWidget {
  const _Chip({required this.model, required this.kind, required this.ref, required this.child});

  /// The inspector's view model, which keeps the chip's menu.
  final InspectorViewModel model;

  /// `bookmark` or `tag`: with the name, the menu's identity.
  final String kind;
  final GraphRef ref;
  final Widget child;

  @override
  Widget build(BuildContext context) => ZsMenuAnchor(
    controller: model.chipMenu('$kind:${ref.name}@${ref.remote}'),
    entries: <ZsMenuEntry>[
      ZsMenuItem(
        label: context.l10n.inspectorCopyName,
        identifier: 'inspector-chip-copy',
        onSelected: () => unawaited(() async {
          try {
            await Clipboard.setData(ClipboardData(text: ref.remote == null ? ref.name : '${ref.name}@${ref.remote}'));
          } on PlatformException {
            return;
          }
          if (context.mounted) {
            announceCopied(context);
          }
        }()),
      ),
    ],
    semanticLabel: ref.name,
    identifier: 'inspector-chip-menu',
    builder: (context, menu) => _MenuTabStop(
      menu: menu,
      ringRadius: ZsMetrics.of(context).radiusChip,
      child: GestureDetector(
        onSecondaryTapUp: (details) => menu.open(position: details.localPosition),
        child: child,
      ),
    ),
  );
}

/// The keyboard's right-click: the context-menu key, or ⇧F10 with no other modifier.
const _menuKeys = <SingleActivator>[
  SingleActivator(LogicalKeyboardKey.contextMenu),
  SingleActivator(LogicalKeyboardKey.f10, shift: true),
];

/// [child] as a Tab stop whose [menu] opens from the keyboard's right-click ([_menuKeys]) and from VoiceOver's "Show
/// menu", as a card's does; the ring sits outside at [ringRadius]. The child's own semantics stay what VoiceOver reads.
class _MenuTabStop extends StatelessWidget {
  const _MenuTabStop({required this.menu, required this.ringRadius, required this.child});

  final ZsMenuController menu;
  final double ringRadius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final intent = VoidCallbackIntent(menu.open);
    return ZsControlCore(
      activateOnKeys: false,
      activateOnTap: false,
      ring: ZsRingPlacement.outside,
      ringRadius: ringRadius,
      shortcuts: <ShortcutActivator, Intent>{
        for (final SingleActivator key in _menuKeys) key: intent,
      },
      actions: <Type, Action<Intent>>{VoidCallbackIntent: VoidCallbackAction()},
      semantics: const SemanticsProperties(),
      excludeChildSemantics: false,
      builder: (context, status) => Semantics(
        customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
          CustomSemanticsAction(label: context.l10n.cardShowMenu): menu.open,
        },
        child: child,
      ),
    );
  }
}

/// A chip's face: [glyph], [ref]'s name and an optional [state] word.
class _ChipBody extends StatelessWidget {
  const _ChipBody({required this.glyph, required this.ref, this.state});

  final String glyph;
  final GraphRef ref;
  final Widget? state;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: colors.flHover,
        borderRadius: BorderRadius.circular(ZsMetrics.of(context).radiusChip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: <Widget>[
          ZanshinIcon(glyph, size: ZsIconSize.sm, color: colors.textDim),
          Flexible(
            child: Text(
              ref.remote == null ? ref.name : '${ref.name}@${ref.remote}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ZsType.id.copyWith(color: colors.text),
            ),
          ),
          ?state,
        ],
      ),
    );
  }
}

/// The action row (DS inspector.jsx:117-124; kit.css:112): margin-top 16, padding 0 20 16, gap 6, a bottom
/// `--fl-border`; Abandon right-aligned.
class _Actions extends StatelessWidget {
  const _Actions({required this.model, required this.data, required this.layout, required this.node});

  final InspectorViewModel model;
  final GraphCardData data;
  final GraphLayout layout;
  final int node;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final String short = graphShortId(layout, node);
    // A divergent @ runs as `@`, and the command shows what runs.
    final String run = _runKey(model.graph, data.key);
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: colors.flBorder)),
      ),
      child: Row(
        spacing: 6,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Expanded(
            child: _ActionVerbs(model: model, data: data, short: short),
          ),
          if (!data.immutable)
            _ActionButton(
              strings.inspectorAbandon,
              GraphAbandon(<String>[run]),
              GraphAbandon(<String>[if (run == data.key) short else run]).command,
              graph: model.graph,
              sentence: strings.tipAbandon,
              variant: ZsButtonVariant.danger,
              identifier: 'inspector-abandon',
            ),
        ],
      ),
    );
  }
}

/// The action row's verbs on [data] in [model], [short] its short id: New on an immutable change; else New on @ or
/// Edit, and Squash.
class _ActionVerbs extends StatelessWidget {
  const _ActionVerbs({required this.model, required this.data, required this.short});

  final InspectorViewModel model;
  final GraphCardData data;
  final String short;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final GraphViewModel graph = model.graph;
    // A divergent @ runs as `@`: jj resolves it after the pre-verb snapshot.
    final String key = _runKey(graph, data.key);
    final String shown = key == data.key ? short : key;
    final String newCommand = GraphNew(parents: <String>[shown]).command;
    // The verbs wrap (`flex-wrap:wrap`, DS kit.css:112); Abandon stays right-aligned beside them.
    final verbs = data.immutable
        ? <Widget>[
            _ActionButton(
              strings.inspectorNewOnTop,
              GraphNew(parents: <String>[key]),
              newCommand,
              graph: graph,
              sentence: strings.tipNewOnThis,
              variant: ZsButtonVariant.primary,
              icon: ZI.plus,
              identifier: 'inspector-new',
            ),
          ]
        : <Widget>[
            if (data.isWorkingCopy)
              _ActionButton(
                strings.newChange,
                GraphNew(parents: <String>[key]),
                newCommand,
                graph: graph,
                sentence: strings.tipNewOnThis,
                variant: ZsButtonVariant.primary,
                identifier: 'inspector-new',
              )
            else
              _ActionButton(
                strings.inspectorEdit,
                GraphEdit(key),
                GraphEdit(short).command,
                graph: graph,
                sentence: strings.tipEdit,
                variant: ZsButtonVariant.primary,
                icon: ZI.workingCopyAt,
                identifier: 'inspector-edit',
              ),
            _SquashButton(model: model, changeKey: data.key, short: shown),
          ];
    return Wrap(spacing: 6, runSpacing: 6, children: verbs);
  }
}

/// The Squash split button of the change [changeKey] in [model], [short] its short id. The label squashes into the
/// parent (the squash form first when both changes carry a description); the chevron offers both verbs.
class _SquashButton extends StatelessWidget {
  const _SquashButton({required this.model, required this.changeKey, required this.short});

  /// Why absorbing is off in [actions]: jj's refusal or nothing to absorb; null while it can run.
  static String? _absorbDisabled(AppLocalizations strings, ChangeActions? actions) => switch (actions?.absorb) {
    ActionOutcome(status: ActionStatus.refused, :final ActionRefusal? refusal) => refusal?.words,
    ActionOutcome(status: ActionStatus.noOp) => strings.inspectorAbsorbNothing,
    _ => null,
  };

  /// A row of the Squash menu: [command] as its hint, its tooltip what it does ([sentence]) or the reason it is off;
  /// enabled while [can] and not [disabled].
  static ZsMenuItem _row(
    String label,
    String command, {
    required bool can,
    required String sentence,
    required String identifier,
    String? disabled,
    VoidCallback? run,
  }) => ZsMenuItem(
    label: label,
    cmd: command,
    enabled: can && disabled == null,
    tooltip: disabled ?? sentence,
    identifier: identifier,
    onSelected: run,
  );

  final InspectorViewModel model;
  final String changeKey;
  final String short;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final GraphViewModel graph = model.graph;
    final String? blocked = graphBlockedReason(strings, graph);
    final bool can = blocked == null && graph.hasActions;
    final ChangeActions? actions = model.actions;
    final ActionOutcome? squash = actions?.squashIntoParent;
    final String? squashDisabled = squash?.status == ActionStatus.refused ? squash?.refusal?.words : null;
    final String squashCommand = GraphSquash(revision: short).command;
    final String? absorbDisabled = _absorbDisabled(strings, actions);
    return ZsSplitButton(
      label: strings.inspectorSquashMenu,
      controller: model.squashMenu,
      onPressed: can && squashDisabled == null ? () => unawaited(model.squash(changeKey)) : null,
      disabledReason: blocked ?? squashDisabled,
      tooltip: blocked ?? squashDisabled ?? strings.tipSquash,
      cmd: squashCommand,
      // A set, so a reason both verbs share is said once.
      menuDisabledReason:
          blocked ??
          (squashDisabled != null && absorbDisabled != null
              ? <String>{squashDisabled, absorbDisabled}.join('\n')
              : null),
      identifier: 'inspector-squash-button',
      entries: <ZsMenuEntry>[
        _row(
          strings.inspectorSquash,
          squashCommand,
          can: can,
          sentence: strings.tipSquash,
          identifier: 'inspector-squash',
          disabled: squashDisabled,
          run: () => unawaited(model.squash(changeKey)),
        ),
        _row(
          strings.inspectorAbsorb,
          GraphAbsorb(short).command,
          can: can,
          sentence: strings.tipAbsorb,
          identifier: 'inspector-absorb',
          disabled: absorbDisabled,
          run: () => unawaited(graph.run(GraphAbsorb(_runKey(graph, changeKey)))),
        ),
      ],
    );
  }
}

/// The id a verb on the card [key] runs with in [graph]'s layout ([graphRunKey]).
String _runKey(GraphViewModel graph, String key) => switch (graph.layout) {
  final GraphLayout layout => graphRunKey(layout, key),
  null => key,
};

/// An action row button: [label] runs [action] on [graph]; its tooltip is [command] with what it does ([sentence]),
/// or the reason it is off.
class _ActionButton extends StatelessWidget {
  const _ActionButton(
    this.label,
    this.action,
    this.command, {
    required this.graph,
    required this.sentence,
    required this.identifier,
    this.variant = ZsButtonVariant.quiet,
    this.icon,
  });

  final String label;
  final GraphAction action;
  final String command;
  final GraphViewModel graph;
  final String sentence;
  final String identifier;
  final ZsButtonVariant variant;
  final String? icon;

  @override
  Widget build(BuildContext context) {
    final String? blocked = graphBlockedReason(context.l10n, graph);
    return ZsTooltip(
      message: blocked ?? sentence,
      cmd: command,
      child: ZsButton(
        label: label,
        variant: variant,
        icon: icon,
        onPressed: blocked == null && graph.hasActions ? () => unawaited(graph.run(action)) : null,
        disabledReason: blocked,
        identifier: identifier,
      ),
    );
  }
}

/// The lengths of the inspector's split of files and diff [extent] long, the divider's band included (Story 10.38):
/// the files keep their size in points, at least 220 (wide) or 110 (narrow), and the diff takes the rest, at least 320
/// or 140; when both cannot fit the diff's minimum wins, and the files never go below 0.
@immutable
class InspectorSplit {
  /// The split of [extent] in the [wide] or the narrow layout.
  const InspectorSplit({required this.wide, required this.extent});

  /// Whether the files sit beside the diff.
  final bool wide;

  /// The split's length along its axis.
  final double extent;

  /// What the two panes share: [extent] less the band.
  double get room => math.max(0, extent - ZsSplitDivider.band);

  /// The files' minimum.
  double get minFiles => wide ? 220 : 110;

  /// The files' maximum: what leaves the diff its minimum.
  double get maxFiles => room - (wide ? 320 : 140);

  /// The files' length for a stored [size] in points, clamped.
  double files(double size) => math.max(0, math.min(maxFiles, math.max(minFiles, size)));
}

/// The split of the files and the diff (Story 10.38; design `Inspector Study.html`, DESIGN-SYSTEM-SYNC #25; DS
/// kit.css:114-124): padding 12 16 14; [wide] puts the files left of the diff, else above it, with a [ZsSplitDivider]
/// between them ("Files and diff"). The files' size in points comes from the settings per layout (250 wide, 160 narrow
/// by default) and is written when a drag ends or on reset; the diff takes the rest, so resizing the inspector keeps
/// the files' size. The files keep 220 / 110 and the diff 320 / 140 (wide / narrow), and when both cannot fit the
/// diff's minimum wins.
///
/// The files pane: the header "Changes" 12.5 600 and the file count, then the rows in a scroll of their own (DS
/// components/content/FileRow, content.css:2-14). The list is one Tab stop with Finder's keys: ↑ ↓ move the current
/// row and show its diff at once — while a key repeats the row moves at once and the diff loads after an 80 ms pause
/// without further repeats; Space toggles the current file's pick on a mutable change; V toggles its Viewed mark; ↩
/// shows its diff; the context-menu key and ⇧F10 open its menu below it. The current row is the focused file's
/// (`--fl-on`), with a 1.5 px `--accent` ring while the list has focus, and is scrolled into view. Or the text that
/// takes the split's place: the stale state, a refusal, an empty change. The rows are the model's shown files; the
/// funnel before the flat / tree switch opens the file masks popover, and while ticked masks hide files a
/// [FileMasksHint] sits below the list.
// WHY: Flutter needs a State for the list's FocusNode and ScrollController.
// ignore: extra_lints/avoid_stateful_widget
class _Changes extends StatefulWidget {
  const _Changes({required this.model, required this.data, required this.wide});

  final InspectorViewModel model;
  final GraphCardData data;
  final bool wide;

  @override
  State<_Changes> createState() => _ChangesState();
}

class _ChangesState extends State<_Changes> {
  final _changes = _ChangesController();

  @override
  void didUpdateWidget(_Changes oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data.key != widget.data.key) {
      _changes.restart();
    }
  }

  @override
  void dispose() {
    _changes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _changes,
    builder: (context, _) => _ChangesBody(changes: _changes, model: widget.model, data: widget.data, wide: widget.wide),
  );
}

/// What the files pane does beside showing itself: the list's focus, scroll, row keys and current row, the key
/// repeat's wait, the context menu and the divider's drag. It notifies where the pane used to rebuild.
class _ChangesController extends ChangeNotifier {
  _ChangesController() {
    focus.addListener(focusChanged);
  }

  /// The pause after a key repeat before the current row's diff loads.
  static const _repeatPause = Duration(milliseconds: 80);

  static String keyOf(InspectorListRow row) => switch (row) {
    InspectorFileListRow() => 'f:${row.path}',
    InspectorFolderListRow() => 'd:${row.path}',
  };

  /// The paths of [row]'s files: a folder's every file, a file's own.
  static List<String> _pathsOf(InspectorListRow row) => switch (row) {
    InspectorFolderListRow(:final List<FileChange> files) => <String>[for (final FileChange file in files) file.path],
    InspectorFileListRow() => <String>[row.path],
  };

  final focus = FocusNode(debugLabel: 'inspector files');
  final files = ScrollController();

  /// The file masks popover's: the funnel and the hint row's Masks… open it under the funnel.
  final masks = MenuController();

  /// One key per row (`f:` a file's path, `d:` a folder's): a key that moved with the current row would carry its
  /// row's state to another row.
  final _rows = <String, GlobalKey>{};

  /// The list's context menu: the row it was opened on, and whether its path was on disk then.
  final menu = ZsMenuController();

  /// The diff's options menu.
  final diffOptions = ZsMenuController();
  final GlobalKey list = GlobalKey(debugLabel: 'inspector files list');

  /// The path a held arrow key moved to (a path, so a reload meanwhile keeps the file); its diff loads once the key
  /// pauses.
  String? _pending;
  Timer? _repeat;

  /// The tree's folder row that is current; null while a file's row is (Story 10.39).
  String? _folder;
  InspectorListRow? menuRow;
  var menuOnDisk = true;

  /// The files' size in points while the divider is dragged; the settings get it once the drag ends.
  double? dragFiles;

  /// Another change is shown: its list starts afresh.
  void restart() {
    _repeat?.cancel();
    _pending = null;
    _folder = null;
    _rows.clear();
    // Another change's list starts at its top.
    if (files.hasClients) {
      files.jumpTo(0);
    }
  }

  GlobalKey rowKey(String key) => _rows.putIfAbsent(key, () => GlobalKey(debugLabel: 'inspector row $key'));

  void focusChanged() => notifyListeners();

  /// The rows the list shows in [model]'s file list: jj's order flat, or the tree's visible rows.
  List<InspectorListRow> rowsOf(List<FileChange> files, InspectorViewModel model) =>
      model.fileList == DiffFileListSetting.tree ? inspectorTreeRows(files, model.collapsed) : inspectorFlatRows(files);

  /// The current row: the current folder's, else the one a held key moved to, else [model]'s focused file's; a file
  /// inside a collapsed folder makes its deepest shown folder current.
  int currentOf(List<InspectorListRow> rows, InspectorViewModel model) {
    if (_folder case final String folder) {
      final int at = rows.indexWhere((row) => row is InspectorFolderListRow && row.path == folder);
      if (at >= 0) {
        return at;
      }
    }
    final String? current = _pending ?? model.focusedPath;
    final int at = rows.indexWhere((row) => row is InspectorFileListRow && row.path == current);
    if (at >= 0 || current == null) {
      return math.max(0, at);
    }
    return math.max(
      0,
      rows.lastIndexWhere((row) => row is InspectorFolderListRow && current.startsWith('${row.path}/')),
    );
  }

  /// A click on [row]: the list takes focus, the row becomes current, and a folder's row opens or closes in [model].
  void tap(InspectorListRow row, InspectorViewModel model) {
    focus.requestFocus();
    _select(row, model);
    notifyListeners();
    if (row case InspectorFolderListRow(:final String path, :final bool open)) {
      model.setCollapsed(path, collapsed: open);
    }
  }

  /// A right-click on [row], or the keyboard's: it becomes current, then the menu opens at [local] (a point in the
  /// list, null while the list has no box) with its disk state read now.
  void openMenu(InspectorListRow row, Offset? local, InspectorViewModel model) {
    final ProjectFiles? files = model.files;
    focus.requestFocus();
    _select(row, model);
    menuRow = row;
    menuOnDisk = files?.exists(row.path) ?? false;
    notifyListeners();
    if (files != null && local != null) {
      menu.open(position: local);
    }
  }

  /// [row]'s menu without a mouse, from the keyboard or VoiceOver: the row scrolls into view and its menu opens below it.
  void openMenuBelow(InspectorListRow row, InspectorViewModel model) {
    final BuildContext? shown = _rows[keyOf(row)]?.currentContext;
    if (shown == null) {
      return;
    }
    for (final policy in <ScrollPositionAlignmentPolicy>[
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      Scrollable.ensureVisible(shown, alignmentPolicy: policy);
    }
    final box = shown.findRenderObject()! as RenderBox;
    openMenu(
      row,
      box.localToGlobal(Offset(0, box.size.height), ancestor: list.currentContext?.findRenderObject()),
      model,
    );
  }

  /// A key in the list of [rows] of [model]; ⌘C hands the current row's absolute path to [copy].
  KeyEventResult onKey(
    KeyEvent event,
    List<InspectorListRow> rows,
    InspectorViewModel model, {
    required ValueChanged<String> copy,
  }) {
    if ((event is! KeyDownEvent && event is! KeyRepeatEvent) || rows.isEmpty) {
      return KeyEventResult.ignored;
    }
    final int current = currentOf(rows, model).clamp(0, rows.length - 1);
    final InspectorListRow row = rows[current];
    final HardwareKeyboard keyboard = HardwareKeyboard.instance;
    final bool others = keyboard.isShiftPressed || keyboard.isAltPressed || keyboard.isControlPressed;
    final bool modified = keyboard.isMetaPressed || others;
    final LogicalKeyboardKey key = event.logicalKey;
    final down = event is KeyDownEvent;
    final bool treeKeys = model.fileList == DiffFileListSetting.tree && !modified;
    // The key groups are tried in this order; null means the key is not that group's.
    return _copyKey(key, row, model, metaAlone: keyboard.isMetaPressed && !others, down: down, copy: copy) ??
        _menuKey(event, row, model) ??
        _openKey(key, row, model, modified: modified, down: down) ??
        _pickKey(key, row, model, modified: modified, down: down) ??
        _viewedKey(key, row, model, modified: modified, down: down) ??
        _collapseKey(key, rows, current, model, treeKeys: treeKeys) ??
        _expandKey(key, rows, current, model, treeKeys: treeKeys) ??
        _stepKey(key, rows, current, model, down: down);
  }

  /// The divider moved the files to [value] points.
  void drag(double value) {
    dragFiles = value;
    notifyListeners();
  }

  /// The divider's drag ended at [value] points: the size of the [wide] or narrow layout goes to [model]'s settings.
  void dragEnd(double value, InspectorViewModel model, {required bool wide}) {
    model.setFilesSize(wide: wide, size: value);
    dragFiles = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _repeat?.cancel();
    focus.dispose();
    files.dispose();
    menu.dispose();
    diffOptions.dispose();
    super.dispose();
  }

  /// ⌘C ([metaAlone]: ⌘ the only modifier) hands [row]'s absolute path in [model] to [copy]; null for another key.
  KeyEventResult? _copyKey(
    LogicalKeyboardKey key,
    InspectorListRow row,
    InspectorViewModel model, {
    required bool metaAlone,
    required bool down,
    required ValueChanged<String> copy,
  }) {
    if (key != LogicalKeyboardKey.keyC || !metaAlone) {
      return null;
    }
    final ProjectFiles? files = model.files;
    if (files == null) {
      return KeyEventResult.ignored;
    }
    if (down) {
      copy(files.absolute(row.path));
    }
    return KeyEventResult.handled;
  }

  /// The keyboard's right-click ([_menuKeys]) opens [row]'s menu; null for another key. While the menu is open its keys
  /// come here too, and a held key must not open it again after Esc.
  KeyEventResult? _menuKey(KeyEvent event, InspectorListRow row, InspectorViewModel model) {
    if (!_menuKeys.any((key) => key.accepts(event, HardwareKeyboard.instance))) {
      return null;
    }
    if (model.files == null) {
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent && !menu.isOpen) {
      openMenuBelow(row, model);
    }
    return KeyEventResult.handled;
  }

  /// Return opens or closes a folder's [row], or shows a file's diff in [model] now; null for another key.
  KeyEventResult? _openKey(
    LogicalKeyboardKey key,
    InspectorListRow row,
    InspectorViewModel model, {
    required bool modified,
    required bool down,
  }) {
    if (modified || (key != LogicalKeyboardKey.enter && key != LogicalKeyboardKey.numpadEnter)) {
      return null;
    }
    if (row case InspectorFolderListRow(:final bool open)) {
      if (down) {
        model.setCollapsed(row.path, collapsed: open);
      }
    } else {
      _show(row.path, model);
      notifyListeners();
    }
    return KeyEventResult.handled;
  }

  /// Space checks or unchecks [row]'s files in [model]; null for another key.
  KeyEventResult? _pickKey(
    LogicalKeyboardKey key,
    InspectorListRow row,
    InspectorViewModel model, {
    required bool modified,
    required bool down,
  }) {
    if (modified || key != LogicalKeyboardKey.space) {
      return null;
    }
    if (!model.selectable) {
      return KeyEventResult.ignored;
    }
    if (down) {
      row is InspectorFolderListRow ? model.togglePicks(_pathsOf(row)) : model.togglePick(row.path);
    }
    return KeyEventResult.handled;
  }

  /// V marks [row]'s files viewed in [model], or not viewed once all are; null for another key.
  KeyEventResult? _viewedKey(
    LogicalKeyboardKey key,
    InspectorListRow row,
    InspectorViewModel model, {
    required bool modified,
    required bool down,
  }) {
    if (modified || key != LogicalKeyboardKey.keyV) {
      return null;
    }
    if (down) {
      final List<String> paths = _pathsOf(row);
      model.setViewedAll(paths, viewed: !paths.every(model.isViewed));
    }
    return KeyEventResult.handled;
  }

  /// ← ([treeKeys]: in the tree, unmodified) closes the open folder at [current] of [rows], else makes its parent
  /// folder current; null for another key.
  KeyEventResult? _collapseKey(
    LogicalKeyboardKey key,
    List<InspectorListRow> rows,
    int current,
    InspectorViewModel model, {
    required bool treeKeys,
  }) {
    if (!treeKeys || key != LogicalKeyboardKey.arrowLeft) {
      return null;
    }
    final InspectorListRow row = rows[current];
    if (row case InspectorFolderListRow(open: true)) {
      model.setCollapsed(row.path, collapsed: true);
      return KeyEventResult.handled;
    }
    for (int j = current - 1; j >= 0; j--) {
      if (rows[j] is InspectorFolderListRow && rows[j].depth < row.depth) {
        _select(rows[j], model);
        notifyListeners();
        _reveal(keyOf(rows[j]), down: false);
        break;
      }
    }
    return KeyEventResult.handled;
  }

  /// → ([treeKeys]: in the tree, unmodified) opens the closed folder at [current] of [rows], else makes its first row
  /// current; null for another key.
  KeyEventResult? _expandKey(
    LogicalKeyboardKey key,
    List<InspectorListRow> rows,
    int current,
    InspectorViewModel model, {
    required bool treeKeys,
  }) {
    if (!treeKeys || key != LogicalKeyboardKey.arrowRight) {
      return null;
    }
    final InspectorListRow row = rows[current];
    if (row case InspectorFolderListRow(:final bool open)) {
      if (!open) {
        model.setCollapsed(row.path, collapsed: false);
      } else if (current + 1 < rows.length) {
        _select(rows[current + 1], model);
        notifyListeners();
        _reveal(keyOf(rows[current + 1]), down: true);
      }
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// ↑ ↓ move the current row from [current] of [rows]; a held key ([down] false) loads the diff once the repeats
  /// pause. Any other key is ignored.
  KeyEventResult _stepKey(
    LogicalKeyboardKey key,
    List<InspectorListRow> rows,
    int current,
    InspectorViewModel model, {
    required bool down,
  }) {
    final int step = switch (key) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    if (step == 0) {
      return KeyEventResult.ignored;
    }
    final InspectorListRow next = rows[(current + step).clamp(0, rows.length - 1)];
    if (down || next is InspectorFolderListRow) {
      _select(next, model);
      notifyListeners();
    } else {
      // A held key: the row follows at once, the diff once the repeats pause.
      _folder = null;
      _pending = next.path;
      notifyListeners();
      _repeat?.cancel();
      _repeat = Timer(_repeatPause, () => _settle(model));
    }
    _reveal(keyOf(next), down: step > 0);
    return KeyEventResult.handled;
  }

  /// Shows [path]'s diff in [model] now, ending a key repeat's wait.
  void _show(String path, InspectorViewModel model) {
    _repeat?.cancel();
    _pending = null;
    _folder = null;
    model.focus(path);
  }

  /// Makes [row] current: a file shows its diff in [model], a folder only becomes current.
  void _select(InspectorListRow row, InspectorViewModel model) {
    switch (row) {
      case InspectorFileListRow(:final String path):
        _show(path, model);
      case InspectorFolderListRow(:final String path):
        _repeat?.cancel();
        _pending = null;
        _folder = path;
    }
  }

  void _settle(InspectorViewModel model) {
    final String? pending = _pending;
    final List<FileChange> files = model.shownFiles;
    if (pending != null && files.any((file) => file.path == pending)) {
      _show(pending, model);
      notifyListeners();
    } else if (pending != null) {
      // The file went in a reload: the row falls back to the focused file's.
      _pending = null;
      notifyListeners();
    }
  }

  /// Scrolls the row of [key] into view after the frame that moved the current row there.
  void _reveal(String key, {required bool down}) => WidgetsBinding.instance.addPostFrameCallback((_) {
    final BuildContext? row = _rows[key]?.currentContext;
    if (row != null && row.mounted) {
      Scrollable.ensureVisible(
        row,
        alignmentPolicy: down
            ? ScrollPositionAlignmentPolicy.keepVisibleAtEnd
            : ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      );
    }
  });
}

/// The files pane's note in place of the files: stale, a failed read, no changes.
class _FilesNote extends StatelessWidget {
  const _FilesNote(this.value, {required this.style});

  final String value;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 2),
    child: JjMessageText(value, key: const ValueKey<String>('inspector-files-note'), style: style),
  );
}

/// The files pane's content of [data] in [model] for the [changes] controller, [wide] when the files sit beside the
/// diff.
class _ChangesBody extends StatelessWidget {
  const _ChangesBody({required this.changes, required this.model, required this.data, required this.wide});

  /// The note of a change without changes: the root's, @'s, a merge's or another change's.
  static String _emptyNote(AppLocalizations strings, GraphCardData data) => data.isRoot
      ? strings.inspectorEmptyRoot
      : data.isWorkingCopy
      ? strings.inspectorEmptyWorkingCopy
      : data.merge
      ? strings.inspectorEmptyMerge
      : strings.inspectorEmpty;

  final _ChangesController changes;
  final InspectorViewModel model;
  final GraphCardData data;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final ShowEntry? entry = model.entry;
    final ZanshinFfiException? error = model.error;
    final TextStyle note = ZsType.secondary.copyWith(fontSize: ZsType.fsControl, color: colors.textDim);
    const padding = EdgeInsets.fromLTRB(16, 12, 16, 14);
    final Widget body;
    if (model.graph.stale != null) {
      body = _FilesNote(strings.staleTitle, style: note);
    } else if (error != null) {
      body = _FilesNote(error.context ?? error.code, style: note);
    } else if (entry == null) {
      if (model.loading) {
        // The real frame with skeletons in it (design sync #38): a fast load only fills it in.
        return _ChangesLoading(changes: changes, model: model, wide: wide, padding: padding);
      }
      body = const SizedBox.shrink();
    } else if (entry.fileChanges.isEmpty) {
      body = _FilesNote(_emptyNote(strings, data), style: note);
    } else {
      final Widget filesPane = _ChangesFiles(changes: changes, model: model, data: data, files: entry.fileChanges);
      final Widget diffPane = _ChangesDiff(changes: changes, model: model, data: data);
      return Padding(
        padding: padding,
        child: LayoutBuilder(
          builder: (context, constraints) => _ChangesSplit(
            changes: changes,
            model: model,
            wide: wide,
            constraints: constraints,
            filesPane: filesPane,
            diffPane: diffPane,
          ),
        ),
      );
    }
    return Padding(
      padding: padding,
      child: Align(alignment: Alignment.topLeft, child: body),
    );
  }
}

/// The files pane's frame with skeletons in it while [model] loads, inside [padding]; [wide] as for the loaded panes.
class _ChangesLoading extends StatelessWidget {
  const _ChangesLoading({required this.changes, required this.model, required this.wide, required this.padding});

  final _ChangesController changes;
  final InspectorViewModel model;
  final bool wide;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    key: const ValueKey<String>('inspector-loading'),
    padding: padding,
    child: Semantics(
      container: true,
      label: context.l10n.inspectorLoadingChanges,
      child: ExcludeSemantics(
        child: LayoutBuilder(
          builder: (context, constraints) => _ChangesSplit(
            changes: changes,
            model: model,
            wide: wide,
            constraints: constraints,
            filesPane: InspectorLoadingFiles(
              tree: model.fileList == DiffFileListSetting.tree,
              checks: model.mutable,
            ),
            diffPane: InspectorLoadingDiff(sideBySide: model.layout == DiffLayoutSetting.sideBySide),
          ),
        ),
      ),
    ),
  );
}

/// The files pane of [files] of [data] in [model]: the header, the file list and the masked files' hint.
class _ChangesFiles extends StatelessWidget {
  const _ChangesFiles({required this.changes, required this.model, required this.data, required this.files});

  final _ChangesController changes;
  final InspectorViewModel model;
  final GraphCardData data;
  final List<FileChange> files;

  @override
  Widget build(BuildContext context) {
    final List<String> masked = model.maskedPaths;
    final MenuController masks = changes.masks;
    return InspectorCheckReveal(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _ChangesHeader(model: model, files: files, masks: masks),
          Expanded(
            child: _ChangesList(changes: changes, model: model, data: data),
          ),
          if (masked.isNotEmpty)
            FileMasksHint(
              count: masked.length,
              showing: model.showMasked,
              onShow: model.toggleShowMasked,
              onMasks: masks.open,
              pickable: model.selectable,
              picked: model.picksState(masked),
              onPick: () => model.togglePicks(masked),
            ),
        ],
      ),
    );
  }
}

/// The files pane's header of [files] in [model]: Select all, the title and count, the viewed count, the file masks
/// funnel of [masks] and the file list switch.
class _ChangesHeader extends StatelessWidget {
  const _ChangesHeader({required this.model, required this.files, required this.masks});

  final InspectorViewModel model;
  final List<FileChange> files;
  final MenuController masks;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final int viewed = model.viewedCount;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        spacing: 10,
        children: <Widget>[
          // In the rows' check column (design calm-study.jsx:214).
          if (model.selectable) _ChangesSelectAll(model: model),
          Text(
            strings.inspectorChanges,
            style: ZsType.secondary.copyWith(
              fontSize: ZsType.fsControl,
              fontWeight: FontWeight.w600,
              fontVariations: const <FontVariation>[FontVariation.weight(600)],
              color: colors.text,
            ),
          ),
          Expanded(
            child: Text(
              strings.inspectorFileCount(files.length),
              key: const ValueKey<String>('inspector-files-meta'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ZsType.secondary.copyWith(color: colors.textDim),
            ),
          ),
          if (viewed > 0) ...<Widget>[
            // It gives way before the buttons and the file list switch.
            Flexible(
              child: _ViewedCount(viewed: viewed, total: files.length),
            ),
            _ViewedButton(model: model, all: viewed == files.length),
          ],
          _ChangesMasks(model: model, files: files, masks: masks),
          _FileListSwitch(model: model),
        ],
      ),
    );
  }
}

/// The header's Select all in the rows' check column: checks or unchecks every file of [model].
class _ChangesSelectAll extends StatelessWidget {
  const _ChangesSelectAll({required this.model});

  final InspectorViewModel model;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return SizedBox(
      width: inspectorCheckGutter,
      child: Center(
        child: InspectorCheck(
          value: model.allState,
          child: ZsCheckbox(
            value: model.allState,
            tristate: true,
            onChanged: (_) => model.pickAll(),
            label: model.allPicked ? strings.inspectorDeselectAll : strings.inspectorSelectAll,
            size: ZsCheckboxSize.sm,
            identifier: 'inspector-select-all',
          ),
        ),
      ),
    );
  }
}

/// The header's count of the [viewed] files among [total], with a check once all are.
class _ViewedCount extends StatelessWidget {
  const _ViewedCount({required this.viewed, required this.total});

  final int viewed;
  final int total;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return ZsTooltip(
      message: strings.inspectorViewedCountTooltip(viewed, total),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: <Widget>[
          if (viewed == total) ZanshinIcon(ZI.check, size: ZsIconSize.xs, color: colors.add),
          Flexible(
            child: Text(
              viewed == total ? strings.inspectorAllViewed : strings.inspectorViewedCount(viewed, total),
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: ZsType.secondary.copyWith(fontSize: 11.5, color: colors.textDim),
            ),
          ),
        ],
      ),
    );
  }
}

/// The header's Reset when [all] files of [model] are viewed, else Mark all viewed.
class _ViewedButton extends StatelessWidget {
  const _ViewedButton({required this.model, required this.all});

  final InspectorViewModel model;
  final bool all;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    if (all) {
      return InspectorTextButton(
        label: strings.inspectorResetViewed,
        identifier: 'inspector-viewed-reset',
        onPressed: model.resetViewed,
      );
    }
    return InspectorTextButton(
      label: strings.inspectorMarkAllViewed,
      identifier: 'inspector-viewed-all',
      onPressed: model.markAll,
    );
  }
}

/// The header's file masks funnel for [files] of [model]; [masks] opens its popover.
class _ChangesMasks extends StatelessWidget {
  const _ChangesMasks({required this.model, required this.files, required this.masks});

  final InspectorViewModel model;
  final List<FileChange> files;
  final MenuController masks;

  @override
  Widget build(BuildContext context) => FileMasksAnchor(
    settings: model.settings,
    paths: <String>[for (final FileChange file in files) file.path],
    controller: masks,
    builder: (context, open) => FileMasksButton(
      active: model.fileMasks.activeCount,
      open: open,
      onPressed: () => masks.isOpen ? masks.close() : masks.open(),
    ),
  );
}

/// The header's switch between [model]'s flat and tree file list.
class _FileListSwitch extends StatelessWidget {
  const _FileListSwitch({required this.model});

  final InspectorViewModel model;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return ZsSegmented<DiffFileListSetting>(
      size: ZsSegmentedSize.sm,
      label: strings.inspectorFileList,
      identifier: 'inspector-file-list',
      value: model.fileList,
      onChanged: model.setFileList,
      segments: <ZsSegment<DiffFileListSetting>>[
        ZsSegment(
          value: DiffFileListSetting.flat,
          icon: ZI.listFlat,
          tooltip: strings.inspectorFileListFlat,
        ),
        ZsSegment(
          value: DiffFileListSetting.tree,
          icon: ZI.listTree,
          tooltip: strings.inspectorFileListTree,
        ),
      ],
    );
  }
}

/// The file list of [data] in [model]: its keys go to [changes], a right-click opens the path's menu.
class _ChangesList extends StatelessWidget {
  const _ChangesList({required this.changes, required this.model, required this.data});

  final _ChangesController changes;
  final InspectorViewModel model;
  final GraphCardData data;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final List<InspectorListRow> rows = changes.rowsOf(model.shownFiles, model);
    final int current = rows.isEmpty ? -1 : changes.currentOf(rows, model).clamp(0, rows.length - 1);
    final InspectorListRow? menuRow = changes.menuRow;
    final ProjectFiles? projectFiles = model.files;
    final InspectorIgnore? ignore = model.ignore;
    final tree = model.fileList == DiffFileListSetting.tree;
    return Focus(
      focusNode: changes.focus,
      onKeyEvent: (_, event) => changes.onKey(
        event,
        rows,
        model,
        copy: (path) => unawaited(model.files?.copy(path, context)),
      ),
      child: Semantics(
        container: true,
        label: strings.inspectorChanges,
        child: ZsMenuAnchor(
          controller: changes.menu,
          entries: menuRow == null || projectFiles == null
              ? const <ZsMenuEntry>[]
              : inspectorPathMenu(
                  context,
                  projectFiles,
                  path: menuRow.path,
                  onDisk: changes.menuOnDisk,
                  folder: menuRow is InspectorFolderListRow,
                  workingCopy: data.isWorkingCopy,
                  // The ignore files on disk are @'s: for another change the row would promise what jj does not do.
                  onIgnore: ignore == null || !data.isWorkingCopy
                      ? null
                      : () => ignore(menuRow.path, folder: menuRow is InspectorFolderListRow),
                ),
          semanticLabel: menuRow?.path,
          identifier: 'inspector-files-menu',
          maxWidth: inspectorMenuMaxWidth,
          cmdMaxWidth: inspectorMenuHintMaxWidth,
          builder: (context, _) =>
              _ChangesRows(changes: changes, model: model, rows: rows, current: current, tree: tree),
        ),
      ),
    );
  }
}

/// The file list's scrolling [rows] of [model]; the row at [current] is current, [tree] while the list is a tree.
class _ChangesRows extends StatelessWidget {
  const _ChangesRows({
    required this.changes,
    required this.model,
    required this.rows,
    required this.current,
    required this.tree,
  });

  final _ChangesController changes;
  final InspectorViewModel model;
  final List<InspectorListRow> rows;
  final int current;
  final bool tree;

  @override
  Widget build(BuildContext context) => ZsScrollArea(
    key: changes.list,
    controller: changes.files,
    identifier: 'inspector-files-list',
    child: SingleChildScrollView(
      controller: changes.files,
      child: Column(
        key: const ValueKey<String>('inspector-files'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 1,
        children: <Widget>[
          for (var i = 0; i < rows.length; i++)
            GestureDetector(
              key: changes.rowKey(_ChangesController.keyOf(rows[i])),
              behavior: HitTestBehavior.opaque,
              onTap: () => changes.tap(rows[i], model),
              onSecondaryTapUp: (details) => changes.openMenu(
                rows[i],
                switch (changes.list.currentContext?.findRenderObject()) {
                  final RenderBox box => box.globalToLocal(details.globalPosition),
                  _ => null,
                },
                model,
              ),
              child: Semantics(
                customSemanticsActions: <CustomSemanticsAction, VoidCallback>{
                  if (model.files != null)
                    CustomSemanticsAction(label: context.l10n.cardShowMenu): () =>
                        changes.openMenuBelow(rows[i], model),
                },
                child: _ChangesRow(
                  changes: changes,
                  model: model,
                  row: rows[i],
                  current: i == current,
                  tree: tree,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// The diff pane of [data] in [model]: the focused file's diff, the previous one dimmed while it loads; nothing without
/// a focused file.
class _ChangesDiff extends StatelessWidget {
  const _ChangesDiff({required this.changes, required this.model, required this.data});

  /// The line menu of the diff of [focused] (or of the dimmed previous file) in [model] while [projectFiles] are known.
  static DiffLineMenu? _lineMenu(
    ProjectFiles? projectFiles,
    InspectorViewModel model,
    String focused,
    GraphCardData data,
  ) => switch (projectFiles) {
    final ProjectFiles files => (context, line) {
      final FileDiff? previous = model.previousDiff;
      final String path = previous?.path ?? focused;
      return inspectorPathMenu(
        context,
        files,
        path: path,
        onDisk: files.exists(path),
        workingCopy: data.isWorkingCopy,
        line: line,
      );
    },
    null => null,
  };

  /// A part's grip strip of [focused] in [model] drags the part, or the selection holding it.
  static InspectorPartSource _partSource(InspectorViewModel model, String focused) {
    final GraphViewModel graph = model.graph;
    return (sections, symbol, strip) => GraphDragSource(
      drag: graph.drag,
      enabled: graph.actionsEnabled,
      eager: true,
      payloadOf: () => model.diffDragOf(focused, part: sections, symbol: symbol),
      child: strip,
    );
  }

  final _ChangesController changes;
  final InspectorViewModel model;
  final GraphCardData data;

  @override
  Widget build(BuildContext context) {
    final String? focused = model.focusedPath;
    if (focused == null || !model.hasSummary) {
      return const SizedBox.shrink();
    }
    final bool pickHunks = model.previousDiff == null && model.hunkable(focused);
    final ProjectFiles? projectFiles = model.files;
    final String? previousPath = model.previousDiff?.path;
    // While another file's diff loads the previous one stays, dimmed.
    return Opacity(
      opacity: model.previousDiff != null ? ZsMetrics.of(context).disabledOpacity : 1,
      child: InspectorCheckReveal(
        child: InspectorDiffView(
          // Keyed by the change too: another change's diff of the same path starts at the top and the left.
          key: ValueKey<String>(data.key),
          path: previousPath ?? focused,
          copyPath: projectFiles?.absolute(previousPath ?? focused),
          lineMenu: _lineMenu(projectFiles, model, focused, data),
          diff: model.focusedDiff ?? model.previousDiff,
          ignoring: model.focusedDiff != null ? model.focusedIgnoring : model.previousIgnoring,
          // A file picked whole opens every gap: the commit takes every line.
          revealAll: model.isPicked(focused),
          whitespace: model.whitespace,
          onWhitespaceChanged: model.setWhitespace,
          optionsMenu: changes.diffOptions,
          contextLines: model.contextLines,
          contextFromRepo: model.contextFromRepo,
          onContextLinesChanged: (lines) => unawaited(model.setContextLines(lines)),
          wordMarks: model.wordMarks,
          error: model.focusError,
          viewed: model.isViewed(focused),
          onViewedChanged: (viewed) => model.setViewed(focused, viewed),
          // Viewed marks the focused file: not while another file's diff stands in for it.
          viewedEnabled: previousPath == null || previousPath == focused,
          layout: model.layout,
          onLayoutChanged: model.setLayout,
          scrollTogether: model.scrollTogether,
          onScrollTogetherChanged: model.setScrollTogether,
          // The dimmed previous file's diff takes no picks: they would land on the focused path.
          // The previous file's lines belong to its own path: its gaps show their counts only.
          readLines: model.previousDiff == null ? (start, end) => model.diffLines(focused, start, end) : null,
          linesRevision: model.focusedRevision,
          partPicked: pickHunks ? (part) => model.partPicked(focused, part) : null,
          onPartToggled: (part) => model.togglePart(focused, part),
          partSource: pickHunks ? _partSource(model, focused) : null,
          lifted: model.previousDiff == null ? (sections) => model.hunkLifted(focused, sections) : null,
          modePicked: pickHunks ? model.modePicked(focused) : null,
          onModeToggled: () => model.toggleMode(focused),
        ),
      ),
    );
  }
}

/// A row of the files pane; [current] puts it on `--fl-on`, with the ring while the list has focus.
class _ChangesRow extends StatelessWidget {
  const _ChangesRow({
    required this.changes,
    required this.model,
    required this.row,
    required this.current,
    required this.tree,
  });

  final _ChangesController changes;
  final InspectorViewModel model;
  final InspectorListRow row;
  final bool current;
  final bool tree;

  @override
  Widget build(BuildContext context) {
    final FocusNode focus = changes.focus;
    final InspectorListRow row = this.row;
    switch (row) {
      case InspectorFileListRow(:final FileChange file):
        final GraphViewModel graph = model.graph;
        // Story 10.27: a mutable change's file row drags its file, or the selection holding it.
        return GraphDragSource(
          drag: graph.drag,
          enabled: model.selectable && graph.actionsEnabled,
          payloadOf: () => model.diffDragOf(file.path),
          child: InspectorFileRow(
            key: ValueKey<String>('inspector-file ${file.path}'),
            file: file,
            focused: current,
            highlighted: false,
            ring: focus.hasFocus && current,
            viewed: model.isViewed(file.path),
            masked: model.isMasked(file.path),
            pickable: model.selectable,
            picked: model.fileState(file.path),
            onPick: () => model.togglePick(file.path),
            tree: tree,
            depth: row.depth,
            lifted: model.fileLifted(file.path),
            conflict: model.isConflicted(file.path),
          ),
        );
      case InspectorFolderListRow(:final List<FileChange> files):
        final paths = <String>[for (final FileChange file in files) file.path];
        return InspectorFolderRow(
          key: ValueKey<String>('inspector-folder ${row.path}'),
          folder: row,
          current: current,
          ring: focus.hasFocus && current,
          pickable: model.selectable,
          picked: model.picksState(paths),
          onPick: () => model.togglePicks(paths),
          conflict: paths.any(model.isConflicted),
        );
    }
  }
}

/// The two panes and the divider between them in [constraints], beside each other when [wide].
class _ChangesSplit extends StatelessWidget {
  const _ChangesSplit({
    required this.changes,
    required this.model,
    required this.wide,
    required this.constraints,
    required this.filesPane,
    required this.diffPane,
  });

  final _ChangesController changes;
  final InspectorViewModel model;
  final bool wide;
  final BoxConstraints constraints;
  final Widget filesPane;
  final Widget diffPane;

  @override
  Widget build(BuildContext context) {
    final split = InspectorSplit(
      wide: wide,
      extent: wide ? constraints.maxWidth : constraints.maxHeight,
    );
    final double room = split.room;
    final double minFiles = split.minFiles;
    final double maxFiles = split.maxFiles;
    final double files = split.files(changes.dragFiles ?? model.filesSize(wide: wide));
    const defaults = LayoutSettings();
    final double defaultFiles = wide ? defaults.inspectorFilesWidth : defaults.inspectorFilesHeight;
    // A pane too short for its header and a row clips instead of overflowing.
    final double paneHeight = wide ? constraints.maxHeight : files;
    final Widget pane = ClipRect(
      child: OverflowBox(
        alignment: Alignment.topCenter,
        minHeight: 0,
        maxHeight: math.max(paneHeight, 72),
        child: filesPane,
      ),
    );
    final AppLocalizations strings = context.l10n;
    return Flex(
      direction: wide ? Axis.horizontal : Axis.vertical,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        SizedBox(width: wide ? files : null, height: wide ? null : files, child: pane),
        ZsSplitDivider(
          axis: wide ? Axis.horizontal : Axis.vertical,
          value: files,
          min: minFiles,
          max: maxFiles,
          defaultValue: defaultFiles,
          total: room,
          label: strings.inspectorSplitLabel,
          tooltip: strings.inspectorSplitTooltip,
          identifier: 'inspector-split',
          onChanged: changes.drag,
          onChangeEnd: (value) => changes.dragEnd(value, model, wide: wide),
        ),
        Expanded(child: diffPane),
      ],
    );
  }
}

/// The parent link's VoiceOver name: "Parent ‹short›, ‹subject›. Press to select it."; "no description" for an empty
/// subject, no subject while it is unknown.
String _parentLinkLabel(AppLocalizations strings, String short, String? subject) => switch (subject) {
  null => strings.inspectorParentLinkBare(short),
  '' => strings.inspectorParentLink(short, strings.cardNoDescription),
  final String subject => strings.inspectorParentLink(short, subject),
};

/// The composer's entrance (DS kit.css:129-130): it rises 12 px × `--motion` and fades in on `--dur-slide` /
/// `--ease-glide`, and leaves with a fade on `--dur-exit-lg` / `--ease-exit`; reduce motion keeps only the fades.
// WHY: Flutter needs a State for the motion's AnimationController (vsync).
// ignore: extra_lints/avoid_stateful_widget
class _ComposerMotion extends StatefulWidget {
  const _ComposerMotion({required this.closing, required this.child});

  final bool closing;
  final Widget child;

  @override
  State<_ComposerMotion> createState() => _ComposerMotionState();
}

class _ComposerMotionState extends State<_ComposerMotion> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this);
  var _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ZsMotion motion = ZsMotion.of(context);
    _controller
      ..duration = motion.durSlide
      ..reverseDuration = motion.durExitLg;
    if (!_started) {
      _started = true;
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(_ComposerMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.closing != oldWidget.closing) {
      if (widget.closing) {
        _controller.reverse();
      } else {
        _controller.forward();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ZsMotion motion = ZsMotion.of(context);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final double v = _controller.value;
        final double eased = widget.closing ? motion.easeExit.flipped.transform(v) : motion.easeGlide.transform(v);
        return Transform.translate(
          key: const ValueKey<String>('inspector-composer-motion'),
          // In it rises from 12 px below; out it drifts back down as it fades.
          offset: Offset(0, 12 * motion.motion * (1 - eased)),
          child: ZsFade(opacity: eased.clamp(0, 1), child: child!),
        );
      },
      child: widget.child,
    );
  }
}

/// `--fl-sheen` over the composer's box.
class _SheenPainter extends CustomPainter {
  const _SheenPainter(this.sheen);

  final ZsLinearGradient sheen;

  @override
  void paint(Canvas canvas, Size size) {
    final Rect rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..shader = sheen.createShader(rect));
  }

  @override
  bool shouldRepaint(_SheenPainter oldDelegate) => oldDelegate.sheen != sheen;
}

/// The composer (DS inspector.jsx:40-79, kit.css:129-144): the island's bottom section, padding 14 16,
/// gap 10, a top `--fl-border` over `--fl-sheen`. Summary and Details (md), the result preview
/// (the rest — on @ the new working copy — above the selected part), the command [InspectorViewModel.composerAction]
/// runs (cut inside its message when it does not fit), Cancel (split only) and the gold Commit / Split — on @ with a
/// part picked the split button Split ▾ Commit, whose highlighted menu row the command, the placeholder
/// and the bookmark chips follow. ↩ runs the gold button wherever the focus is, except in Details (a new line); ⌘↩ runs
/// it there too. In the open menu both run its highlighted row. When Split would take everything only its hint, Discard
/// and Cancel show, the draft kept; without a gold button ↩ presses the focused one. A refusal shows in the warn colour.
/// With a pick the danger Discard sits left of them; while the pointer is on it the preview reads Keeps / Discarded and
/// the line shows its `jj restore`. The keyboard focus on it shows the restore only without a gold button; with one the
/// preview and the line keep showing what ↩ runs.
// WHY: Flutter needs a State for the Summary and Details text controllers.
// ignore: extra_lints/avoid_stateful_widget
class _Composer extends StatefulWidget {
  const _Composer({
    required this.model,
    required this.data,
    required this.shortId,
    required this.blocked,
    required this.closing,
  });

  final InspectorViewModel model;
  final GraphCardData data;
  final String shortId;

  /// Why the run is disabled.
  final String? blocked;

  /// Whether the composer is leaving: it then keeps showing what it showed last while open.
  final bool closing;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  late final _composer = _ComposerController(widget.model.composerFields);
  final GlobalKey _contentKey = GlobalKey(debugLabel: 'inspector-composer-content');

  // The body as last built while open: while the composer leaves the model has no picks any more, and a body built from
  // it would flash the empty-pick form during the exit fade.
  Widget? _shown;

  @override
  void didUpdateWidget(_Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Every edit reaches the model at once, so an edited composer never differs from it and keeps its text under the
    // hint. An untouched one follows the description, the text it held when its run found a newer one, or the kept draft
    // that moved to its card. While a run settles the entry is still the one from before the run.
    final InspectorDraft fields = widget.model.composerFields;
    if (!widget.closing && !widget.model.composerSettling && fields != _composer.draft) {
      _composer.load(fields);
    }
  }

  @override
  void dispose() {
    _composer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _composer,
    builder: (context, _) {
      if (widget.closing && _shown != null) {
        return _shown!;
      }
      if (widget.model.discardCommand == null) {
        // Discard went with the picks; its region sends no exit, so a button that comes back must not start hot.
        _composer.discardStates
          ..update(WidgetState.hovered, false)
          ..update(WidgetState.focused, false);
      }
      return _shown = _ComposerBody(
        contentKey: _contentKey,
        composer: _composer,
        model: widget.model,
        data: widget.data,
        shortId: widget.shortId,
        blocked: widget.blocked,
      );
    },
  );
}

/// What the composer does beside showing itself: the fields' text, the highlighted menu row, the fitted command line
/// and the run. It notifies where the composer used to rebuild.
class _ComposerController extends ChangeNotifier {
  _ComposerController(this.initial) {
    discardStates.addListener(_discardChanged);
  }

  /// The model's draft when the composer was first built; the fields start with it.
  final InspectorDraft initial;

  /// The Summary field's text.
  late final summary = ZsTextEditingController(text: initial.summary);

  /// The Details field's text.
  late final details = ZsTextEditingController(text: initial.details);

  /// The split button's menu.
  final menu = ZsMenuController();

  /// The Discard button's states, from which [discardHot] comes.
  final discardStates = WidgetStatesController();

  /// The Discard button's focus; it goes with the button, where a forced `focused` state would stay.
  final discardFocus = FocusNode(debugLabel: 'inspector-composer-discard');

  /// The verb of the split button's highlighted menu row, which the preview follows meanwhile.
  ComposerVerb? highlighted;

  var _disposed = false;

  // The Discard button's hover and focus as the composer was last told. Both, as only the composer knows whether the
  // focus counts: told of "either" alone it would miss a pointer that comes or goes while Discard has the focus.
  ({bool hovered, bool focused}) _told = (hovered: false, focused: false);

  /// The fields' text.
  InspectorDraft get draft => (summary: summary.text, details: details.text);

  ({bool hovered, bool focused}) get _discard {
    final Set<WidgetState> states = discardStates.value;
    return (
      hovered: states.contains(WidgetState.hovered),
      focused: states.contains(WidgetState.focused) && discardFocus.hasFocus,
    );
  }

  /// Puts [draft] into the fields.
  void load(InspectorDraft draft) {
    summary.text = draft.summary;
    details.text = draft.details;
  }

  /// Whether Discard is hot, so that the preview, where there is one, and the command line show what it does: the pointer
  /// is on it or, while there is no run button ([splitAll]), the keyboard focus. With a run button the focus does not
  /// count, as ↩ runs that one.
  bool discardHot({required bool splitAll}) => _discard.hovered || (splitAll && _discard.focused);

  /// Runs [model]'s Discard unless [blocked] or there is none; once it is done the button stops being hot — it went with
  /// the picks. A refusal keeps the picks, the button and whether it is hot.
  void discard(InspectorViewModel model, {required String? blocked}) {
    if (blocked != null || !model.graph.hasActions || model.discardAction == null) {
      return;
    }
    unawaited(
      model.runDiscard().then((result) {
        if (result is GraphActionDone && !_disposed) {
          discardStates
            ..update(WidgetState.hovered, false)
            ..update(WidgetState.focused, false);
        }
      }),
    );
  }

  /// The verb the preview shows: the highlighted row's while it is one of [model]'s composer verbs, else the button's.
  ComposerVerb? shown(InspectorViewModel model) {
    final ComposerVerb? verb = model.composerVerb;
    final ComposerVerb? row = highlighted;
    return row != null && (row == verb || row == model.composerAlternative) ? row : verb;
  }

  /// Whether [model]'s composer may run, unless [blocked].
  bool ready(InspectorViewModel model, {required String? blocked}) =>
      blocked == null &&
      model.graph.hasActions &&
      model.composerAction != null &&
      !model.splitsEverything &&
      !model.composerSettling;

  /// A field changed: the draft goes to [model] under [key].
  void changed(InspectorViewModel model, String key) {
    model.updateComposerDraft(key, (summary: summary.text, details: details.text));
    notifyListeners();
  }

  /// The split button's menu row of [verb] was highlighted ([on]) or left.
  void highlight(ComposerVerb verb, {required bool on}) {
    if (!_disposed) {
      highlighted = on ? verb : (highlighted == verb ? null : highlighted);
      notifyListeners();
    }
  }

  /// The command line of [model]'s composer: [full] when it fits [width] at [scaler] in [direction], else the command
  /// with every `-m` paragraph cut to the most characters that fit (an end ellipsis only when even "…" alone
  /// overflows).
  String fitted(
    String full,
    double width,
    TextStyle style,
    InspectorViewModel model, {
    required TextScaler scaler,
    required TextDirection direction,
  }) {
    if (full.isEmpty) {
      return full;
    }
    bool fits(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final bool fit = painter.width <= width;
      painter.dispose();
      return fit;
    }

    if (fits(full)) {
      return full;
    }
    final int longest = InspectorViewModel.paragraphsOf(
      model.composerFields,
    ).fold(0, (most, paragraph) => math.max(most, paragraph.characters.length));
    // The largest k below the longest paragraph whose cut fits; k = 0 when none does.
    final ComposerVerb? verb = shown(model);
    var low = 0;
    int high = longest - 1;
    while (low < high) {
      final int mid = (low + high + 1) ~/ 2;
      if (fits(model.composerCommandCut(mid, verb: verb) ?? '')) {
        low = mid;
      } else {
        high = mid - 1;
      }
    }
    return model.composerCommandCut(low, verb: verb) ?? full;
  }

  /// Runs [model]'s composer as [verb] (the button's when null) unless it is not ready or [blocked].
  void run(InspectorViewModel model, {required String? blocked, ComposerVerb? verb}) {
    if (!ready(model, blocked: blocked)) {
      return;
    }
    unawaited(
      model.runComposer(verb).then((result) {
        if (result is GraphActionDone && !_disposed) {
          summary.clear();
          details.clear();
        }
      }),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    summary.dispose();
    details.dispose();
    menu.dispose();
    discardStates
      ..removeListener(_discardChanged)
      ..dispose();
    discardFocus.dispose();
    super.dispose();
  }

  void _discardChanged() {
    final ({bool hovered, bool focused}) now = _discard;
    if (_disposed || now == _told) {
      return;
    }
    _told = now;
    // The button's core drops its hover while it rebuilds disabled, inside the composer's own build: tell the composer
    // after that frame.
    final WidgetsBinding binding = WidgetsBinding.instance;
    if (binding.schedulerPhase == SchedulerPhase.persistentCallbacks) {
      binding.addPostFrameCallback((_) {
        if (!_disposed) {
          notifyListeners();
        }
      });
    } else {
      notifyListeners();
    }
  }
}

/// Picks one count, added or removed, from a file's line [stat].
typedef _StatPart = int Function(({int added, int removed}) stat);

/// The text styles of the composer's result rows: the label, the file count, the ± counts and the note.
typedef _PartStyles = ({TextStyle label, TextStyle node, TextStyle note, TextStyle stat});

/// The composer's content of [data] in [model] for the [composer] controller; [blocked] says why the run is disabled.
/// The run button is the default: ↩ runs it wherever the focus is in the composer, Cancel, Discard, Load new and the
/// menu arrow included, and nothing while it is off; ⌘↩ runs it too. While Split would take everything there is no run
/// button and so no default: ↩ then presses the focused button. [contentKey] keeps the content's elements, and with them
/// focus and hover, when the default comes or goes.
class _ComposerBody extends StatelessWidget {
  const _ComposerBody({
    required this.contentKey,
    required this.composer,
    required this.model,
    required this.data,
    required this.shortId,
    required this.blocked,
  });

  final GlobalKey contentKey;
  final _ComposerController composer;
  final InspectorViewModel model;
  final GraphCardData data;
  final String shortId;
  final String? blocked;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final String run = model.commitsAll ? strings.inspectorCommitAll : _composerVerbName(strings, model.composerVerb);
    void start() => composer.run(model, blocked: blocked);
    final Widget content = _ComposerContent(
      key: contentKey,
      composer: composer,
      model: model,
      data: data,
      shortId: shortId,
      blocked: blocked,
      run: run,
    );
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.enter, meta: true): start,
        const SingleActivator(LogicalKeyboardKey.numpadEnter, meta: true): start,
      },
      child: Semantics(
        container: true,
        label: run,
        child: CustomPaint(
          painter: _SheenPainter(colors.flSheen),
          child: Container(
            key: const ValueKey<String>('inspector-composer'),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: colors.flBorder)),
            ),
            child: model.splitsEverything ? content : ZsDefaultButtonScope(onDefault: start, child: content),
          ),
        ),
      ),
    );
  }
}

/// The composer's fields, result and command row of [data] in [model]; [run] names the run button.
class _ComposerContent extends StatelessWidget {
  const _ComposerContent({
    required this.composer,
    required this.model,
    required this.data,
    required this.shortId,
    required this.blocked,
    required this.run,
    super.key,
  });

  final _ComposerController composer;
  final InspectorViewModel model;
  final GraphCardData data;
  final String shortId;
  final String? blocked;
  final String run;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final bool isAt = data.isWorkingCopy;
    final bool splitAll = model.splitsEverything;
    final bool hot = composer.discardHot(splitAll: splitAll) && model.discardCommand != null;
    final ZanshinFfiException? error = model.composerError;
    final TextStyle note = ZsType.secondary.copyWith(fontSize: 11.5, height: 1.45, color: colors.textDim);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: <Widget>[
        // Split cannot take every change (it would leave an empty one): only the hint and Cancel show. The
        // draft stays in the controllers and shows again once a pick goes.
        if (!splitAll) ...<Widget>[
          if (model.composerDescribedMeanwhile(data.key))
            _DescriptionChangedHint(
              identifier: 'inspector-composer-load-new',
              onLoad: () => model.loadNewComposerDescription(data.key),
            ),
          _ComposerFields(composer: composer, model: model, dataKey: data.key, blocked: blocked),
          _ComposerResult(composer: composer, model: model, isAt: isAt, hot: hot, note: note),
        ],
        // One row widget in both cases, so Discard keeps its element when the split-all case flips.
        _ComposerCommandRow(
          composer: composer,
          model: model,
          data: data,
          shortId: shortId,
          blocked: blocked,
          run: run,
          splitAll: splitAll,
          hot: hot,
          isAt: isAt,
          note: note,
        ),
        if (error != null)
          JjMessageText(
            error.context ?? error.code,
            key: const ValueKey<String>('inspector-composer-error'),
            style: note.copyWith(color: colors.warn),
          ),
      ],
    );
  }
}

/// The composer's Summary and Details fields: a change goes to [model] under [dataKey], Return in Summary runs it
/// unless [blocked].
class _ComposerFields extends StatelessWidget {
  const _ComposerFields({required this.composer, required this.model, required this.dataKey, required this.blocked});

  final _ComposerController composer;
  final InspectorViewModel model;
  final String dataKey;
  final String? blocked;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: <Widget>[
        ZsTextField(
          controller: composer.summary,
          size: ZsTextFieldSize.md,
          placeholder: composer.shown(model) == ComposerVerb.commit
              ? strings.inspectorComposerSummaryAt
              : strings.inspectorComposerSummarySplit,
          label: strings.inspectorSummary,
          identifier: 'inspector-composer-summary',
          onChanged: (_) => composer.changed(model, dataKey),
          onSubmitted: (_) => composer.run(model, blocked: blocked),
        ),
        ZsTextField(
          controller: composer.details,
          size: ZsTextFieldSize.md,
          multiline: true,
          placeholder: strings.inspectorDetails,
          label: strings.inspectorDetails,
          identifier: 'inspector-composer-details',
          onChanged: (_) => composer.changed(model, dataKey),
        ),
      ],
    );
  }
}

/// The composer's result preview of [model]: the rest and the selected part with the line between them; [isAt] on @,
/// [hot] while Discard is hot, [note] the notes' style.
class _ComposerResult extends StatelessWidget {
  const _ComposerResult({
    required this.composer,
    required this.model,
    required this.isAt,
    required this.hot,
    required this.note,
  });

  /// The rows' styles in [colors], with [note] for the notes.
  static _PartStyles _styles(ZsColors colors, TextStyle note) {
    final TextStyle node = ZsType.secondary.copyWith(fontSize: 12, color: colors.textDim);
    return (
      label: node.copyWith(
        fontWeight: FontWeight.w600,
        fontVariations: const <FontVariation>[FontVariation.weight(600)],
        color: colors.text,
      ),
      node: node,
      note: note,
      stat: ZsType.id.copyWith(fontSize: ZsType.fsSm),
    );
  }

  final _ComposerController composer;
  final InspectorViewModel model;
  final bool isAt;
  final bool hot;
  final TextStyle note;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final paths = <String>[for (final FileChange file in model.entry?.fileChanges ?? const []) file.path];
    // On @ with nothing checked the bare `jj commit` takes every file.
    final bool all = model.commitsAll;
    final List<String> bookmarks = model.composerBookmarks;
    final ComposerVerb? shown = composer.shown(model);
    final ComposerPart? landing = shown == null ? null : model.bookmarksLandOn(shown);
    // `jj restore` leaves the bookmarks on the change: while Discard is hot they show on its Keeps row.
    final ComposerPart? chipsOn = bookmarks.isEmpty ? null : (hot ? ComposerPart.rest : landing);
    final _PartStyles styles = _styles(colors, note);
    final Color faint = colors.textFaint;
    return Stack(
      key: const ValueKey<String>('inspector-composer-result'),
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: Column(
            spacing: 2,
            children: <Widget>[
              _ComposerRestRow(
                model: model,
                files: all ? const <String>[] : paths.where((p) => !model.isPicked(p)).toList(),
                isAt: isAt,
                hot: hot,
                bookmarks: chipsOn == ComposerPart.rest ? bookmarks : const <String>[],
                styles: styles,
              ),
              _ComposerSelectedRow(
                model: model,
                files: all ? paths : paths.where(model.hasPick).toList(),
                isAt: isAt,
                hot: hot,
                summary: composer.summary.text.split('\n').first,
                bookmarks: chipsOn == ComposerPart.selected ? bookmarks : const <String>[],
                styles: styles,
              ),
            ],
          ),
        ),
        // The line from the rest down to the selected part (DS kit.css:135).
        Positioned(
          left: 8.25,
          top: 17,
          width: 1.5,
          height: 16,
          child: ColoredBox(color: faint.withValues(alpha: faint.a * .7)),
        ),
      ],
    );
  }
}

/// The composer's rest row: what stays (or, while [hot], what Discard keeps) with [files] of [model]; [isAt] on @,
/// [bookmarks] the chips it shows.
class _ComposerRestRow extends StatelessWidget {
  const _ComposerRestRow({
    required this.model,
    required this.files,
    required this.isAt,
    required this.hot,
    required this.bookmarks,
    required this.styles,
  });

  final InspectorViewModel model;
  final List<String> files;
  final bool isAt;
  final bool hot;
  final List<String> bookmarks;
  final _PartStyles styles;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    final String subject = InspectorViewModel.draftFrom(model.description ?? '').summary;
    return _PartRow(
      dot: _PartDot(chosen: false, hot: hot, isAt: isAt),
      label: <Widget>[
        if (isAt) ...<Widget>[
          ZanshinIcon(ZI.workingCopyAt, size: ZsIconSize.sm, color: colors.co),
          Text(
            hot ? strings.inspectorComposerKeepsAt : strings.inspectorComposerNewWorkingCopy,
            style: styles.label,
          ),
        ] else
          Text(hot ? strings.inspectorComposerThisKeeps : strings.inspectorComposerRest, style: styles.label),
        if (bookmarks.isNotEmpty)
          Flexible(
            child: _ComposerChips(part: ComposerPart.rest, bookmarks: bookmarks),
          ),
      ],
      meta: files.isEmpty
          ? Text(strings.inspectorComposerEmpty, style: styles.node)
          : _PartCount(model: model, files: files, chosen: false, node: styles.node, stat: styles.stat),
      note: _PartNote(
        hot
            ? strings.inspectorComposerDiscardStays
            : isAt
            ? strings.inspectorComposerStays
            : strings.inspectorComposerKeeps(subject),
        style: styles.note,
      ),
    );
  }
}

/// The composer's selected row: the new change with [files] of [model] and the [summary] it takes, or, while [hot],
/// what Discard drops; [isAt] on @, [bookmarks] the chips it shows.
class _ComposerSelectedRow extends StatelessWidget {
  const _ComposerSelectedRow({
    required this.model,
    required this.files,
    required this.isAt,
    required this.hot,
    required this.summary,
    required this.bookmarks,
    required this.styles,
  });

  final InspectorViewModel model;
  final List<String> files;
  final bool isAt;
  final bool hot;
  final String summary;
  final List<String> bookmarks;
  final _PartStyles styles;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    if (hot) {
      return _PartRow(
        dot: _PartDot(chosen: true, hot: hot, isAt: isAt),
        label: <Widget>[
          Text(
            strings.inspectorComposerDiscarded,
            key: const ValueKey<String>('inspector-composer-discarded'),
            style: styles.label.copyWith(color: colors.rem),
          ),
        ],
        meta: _PartCount(model: model, files: files, chosen: true, node: styles.node, stat: styles.stat),
        note: _PartNote(strings.inspectorComposerDiscardBack, style: styles.note, color: colors.rem),
      );
    }
    return _PartRow(
      dot: _PartDot(chosen: true, hot: hot, isAt: isAt),
      label: <Widget>[
        Text(strings.inspectorComposerSelected, style: styles.label),
        if (bookmarks.isNotEmpty)
          Flexible(
            child: _ComposerChips(part: ComposerPart.selected, bookmarks: bookmarks),
          ),
      ],
      meta: files.isEmpty
          ? Text(strings.inspectorComposerNothingYet, style: styles.node)
          : _PartCount(model: model, files: files, chosen: true, node: styles.node, stat: styles.stat),
      note: summary.isEmpty
          ? _PartNote(strings.inspectorComposerNoDescription, style: styles.note)
          : _PartNote(strings.inspectorComposerMessage(summary), style: styles.note, color: colors.text),
    );
  }
}

/// The change's local [bookmarks] on [part] (Inspector Extras Study `.xs-bm`): an `--accent` bookmark glyph and the name
/// in mono 11 on an `--fl-on` pill 18 high. Chips that do not fit are cut at the row's free space.
class _ComposerChips extends StatelessWidget {
  const _ComposerChips({required this.part, required this.bookmarks});

  final ComposerPart part;
  final List<String> bookmarks;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final ZsColors colors = ZsColors.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: <Widget>[
          for (final String name in bookmarks)
            ZsTooltip(
              message: strings.inspectorComposerBookmarkHere(name),
              child: Container(
                key: ValueKey<String>('inspector-composer-bookmark-${part.name}-$name'),
                height: 18,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: colors.flOn,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: <Widget>[
                    ZanshinIcon(ZI.bookmark, size: ZsIconSize.xs, color: colors.accent),
                    Text(
                      name,
                      softWrap: false,
                      style: ZsType.id.copyWith(fontSize: ZsType.fsSm, color: colors.text, height: 1),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The composer's bottom row: the command line, Discard, Cancel and, unless [splitAll], the run button named [run];
/// [hot] while Discard is hot, [isAt] on @.
class _ComposerCommandRow extends StatelessWidget {
  const _ComposerCommandRow({
    required this.composer,
    required this.model,
    required this.data,
    required this.shortId,
    required this.blocked,
    required this.run,
    required this.splitAll,
    required this.hot,
    required this.isAt,
    required this.note,
  });

  final _ComposerController composer;
  final InspectorViewModel model;
  final GraphCardData data;
  final String shortId;
  final String? blocked;
  final String run;
  final bool splitAll;
  final bool hot;
  final bool isAt;
  final TextStyle note;

  @override
  Widget build(BuildContext context) {
    final String? discardCommand = model.discardCommand;
    return Row(
      spacing: 6,
      children: <Widget>[
        Expanded(
          child: _ComposerCommandLine(composer: composer, model: model, splitAll: splitAll, hot: hot, note: note),
        ),
        if (discardCommand != null)
          _ComposerDiscard(composer: composer, model: model, blocked: blocked, command: discardCommand),
        if (splitAll || !isAt)
          ZsButton(
            label: context.l10n.inspectorCancel,
            onPressed: model.clearPicks,
            identifier: 'inspector-composer-cancel',
          ),
        if (!splitAll)
          _ComposerRunButton(
            composer: composer,
            model: model,
            data: data,
            shortId: shortId,
            blocked: blocked,
            run: run,
          ),
      ],
    );
  }
}

/// The composer's command line: the restore Discard runs while [hot], the split-all hint in [note] when [splitAll],
/// else [model]'s command fitted to the row.
class _ComposerCommandLine extends StatelessWidget {
  const _ComposerCommandLine({
    required this.composer,
    required this.model,
    required this.splitAll,
    required this.hot,
    required this.note,
  });

  final _ComposerController composer;
  final InspectorViewModel model;
  final bool splitAll;
  final bool hot;
  final TextStyle note;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final TextStyle commandStyle = DefaultTextStyle.of(
      context,
    ).style.merge(ZsType.command.copyWith(fontSize: ZsType.fsSm, color: colors.textFaint));
    if (hot) {
      // The restore Discard runs, in `--rem` (feedback-study.css `.fs-cmd-rem`).
      return Text(
        model.discardCommand ?? '',
        key: const ValueKey<String>('inspector-composer-command'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: commandStyle.copyWith(color: colors.rem),
      );
    }
    if (splitAll) {
      return Text(
        context.l10n.inspectorSplitAllHint,
        key: const ValueKey<String>('inspector-composer-hint'),
        style: note,
      );
    }
    // Nothing checked on another change: no command. The line follows a highlighted menu row; the button's tooltip
    // keeps naming its own verb.
    final String command = model.composerCommandAs(composer.shown(model)) ?? '';
    return LayoutBuilder(
      builder: (_, constraints) => Text(
        composer.fitted(
          command,
          constraints.maxWidth,
          commandStyle,
          model,
          scaler: MediaQuery.textScalerOf(context),
          direction: Directionality.of(context),
        ),
        key: const ValueKey<String>('inspector-composer-command'),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: commandStyle,
      ),
    );
  }
}

/// The composer's Discard with its tooltip naming [command]; it runs [model]'s Discard through [composer] unless
/// [blocked].
class _ComposerDiscard extends StatelessWidget {
  const _ComposerDiscard({required this.composer, required this.model, required this.blocked, required this.command});

  final _ComposerController composer;
  final InspectorViewModel model;
  final String? blocked;
  final String command;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    return ZsTooltip(
      message: blocked ?? strings.tipDiscard,
      cmd: command,
      child: ZsButton(
        label: strings.inspectorDiscard,
        variant: ZsButtonVariant.danger,
        onPressed: blocked == null && model.graph.hasActions ? () => composer.discard(model, blocked: blocked) : null,
        disabledReason: blocked,
        focusNode: composer.discardFocus,
        statesController: composer.discardStates,
        identifier: 'inspector-composer-discard',
      ),
    );
  }
}

/// The composer's run button named [run]: a split button with both verbs' menu rows when [model] offers two, else a
/// plain button; it runs through [composer] unless [blocked].
class _ComposerRunButton extends StatelessWidget {
  const _ComposerRunButton({
    required this.composer,
    required this.model,
    required this.data,
    required this.shortId,
    required this.blocked,
    required this.run,
  });

  /// Where a verb leaves the bookmarks, said under its menu row while the two verbs differ.
  static String? _landsNote(AppLocalizations strings, InspectorViewModel model, ComposerVerb verb) {
    if (!model.composerBookmarksDiffer) {
      return null;
    }
    final List<String> bookmarks = model.composerBookmarks;
    final int count = bookmarks.length;
    final String names = switch (count) {
      1 => bookmarks.single,
      2 => strings.inspectorComposerBookmarkPair(bookmarks.first, bookmarks.last),
      _ => strings.inspectorComposerBookmarkCount(count),
    };
    return model.bookmarksLandOn(verb) == ComposerPart.rest
        ? strings.inspectorComposerBookmarksMove(names, count)
        : strings.inspectorComposerBookmarksStay(names, count);
  }

  /// [button]'s menu row of [verb], enabled while [ready]; highlighting it previews [verb].
  static ZsMenuItem _verbRow(
    _ComposerRunButton button,
    AppLocalizations strings,
    ComposerVerb verb, {
    required bool ready,
  }) {
    final _ComposerController composer = button.composer;
    final InspectorViewModel model = button.model;
    return ZsMenuItem(
      label: _composerVerbName(strings, verb),
      cmd: verb == ComposerVerb.split
          ? GraphSplit(button.shortId, message: const <String>[]).command
          : GraphCommit(button.data.key, message: const <String>[]).command,
      note: _landsNote(strings, model, verb),
      noteIcon: ZI.bookmark,
      enabled: ready,
      identifier: 'inspector-composer-${verb.name}',
      onHighlight: (on) => composer.highlight(verb, on: on),
      onSelected: () => composer.run(model, blocked: button.blocked, verb: verb),
    );
  }

  final _ComposerController composer;
  final InspectorViewModel model;
  final GraphCardData data;
  final String shortId;
  final String? blocked;
  final String run;

  @override
  Widget build(BuildContext context) {
    final AppLocalizations strings = context.l10n;
    final bool ready = composer.ready(model, blocked: blocked);
    final ComposerVerb? verb = model.composerVerb;
    final ComposerVerb? alternative = model.composerAlternative;
    final String labelCommand = model.composerCommand ?? '';
    final String? runCmd = labelCommand.isEmpty ? null : labelCommand;
    final String? runTip =
        blocked ??
        (runCmd == null
            ? null
            : model.commitsAll
            ? strings.tipCommitAll
            : verb == ComposerVerb.split
            ? strings.tipSplit
            : strings.tipCommit);
    void start([ComposerVerb? verb]) => composer.run(model, blocked: blocked, verb: verb);
    final Widget runButton = alternative != null && verb != null
        ? ZsSplitButton(
            label: run,
            controller: composer.menu,
            variant: ZsButtonVariant.primary,
            onPressed: ready ? start : null,
            disabledReason: blocked,
            tooltip: runTip,
            cmd: runCmd,
            menuDisabledReason: blocked,
            identifier: 'inspector-composer-run',
            entries: <ZsMenuEntry>[
              _verbRow(this, strings, verb, ready: ready),
              _verbRow(this, strings, alternative, ready: ready),
            ],
          )
        : ZsButton(
            label: run,
            variant: ZsButtonVariant.primary,
            onPressed: ready ? start : null,
            disabledReason: blocked,
            identifier: 'inspector-composer-run',
          );
    return runButton is ZsButton && runTip != null
        ? ZsTooltip(message: runTip, cmd: runCmd, child: runButton)
        : runButton;
  }
}

/// [verb]'s button and menu label.
String _composerVerbName(AppLocalizations strings, ComposerVerb? verb) =>
    verb == ComposerVerb.split ? strings.inspectorSplit : strings.inspectorCommit;

/// A composer result row 24 high: [dot], [label], [meta], then [note] at the right.
class _PartRow extends StatelessWidget {
  const _PartRow({required this.dot, required this.label, required this.meta, required this.note});

  final Widget dot;
  final List<Widget> label;
  final Widget meta;
  final Widget note;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 24,
    child: Row(
      spacing: 8,
      children: <Widget>[
        dot,
        ...label,
        meta,
        Expanded(
          child: Align(alignment: Alignment.centerRight, child: note),
        ),
      ],
    ),
  );
}

/// A composer result row's dot, filled while [chosen]; [hot] while Discard is hot, [isAt] on @.
class _PartDot extends StatelessWidget {
  const _PartDot({required this.chosen, required this.hot, required this.isAt});

  final bool chosen;
  final bool hot;
  final bool isAt;

  // While Discard is hot the selected part is the discarded one: its dot is `--rem` (feedback-study.css `.fs-gone`).
  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    return Container(
      width: 9,
      height: 9,
      margin: const EdgeInsets.symmetric(horizontal: 2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: chosen ? (hot ? colors.rem : colors.accent) : null,
        border: Border.all(
          width: 1.5,
          color: chosen
              ? (hot ? colors.rem : colors.accentLine)
              : isAt
              ? colors.co
              : colors.textFaint,
        ),
        boxShadow: !chosen && isAt ? <BoxShadow>[BoxShadow(color: colors.coSoft, spreadRadius: 3)] : null,
      ),
    );
  }
}

/// The file count and ± of [files] in a composer part: in the selected part ([chosen]) their picked sections' (all of
/// a file when whole), in the rest the remainder.
class _PartCount extends StatelessWidget {
  const _PartCount({
    required this.model,
    required this.files,
    required this.chosen,
    required this.node,
    required this.stat,
  });

  final InspectorViewModel model;
  final List<String> files;
  final bool chosen;
  final TextStyle node;
  final TextStyle stat;

  @override
  Widget build(BuildContext context) {
    final ZsColors colors = ZsColors.of(context);
    final bool all = model.commitsAll;
    final bool sums = model.hasSummary;
    int part(String p, _StatPart of) {
      final FileDiff? file = model.summaryOf(p);
      final int whole = of((added: file?.added ?? 0, removed: file?.removed ?? 0));
      final int picked = all ? whole : of(model.pickedStat(p));
      return chosen ? picked : whole - picked;
    }

    final int added = files.fold(0, (sum, p) => sum + part(p, (s) => s.added));
    final int removed = files.fold(0, (sum, p) => sum + part(p, (s) => s.removed));
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: <Widget>[
        Text(context.l10n.inspectorFileCount(files.length), style: node),
        if (sums && added > 0) Text('+$added', style: stat.copyWith(color: colors.add)), // l10n-ignore: a count
        if (sums && removed > 0) Text('−$removed', style: stat.copyWith(color: colors.rem)), // l10n-ignore: a count
      ],
    );
  }
}

/// A composer result row's note, one line in [style], in [color] when given.
class _PartNote extends StatelessWidget {
  const _PartNote(this.text, {required this.style, this.color});

  final String text;
  final TextStyle style;
  final Color? color;

  @override
  Widget build(BuildContext context) => Text(
    text,
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: style.copyWith(color: color, height: 1),
  );
}
