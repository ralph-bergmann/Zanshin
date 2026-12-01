# Code-Review: gesamter Quelltext

Datum: 2026-11-30 · Stand: `e1f92511` (main, Arbeitsverzeichnis sauber) · Scope: rund 220.000 Zeilen
handgeschriebener Produktivcode in `crates/`, `packages/`, `app/lib` und `app/macos`.
Storys dazu: Epic 14 in `epics.md`.

## Kurzfassung

Der Code ist in gutem Zustand. Kein Reviewer hat einen Fehler gefunden, der Speicher beschädigt oder Daten
unwiederbringlich zerstört. Von 52 gemeldeten Fehlern ist einer als schwer eingestuft: Ein Projekt zu schließen
oder zu wechseln wartet auf einen laufenden Fetch, Poll oder Push des alten Repositorys, und nichts bricht diesen
ab (A1). Zwei weitere können eine ungewollte Änderung auslösen: ein Drop auf die falsche Karte nach dem Scrollen
(G2) und eine Datei-Auswahl, die als Pfadpräfix mehr trifft als angekreuzt (I7). Beide sind nicht reproduziert;
nach dem Projektgrundsatz ist jede Mutation per `jj undo` umkehrbar.

Zwei weitere Lesedurchgänge über die zuvor ungelesenen Teile stehen in §9 und §10. Der zweite fand neun Fehler
(N1 bis N9) und bestätigte J1, der dritte 43 (D1 bis D43). Keiner davon ist schwer. Vier der mittleren sind
selbst nachgelesen und betreffen alltägliche Wege: Im Push-Sheet gibt „Allow" die Checkbox nicht frei (D16), und
„Rename mine…" lässt sich mit dem vorgeschlagenen Namen nicht bestätigen (D17). Settings setzt Revset-Symbole
nach einer falschen Regel in Anführungszeichen (D24) und schickt Textwerte roh an `jj config set` (D25).
Die in §1 und §9.5 genannten Lücken sind damit geschlossen.

Ein Pilot hat danach einen Teil der Tests geprüft (§11): 444 Tests der Oberfläche und alle 511 Szenarien des
Parity-Orakels. Die Tests schreiben selten etwas Falsches fest. Zwei Tests nageln den Kopier-Fehler I1 fest, und
einer erwartet im Kartenmenü einen Text, der von Story und Design-System abweicht (T2, entschieden in §13).
Häufiger können die Tests einen Fehler nicht sehen: Der Nachweis läuft gegen das Modell oder eine Attrappe, und
kein Orakel-Szenario nennt das Ergebnis, das es erwartet.

Eine zweite Runde hat die Tests von Inspektor, Graph-Aktionen, Rail-Panels und Projects gelesen (§12), rund 640
Tests. Dort schreiben mehr Tests einen bekannten Fehler fest: sechs der 31 betrachteten Fehler, darunter die
Dateiform `root:` aus I7, die in 58 Zeilen von vier Testdateien steht. Acht Fehler verdeckt eine Attrappe, elf haben keinen Test. Die
Reviewer bemerkten dabei elf mögliche Fehler am Produkt (P1 bis P11); zwei kleine habe ich selbst nachgelesen.
Ungelesen bleiben rund 163.000 Testzeilen und generierter Code (§10.8, §12.8). Die acht Fragen, die danach
offen waren, hat Ralph am 2026-12-01 entschieden (§13).

Die Schwächen sind struktureller Art:

1. Der Code ist umfangreich und wiederholt sich. Laut den Reviewern steht ein Verb in `zanshin_core` an sechs
   Stellen, und in `zanshin-ffi` wiederholen sich drei Fünfzeiler je 73- bis 115-mal. 18 Produktivdateien haben
   mehr als 2.000 Zeilen.
2. Die meisten UI-Fehler sitzen an zwei Nähten: zwischen Scrollen, Ziehen und Neuladen im Graphen und zwischen
   Textfeldern und Modell im Inspektor.
3. Die Dokumentation läuft dem Code nach. `project-context.md` beschreibt an mehreren Stellen einen Stand, den es
   nicht gibt, und 3.316 Kommentarzeilen verweisen auf Storys.
4. Der Rust-Workspace steht auf Edition 2021 bei Toolchain 1.99.1. Das ist die einzige veraltete
   Grundsatzentscheidung.

## 1. Vorgehen und Grenzen

Acht Reviewer haben je einen Bereich gelesen. Ich habe Build, Abhängigkeiten und Konfiguration selbst geprüft
und 13 der gemeldeten Fehler am Code nachgelesen. Die Spalte „Stand" in §2 sagt, worauf ein Befund beruht:

- **gelesen**: Ich habe die genannten Stellen selbst gelesen, und sie stimmen mit der Meldung überein.
- **teils**: Ich habe einen Teil der Kette gelesen; der Rest stammt vom Reviewer.
- **Reviewer**: Ich habe nichts davon nachgeprüft.

Was dieser Bericht nicht leistet:

- Nichts wurde gebaut oder ausgeführt, und kein Befund ist reproduziert. Ausnahmen: `flutter pub get` (nach
  `cargo make clean`) und zwei gültige Läufe `dart analyze --plugins` (Paket `app`; zwei Testdateien vom
  Wurzelverzeichnis), beide mit leerer Ausgabe und Exit 0. Eine Gegenprobe mit einer Datei, die sicher einen
  Plugin-Befund hat, habe ich nicht gemacht; die leere Ausgabe beweist also nicht, dass die Plugins liefen.
- Die Sprachserver fielen nach `cargo make clean` weitgehend aus. Aufrufer und Duplikate wurden mit `rg`
  gesucht und sind nicht über Symbole aufgelöst.
- Die Tests (rund 185.000 Zeilen) wurden nur durchsucht, ob ein vermuteter Fehler festgeschrieben ist.
- Im ersten Durchgang blieben unter anderem ungelesen: etwa ein Drittel von `push.rs` (den dortigen
  `CommitsValidator` hat der zweite jj-Reviewer gelesen), `revert.rs`, `parallelize.rs`, `simplify_parents.rs`,
  `workspace.rs`; der Geometrie-Teil von `route_classes.dart`; die Eintrags-Builder von `graph_card_menu.dart`
  (945 Zeilen); viele Zeilen-Widgets des Inspektors; 20 kleine Graph-Dateien; die Token-Tabellen von
  `zanshin_ui` Wert für Wert; der Rumpf von `schemas/envelope.fbs`; `zanshin-parity`. Den größten Teil davon hat
  ein zweiter Durchgang nachgelesen (§9), den Rest ein dritter (§10). Was danach noch ungelesen ist, steht in
  §10.8.
- Kein Punkt aus §4 (Optimierung) wurde gemessen.

Zum Ablauf:

- Drei meiner Zählungen im Zwischenstand waren falsch: Story-Verweise, TODOs und `#[allow]`, jeweils „keine".
  Bei den ersten beiden lag es an `\b`, das `git grep -E` auf macOS nicht als Wortgrenze versteht; die Ursache
  der dritten kenne ich nicht. Die Zahlen in diesem Bericht stammen aus `rg`.
- Reviewer haben gegen den Auftrag drei Kopien von jj-Quelldateien ins Scratchpad der Sitzung geschrieben; nur
  eine davon wurde gemeldet. Sie waren bytegleich mit v0.47.1 und sind gelöscht. Ein Reviewer hat einmal `sed -n`
  benutzt. Im Repository wurde nichts verändert.
- Der Editor zeigte `avoid_long_functions` für `main` in Testdateien an, `dart analyze --plugins` meldet dort
  nichts. Die Ursache kenne ich nicht; das Startverzeichnis ist es nicht. Der Punkt betrifft `../lints` und ist
  kein Befund dieses Berichts.

## 2. Fehler

Die Tabellen fassen die 52 Meldungen in 49 Zeilen zusammen. Schweregrade stammen von den Reviewern.
Zwischenstufen wie „niedrig bis mittel" habe ich gerundet: I3 auf mittel, J3, J4, I4, B3, B5 und X3 auf niedrig.
J1 hat der Reviewer als mittel eingestuft; wegen des engen Auslösers halte ich ihn eher für niedrig.

### 2.1 App: Schließen, Sync, Menü

| # | Befund | Schwere | Stand |
|---|---|---|---|
| A1 | Projekt schließen oder wechseln wartet auf den Fetch, Poll oder Push des alten Repositorys. `_close` und `_switchTo` warten in der seriellen Queue auf `_closeRepo` (`project_session.dart:453`, `:469`), der Worker stellt `CloseRepoCommand` hinter den Netzwerkaufruf (`zanshin_worker.dart:5424-5459`), und `SyncModel` bricht nichts ab. Laut Reviewer steht die App bei unerreichbarem Remote, bis git aufgibt. | hoch | teils |
| A2 | Ein laufender Clone hält die Queue von `ProjectSession`. Projects währenddessen zu schließen lässt ihn ohne Abbruchmöglichkeit weiterlaufen; als letztes Fenster beendet es den Prozess mitten im Clone. | mittel | Reviewer |
| A3 | Nicht gefangene asynchrone Fehler gehen nur an `dart:developer` (`main.dart:89-95`) und fehlen damit im Log eines Release-Builds. | mittel | Reviewer |
| A4 | Change- und Go-Kürzel wirken auf den Graphen, während ein anderes Fenster aktiv ist. ⌘⌫ im Projects-Fenster kann den gewählten Change verwerfen. | mittel | Reviewer |
| A5 | `PushSheetModel.push` bleibt bei jedem Fehler außer `ZanshinFfiException` für immer in `pushing`. | niedrig | Reviewer |
| A6 | „Track" auf einem alten „Opened"-Toast läuft auf einem geschlossenen Handle. | niedrig | Reviewer |
| A7 | Das Fetch-Fix-it im Push-Sheet umgeht `SyncModel`; Statuspunkt und Badge können hängen bleiben. | niedrig | Reviewer |

Zu A1: Nicht gelesen habe ich, ob `repo.close()` bis zur Antwort des Workers wartet. Eine Stelle schließt
bereits ohne zu warten (`project_session.dart:255`).

### 2.2 Graph: Leinwand und Modell

| # | Befund | Schwere | Stand |
|---|---|---|---|
| G1 | Ein weiter „Go to"-Sprung korrigiert die Scroll-Position ohne Benachrichtigung; Minimap und Overlay-Ebenen bleiben am alten Offset bis zum nächsten Scroll-Tick. | mittel | Reviewer |
| G2 | Scrollt die Leinwand unter einem ruhenden Zieh-Zeiger, bleibt das Drop-Ziel auf der weggescrollten Karte. Loslassen führt das Verb auf ihr aus. `_resolveDropTarget` hat nur zwei Aufrufer (`graph_canvas.dart:789`, `:883`), die Scroll-Listener gehören nicht dazu. | mittel | teils |
| G3 | Eine Layout-Anfrage, die beim Start eines Drags schon läuft, landet mitten im Drag. `drag.holding` wird nur für neue Anfragen geprüft (`graph_view_model.dart:1042`), nicht in `_run` (`:1078-1081`). | mittel | gelesen |
| G4 | Ein Watcher-Fehler setzt `_degraded`, das nie gelesen und nie zurückgesetzt wird (`graph_view_model.dart:1007`). Der Graph kann ohne Hinweis veralten. | mittel | gelesen |
| G5 | Abandon leert die Auswahl auch dann, wenn ein anderer Change verworfen wurde. | niedrig | Reviewer |
| G6 | Der `OverlayEntry` des Drag-Ghosts wird entfernt, aber nie disposed (`graph_view.dart:264-270`, `:456-457`). | niedrig | gelesen |

Zu G2: Ob ein Mausrad-Scroll während eines Drags ankommt, wurde nicht ausprobiert. Vor dem Fix reproduzieren.

### 2.3 Graph: Inspektor, Diff, Suche

| # | Befund | Schwere | Stand |
|---|---|---|---|
| I1 | Kopieren mehrerer Diff-Zeilen verliert jeden Zeilenumbruch. Der Test schreibt das fest: Er erwartet die Zeilen 38 bis 46 mit `.join()` ohne Trenner (`inspector_diff_view_test.dart:2739-2757`). Laut Reviewer mischt Side-by-side zusätzlich beide Seiten. | mittel | gelesen |
| I2 | Ein zweiter Commit direkt nach dem ersten legt einen leeren Commit an, weil der Composer vor dem Neuladen wieder frei ist. | mittel | Reviewer |
| I3 | Composer- und Describe-Felder zeigen einen Text, das Kommando sendet einen anderen. Die Textcontroller werden einmal gefüllt und danach nicht mit dem Modell abgeglichen. | mittel | Reviewer |
| I4 | Das Squash-Formular schließt sich sofort wieder, wenn die Arbeitskopie ungesicherte Änderungen hat. | niedrig | Reviewer |
| I5 | Der „Viewed"-Schalter wirkt auf eine andere Datei als die angezeigte, solange ein Diff lädt. | niedrig | Reviewer |
| I6 | Squash entfällt ohne Rückmeldung, wenn sich die Auswahl während des Plan-Lesens ändert. | niedrig | Reviewer |
| I7 | Ganze Dateien werden als Pfadpräfix gesendet (`root:<pfad>`, `graph_actions.dart:300`, `:375`, `:427`, `:473`). `root:` trifft laut jj-Doku eine Datei oder alles unter einem Verzeichnis, `root-file:` genau eine Datei (`docs/filesets.md:44-46` @ v0.47.1). Löscht ein Change die Datei `foo` und legt `foo/a.txt` an, trifft die Auswahl von `foo` beide; bei Discard ginge mehr zurück als angekreuzt. | niedrig | teils |
| I8 | Geöffnete Whitespace-Lücken überleben einen geänderten Diff derselben Datei. | niedrig | Reviewer |
| I9 | Das Suchkürzel `/` feuert je nach Tastaturbelegung auch bei `?`. | niedrig | Reviewer |

Zu I1: Ob das Verhalten gewollt ist, weiß ich nicht. Der Test prüft eigentlich das Ziehen bei Zoom und
horizontalem Scrollen; die Erwartung ohne Zeilenumbruch wirkt mit eingefroren. Nach Entscheidung 14.a wird es
geändert.
Der Reviewer fand keinen Weg, auf dem eine Teilauswahl von Hunks auf falsche Zeilen abgebildet wird.

### 2.4 `zanshin-jj`: Abweichungen von der CLI

Bis auf J4 sind die Befunde hier Abweichungen vom beobachtbaren Verhalten der CLI bei v0.47.1. Nach der
Projektregel sind sie entschieden: beheben.

| # | Befund | Schwere | Stand |
|---|---|---|---|
| J1 | `git push` prüft den Root-Commit, wenn `immutable_heads()` leer auswertet, und verweigert den Push. Die CLI hängt `root()` an (`frontend/src/revset_util.rs:57-58`), Zanshins `immutable_heads_expression` nicht (`revset.rs:1187`, benutzt in `push.rs:1643`, `:721-723`). | mittel | gelesen |
| J2 | Das Revset-Parsen ignoriert `[fileset-aliases]` (`revset.rs:602`, `:655`). `files(SRC)` im Graphen findet nichts, im Template funktioniert derselbe Ausdruck. | mittel | Reviewer |
| J3 | `abandon` mit mehreren Zielen schreibt eine andere Op-Log-Beschreibung als `jj abandon`: Argumentreihenfolge und Duplikate statt eines `IndexSet` (`mutate.rs:1514-1524`, `:1600-1608`; CLI `abandon.rs:87`, `:182-188`). | niedrig | teils |
| J4 | `Repo::diff_lines` kann bei `-w`/`-b` einen unveränderten Block als reine Links-Zeilen liefern. | niedrig | Reviewer |
| J5 | Vier Verben machen den Snapshot, bevor sie ein fehlendes Pflichtargument ablehnen: `bookmark_create`, `bookmark_delete`, `file_track`, `file_untrack` laufen über `with_verb`, die Geschwister über `with_checked_verb` (`repo.rs:3203`, `:3235`, `:5039`, `:5085`). | niedrig | teils |
| J6 | `git remote add/remove/rename` schreiben den rohen Remote-Namen in die Op-Beschreibung, die CLI `as_symbol()`. | niedrig | Reviewer |
| J7 | `resolve` lehnt noch in der Prüfreihenfolge von v0.46.0 ab. | niedrig | Reviewer |
| J8 | `working_copy_status` liest Kopier-Datensätze nur vom ersten Parent. | niedrig | Reviewer |
| J9 | Das eingebaute `revsets.log` überdeckt den CLI-Standard `builtin_log()`. | niedrig | Reviewer |

Zu J1: Mit Standardkonfiguration tritt der Fehler nicht auf, weil `trunk()` auf `root()` zurückfällt
(`cli/src/config/revsets.toml:26-35`). Er braucht ein überschriebenes `immutable_heads()`, das leer auswertet,
und ein Remote ohne bekannte Refs. Der jj-Reviewer des zweiten Durchgangs hat J1 auf Nachfrage bestätigt
(§9.3). Zu J3: Die Reihenfolge, in der die CLI das Set füllt, habe ich nicht gelesen.

### 2.5 Brücke und FFI

| # | Befund | Schwere | Stand |
|---|---|---|---|
| B1 | `_doClose` beendet den Worker, bevor es die Event-Senke abräumt. `_onWorkerDeath` macht es umgekehrt und begründet die Reihenfolge im Kommentar (`zanshin_worker.dart:3647-3660`, `:3807-3813`). | niedrig | gelesen |
| B2 | C-String-Adapter ohne NUL-Prüfung schneiden still ab (`openRepo`, `detect`, `convert`, `getChange`). Bei anderen Verben landet der abgelehnte Wert, bei `describe` die ganze Commit-Nachricht, auf WARNING im Log. | niedrig | Reviewer |
| B3 | Handles wechseln den OS-Thread (Helfer-Isolates), aber nichts prüft `RepoSession: Send`; drei SAFETY-Kommentare nennen noch „das eine Worker-Isolate". Die `unsafe impl Send`/`Sync` von `ZanshinBuf` stützen sich auf dieselbe überholte Annahme. | niedrig | Reviewer |
| B4 | `internal.panic` trägt keinen Ort und erreicht die Logdatei nicht; es gibt keinen Panic-Hook. | niedrig | Reviewer |
| B5 | Kein FFI-Span; das `debug!`-Ereignis steht in rund 110 Hüllen außerhalb von `catch`. | niedrig | Reviewer |
| B6 | Der Watcher verwirft bei vollem Kanal das neueste Ereignis; Regel und Logtext sagen „oldest". | niedrig | Reviewer |
| B7 | Rund 17 Decoder legen träge FlatBuffers-Listen in öffentliche Modelle; sie halten den ganzen Antwortpuffer am Leben. | niedrig | Reviewer |
| B8 | `_lastPreconditions` bekommt nach `closeRepo` wieder einen Eintrag; ein Cancel-Token bleibt registriert, wenn der Helfer Rust nie erreicht. | niedrig | Reviewer |

### 2.6 Controls und Swift

| # | Befund | Schwere | Stand |
|---|---|---|---|
| U1 | In einem Menü oder einer Select-Liste, die höher ist als das Fenster, scrollt die Tastatur-Markierung nicht mit. ↩ wählt dann eine Zeile, die man nicht sieht. | mittel | Reviewer |
| U2 | Ein offenes Menü bleibt offen, wenn sein Fenster den Fokus verliert. | niedrig | Reviewer |
| U3 | Das Typeahead im Menü prüft keine Modifier (`zs_menu_panel.dart:530-542`, `:612-618`). ⌘W oder ⌘, würden dann geschluckt. | niedrig | teils |
| U4 | Hover in `ZsControlCore` stimmt nach Deaktivieren und Aktivieren nicht mehr. | niedrig | Reviewer |
| U5 | Die Tabs-Variante des Segmented Control meldet sich bei VoiceOver als Buttons. | niedrig | Reviewer |
| U6 | Ein fehlgeschlagener Vollbild-Wechsel lässt die Toolbar des Projektfensters verborgen (`MainWindowChrome.swift:342-354`). | niedrig | Reviewer |

Zu U3: Ob Flutter bei gedrücktem ⌘ ein Zeichen liefert, habe ich nicht geprüft.

### 2.7 Gate

| # | Befund | Schwere | Stand |
|---|---|---|---|
| X1 | Der Gate-Plan kennt das externe Lint-Plugin nicht. `toolchains()` stempelt nur `rustc` und `dart` (`gate_plan.rs:528-547`); `../lints` kommt in der Datei nicht vor. Nach einer Regeländerung dort meldet `cargo make test` „no step needed". | mittel | gelesen |
| X2 | Swift-Änderungen im Plugin `zanshin_shell_macos` planen keinen Schritt, der Swift kompiliert. | mittel | Reviewer |
| X3 | `cargo deny check advisories` läuft nur bei vollem Plan; bei reiner Dart-Arbeit bleibt ein neues Advisory unbemerkt. | niedrig | Reviewer |
| X4 | Eine umbenannte Datei fällt im Coverage-Ratchet auf die 80-%-Schwelle zurück; der Extern-Coverage-Wächter lässt Funktionen ohne `FNDA`-Zeile durch. | niedrig | Reviewer |

## 3. Refactoring

Nach Wirkung geordnet. Alle Punkte und die Größen (S, M, L) stammen aus den Reviewer-Berichten; selbst
nachgezählt habe ich nur die Dateigrößen.

1. Ein Verb steht an sechs Stellen (`zanshin_core`, L): Adapter, Kommando-Klasse, `switch`-Arm, Handler,
   `ZanshinWorker.verb` und `RepoHandle.verb`, für rund 100 Verben. Schritt 1 faltet die handle-bezogenen
   Worker-Methoden in `RepoHandle` und entfernt laut Reviewer etwa 2.800 Zeilen. Schritt 2 (tabellengetrieben)
   berührt die Regel der versiegelten `WorkerCommand`-Hierarchie; nach Entscheidung 14.e kommen beide Schritte.
2. Drei Fünfzeiler wiederholen sich in `zanshin-ffi` (M): der Request-Leser (73 Kopien), das
   `FfiErrorObj`-Literal (93) und die Hülle aus `debug!`, `catch` und `vec_into_token` (rund 115). Eine
   gemeinsame Hülle behebt B5 mit.
3. 18 Produktivdateien haben mehr als 2.000 Zeilen (Rust-Dateien einschließlich ihrer Inline-Tests). Die
   größten: `graph_inspector.dart` (6.886), `repo.rs` in `zanshin-jj` (6.023), `zanshin_worker.dart` (5.688),
   `config.rs` (5.089), `repo_handle.dart` (3.139), `worker_command.dart` (3.101), `envelope.rs` (2.791),
   `repo.rs` in `zanshin-ffi` (2.688). Für den Inspektor liegt ein Schnitt in elf `part`-Dateien vor, für
   `config.rs` in drei Teile (Laden, Getter, Schreiben), für `_CanvasController` in Drop-Zielsuche mit
   Auto-Scroll und Timer.
4. Zustand liegt an zwei Orten. Auswahl, „now", `actionsEnabled` und `drag` leben in `GraphViewModel` und
   `GraphCardController` und werden von Hand abgeglichen; Composer-Text lebt in Textcontrollern und im Modell
   (Ursache von I2 und I3).
5. Helfer sind doppelt: Fehler-Mapper `be`/`jj`/`res`/`rev` in acht Rust-Modulen; `RevsetParseContext` an zwei
   Stellen (Ursache von J2); Quoting für Revsets in `graph_actions.dart`, `graph_layout.dart` und
   `revset_text.dart` mit abweichenden Regeln; `_gitRemote = 'git'` sechsmal; „Fokus im Textfeld" fünfmal;
   Fehlertext für jj-Fehler an 14 Stellen; serielle Queue zweimal.
6. Die Token-Tabellen sind von Hand geschrieben (`zanshin_ui`, L). `zs_colors.dart` schreibt 156 Tokens je
   neunmal. Die Tests lesen das DS-CSS bereits; die Klassen ließen sich daraus erzeugen.
7. Objekte werden nach der Konstruktion verdrahtet: öffentliche veränderliche Callback-Felder in
   `GraphCardController`, `GraphDrag`, `ShellController`, `CalmController`; Controller, die Widget-Eingaben über
   `follow()` spiegeln (`ProjectsTreeController`, `ProjectsWindowController`, `_MoveSheetController`). Das
   widerspricht der Regel „Flutter widgets and their controllers".
8. Toter Code (laut Reviewern, bis auf `degraded`, das ich nachgelesen habe): `handle::validate_handle`,
   `vec_into_ffi_buf`, `zanshin_buffer_free`; `degraded`, `warnings`, `lastPrecondition` im Graph-Modell;
   `LayoutEngine.modelY` und `requestedModel`; die Abhängigkeiten `ffi`, `flat_buffers` und `lottie` in
   `app/pubspec.yaml` samt zwei Lottie-Dateien (885 KB), die laut Reviewer nichts lädt.
9. `zanshin_ui` hängt für ein Enum (`AccentSource`) an `zanshin_settings` und zieht damit freezed, json und
   path_provider nach.

Die Architektur-Review vom 2026-11-07 ist laut Reviewer bis auf Phase 5 (Paketgrenzen) und zwei kleine Reste
umgesetzt.

## 4. Optimierung

Alle Punkte stammen von den Reviewern, und keiner ist gemessen. Jede Story dazu muss zuerst messen.

- Rebuilds reichen zu weit. Die Menüleiste wird bei jeder Modell-Benachrichtigung neu gebaut und gesendet; der
  Inspektor baut bei vier Quellen komplett neu, darunter jede geladene Inhaltsseite; Hover im Diff baut den
  ganzen Rumpf neu; jede Änderung der gepinnten Karten legt alle montierten Karten neu aus.
- Daten werden doppelt kopiert. Jede Antwort außer dem Graphen wird zweimal kopiert (`readToken`, dann
  `SendPort`); in Rust kommt `finished_data().to_vec()` dazu. Topologie-IDs werden von Bytes zu Hex, zurück zu
  Bytes und wieder zu Hex gewandelt.
- Arbeit wird verworfen. Der Summary-Modus des Diffs berechnet alle Hunks und löscht sie; pro Datei laufen bis
  zu vier Zeilen-Diffs; eine geladene Inhaltsseite wird verworfen, wenn eine weitere wartet; die
  Such-Entprellung sendet jedes getippte Präfix.
- Reads wiederholen sich pro Operation. Eine jj-Operation löst laut Reviewer ein Dutzend Worker-Aufrufe mit
  Snapshot aus; der Config-Stack wird pro Verb mehrfach geladen.
- Manches läuft dauernd. Die TRACE-Konsolenschicht ist im ausgelieferten cdylib immer an; der Debouncer weckt
  je offenem Repository 80-mal pro Sekunde einen Thread; `ZsRoot` baut bei jedem Build ein neues `ThemeData`.

## 5. Coding-Stil und Stand der Technik

### Dart und Flutter

Der Dart-Code ist aktuell: versiegelte Klassen mit vollständigen `switch`es, Records, Patterns, null-aware
Elemente, `Color.withValues`, `WidgetStatesController`, `RawMenuAnchor`. Es gibt kein `setState` und keine
veralteten APIs (`withOpacity`, `MaterialState*`, `textScaleFactor`: null Treffer laut Reviewern). Jedes
`// ignore:` trägt eine Begründung. Nicht genutzt werden Dot-Shorthands in `app/lib` und Primary Constructors.

### Rust

Der Rust-Code ist sauber, steht aber auf Edition 2021. `Cargo.toml:17` setzt `edition = "2021"` und
`resolver = "2"` bei Toolchain 1.99.1; Edition 2024 ist seit 1.85 stabil. Sie bringt let-chains (die Ports
schachteln heute `if let`, wo Upstream kettet), `#[unsafe(no_mangle)]` für 122 Exporte und
`unsafe_op_in_unsafe_fn` als Standard. `rustfmt.toml` nennt ebenfalls 2021 und im Kommentar noch die Toolchain
1.95.0.

### Regeln für `unsafe` und Panics

Diese Regeln prüft nur die Review; es gibt kein `[workspace.lints.rust]`. `clippy::undocumented_unsafe_blocks`
und `unsafe_op_in_unsafe_fn` würden die SAFETY-Regel erzwingen. `cancel.rs` enthält vier `unsafe`-Blöcke
außerhalb des erlaubten Orts, laut Reviewer jeder mit SAFETY-Kommentar. `copy_cache.rs` (vom 28.11.) hat zwei
`expect()` im Bibliothekscode (`:55`, `:62`) und keine SPDX-Zeile; der Reviewer nennt weitere Index-Zugriffe in
`change.rs:195` und `hunks.rs`.

### `#[allow]` und `#[expect]`

In den `src`-Verzeichnissen von `zanshin-jj`, `zanshin-ffi`, `zanshin-mcp`, `xtask` und `test-helpers` hat
`#[allow]` 24 Treffer: 22 mit Begründung, einer in einem Doc-Beispiel, einer ohne
(`crates/zanshin-ffi/src/op_log.rs:753`). `#[expect]` kommt dort nicht vor. `tests/`, `benches/` und
`zanshin-parity` habe ich nicht gezählt. `#[expect(…, reason = "…")]` meldet sich, sobald der Lint nicht mehr
feuert.

### Kommentare

Die Kommentare tragen Projektgeschichte. 3.316 Kommentarzeilen nennen eine Story oder ein Epic: `zanshin-jj`
1.068, `app/lib` 782, `zanshin_core` 686, `zanshin-ffi` 620, `zanshin_settings` 93, `zanshin_ui` 56, Runner 11.
Dazu kommen laut Reviewer 270 in `schemas/envelope.fbs`, die in den generierten Code fließen, und 85
ARB-Beschreibungen. Die Regel verbietet solche Verweise, verbietet aber auch, sie pauschal zu entfernen
(Entscheidung 14.b). 555 Kommentarzeilen nennen jj v0.46.0 (501 davon in `zanshin-jj`), 189 nennen v0.47.x; der
Pin ist 0.47.1. Der Reviewer des Schreibpfads sieht in J7 ein Beispiel dafür, dass veraltete Anker echte
Abweichungen verdecken.

### Kleinigkeiten

`.editorconfig` trägt noch `SPDX-License-Identifier: Apache-2.0`; `AppDelegate.swift` und `RunnerTests.swift`
haben keine SPDX-Zeile; `intl: any` steht in zwei Pubspecs. TODO-Marker gibt es einen eigenen
(`convert.rs:574`). Laut Reviewer läuft Swift im Swift-5-Modus ohne `@MainActor`.

## 6. Dokumentation gegen Code

`project-context.md` ist die verbindliche Regeldatei und weicht an diesen Stellen vom Code ab:

| Dokument sagt | Code |
|---|---|
| `rustfmt.toml`: `max_width = 100` | 120 |
| `rmcp =1.7.0`, `insta`, `tokio` als Abhängigkeiten | nicht in `[workspace.dependencies]` |
| `zanshin-mcp` als MCP-Server mit Tools und Smoke-Test | `main.rs` mit 5 Zeilen, Coverage 0,00 % |
| „5 lib crates + 1 bin + xtask" | 3 Bibliotheken, 3 Binaries (laut Reviewer) |
| Watcher: `tokio::mpsc`, „drop-oldest" | `std::sync::mpsc`; verwirft laut Reviewer das neueste |
| Flutter ≥ 3.44, Dart ≥ 3.13, `ffigen 20.1.1` | Paket-Pubspecs: 3.48, 3.14, `ffigen ^23.0.0` (Wurzel-Pubspec: 3.44, 3.12) |
| jj-Quellen in `cli/`, `lib/`, `core/`, `dsl/` … | bei v0.47.1 auch `frontend/` (dort liegen `revset_util.rs`, `workspace_env.rs`) |
| `Isolate.run` nur in den Worker-Helfern | auch in `graph_minimap.dart:462` und im Router (laut Reviewer) |
| „Last Updated: 2026-09-06" | Einträge bis 2026-11-30 |
| jj-lib-Quellen unter `~/.cargo/registry/src/*/jj-lib-<version>/` (auch in `CLAUDE.md`) | auf diesem Rechner unter `$CARGO_HOME/registry/src/` (`CARGO_HOME` zeigt auf `…/development/sdks/cargo`); unter `~/.cargo` liegen nur 0.46.0 und 0.47.0, die gepinnte 0.47.1 nicht |

`project-context.md` hat 998 Zeilen und rund 31.000 Tokens. Die Datei passt nicht mehr in einen Lesevorgang des
Agenten (Grenze 25.000) und wiederholt den Vermerk „Changed 2026-10-14 (Ralph)" an vier Stellen, obwohl ihr
eigener Schlussabschnitt verlangt, sie schlank zu halten.

Aus dem zweiten Durchgang (§9) kommen zwei Stellen außerhalb von `project-context.md` dazu:

- `route_classes.dart:8-11`, `layout_engine.dart:14` und zwölf Zeilen in `docs/graph-layout.md` nennen
  `spikes/graph-layout-lab/` als Referenz der Routing-Regeln. `spikes/` wurde mit `934feec5` entfernt.
- Laut Reviewer beschreiben Doc-Kommentare in `zanshin-jj` eine Ablehnung für Merges mit dem Root-Commit, die es
  bei v0.47.1 nicht mehr gibt (`revert.rs:71-74`, `duplicate.rs:88-91`, `repo.rs:1583-1588`, `:4154-4155`,
  `:4498-4499`, `rebase.rs:624-626`), ebenso drei Zeilen im Parity-Orakel (`refusal_order.rs:167-168`,
  `:191-192`, `:215-216`).

## 7. Was gut ist

Die Coverage-Baseline habe ich selbst gelesen. Die übrigen Punkte geben Urteile der Reviewer wieder, der
letzte außerdem die Beschreibung des Gates in den Projektregeln; die Planungsregeln und das Parity-Orakel habe
ich nicht gelesen.

- Die Übereinstimmung mit der CLI ist sorgfältig gebaut: Jedes Verb folgt der CLI Schritt für Schritt, mit
  Quellenangabe; die Reviewer fanden in beiden jj-Bereichen zusammen neun Befunde, keinen davon schwer.
- Die FFI-Grenze ist einheitlich: Alle 122 `extern "C"`-Funktionen sind gegen Panics gekapselt (das `debug!`
  davor nicht, siehe B5), und der Bibliothekscode kommt fast ohne `unwrap`, `expect` und `panic!` aus.
- In der Brücke gibt es für den Besitz von Puffern genau eine Schreibweise; Start, Ende und Tod des Workers sind
  gegen ein echtes Isolate und das echte cdylib getestet.
- Das UI geht mit asynchronem Code diszipliniert um: serielle Tokens, `_disposed`-Wächter nach jedem `await`,
  IDs statt Indizes.
- Die Coverage-Baseline liegt für jede Rust-Datei bei 95 bis 100 %, außer `status.rs` (90 %),
  `revset_search.rs` (93 %) und dem MCP-Stub (0 %).
- Das Gate plant seine Schritte nach den geänderten Pfaden, hält die Coverage als Ratchet und vergleicht
  Zanshin im Parity-Orakel mit der echten CLI.

## 8. Entscheidungen (Ralph, 2026-11-30)

- **14.a** Kopieren aus dem Diff behält die Zeilenumbrüche. In Side-by-side wird nur die Seite kopiert, auf der
  die Auswahl begann.
- **14.b** Story- und Epic-Verweise werden einmal aus Kommentaren, Schema und ARB-Beschreibungen entfernt; die
  jj-Anker auf v0.46.0 bekommen den gepinnten Tag.
- **14.c** Der Graph zeigt einen Watcher-Fehler vorerst mit dem Stale-Hinweis. Vorher will Ralph im Design
  sehen, wie der Graph das anzeigt, mit simuliertem Fehler, weil der echte vermutlich nie auftritt.
- **14.d** Projects während eines Clones zu schließen fragt nach. Das Sheet bietet auch an, das Fenster von
  selbst zu schließen, sobald der Clone fertig ist.
- **14.e** Beide Schritte: Nach dem Falten der Worker-Methoden ersetzt ein tabellengetriebenes
  `HandleRequestCommand` die Kommando-Klassen pro Verb. Die Regel zur versiegelten Hierarchie ändert sich mit.
- **14.f** Die Namensregel wird geändert („der jj-Befehlspfad, wörtlich"); kein Export wird umbenannt.
- **14.g** `cancel.rs` wird erlaubter Ort für `unsafe`. Für `Isolate.run` in Minimap und Router gibt es noch
  keine Ausnahme: zuerst ein Benchmark gegen einen langlebigen Helfer-Isolate, falls er sich bauen lässt.

## 9. Nachtrag: zweiter Lesedurchgang

Ralph hat entschieden, die ungelesenen Teile nachlesen zu lassen. Fünf Reviewer haben je einen kleinen Bereich
bekommen, mit dem Auftrag, jede Zeile zu lesen und die gelesenen Zeilenbereiche zu melden. Auch hier wurde
nichts gebaut oder ausgeführt, und kein Befund ist reproduziert.

### 9.1 Was gelesen wurde

| Bereich | Gelesen laut Reviewer | Neue Fehler |
|---|---|---|
| `zanshin-jj`: `revert.rs`, `parallelize.rs`, `simplify_parents.rs`, `workspace.rs` und die übrigen Lücken | alle zugewiesenen Zeilen | keiner |
| Graph: Kartenmenü, Ref-Popover, Zeilen-Widgets des Inspektors, Suchzeilen, Revset-Konfiguration | alle zugewiesenen Zeilen | N1 bis N3 |
| Graph: 20 kleine Dateien, `graph_actions.dart`, Lückenplatzierung, Layout von Karte und Stapelkarte, Kantenbögen | alle zugewiesenen Zeilen | N4, N5 |
| `route_classes.dart` ganz; die 23 Decoder in `packages/zanshin_core/lib/src/ffi/` | alle Zeilen; von `schemas/envelope.fbs` 2.920 der 3.605 Zeilen | keiner |
| `zanshin_ui`: 21 Controls, 9 Dateien in `design/`, 8 in `materials/`, `zs_en.arb` | alle Zeilen | N6 bis N9 |

Der Reviewer der Decoder hat die Rust-Seite nur an den Struct-Literalen der Builder geprüft. Wie ein Builder
die Werte berechnet, die er schreibt, hat er nicht gelesen.

Die Token-Tabellen hat der Reviewer Feld für Feld gezählt: `ZsColors` hat 156 Felder, `ZsMetrics` 78,
`ZsElevation` 15, `GraphTheme` 33, und jedes Feld steht in Konstruktor, Paletten, `copyWith`, `lerp`, `==`,
`hashCode` und `toCss`. Er fand kein fehlendes Feld und keinen Kopierfehler. Rund 25 Farbwerte hat er in beiden
Themes mit dem DS-CSS verglichen, alle stimmen.

### 9.2 Neue Fehler

Die Spalte „Stand" hat dieselbe Bedeutung wie in §2.

| # | Befund | Schwere | Stand |
|---|---|---|---|
| N1 | „Move to…" im Bookmark-Popover nimmt freien Text als Revision an und zeigt dazu `jj bookmark move <name> --to <text>`. Das Backend löst den Text nur als Präfix einer Change-Id oder Commit-Id auf (`graph_card_menu.dart:732-744`, `graph_actions.dart:1156-1167`, `crates/zanshin-ffi/src/bookmark_ops.rs:118`, `crates/zanshin-jj/src/bookmark_ops.rs:631-634`, `op_support.rs:661-689`, `:861-869`). `@-`, `main` oder `trunk()` werden abgelehnt, obwohl `--to` in der CLI ein Revset ist (`cli/src/commands/bookmark/move.rs:65-67` @ v0.47.1). Der Eintrag sendet außerdem nie `--allow-backwards`. | mittel | gelesen |
| N2 | Ist `@` ein Commit eines divergenten Change, kann ein Verb auf der Karte der Arbeitskopie den Commit treffen, den der Snapshot vor dem Verb gerade ersetzt hat. Die Karte wird dann über ihre Commit-Id angesprochen (`graph_card.dart:318-319`), und eine Commit-Id löst sich auch für einen nicht mehr sichtbaren Commit auf (`op_support.rs:651-653`). | mittel | teils |
| N3 | Side-by-side: Das Zeilenmenü auf der linken Hälfte einer Zeile, die aus einer unveränderten Lücke geöffnet wurde, trägt die falsche Zeilennummer. `_SideCell` sucht die Zeile in `view.hunk.lines` (`inspector_diff_hunk.dart:1259-1261`). Geöffnete Zeilen stammen aus dem Lesevorgang der Lücke (`inspector_diff_view.dart:1128-1131`) und stehen dort nicht, also fällt `diffNewLineOf` auf die erste neue Zeile des Hunks zurück (`:207-217`). | niedrig | teils |
| N4 | „Squash into Parent" meldet, markiert und wählt den falschen Change, wenn der Parent in der Ansicht fehlt. `_firstParent` liefert den ersten angezeigten Vorfahren (`graph_view_model.dart:841`, `:849-857`), jj squasht in den echten Parent, und der Toast nennt den Vorfahren (`graph_toasts.dart:415-425`). | niedrig | teils |
| N5 | „New change here" auf einer Bookmark-Zeile landet auf einem gleichnamigen Tag. Die Zeile sendet den Namen als Revset-Symbol (`app/lib/src/features/bookmarks/list_model.dart:62-63`), und jj-lib löst ein Symbol zuerst als Tag auf (`lib/src/revset.rs:2668` @ v0.47.1). | niedrig | teils |
| N6 | Der große Primary-Button („New change") verliert deaktiviert seinen Glas-Blur. `ZsControlCore` legt ein `Opacity` um die Fläche (`zs_control_core.dart:488-490`, `dimWhenDisabled` ist Standard), die Fläche ist ein `ZsSurface` mit `filter: elevation.glassBlur` (`zs_button.dart:346-357`), und `zs_surface.dart:38-40` hält fest, dass ein `Opacity` über dem Filter den Blur entfernt. | mittel | gelesen |
| N7 | Die Linie der Resize-Kante blinkt nach jedem Loslassen. Während des Ziehens liegt eine deckende `MouseRegion` über dem Streifen, `aged` fällt zurück (`zs_resize_edge.dart:375-391`), und die Linie kommt erst nach `--delay-resize` wieder (`:544-545`). | niedrig | teils |
| N8 | `ZsRadio`: Der gewählte Radio bekommt den Hover-Schleier von seiner Zeile (`zs_radio.dart:141`). Das DS beschränkt den Zeilen-Hover auf nicht gewählte Radios (`controls.css:26`, `:29`). Laut Reviewer zeigt ein Radio ohne Zeile nach dem ersten Klick gar keinen Hover mehr. | niedrig | teils |
| N9 | Ein Teil des Split-Buttons behält bei Tastaturfokus die gedämpfte Textfarbe. `lit` ist `status.hovered \|\| status.pressed` (`zs_split_button.dart:272-277`); das DS setzt `color: var(--text)` auch bei `:focus-visible` (`actions.css:68`). | niedrig | gelesen |

Zu N1: Die Kette vom Menüeintrag bis zum Resolver habe ich gelesen. Laut Reviewer tippt der Widget-Test genau
`@-`, läuft aber gegen eine Attrappe der Aktionen und erreicht das Handle nie; das habe ich nicht nachgeprüft.

Zu N2: Der Reviewer stuft den Fehler als plausibel ein. Gelesen habe ich, dass der Watcher nur
`.jj/repo/op_heads/heads/` und `.jj/working_copy/checkout` beobachtet (`crates/zanshin-ffi/src/watcher.rs:6-7`).
Eine geänderte Datei lädt den Graphen also nicht neu. Offen ist, ob ein anderer Lesevorgang vorher einen
Snapshot auslöst. Die CLI verhält sich bei einer veralteten Commit-Id genauso; dort hat der Nutzer die Id
getippt, hier hat er die Karte von `@` angeklickt.

Zu N3: Dass die linke Zelle einer Kontextzeile nur eine linke Nummer trägt, stammt vom Reviewer. Die rechte
Hälfte und das einspaltige Layout sind laut Reviewer richtig.

Zu N4: Dass eine gefilterte Ansicht an dieser Stelle eine indirekte Kante liefert, stammt vom Reviewer.

Zu N5: Die CLI löst `jj new <name>` genauso auf. Laut Reviewer zeigen Vorschaukarte, Anker und Auswahl
danach trotzdem auf den Commit des Bookmarks.

Zu N6: Den Widget-Baum habe ich gelesen, die sichtbare Wirkung ist nicht ausprobiert. „New change" ist der
einzige große Primary-Button der App (`new_change_button.dart:47`). Laut Reviewer ist er deaktiviert, solange
eine Aktion läuft; der Graph hinter ihm würde dann für die Dauer jedes jj-Kommandos scharf.

Zu N7: Der Reviewer stuft den Fehler als plausibel ein; er beruht auf der gelesenen Reihenfolge der Hit-Tests.

### 9.3 Zu J1

Der jj-Reviewer hatte zuerst geschrieben, die Commit-Prüfungen im Push stimmten mit der CLI überein. Auf
Nachfrage hat er die Stelle nachgelesen und J1 bestätigt. Zwei Ergänzungen von ihm:

- Der Fehler stammt aus der ursprünglichen Portierung. Schon bei v0.46.0 hängte die CLI `root()` an
  (`cli/src/revset_util.rs:208-218` @ v0.46.0).
- Der Doc-Kommentar in `revset.rs:1176-1178` nennt die Funktion „the CLI's `immutable_heads_expression()`".
  Das ist sie erst, wenn sie `heads.union(root())` zurückgibt. `immutable_expression` hängt dann nur noch
  `.ancestors()` an und liefert dieselbe Menge wie heute. Neben `immutable_expression` gibt es einen
  Produktiv-Aufrufer, `push.rs:1644`.

### 9.4 Weitere Beobachtungen

Die Reviewer haben diese Punkte gemeldet, ohne sie als Fehler einzustufen. Nachgeprüft habe ich nur die
`spikes/`-Verweise (§6).

| Bereich | Beobachtung |
|---|---|
| Graph | Zwei Reviewer melden unabhängig, dass ein Knotenschlüssel als Change-Id gelesen wird. Ein angezeigter Parent, der über seine Commit-Id geführt wird (divergent oder verborgen), gilt als „nicht im Graphen": `graph_inspector.dart:3493-3500`, `graph_move_sheet.dart:720-727`, `graph_gap_callout.dart:46-50`. `graph_toasts.dart:341` und `:527-549` kürzen einen solchen Schlüssel auf 8 Zeichen, Kommandos zeigen 12. |
| Graph | Die Chips des Inspektors und der fehlende Parent öffnen ihr Menü nur per Rechtsklick (`graph_inspector.dart:4363-4364`, `:3535-3536`). Tastatur und VoiceOver erreichen „Copy name" und „Copy change id" nicht. |
| Graph | Die Zeilen „Track" und „Untrack" im Tag-Popover zeigen kein jj-Kommando (`graph_card_menu.dart:827-852`, `:938-943`). `_CountStatus` gibt Zahlen unformatiert aus (`revset_configs_window.dart:1613-1620`). |
| Graph | Drei Stellen setzen übersetzte Texte im Code zusammen oder ändern ihre Schreibung: `file_masks_hint.dart:75`, `graph_search_field.dart:1586`, `revset_configs_window.dart:1693`. |
| Graph | Die Prüfung von Ref-Namen testet „beginnt mit `.`" und „endet auf `.lock`" am ganzen Namen (`graph_ref_name.dart:30-35`). git wendet beide Regeln auf jede Komponente an; `a/.b` wird angelegt und scheitert beim Export oder Push. Ob die Refs-Studie das so entschieden hat, steht nirgends. |
| Graph, ungemessen | Kantenpfade werden bei jedem Paint neu gebaut (`graph_edge_painter.dart:291-317`, `:678-711`). Die Lückenplatzierung läuft für eine lange gestrichelte Kante über alle Läufe und Karten ihres Bereichs, anders als der Kommentar in `graph_gaps.dart:36-37` sagt (`:766`, `:779`). Die Stapelkarte layoutet bei jedem Minutentakt (`graph_stack_card.dart:830`). |
| Router | Die Umweg-Phase vergleicht jeden Umweg mit allen schon gewählten (`route_classes.dart:1455-1466`, `:1486-1492`); ungemessen. Eine Kante von einem Knoten auf sich selbst, ein Kind unterhalb seines Parents und ungeprüfte `RouteMetrics` ergeben undefinierte Geometrie statt `ArgumentError` (`:105-117`, `:448-466`). Die Layout-Engine erzeugt heute keine solche Eingabe. |
| Decoder | `rg` zählt 8 Kopien von `_okEnvelope`, 43 handgeschriebene `if (!env.ok)` und 54 Prüfungen `payload is! fbs.X`; den generischen Helfer gibt es einmal (`config.dart:518`). Für ein Feld, das Rust immer schreibt, gelten zwei Regeln: Ein Teil der Decoder lehnt den fehlenden Wert als `ffi.unknown` ab, ein anderer macht daraus `''`. |
| Decoder | `remote.dart:22-23` nennt `zanshinRemotes` „exactly like `zanshinBookmarks`", das inzwischen einen Request-Puffer nimmt. `request_bytes.dart:22-27` zählt noch „six adapters" und „fourteen files". |
| `zanshin-jj` | Gemeinsam genutzte Helfer liegen in `push.rs`; `single_commit` läuft über das ganze Revset; `lib.rs:171-191` hält ein Modul `test_support` unter `#[cfg(test)]`. |
| `zanshin_ui` | `ZsMetrics.of` löst bei jedem Aufruf neu auf, mit mindestens einem `copyWith` über 78 Felder, an rund 123 Aufrufstellen (`zs_metrics.dart:103-145`); ungemessen. |
| `zanshin_ui` | Kein Test prüft pro Feld, dass `copyWith`, `lerp`, `==` und `hashCode` von `ZsColors`, `ZsMetrics` und `ZsElevation` ein Feld enthalten. Ein neues Feld, das dort fehlt, käme durch das Gate. `GraphTheme` hat einen solchen Test. |
| `zanshin_ui` | `dsSyncedThrough` steht auf 15, das DS-Readme nennt „Synced through #41". Der Entfernen-Knopf des Chips hat keinen `identifier` (`zs_chip.dart:376-381`). |
| Kosmetisch | Die Legenden-Pille teilt ein Symbol, das jj in Anführungszeichen setzt (`graph_card.dart:541-551`). `InspectorCheckReveal` hängt je Pane einen globalen Tastatur-Handler ein (`inspector_check_reveal.dart:39`). |

### 9.5 Nach dem zweiten Durchgang ungelesen

Diese Teile hat der dritte Durchgang gelesen (§10), bis auf die Tests und die zwei Szenario-Listen des Orakels.

- Die FFI-Wrapper pro Substantiv in `zanshin-ffi`, rund 11.000 Zeilen mit ihren Inline-Tests.
- Der mechanische Verb-Code in `zanshin_core`: die Mitte von `zanshin_worker.dart`, `repo_handle.dart` und
  `worker_command.dart` ab Zeile 330, rund 8.400 Zeilen.
- Die App außerhalb des Graphen: etwa 35 ungeöffnete Dateien und die View-Hälften von vier großen Dateien,
  geschätzt über 10.000 Zeilen.
- Kleinere Teile: `gen_fixture.rs`, die zweite Hälfte von `test-helpers`, 685 Zeilen des Schemas,
  `zanshin-parity`.
- Die Tests bleiben ausgenommen.

### 9.6 Zum Ablauf

- Kein Reviewer hat den LSP benutzt (in den fünf Protokollen gezählt); Symbole und Aufrufer wurden mit `rg`
  gesucht.
- Der jj-Reviewer hat mit `find` unter `/` und unter `$CARGO_HOME` nach Dateinamen gesucht und eine Funktion
  zuerst aus dem Arbeitsverzeichnis von `../jj` gelesen, danach noch einmal am Tag. Die anderen vier haben
  `wc -l` benutzt, drei davon auch `ls`, und `rg`-Ausgaben mit `head`, `cut` oder `tr` gefiltert. Der Reviewer
  von `zanshin_ui` hat Ausgaben nach `/dev/null` umgeleitet; eine Datei entstand dabei nicht.
- Nach den fünf Läufen war `git status` unverändert, und im Scratchpad der Sitzung lagen nur meine zwei
  Analyse-Protokolle.
- Die Antwort „Alles Ungelesene" hatte ich in der Frage zu knapp beschrieben: Sie deckte die fünf Bereiche aus
  §9.1 ab und ließ die Teile aus §9.5 aus.

## 10. Zweiter Nachtrag: dritter Lesedurchgang

Ralph hat entschieden, auch die Teile aus §9.5 nachlesen zu lassen. Sieben Reviewer haben je einen Bereich
Zeile für Zeile gelesen. Gebaut oder ausgeführt wurde wieder nichts, und kein Befund ist reproduziert.

Das Ergebnis: 43 weitere Fehler (D1 bis D43), keiner schwer, acht mittel. Die mechanische Kette vom Handle bis
in die Rust-Wrapper ist fehlerfrei verdrahtet. Die Fehler sitzen in den Oberflächen, die im ersten Durchgang
nur überflogen wurden (Push-Sheet, Settings, Rail-Panels), und in dem, was das Parity-Orakel nicht vergleicht.

### 10.1 Was gelesen wurde

| Bereich | Gelesen laut Reviewer | Neue Fehler |
|---|---|---|
| `zanshin_core`: `repo_handle.dart` 330 bis 3139, `zanshin_worker.dart` 820 bis 3600 | alle Zeilen; 107 Verben Schritt für Schritt bis zum Kommando | D1 |
| `zanshin_core`: `worker_command.dart` ganz, Dispatcher und Handler, die Adapter in `lib/src/ffi/` | alle Zeilen; 110 Kommandos bis in die Request-Bytes | D2, D3 |
| `zanshin-ffi`: 24 Wrapper-Dateien und `envelope.rs` 1000 bis 1355, ohne Inline-Tests | alle Zeilen; 77 Wrapper, 57 Request-Leser | D4 bis D6 |
| App: Floating Shell, Bookmark- und Tag-Listen, Views der Undo-Timeline | alle zugewiesenen Zeilen | D7 bis D15 |
| App: `push_sheet.dart`, `shell_toasts.dart`, Views von Projects, `home_page.dart` | alle zugewiesenen Zeilen | D16 bis D23 |
| App: zehn Settings-Dateien, Boot-Splash, drei Fenster-Helfer | alle 5.445 Zeilen | D24 bis D34 |
| Mechanik des Parity-Orakels und acht kleine Szenario-Dateien; `test-helpers` 330 bis 795; `gen_fixture.rs`; der Rest von `envelope.fbs` | alle Zeilen | D35 bis D43 |

Das Schema `envelope.fbs` ist damit ganz gelesen: 2.920 Zeilen im zweiten, die übrigen 685 im dritten
Durchgang.

### 10.2 Brücke und FFI

| # | Befund | Schwere | Stand |
|---|---|---|---|
| D1 | `diffLines` verliert die Warnungen des Aufrufs. Der Decoder gibt `List<HunkLine>` zurück und liest sie nicht (`ffi/diff.dart:422-432`), obwohl Rust sie in den Envelope schreibt (`crates/zanshin-ffi/src/diff.rs:273-278`). Die Klassendoku sagt sie für jedes Ergebnis zu (`repo_handle.dart:69-70`). | niedrig | gelesen |
| D2 | `abandon` prüft seine Change-Ids nicht auf NUL-Zeichen (`ffi/mutation_result.dart:83-87`, `:387-403`); der Nachbar `zanshinNewChange` prüft jede Liste (`:55-58`). Gehört zur Klasse B2. | niedrig | gelesen |
| D3 | Ein Abbruch, den der Scheduler für einen wartenden Netzwerkaufruf vormerkt, bleibt in `_cancelledWhileQueued`, wenn der Aufruf nie startet. `cancel` trägt ein (`zanshin_worker.dart:5532`), nur `run` entfernt (`:5474`). Zurück bleibt eine Zahl im Set. | niedrig | gelesen |
| D4 | Ein generischer Request-Leser gibt eine Tabelle zurück, deren Lebensdauer der Aufrufer wählt (`metaedit_duplicate_fix.rs:46-54`). Die Funktion ist als sicher deklariert und baut den Slice aus einem rohen Zeiger. Die drei Aufrufer kopieren sofort in eigene Werte; ein vierter könnte ohne `unsafe` auf freigegebenen Speicher zeigen. | niedrig | gelesen |
| D5 | Ein unbekanntes `ResolveTool` wird mit `jj.invalid_input` abgelehnt (`resolve.rs:96-101`). Für denselben Fall melden die Geschwister-Leser `ffi.invalid_argument` (zum Beispiel `movement.rs:49`). | niedrig | gelesen |
| D6 | Ein Cancel-Token bleibt registriert, wenn der Request-Leser ablehnt. `zanshin_git_push` und `zanshin_fix` hängen das Token erst nach dem Lesen an (`push.rs:420-421`, `metaedit_duplicate_fix.rs:286-288`), und nur der Guard entfernt den Eintrag (`crates/zanshin-jj/src/cancel.rs:169-171`). | niedrig | teils |

Zu D1: Laut Reviewer ist `diffLines` das einzige Handle-Verb ohne Warnkanal. Der Fix ändert einen öffentlichen
Rückgabetyp.

Zu D4: Genau diese Form schließen `repo.rs:237-245` und `envelope.rs:694-697` laut Reviewer aus. Die Zählung
„73 Kopien des Leser-Vorspanns" aus §3 übersieht, dass ein Modul schon einen gemeinsamen Leser hat.

Zu D6: Auslösen kann das nur ein fehlerhafter Aufrufer. Wer das Token registriert, habe ich nicht gelesen.

Was die Reviewer geprüft und richtig gefunden haben:

- Jeder Parameter von `RepoHandle.verb` erreicht den gleichnamigen Parameter von `ZanshinWorker.verb` und
  das gleichnamige Feld des Kommandos; Standardwerte, Handle-Prüfung und Decoder passen bei allen 107 Verben.
- Jeder der 110 Dispatcher-Zweige ruft den Handler seines Verbs, jeder Handler gibt jedes Feld an den Adapter,
  und jeder Adapter schreibt es in das gleichnamige Schema-Feld mit dem Request-Kind seines Verbs.
- In den 77 Rust-Wrappern ist kein Feld vertauscht, kein falscher `Repo`-Aufruf, kein verlustbehafteter
  Fehlerzweig und keine Stelle, die außerhalb des Panic-Schutzes abbrechen kann.

Diese drei Aussagen stammen von den Reviewern; ich habe sie nicht nachgeprüft.

### 10.3 Rail-Panels: Shell, Bookmark-Listen, Undo-Timeline

| # | Befund | Schwere | Stand |
|---|---|---|---|
| D7 | Das Flyout der Rail schließt sich, sobald ein Menü oder Popover angeklickt wird, das aus ihm geöffnet wurde. Das Flyout schließt bei jedem Tap außerhalb seiner Tap-Gruppe (`shell_panels.dart:199-201`); das Zeilenmenü liegt als Overlay in der Gruppe des Menüs (`zs_menu_anchor.dart:429-430`). Laut Reviewer verschwindet das Rename-Popover mit dem Flyout, „Rename…" lässt sich dort also nicht abschließen. | mittel | teils |
| D8 | Ein lokales Bookmark mit zwei getrackten Remotes zeigt „diverged from origin", obwohl es mit origin gleich ist. `_localRowState` vergleicht mit dem ersten getrackten Remote (`list_model.dart:663-677`), und `_arrows` meldet `diverged`, sobald keine Seite voraus ist (`:633-647`). | niedrig | teils |
| D9 | Jede neue Operation baut alle Zeilen der Undo-Timeline neu auf, weil die Liste nach Operation-Id geschlüsselt ist (`undo_timeline_rail_item.dart:197-216`). Laut Reviewer verliert Undo, Redo oder Restore danach den Tastaturfokus. | niedrig | teils |
| D10 | Ein schließender Inspector springt während seines Ausblendens auf die gemerkte Breite, wenn ein Panel angeheftet ist (`shell_layout.dart:145-150`). | niedrig | teils |
| D11 | Solange der Inspector gequetscht ist, lässt sich die Panel-Kante nur schmaler ziehen, die Inspector-Kante gar nicht (`shell_layout.dart:98-99`). | niedrig | teils |
| D12 | „Show changes" und zurück landet am Anfang der Operationsliste, mit dem Fokus auf dem Listen-Container (`undo_timeline_rail_item.dart:159-170`, `:241-250`). | niedrig | Reviewer |
| D13 | Auf Bookmark- und Tag-Zeilen sind „Rename…" und „Copy name" nur per Rechtsklick erreichbar (`bookmark_row_tile.dart:266-268`); VoiceOver kommt laut Reviewer nicht an die Knöpfe der Zeile. | niedrig | teils |
| D14 | Der Tab-Stopp einer älteren Operationszeile zeigt keinen Fokus an (`undo_timeline_rail_item.dart:334-340`, `:370-375`). | niedrig | Reviewer |
| D15 | Ein bestätigtes Löschen oder Umbenennen entfällt ohne Meldung, wenn inzwischen eine Aktion läuft oder die Arbeitskopie veraltet ist (`ref_delete_flow.dart:50-60`, `:158-166`). | niedrig | Reviewer |

Zu D7: Betroffen ist nur ein Fenster, das für das angeheftete Panel zu schmal ist, sodass es als Flyout
erscheint. Die beiden Tap-Gruppen habe ich gelesen. Dass Flutter den Tap auf das Menü als „außerhalb" wertet,
ist nicht ausprobiert; der Reviewer vermutet dasselbe für das Masken-Popover und das Optionsmenü der
Undo-Timeline.

Zu D9: Der Reviewer hält einen zweiten Effekt für plausibel. Landet eine Operation, während der Zeiger auf
einer Zeile ruht, verschiebt sich die Liste um eine Zeile, und ein Klick trifft „Restore to here" der
Nachbar-Operation. Restore fragt nicht nach.

Zu D11: Der Code folgt seiner eigenen Formel; der Reviewer stuft das Ergebnis als plausibel ungewollt ein.

Den Lösch-Ablauf (`only here`, `on push`, `now`) und die Ziele von Undo, Redo und Restore hat der Reviewer mit
der CLI bei v0.47.1 verglichen und richtig gefunden.

### 10.4 Push-Sheet und Projects

| # | Befund | Schwere | Stand |
|---|---|---|---|
| D16 | „Allow" aktiviert die Checkbox nicht, die es freigeben soll. Zeile und Change-Zeile übergeben den Ablehnungsgrund immer als `disabledReason` (`push_sheet.dart:617-623`, `:1077-1083`), und `ZsControlCore` sperrt ein Control, sobald ein Grund gesetzt ist (`zs_control_core.dart:217`). Die Pläne werden ohne Allow-Flags gerechnet (`push_sheet_model.dart:582`, `:605`), der Grund bleibt also stehen. | mittel | gelesen |
| D17 | „Rename mine…" lässt sich mit dem vorgeschlagenen Namen nicht bestätigen. Das Sheet bekommt den Vorschlag als `request.initialText` (`push_sheet.dart:116-123`); das Namens-Sheet behandelt diesen Wert als bisherigen Namen und sperrt Bestätigen, solange der Text ihm gleicht (`graph_name_sheet.dart:76`, `:126`, `:236`). | mittel | gelesen |
| D18 | ↩ und Esc wirken nicht mehr, sobald Push nicht das fokussierte Control ist. Die Tastenkürzel hängen unter dem `FocusScope` des Sheets (`push_sheet.dart:47-54`, `:80-90`), und ein deaktivierter Push-Knopf gibt den Fokus ab, ohne dass ihn etwas zurückholt. | mittel | Reviewer |
| D19 | Remote-Chips, Modus-Chips, Allow und die Change-Checkbox wirken während eines Fix-its aktiv, tun aber nichts. Sie prüfen nur die Phase (`push_sheet.dart:1040`, `:1060`); die Zeilen prüfen auch `fixing` (`:603`). | niedrig | teils |
| D20 | Ein Rename, das bestätigt wird, während das Sheet neu plant, entfällt ohne Meldung (`push_sheet.dart:257-262`). | niedrig | Reviewer |
| D21 | Das Rename-Popover behält den Text der ersten Zeile, wenn es während seines Ausblendens für eine andere Zeile geöffnet wird: `GraphNameSheet` hat dort keinen Key (`push_sheet.dart:116-131`). | niedrig | Reviewer |
| D22 | „1d ago" bezeichnet etwas Älteres als „yesterday". Ab 24 Stunden gilt der Kalendertag davor als „yesterday", alles andere zählt volle 24-Stunden-Tage (`relative_time.dart:20-30`): Sonntag 23:00 liest sich am Dienstag um 00:30 als „1d ago". | niedrig | gelesen |
| D23 | Die „zuletzt geöffnet"-Angaben veralten in einem ruhenden Projects-Fenster; `DateTime.now()` wird nur bei einer Modelländerung gelesen (`projects_window.dart:1185`). | niedrig | Reviewer |

Zu D16: Die Kette habe ich gelesen, in Widget und Modell. Laut Reviewer übersehen die Tests den Fehler, weil
ihr Helfer „aktiv" als `onChanged != null` misst. Ein Change ohne Beschreibung lässt sich damit aus dem Sheet
nicht pushen, obwohl die Zeile „Allowed" meldet.

Zu D17: `_proposedRename` erzeugt den ersten freien Namen (`push_sheet.dart:900-905`). Der bestehende Test
tippt laut Reviewer erst einen anderen Namen und merkt es deshalb nicht.

Zu D18: Der Reviewer stuft den Fehler als plausibel ein. Er beruht auf Flutters Fokusregeln, wie er sie
gelesen hat, und darauf, dass ein Frame entsteht, während Push deaktiviert ist.

### 10.5 Settings und Boot

| # | Befund | Schwere | Stand |
|---|---|---|---|
| D24 | Bookmark-Chips und Trunk-Auswahl setzen Revset-Symbole nach einer Regel in Anführungszeichen, die weiter ist als jjs Bezeichner. `_bareSymbol` lässt `\w . / @ + -` in beliebiger Folge zu (`immutable_heads.dart:218`, benutzt in `:101`); jj erlaubt zwischen zwei Teilen genau einen Punkt, ein Plus oder Bindestriche und kein `@` (`dsl/src/revset.pest:24-29` @ v0.47.1). Das Bookmark `c++20` wird als `present(c++20)` geschrieben. Die Trunk-Auswahl baut `name@remote` ganz ohne Anführungszeichen (`settings_view_model.dart:619`). | mittel | gelesen |
| D25 | Settings schickt Textwerte roh an `jj config set`. Rust versucht zuerst TOML und nimmt den Text nur dann als bloße Zeichenkette, wenn er nicht mit einem Anführungszeichen oder einer Klammer beginnt oder endet (`config_cmd.rs:628-650`, Aufruf `:960`). Der Name `Jane Doe [C]` wird abgelehnt; ein Trunk `"my trunk"` wird ohne Anführungszeichen gespeichert, und `123` als Zahl. | mittel | gelesen |
| D26 | „Show" und der Sprung nach einem abgelehnten Speichern scrollen nicht zur Stelle (`settings_config_file_page.dart:347-354`); die Markierung bleibt außerhalb des Sichtbereichs. | niedrig | Reviewer |
| D27 | Ein offenes Remote-Formular verliert seinen Text, wenn sich die Liste darüber ändert. `SettingsGroup` legt um jedes Kind nach dem ersten eine Hülle ohne Key (`settings_group.dart:47-56`). | niedrig | Reviewer |
| D28 | Nach einem gelungenen Rename bleibt `form` der Gruppe gesetzt (`settings_remotes_group.dart:544-568`). Der Text „keine Remotes" erscheint dann nicht, und das Formular öffnet sich wieder, wenn ein Remote mit dem alten Namen auftaucht. | niedrig | Reviewer |
| D29 | Der Hinweis „auf der Platte geändert" behält einen veralteten Text. Ändert sich die Datei zu X und zurück, zeigt Reload X als sauberen Stand, und das nächste Speichern schreibt X (`settings_config_file_page.dart:293-299`, `:423`). | niedrig | Reviewer |
| D30 | VoiceOver liest die Push-URL eines Remotes nicht vor (`settings_remotes_group.dart:253-257`). | niedrig | Reviewer |
| D31 | Ein Bookmark-Chip trifft zuerst ein gleichnamiges Tag: `present(<name>)` ist ein Symbol, und jj-lib löst Tags vor Bookmarks auf. Gleiche Ursache wie N5. | niedrig | teils |
| D32 | Zwei von Hand geschriebene Formen, zum Beispiel `present("main"@"origin")`, werden als Chip gelesen und bei der nächsten Änderung umgeschrieben (`immutable_heads.dart:64-71`). `present()` verdeckt das dann fehlende Symbol. | niedrig | teils |
| D33 | Der Autor-Hinweis nimmt einen Abstand ein, auch wenn er nichts zeigt (`settings_author_fact.dart:25-27`). | niedrig | Reviewer |
| D34 | Scheitert ein Aufruf des Splash- oder Hauptfensters, bleibt kein Fenster oder ein hängender Splash (`zanshin_boot_sequence.dart:164-193`). | niedrig | Reviewer |

Zu D24: Die Seite liest den Chip als gültig zurück. Laut Reviewer leert eine gescheiterte Zählung nur die
Zahl, eine Fehlermeldung erscheint nicht. `jjRefSymbol` in `graph_layout.dart:250` hat die richtige Regel.

Zu D25: `jj config set` verhält sich auf der Kommandozeile genauso; dort setzt der Nutzer die Anführungszeichen
selbst. Die Ergebnis-Zeile der Immutable-Seite zeigt laut Reviewer eine TOML-Zeichenkette in
Anführungszeichen, gesendet wird der rohe Text.

Zu D34: Der Reviewer stuft den Fehler als plausibel ein. Ob einer dieser Aufrufe scheitern kann, hat er nicht
gefunden.

### 10.6 Parity-Orakel und Test-Helfer

Die Mechanik des Orakels hat laut Reviewer keinen Fehler, der ein Szenario von selbst bestehen lässt. Schwach
ist, was der erfasste Zustand auslässt.

| # | Befund | Schwere | Stand |
|---|---|---|---|
| D35 | Der verglichene Zustand kennt keine Remote-Bookmarks, Remote-Tags, ihren Tracking-Stand und keine lokalen Tags (`state.rs:37-57`). Laut Reviewer können `op_restore_what_remote_tracking` und `op_revert_what_remote_tracking` deshalb an dem Effekt, den ihr Name nennt, nicht scheitern. | mittel | teils |
| D36 | Konflikt-Labels werden nur verglichen, wenn der Commit mit dem Konflikt das `@` der Standard-Arbeitskopie ist (`state.rs:314`, `:325-330`, `:630-637`). Zanshin setzt die Labels an drei Stellen von Hand. | mittel | Reviewer |
| D37 | Zwei Zeitstempel-Szenarien können am Zeitstempel nicht scheitern, weil jeder Zeitstempel nach 2001 als `recent` ausgegeben wird (`scenarios.rs:4326-4347`, `:4423-4457`). | niedrig | Reviewer |
| D38 | `refusal_order.rs` beschreibt eine Ablehnung für Merges mit dem Root-Commit, die jj 0.47.1 nicht mehr hat (`:7-10`, `:167-168`, `:191-192`, `:215-216`). Die drei Zeilen bestehen weiter, prüfen aber dasselbe wie die jeweils erste. | niedrig | Reviewer |
| D39 | Ein Szenario mit doppelter Id liefe nie, und kein Test merkte es (`main.rs:579-591`). Heute gibt es keine doppelte Id. | niedrig | Reviewer |
| D40 | Der Test-Helfer baut ein Konflikt-Ref in einer Form, die jj nie schreibt (`crates/test-helpers/src/lib.rs:739-749`); `merge_ref_targets` vereinfacht sie laut Reviewer zu einem einzelnen Ziel. | niedrig | Reviewer |
| D41 | Der exakte Versions-Pin deckt zwei der acht jj-Crates. `Cargo.toml:39` und `:47` pinnen `jj-lib` und `jj-cli`; deren Abhängigkeiten auf `jj-core`, `jj-git-backend` und die übrigen sind Caret-Angaben (`jj-lib-0.47.1/Cargo.toml:122-136`). Nur `Cargo.lock` hält sie fest. | niedrig | gelesen |
| D42 | Der Treiber erbt `JJ_EDITOR` und die Debug-Variablen aus der Shell des Entwicklers (`driver.rs:42-56`). | niedrig | Reviewer |
| D43 | `creation_read_back` vergleicht die Bookmark-Liste, ohne zu prüfen, ob `jj bookmark list` gelaufen ist (`git_scenarios.rs:367-376`). Scheitert der Befehl auf beiden Seiten, stimmen zwei leere Texte überein. | niedrig | gelesen |

Zu D35: Die Liste der Aspekte habe ich gelesen, die beiden Szenarien nicht. Szenarien, die mit `push()` oder
`tag()` gebaut sind, lesen die Remote-Seite laut Reviewer über die CLI zurück.

Zu D38: Das bestätigt den Hinweis aus §6 mit Belegen: Bei 0.47.1 entfernt das Git-Backend den Root-Commit aus
den Parents (`jj-git-backend-0.47.1/src/git_backend.rs:1344-1347`). Das Szenario `revert_root_merge_refused`
heißt noch so, obwohl beide Seiten jetzt Erfolg melden.

Zu D41: `Cargo.lock` ist eingecheckt. Der Fall tritt erst nach einem `cargo update` ein, wenn eines der sechs
Crates eine neue 0.47.x-Version bekommt; beide Seiten des Orakels wären dann gleich betroffen.

### 10.7 Weitere Beobachtungen

Die Reviewer haben diese Punkte gemeldet, ohne sie als Fehler einzustufen. Ich habe nichts davon nachgeprüft.

| Bereich | Beobachtung |
|---|---|
| Brücke | Fünf Doc-Kommentare in `repo_handle.dart` behaupten „keine Warnung", obwohl das Verb warnt (`:992-993`, `:1053-1055`, `:1917-1918`, `:1942-1944`, `:2342-2343`). Die Liste der Verben ohne Snapshot bei `lastPrecondition` ist unvollständig (`:110-113`). Neun Kommentare in `worker_command.dart` beschreiben einen älteren Stand, zum Beispiel „the one exception" (`:24-28`) und „paths only" (`:2254`, `:2405`). |
| Brücke | `RepoHandle.close()` merkt sich seinen laufenden Aufruf nicht; ein zweiter Aufruf kehrt zurück, bevor das Repository geschlossen ist (`repo_handle.dart:131-148`). Ein Aufrufer, der zweimal wartet, wurde nicht gefunden. |
| Brücke, ungemessen | Baum-Id-Listen aus `show` und `selectTree` sind träge FlatBuffers-Listen und halten den ganzen Antwortpuffer (`commit_views.dart:347-350`, `selected_tree.dart:276-277`). Gehen sie in einem Kommando zurück an den Worker, wird vermutlich der ganze Puffer kopiert. Erweitert B7. |
| FFI | `MovementRequest` ist neben `SquashRequest` eine zweite Tabelle, deren zwei Wrapper denselben Request-Kind annehmen (`movement.rs:41`). Ein Puffer, der für das Lesen gebaut wurde, führt auch die Bewegung aus. Das Schema nennt nur `SquashRequest` (`envelope.fbs:150-155`). |
| FFI | Rund 15 Doc-Kommentare beschreiben ein anderes Verhalten als der Code, zum Beispiel sieben statt acht Ergebnisse bei `zanshin_change_actions` (`drop_actions.rs:154-162`) und ein Absatz zu `zanshin_git_remote_set_url`, der von add, remove und rename kopiert ist (`git.rs:514-518`). `docs/ffi-abi.md` nennt „thirty wrappers" (`:406`) und „80 request-buffer symbols" (`:522`). |
| FFI | Drei Leser lehnen selbst mit `jj.invalid_input` ab (`resolve.rs:90-94`, `select_tree.rs:67-76`, `workspace.rs:123-131`) und überspringen damit die Korrektur der sicheren Konfiguration, die ihre Geschwister über `with_checked_verb` bekommen. |
| Push-Sheet | Ein Allow lässt sich nicht zurücknehmen, weil der Chip nach dem Erlauben verschwindet. `_actionTone` wählt den Ton aus dem Textanfang (`push_sheet.dart:1553-1561`). Der Erledigt-Zustand hat keinen Fetch-Chip für ein Ref, das am Lease scheitert, den das DS nennt. |
| Projects | `_ask` ersetzt ein offenes Angebot, ohne es abzuschließen (`projects_window.dart:800-808`). Ein Finder-Drop wird während eines Angebots abgelehnt, während einer Frage nicht (`:608-611`). `_menuEntriesOf` baut die Gruppen für jede Zeile bei jedem Neuaufbau neu (`projects_tree.dart:1324`); ungemessen. |
| Rail-Panels | Zeilenmenü, Rename-Popover und Optionsmenü halten die Ruhe-Steuerung nicht an (`floating_shell.dart:61-62` nennt den Vertrag). Unterbrochene Panel-Bewegung springt (`shell_panel_motion.dart:106-116`). Der Hover ändert die Zeilenhöhe in der Undo-Timeline (`undo_timeline_rail_item.dart:382`). |
| Settings | Schreiben geht in den User- oder Repo-Scope, nie in den Workspace-Scope; liegt dort oder in der Umgebung ein Wert darüber, zeigt ein Schreiben keine Wirkung, und die Seite sagt es nicht. „Reset to jj's default" entfernt nur den Repo-Wert. Alle Schalter aus schreibt `none()` und führt damit in die Voraussetzung von J1. `errors` ist nur nach Namen geschlüsselt (`settings_view_model.dart:297`, `:310`). |
| Settings | `ssh://git@host/…` gilt als Zugangsdaten und wird als `ssh://•••@host` gezeigt (`settings_view_model.dart:828-834`). Relative URLs gehen unverändert an jj; die CLI würde sie zu absoluten Pfaden auflösen. |
| Boot | `splashIndicatorMinShow` steht auf 3 Sekunden mit dem Kommentar „while the card is being worked on" (`zanshin_boot_sequence.dart:18-21`); die Spezifikation nennt 1.000 Millisekunden. Jeder Start, der länger als 250 Millisekunden dauert, wartet damit mindestens 3 Sekunden. |
| Orakel | Nicht verglichen werden auch Vorgänger eines Commits, Zeitstempel, Signaturen, Hostname und Benutzer einer Operation, Sparse-Muster. Eine Ablehnung ist ein Wahrheitswert: Ein clap-Fehler, eine Ablehnung des Befehls und ein Absturz zählen gleich. Warnungen werden nur gezählt. |
| Orakel | `project-context.md:210-212` sagt, das Orakel lese CLI-Text nur zum Zählen von Warnungen. Sechs Dateien vergleichen CLI-Text wörtlich. `gen_fixture.rs:78-79` sagt, neu erzeugte Fixtures behielten ihre Hashes; `make_settings` pinnt keinen Zeitstempel. |
| Texte | Weitere Stellen setzen übersetzte Texte im Code zusammen oder geben Zahlen unformatiert aus, unter anderem `bookmark_row_tile.dart:211`, `undo_timeline_rail_item.dart:487`, `ref_delete_sheet.dart:48`, `push_sheet.dart:497`, `settings_project_tab.dart:29`, `settings_general_tab.dart:561`. Ein roher Dart-Fehlertext erreicht die Panel-Notiz (`list_model.dart:239`, `undo_timeline_model.dart:169`). |
| Bedienung | Der Schreibfehler einer Settings-Zeile ist keine Live-Region (`settings_row.dart:95-99`); „Edited" und „Saved" werden nicht angesagt. Umsortieren in Projects hat keinen Tastaturweg (steht im Ledger, Zeile 1495). |

### 10.8 Weiterhin ungelesen

- Die Tests und die Inline-Testmodule der Rust-Dateien. Ein Pilot hat danach gut 21.000 Testzeilen gelesen,
  darunter die zwei Szenario-Listen des Orakels (§11).
- Die Verb-Rümpfe in `zanshin-jj` gegen die Fehlerlisten der Wrapper; der Reviewer hat Signaturen und
  Argumentreihenfolge geprüft und nur wenige Rümpfe gelesen.
- Generierter Code: `envelope_generated.rs`, die Dart-Builder, `bindings.dart`, `main.inject.dart`.
- `app_en.arb` über die Stichproben hinaus.

### 10.9 Zum Ablauf

- Der Dart-Sprachserver hat bei allen fünf Dart-Reviewern funktioniert, sie haben ihn für Datei-Gliederungen
  genutzt. Der Rust-Sprachserver ist bei beiden Rust-Reviewern abgestürzt; sie haben mit `rg` gesucht.
- Drei Reviewer haben Ausgaben mit `2>/dev/null` umgeleitet, gegen den Auftrag. Mehrere haben
  Shell-Schleifen um `rg` gebaut und dessen Ausgabe mit `awk`, `tail`, `sort` oder `comm` weiterverarbeitet,
  nie eine Datei. Zwei haben Flutter-Quellen außerhalb des Repositorys gelesen, einer `git log -S` benutzt.
- Nach den sieben Läufen war `git status` unverändert, und im Scratchpad der Sitzung lagen nur meine zwei
  Analyse-Protokolle.
- Meine Schätzung vor dem Start war falsch: Ich hatte etwa vier Reviewer genannt und die Restbereiche zu klein
  beschrieben. Nach den Protokollen des ersten Durchgangs waren es rund 38.000 Zeilen und sieben Reviewer.

## 11. Dritter Nachtrag: Pilot zur Prüfung der Tests

Ralphs Einwand: Die Tests nageln den Stand fest, also muss auch geprüft werden, ob sie das richtige Verhalten
festnageln. Die Tests umfassen rund 204.000 Zeilen ohne die Inline-Testmodule (nachgezählt über die
Testordner von `app`, den drei Dart-Paketen und den drei Rust-Crates; §1 nennt 185.000). Ein Pilot mit vier
Reviewern hat gut 21.000 davon gelesen: 444 Tests der Oberfläche und alle 511 Szenarien des Parity-Orakels.
Ausgeführt wurde kein Test.

Die Tests schreiben selten etwas Falsches fest. Viele Fehler können sie aber nicht sehen, weil der Nachweis
gegen das Modell oder eine Attrappe läuft, wo das Widget oder das echte jj gefragt wäre.

### 11.1 Was gelesen wurde

| Bereich | Gelesen laut Reviewer | Tests |
|---|---|---|
| Push-Sheet und Sync: fünf Testdateien, `fake_remote_sync.dart` | alle Zeilen | 139 |
| Kartenmenü, Move-Sheet, Ref-Popover, Diff-Ansicht des Inspektors | alle Zeilen | 181 |
| Settings: sechs Testdateien und ihre Helfer | alle Zeilen | 124 |
| `scenarios.rs` und `git_scenarios.rs` des Parity-Orakels | alle 8.298 Zeilen | 511 Szenarien |

Jeder Reviewer hat dieselben Fragen gestellt: Was steht als Attrappe für das Echte ein? Folgt die Erwartung
aus Design-System, Story oder CLI? Kann der Test scheitern? Misst ein Helfer nur einen Stellvertreter?

### 11.2 Tests, die etwas Falsches festschreiben

| # | Befund | Stand |
|---|---|---|
| T1 | Zwei Tests schreiben den Kopier-Fehler I1 fest. Der erste erwartet neun Zeilen ohne Trenner (`inspector_diff_view_test.dart:2739-2757`), der zweite in Side-by-side linke und rechte Zellen hintereinander (`:2885`). | gelesen |
| T2 | Das Menü einer unveränderlichen Karte zeigt nur „Immutable", und der Test erwartet genau das (`graph_card_menu_test.dart:155`, `:174`; `app_en.arb:1822`). Story 10.15 und die DS-Karte nennen „Immutable · ‹Grund›" (`epics.md:11301`, `card-menu.card.html:51`). | gelesen |
| T3 | Die Settings-Tests schreiben den Roh-Text fest, der hinter D25 steht, zum Beispiel `set user user.name Ralph Stein` (`settings_window_test.dart:273`, `:309`, `:793`, `:806`, `:897`). Der Nachweis der Story verlangt es so: „with the typed value" (`epics.md:14581`). | gelesen |
| T4 | Der Compose-Test und der Trunk-Test benutzen nur Namen, bei denen die falsche Regel aus D24 und jjs Regel dasselbe ergeben (`immutable_heads_test.dart:25-32`, `settings_window_test.dart:782-795`). | teils |
| T5 | Die Tests zur Custom-Revset-Prüfung hinterlegen den Fehler für den eigenen Ausdruck allein (`settings_window_test.dart:933-942`, `:959-970`). Die Story verlangt, den ganzen Alias zu prüfen (`epics.md:14499`). | Reviewer |

Zu T2: Ob eine spätere Entscheidung den Grund im Menü gestrichen hat, hat der Reviewer nicht gefunden. Das ist
ein neuer Befund am Produkt und eine Frage an Ralph (entschieden, §13). Dieselbe DS-Karte zeigt zwischen „Insert after" und
„Revert" einen Trenner, den die Story nicht nennt; der Test folgt der Story.

Zu T3: D25 steckt damit schon in der Story 11.7 und nicht erst im Code.

Kein Test in den drei Oberflächen-Bereichen erwartet einen Text, den jj nicht lesen könnte. Die Befehle, die
die Push-Tests erwarten, sind laut Reviewer bei v0.47.1 gültig.

### 11.3 Attrappen und Helfer, die Fehler verdecken

| # | Befund | Verdeckt | Stand |
|---|---|---|---|
| T6 | Die Config-Attrappe hat eine eigene Regel: Zahlen und Listen bleiben roh, alles andere bekommt Anführungszeichen (`fake_projects_environment.dart:152-153`). Das echte `jj config set` liest zuerst TOML. `configUnset` gelingt auch für einen Schlüssel, den die Datei nicht hat; keine Attrappe merkt sich das Repository eines Schreibens. | D25 | gelesen |
| T7 | Die Revset-Attrappe hält jeden Ausdruck für gültig und bietet als Bookmarks nur `main`, `dev` und `develop` an (`fake_settings_reads.dart:94-109`). | D24, D31, D32 | gelesen |
| T8 | `FakeRemoteSync` kann nichts abbrechen und keinen Probelauf anhalten: `cancel` ist leer und wird nicht aufgezeichnet (`fake_remote_sync.dart:159`), `pushGate` wirkt nur auf echte Pushes (`:148`). | A1, D20 | gelesen |
| T9 | Push-Testdaten in einer Form, die die Brücke nie liefert: Konflikt- und Untracked-Zeilen ohne `explicitRefusal` (`push_sheet_test.dart:690-713`, `:782-790`), `remoteUntracked` ohne Klasse (`:456-470`). | falsche Zweige im Sheet | Reviewer |
| T10 | Die Aktions-Attrappe des Kartenmenüs nimmt jede Aktion und jeden Text an, lehnt nie ab und liefert ein leeres Ergebnis (`graph_card_menu_test.dart:1636-1663`). Viele Tests vergleichen dazu nur den gedruckten Befehl; `GraphNew` mit `parents` und mit `revsets` druckt denselben Text. | N1, N4 | Reviewer |
| T11 | Bookmark- und Tag-Zeilen der Testdaten tragen `'c$_b'` als Ziel (`graph_card_menu_test.dart:378-381`), `Bookmark.target` ist aber eine Change-Id. Laut Reviewer verschieben drei Tests deshalb ein Ref auf die Karte, auf der es schon liegt. | leere Auswahl im Move-Picker | teils |
| T12 | In keinem Fixture unterscheiden sich Schlüssel, Change-Id und Commit-Id einer Karte. Eine divergente oder verborgene Karte kommt nie vor. | N2, Schlüssel als Change-Id gelesen (§9.4) | Reviewer |
| T13 | Die Attrappe für das Nachlesen einer Lücke liefert immer alle Zeilen (`inspector_diff_view_test.dart:870-872`). Das echte Lesen endet am Dateiende. Laut Reviewer speichert `expand` dann eine geöffnete Lücke ohne Zeilen, und die Zahl der Zeile sinkt, ohne dass etwas erscheint. | einen möglichen neuen Fehler | Reviewer |
| T14 | Alle Attrappen antworten innerhalb von Microtasks. Eine ganze Verb-Kette ist fertig, bevor die Oberfläche neu baut. | D28 | Reviewer |

Helfer, die einen Stellvertreter messen: `checkbox()` liest „aktiv" als `onChanged != null`
(`push_sheet_test.dart:877`, gelesen); mehrere Widget-Tests lesen den Zustand des Modells statt des Controls;
`numbers()` im Diff-Test sieht keine Trenner; `rig.tap` trifft ein gesperrtes Control, ohne dass der Test es
merkt.

### 11.4 Tests, die nicht scheitern können

| # | Stelle | Warum | Stand |
|---|---|---|---|
| T15 | `remote_sync_test.dart:72-80` | Bloßer Push, `--tracked` und `--deleted` erwarten alle einen leeren Plan. Vertauschte Flags fielen nicht auf. | gelesen |
| T16 | `sync_model_test.dart:599-612` | Der Plan des Rigs ist laut Reviewer leer, `canPush` ist also vor, während und nach dem Fetch falsch. Die Bedingung `!_fetching` lässt sich entfernen, ohne dass ein Test bricht. | teils |
| T17 | `graph_card_menu_test.dart:229` | `expect(ran, isEmpty)` folgt auf eine Schleife, die nie eine Aktion auslöst. | gelesen |
| T18 | `graph_card_menu_test.dart:836-838`, `:1125-1132`; `graph_move_sheet_test.dart:232-236` | Die geprüfte Liste bleibt auf beiden Wegen leer; eine Attrappe wirft immer; `.toSet()` entfernt die Wiederholungen, die der Test zählen will. | Reviewer |
| T19 | `settings_remotes_group_test.dart:267-268`, `:418-419`; `settings_config_file_page_test.dart:158-160`; `settings_window_test.dart:803`, `:262-274` | Unter anderem: Das geöffnete Formular ersetzt die Zeile mit der Warnung, sie ist also in jedem Fall weg; `writes == 1` zählt ein Ereignis, das die Attrappe selbst auslöst. | Reviewer |

Dazu kommen laut den Reviewern lose Vergleiche (`findsWidgets`, `isNotNull`, `containsAll`), wo ein genauer
gemeint war, und Prüfungen, die nur das Fehlen von etwas zeigen (`skippedOn` wird nur als `isNull` geprüft).

### 11.5 Die Szenarien des Parity-Orakels

Der Reviewer fand kein Szenario, bei dem die beiden Seiten verschiedene Befehle bekommen, und keines, dessen
Aufbau den behaupteten Zustand verfehlt, bis auf T24. Die sechs Einträge im Ledger des Orakels sind nicht
veraltet.

| # | Befund | Schwere | Stand |
|---|---|---|---|
| T20 | Die Operation, auf der die Arbeitskopie aufgezeichnet ist, wird nicht verglichen. `capture` lädt nur das Repository (`state.rs:108-117`). Nur 26 Szenarien lesen sie selbst zurück. In den übrigen rund 480 fiele ein Verb nicht auf, das seine Operation schreibt und die Arbeitskopie auf der alten stehen lässt. | mittel | teils |
| T21 | Kein Szenario nennt das Ergebnis, das es erwartet. `Scenario` hat kein Feld dafür (`scenarios.rs:78-95`), ein Szenario besteht, sobald beide Seiten übereinstimmen. Ein Name mit `_refused` oder `_noop` wird nie geprüft. Rund 110 Szenarien vergleichen eine Ablehnung als einen Wahrheitswert. | mittel | gelesen |
| T22 | Rückgabewerte werden nie verglichen. `colocation_outcome` behält nur, ob ein Fehler kam (`scenarios.rs:5568-5573`); die zwei Status-Szenarien, zwei Interdiff-Szenarien und ein weiteres prüfen damit fast nichts. | niedrig | gelesen |
| T23 | Kein Szenario lässt squash, split, commit, diffedit oder restore in einem Konflikt enden. Die von Hand gesetzten Konflikt-Labels in `squash_split.rs` und `select_tree.rs` werden nie erzeugt. | mittel | Reviewer |
| T24 | `describe_environment_trailers` beschreibt einen Commit, der weder unveränderlich noch die Arbeitskopie ist (`scenarios.rs:2924-2934`). Beide geprüften Merkmale sind immer „n", auch bei einer falschen Umsetzung. | niedrig | Reviewer |
| T25 | Der Zustand auf der Platte ist nur Text. Das Ausführbar-Bit wird in vier Szenarien verglichen. | niedrig | Reviewer |

Zu T21: Nach einem Pin-Wechsel, der ein Flag umbenennt, lehnt die CLI mit einem clap-Fehler ab. Jedes
Ablehnungs-Szenario auf einer sauberen Arbeitskopie stimmt dann weiter überein. Den bekannten Fall
`revert_root_merge_refused` (D38) erklärt dieselbe Lücke.

Die bekannten Lücken aus §10.6 hat der Reviewer ausgezählt: fünf Szenarien für Remote-Bookmarks und
Tracking (D35), eines für Konflikt-Labels (D36), drei für Zeitstempel (D37), zwei Signier-Szenarien ohne
Signier-Backend, rund 48 Szenarien, deren Warnungen nur gezählt werden.

Verben ohne ein Szenario in den zwei Listen, laut Reviewer: `git_import`, `git_export`, `file_track`,
`file_untrack`, `tag_unsigned`, `arrange`, `remote_changes`, die vier `git_remote_*` (nur Ablehnungen in einer
anderen Datei), dazu die lesenden Verben. Nie gesetzte Optionen unter anderem: `allow_empty_description`,
`allow_private` und `allow_conflicts` bei `git_push`, `--into` bei `restore` und `absorb`,
`allow_cross_workspace` bei `undo`.

### 11.6 Warum die bekannten Fehler durchkamen

Die Reviewer haben für 26 bekannte Fehler ihres Bereichs nachgesehen, welcher Test sie hätte finden müssen.

| Ursache | Fehler |
|---|---|
| Ein Test schreibt den Fehler oder seine Form fest | I1, D24, D25, D31 |
| Eine Attrappe oder ein Helfer verdeckt ihn | A1, D20, D28, N1, N2 |
| Der Test prüft etwas anderes | A7, D17, D26, D30 |
| Es gibt keinen Test | A5, D16, D18, D19, D21, D27, D29, D32, D33, I7, I8, N3, N4 |

Zu I7: Die Einordnung gilt für die Dateien des Piloten. In den Tests von Inspektor, Aktionen und Drag ist
die Form festgeschrieben (T32, §12.2).

Zu D16 eine Korrektur gegenüber §10.4: Der Helfer `checkbox()` liest zwar `onChanged != null`, verdeckt hat den
Fehler aber, dass kein Widget-Test je auf einen Allow-Chip tippt (`push_sheet_test.dart:422-426`). Der
Nachweis der Story lief gegen das Modell (`push_sheet_model_test.dart:115-120`).

Zu D17: Der Test prüft, dass das Popover `fix-2` vorschlägt, und tippt dann `fix-mine`, bevor er bestätigt
(`push_sheet_test.dart:996-1010`, gelesen).

Zu N1: Der Test tippt `'@- '` und `'@'`, prüft nur das Feld und bestätigt nie
(`graph_card_menu_test.dart:1445-1462`, gelesen). Die Kette aus Fixture und Orakel belegt, dass der gezeigte
Text für die CLI gültig ist; nichts belegt, dass das Handle dasselbe tut.

### 11.7 Lücken

Verhalten ohne einen Test, der scheitern würde, laut den Reviewern das Wichtigste:

- Nichts verbindet die Settings-Oberfläche mit einem echten `jj config set` oder einer echten
  Alias-Auflösung. `repo_settings_reads_test.dart` hat schon einen echten Worker.
- Im Push-Sheet betätigt kein Widget-Test die Modus-Chips, Done, die Fortschrittsanzeige oder die Prüfzeile.
  Tastatur nach einem deaktivierten Push ist ungetestet.
- „Rename…" und „Move to…" werden in keinem Test über die Oberfläche bestätigt; der Hauptknopf des
  Namens-Sheets wird nie getippt.
- Im Diff-Test klickt nichts mit der rechten Taste auf eine Code-Zeile. Der Inspektor-Test tut es
  (§12.9); offen ist dort nur die Zeile aus einer geöffneten Lücke.
- Trunk › Custom, „Fetch from", „Push to" und das Projekt-E-Mail-Feld der Settings haben keinen Test für das
  Schreiben.

Zwei weitere mögliche Fehler am Produkt, beide nur plausibel: `tomlString` zeigt einen Text mit Rückstrich als
ungültiges TOML (`immutable_heads.dart:205-209`); Trunk › Custom mit leerem Feld entfernt im Repo-Scope einen
Wert, der im User-Scope steht (`settings_project_tab.dart:215-217`).

### 11.8 Was der Pilot über den Rest sagt

Vier Reviewer haben rund 3,3 Mio. Tokens verbraucht. Die Funde wiederholen drei Ursachen: Der Nachweis läuft
gegen das Modell, eine Attrappe hat eine eigene Regel, oder ein Szenario nennt sein erwartetes Ergebnis nicht.
Diese Ursachen lassen sich an der Wurzel beheben, ohne die übrigen rund 183.000 Testzeilen zu lesen:

- Die Attrappen an das Echte angleichen und je Oberfläche einen Test gegen einen echten Worker ergänzen.
- Für jeden Fix in Epic 14 den Nachweis auf der richtigen Ebene verlangen: das Control im Widget-Test tippen,
  und wo jj etwas liest oder ablehnt, gegen einen echten Worker oder das Orakel prüfen.
- Im Orakel das erwartete Ergebnis je Szenario festhalten und die fehlenden Aspekte ergänzen.

Lesen lohnt danach noch dort, wo die Review Fehler der Oberfläche fand und die Tests ungelesen sind: der große
Inspektor-Test (7.078 Zeilen), `graph_actions_test.dart`, die Tests der Rail-Panels und von Projects. Für die
Rust-Tests bleibt der Vorschlag, sie zu mutieren statt zu lesen. Beides ist Ralphs Entscheidung.

In Epic 14 steht der Pilot so: eine Hausregel zum Nachweis auf der Ebene des Fehlers; die Attrappen in der
Fix-Story, die sie braucht (14.3, 14.5, 14.17, 14.18, 14.20); das Orakel in 14.21, Punkte 8 bis 12; die Tests,
die nicht scheitern können, und die Lücken ohne Fix-Story in der neuen Story 14.22. T2 ist als Frage an Ralph
in 14.17 vermerkt.

### 11.9 Zum Ablauf

- Der Dart-Sprachserver hat funktioniert, der Rust-Sprachserver ist wieder abgestürzt.
- Abweichungen: einmal `2>&1`, zweimal `git ls-tree`, einmal `git grep` gegen `../jj` am Tag (ein zweiter
  Versuch wurde vom Berechtigungssystem abgelehnt), einmal `sed` auf `/dev/null`, mehrfach `ls`.
- Nach den vier Läufen war `git status` leer.
- `graph_inspector_test.dart` passte nicht in den Piloten; angekündigt hatte ich „Kartenmenü mit Inspektor".

## 12. Vierter Nachtrag: drei weitere Testbereiche

Nach dem Piloten haben drei Reviewer die Tests der Bereiche gelesen, in denen die Review Fehler der Oberfläche
fand: Inspektor, Graph-Aktionen mit Drag und Toasts, Rail-Panels mit Projects. Das sind knapp 20.000 Zeilen und
rund 640 Tests. Ausgeführt wurde wieder nichts. Die Befunde zählen ab T26 weiter; mögliche Fehler am Produkt
heißen P1 bis P11.

Das Muster des Piloten wiederholt sich. Neu sind zwei Dinge: In diesen Bereichen schreiben mehr Tests einen
bekannten Fehler fest, und die Tests gegen den echten Worker haben eine eigene Schwäche (T54).

### 12.1 Was gelesen wurde

| Bereich | Zeilen | Tests |
|---|---|---|
| Inspektor: `graph_inspector_test.dart`, `graph_harness.dart` | 7.489 | 228 |
| Graph: `graph_actions_test.dart`, `graph_drag_test.dart`, `graph_toasts_test.dart`, `scripted_graph_source.dart` | 4.423 | 150 |
| Rail-Panels und Projects: zehn Testdateien, drei Helfer | 7.958 | 262 |

Zugeschnitten habe ich enger als die Bereiche heißen. Ungelesen blieben unter anderem
`operation_changes_model_test.dart`, `worker_project_repos_test.dart`, `project_capsule_test.dart`,
`app_menu_model_test.dart` und `graph_view_model_test.dart`; die Reviewer haben dort einzelne Stellen
aufgeschlagen.

### 12.2 Tests, die etwas Falsches festschreiben

| # | Befund | Stand |
|---|---|---|
| T26 | Die Breitenformel aus D11 ist erwartet: bei 1192 px `panelMax == 300` und `inspectorMax == 460` (`shell_layout_test.dart:102-108`, `pinned_panel_test.dart:117-129`). Laut Reviewer verlangt schon Story 11.3 diese Formel. | gelesen |
| T27 | Ein getrackter Remote-Tag ohne Abstände gilt als „diverged" (`list_model_test.dart:443-448`). Das ist die zweite Hälfte von D8. | gelesen |
| T28 | Nach Esc aus „Show changes" liegt der Fokus auf dem Listen-Container (`operation_changes_model_test.dart:518`). Das ist D12. | gelesen |
| T29 | 30 Stunden zurück heißt „yesterday", 39 Stunden zurück „1d ago" (`relative_time_test.dart:21-22`). Das ist D22. Laut Reviewer benutzt auch die Undo-Timeline dieselbe Funktion. | gelesen |
| T30 | „Track" auf dem alten Toast soll nach einem Projektwechsel noch auf dem alten Repository laufen (`home_page_test.dart:521-538`). Das ist A6. Der Test besteht nur, weil die Attrappe nach `close()` weiter antwortet (T39). | gelesen |
| T31 | Die Change-Einträge des Menüs laufen in einem Rig, das nie ein Hauptfenster zum Key-Fenster macht (`app_menu_model_test.dart:427-439`). Das ist A4. | teils |
| T32 | I7 ist breit festgeschrieben: `root:<Pfad>` steht laut Reviewern in 21 Erwartungen des Inspektor-Tests und in je neun des Aktions- und des Drag-Tests; nachgezählt enthalten 58 Zeilen der vier Dateien `root:`. Die Form kommt aus den Nachweisen von Story 10.48. §11.6 führte I7 unter „kein Test"; das galt nur für die Dateien des Piloten. | teils |
| T33 | „A new operation closes the squash form" (`graph_inspector_test.dart:5014-5028`) schreibt die Regel fest, aus der I4 entsteht. Der Fix muss die Regel enger fassen und den Test mit ihr. | Reviewer |
| T34 | „Abandon: the selection clears" (`graph_view_model_test.dart:715-724`) gehört zu G5. Story 10.9 sagt dasselbe (`epics.md:10592`); der Fehler steht also schon in der Story. | Reviewer |
| T35 | Der Undo-Toast soll „Undid jj abandon ovknlmrozz" zeigen, mit voller Id (`graph_toasts_test.dart:345`, `:355`). Die Fixture-Ids haben zehn Buchstaben. Der Code kürzt nur Ids mit 32 Buchstaben (`graph_toasts.dart:517-524`); in der App erscheint der erwartete Text nie. | gelesen |
| T36 | Der Fuß des Describe-Formulars soll den Befehl mit dem vollen Schlüssel zeigen (`graph_inspector_test.dart:1717`, `:1720`). Entscheidung 16.35 verlangt höchstens den eindeutigen Präfix, mindestens acht Zeichen (`epics.md:10464`). Siehe P1. | gelesen |
| T37 | Das Konflikt-Zeichen einer Dateizeile soll `warn` tragen (`graph_inspector_test.dart:4853`, `:4884`). Die DS-Karte nennt `--conflict` (`content.css:31`), Story 10.51 „wie die Konflikt-Flag im Kopf", und die ist `warn`. Story und Design-System widersprechen sich. | Reviewer |
| T38 | Ein Drag-Test scrollt in seinem Aufbau unter einem ruhenden Zeiger und braucht danach das Menü auf dem alten Ziel (`graph_drag_test.dart:1210-1260`). Das ist das Verhalten von G2; der Test bricht mit dem Fix. | Reviewer |

Kleineres, laut den Reviewern: Ein Verb ohne Wirkung meldet „Nothing changed.", die CLI sagt bei `bookmark move`
„No bookmarks to update." (`graph_toasts_test.dart:591-598`). Ein Gruppentitel nennt noch v0.46.0
(`graph_actions_test.dart:1643`; Entscheidung 14.b). Der Tooltip eines Ordners mit Konflikt hat einen anderen
Wortlaut als im Design-System.

Keiner der drei Reviewer fand einen erwarteten jj-Befehl, den die CLI bei v0.47.1 nicht lesen könnte.

### 12.3 Attrappen und Helfer, die Fehler verdecken

| # | Befund | Verdeckt | Stand |
|---|---|---|---|
| T39 | `FakeProjectRepo.close()` antwortet sofort und lässt sich als einziger Aufruf nicht anhalten. `read()` und `trackBookmarks()` gelingen auch nach `close()` (`fake_projects.dart:197-223`). | A1, A6 | gelesen |
| T40 | Alle Flyout-Tests benutzen Demo-Panels aus reinem Text (`shell_host.dart:52-69`). Die echten Panels werden nur angeheftet bei 1440 px geprüft, nie im Flyout. | D7 | teils |
| T41 | Die Timeline-Attrappe lehnt jedes Verb mit „busy" ab, ändert das Log nie und meldet kein Ereignis (`fake_undo_timeline.dart:378-400`). | D9; laut Reviewer auch der Nachweis „a refusal shows its message" aus Story 11.9 | gelesen |
| T42 | `RecordingGraphActions.run` antwortet in einem Microtask mit festem Ergebnis; keine Aktion ändert die Listen (`fake_bookmark_list.dart:163-192`). | D15 | Reviewer |
| T43 | Das Projects-Fenster liest `DateTime.now()` direkt (`projects_window.dart:1185`); die Tests können keine Uhr setzen und prüfen nur „now". | D23 | Reviewer |
| T44 | Die Aktions-Attrappe des Inspektors nimmt jede Aktion an, liest weder Pfade noch Hunks, meldet nie eine neue Arbeitskopie und zählt Operationen mit einem eigenen Zähler (`graph_inspector_test.dart:6909-6957`). Das Layout liefert nach jedem Verb dieselben sechs Knoten. | I2, I7 | teils |
| T45 | Der Squash-Plan der Attrappe antwortet sofort, lässt sich nicht anhalten und schreibt keine Operation (`graph_inspector_test.dart:348-356`). | I4, I6 | Reviewer |
| T46 | In allen Fixtures der drei Bereiche gilt Schlüssel gleich Change-Id gleich Commit-Id. Keine Karte ist verborgen, divergent oder unveränderlich, jede Kante ist direkt, der Commit-Präfix ist immer 0. `parents` sind Layout-Schlüssel, das echte `Change.parents` sind Change-Ids. | N2, N4, die Schlüssel-Befunde aus §9.4 | Reviewer |
| T47 | `ScriptedGraphSource.layout()` antwortet in einem Microtask, und kein Drag-Test hält eine Anfrage über einen Drag-Beginn. Die Quelle meldet nach einem eigenen Verb kein Ereignis; der echte Watcher tut das. | G3; die Zahl der Reloads nach einem Drop | Reviewer |
| T48 | `_Drops` liefert für jede Quelle und jedes Ziel die vorgegebenen Zeilen, auch für die Wurzel und eine unveränderliche Karte (`graph_drag_test.dart:1484-1500`). | den Nachweis aus Story 10.27, dass beide keine Ziele sind | Reviewer |

Helfer, die einen Stellvertreter messen, laut den Reviewern: Das Optionsmenü des Diffs und der Layout-Umschalter
werden nie getippt, die Tests rufen `onSelected` und `onChanged` direkt. `closeForm()` steht für Esc. „Tab
landet auf der Zeile" wird aus `canRequestFocus` gelesen, Tab wird nie gedrückt. Die Einfügemarke beim
Umsortieren in Projects wird nur als Zustand des Controllers geprüft.

### 12.4 Tests, die nicht scheitern können

| # | Stelle | Warum | Stand |
|---|---|---|---|
| T49 | `graph_inspector_test.dart:4214-4253`, `:4976-5012` | „Save runs the drop with the edited text" tippt nichts. Erwartet wird der Text, den der Plan selbst liefert. Kein Test in `app/test` bearbeitet das Squash-Formular. | gelesen |
| T50 | `graph_inspector_test.dart:1600-1617` | „A remote chip does not drag" liest die Nutzlast nach dem Loslassen der Maus, und Loslassen bricht immer ab. | gelesen |
| T51 | `graph_inspector_test.dart:1742-1767` | „⌘↩ saves nothing" besteht auch ohne die ⌘↩-Bindung. Es ist das einzige ⌘↩ der Datei; kein Test speichert oder startet damit, obwohl zwei Storys das verlangen. | teils |
| T52 | `graph_inspector_test.dart:1549-1557`, `:1559-1578`, `:1918-1926`, `:5464-5466` | Unter anderem: Die Überschreibung kommt nach dem einzigen Lesen; zwei verglichene Werte sind dasselbe Objekt; die „aktuelle Zeile" wird an einer Farbe erkannt, die jede Zeile hat. | Reviewer |
| T53 | `graph_drag_test.dart:753-771` | „After a drop the held reload runs once, when the verb finished": Es läuft kein Verb. Ein Change-Drag bricht beim Loslassen ab, solange das Menü nicht offen ist (`graph_drag.dart:211`). | teils |
| T54 | `graph_actions_test.dart:911-925`, `:927-949`, `:1262-1272`, `:1305-1306`, `:1312-1325`, `:432-442`, `:365-377` | Diese Tests laufen gegen den echten Worker, wählen aber Quelle und Ziel so, dass sie jjs Vorgaben gleichen: Quelle `@`, Ziel der Elternteil, die einzige Datei. Ob `from`, `into`, `to`, `paths` und `-A` ankommen, zeigt keiner. | teils |
| T55 | `graph_drag_test.dart:147-168` | „drop-menu.txt holds every command the drop menu shows" baut die Liste ohne die drei Diff-Zeilen. Die gepinnte CLI führt deren sechs Befehlsformen nie aus. | Reviewer |
| T56 | `projects_window_test.dart:2215-2224`, `:581-587` | „Neutralises the selection" vergleicht zwei Theme-Farben und sieht keine Zeile an. „A cancelled picker does nothing" besteht auch, wenn der Knopf nicht verdrahtet ist. | gelesen |

Dazu laut den Reviewern mehrere Zeit- und Schwellen-Tests, die nur eine Seite prüfen: „gone after 6.5 s" sieht
erst nach 6,7 Sekunden hin, die 5-px-Schwelle des Drags wird mit 4,2 px und dem halben Weg geprüft.

### 12.5 Warum die bekannten Fehler dieser Bereiche durchkamen

| Ursache | Fehler |
|---|---|
| Ein Test schreibt den Fehler fest | A4, A6, D11, D12, D22, I7 |
| Eine Attrappe verdeckt ihn | A1, D7, D9, G3, I2, I4, I6, N4 |
| Der Test prüft etwas anderes | D10, D14, G2, G4, G5, I3 |
| Es gibt keinen Test | A2, D8, D13, D15, D23, G6, I5, I8, I9, N2, N3 |

D8 steht unter „kein Test", weil kein Fixture ein lokales Ref mit zwei abweichenden Remotes hat; die zweite
Hälfte ist in T27 festgeschrieben. N2 und N4 hatte der Pilot aus Sicht der Kartenmenü-Tests anders eingeordnet.

### 12.6 Mögliche Fehler am Produkt

Die Reviewer sollten Tests prüfen, haben beim Lesen aber Folgendes am Produkt bemerkt. Nichts davon ist
reproduziert.

| # | Befund | Stand |
|---|---|---|
| P1 | Der Fuß des Describe-Formulars baut den Befehl aus dem vollen Schlüssel (`graph_inspector.dart:3197-3198`), der Squash-Befehl an derselben Stelle aus der kurzen Id (`:2072`). In einem echten Repository stehen dort 32 Zeichen. | gelesen |
| P2 | Nach einem Stale-Fehler lässt ein späterer Fehler anderer Art `_stale` gesetzt (`undo_timeline_model.dart:158-165`; laut Reviewer auch `list_model.dart:229-236`). Die Timeline zeigt dann weiter den Stale-Hinweis und verdeckt den Fehler. | teils |
| P3 | Undo- und Redo-Toast kürzen nur Ids aus 32 Buchstaben (`graph_toasts.dart:517-524`). Der Schlüssel einer verborgenen oder divergenten Karte ist eine Commit-Id mit 40 Hex-Zeichen und bleibt ungekürzt. Gleiche Wurzel wie §9.4. | teils |
| P4 | `GraphRevert` und `GraphNew()` ohne Ziel lesen die Change-Id von `@` aus `status()` und schicken sie (`graph_actions.dart:963`, `:1053`). Bei einem divergenten `@` wird die Id laut Reviewer abgelehnt, obwohl der gezeigte Befehl mit `@` gültig ist. Gleiche Klasse wie N2. | teils |
| P5 | Zu I2: „Commit, dann Commit" fand der Reviewer im Code nicht. Nach einem Split auf `@` aber ist der Knopf, bis das neue Layout da ist, als „Commit all" aktiv; ein zweites ⌘↩ würde den Rest committen. | Reviewer |
| P6 | Zu I3, zwei weitere Wege: Nach Describe über den Titel zeigt der Composer den alten Text und den neuen Befehl. Ein Describe-Formular, das über einen Reload offen bleibt, behält seine alte Vorbelegung, und Save überschreibt die neuere Beschreibung ohne Hinweis. | Reviewer |
| P7 | Eine Vorschau des Drags bleibt nach einem Operations-Ereignis für das aktuelle Ziel stehen; der Cache wird erst beim nächsten Zielwechsel geleert (`graph_drag.dart:261-297`). Story 10.10 verlangt das Leeren bei jedem Ereignis. jj prüft das Verb erneut, die Wirkung ist klein. | Reviewer |
| P8 | VoiceOver erreicht „Show changes" auf älteren Operationszeilen nicht: Der Knopf erscheint nur bei Hover oder Tastaturfokus, und die Zeile bietet nur Restore als eigene Aktion. Gleiche Klasse wie D13. | Reviewer |
| P9 | Der Inspektor fragt `changeActions` mit der Change-Id und führt die Verben mit dem Schlüssel aus. Bei einer Karte, deren Schlüssel die Commit-Id ist, gilt die Vorschau einem anderen Commit oder fällt weg. Gleiche Klasse wie §9.4. | Reviewer |
| P10 | Die Schutzprüfung der Undo-Timeline und der Name des Undo lesen nur die geladene Seite von 50 Operationen (`undo_timeline_model.dart:72-83`). | Reviewer |
| P11 | Ein Bookmark auf einem divergenten Change: Auswahl und „New" nehmen den ersten Commit des Change im Layout, nicht den, auf den das Bookmark zeigt. Story 10.14 verlangt es laut Reviewer so; das ist eine Frage an die Story. | Reviewer |

### 12.7 Lücken

Laut den Reviewern das Wichtigste, über die Listen oben hinaus:

- Kein echter Test zeigt, dass die Verben des Drags richtig am Handle ankommen: Squash auf einen Commit, der
  nicht der Elternteil ist, `bookmark move` mit Ziel, `--allow-backwards` und `--from`, `new` mit Eltern,
  `rename` mit Überschreiben.
- Befehle, die die gepinnte CLI nie ausführt: die Diff-Drops, `jj commit`, `jj split`, `jj restore`, die
  Tag-Verben, `jj describe -m`, Undo, Redo und `op restore`. Die zwei Fixture-Dateien haben 29 Zeilen.
- Kein Test setzt ein echtes Panel in das Flyout. Unter 1052 px öffnet nichts ein Zeilenmenü, das
  Rename-Popover oder „Show changes".
- Kein Test schließt oder wechselt ein Projekt, während ein Netzaufruf oder ein Clone gehalten wird.
- Das gezeichnete Drop-Menü wird nicht gelesen; geprüft werden Geometrie und Zeilendaten.
- Kein Test zeigt, was der Nutzer sieht, wenn der Runner ein bestätigtes Verb abweist: Delete-Sheet, Rename,
  Undo, Redo, Restore.

### 12.8 Was das für den Rest heißt

Die drei Reviewer haben rund 2,8 Mio. Tokens verbraucht. Gelesen sind jetzt rund 41.000 von 204.000
Testzeilen. Die Ursachen sind dieselben wie im Piloten, und sie sind in Epic 14 an der Wurzel gefasst. Neu
ist T54: Auch ein Test gegen den echten Worker beweist nichts, wenn seine Argumente jjs Vorgaben gleichen.

Ungelesen bleiben der Rest von `app/test` (rund 29.000 Zeilen, vor allem Leinwand, Karten, Suche und
Fenster), `zanshin_ui` (12.000), `zanshin_core` (29.000), die Rust-Tests (80.000) und die übrigen Dateien
des Orakels (4.000). Weiterlesen bringt nach zwei Runden vor allem Wiederholungen; für die Rust-Tests bleibt
der Vorschlag, sie zu mutieren.

In Epic 14 steht die Runde so: Die festgeschriebenen Tests und die Attrappen bei der Fix-Story, die sie
ändert (14.3, 14.4, 14.5, 14.17, 14.19). T49 bis T56 in Story 14.22. P1 bis P10 als „erst reproduzieren" in
der Story ihres Bereichs. T37 und P11 als Fragen an Ralph; beide sind in §13 entschieden.

### 12.9 Zum Ablauf

- Eine Aussage aus meinem ersten Eintrag war falsch: Story 14.5 und §11.7 sagten, kein Test klicke mit der
  rechten Taste auf eine Code-Zeile. `graph_inspector_test.dart:6272` tut das. Die Lücke ist enger: eine Zeile
  aus einer geöffneten Lücke, Side-by-side, linke Hälfte. Die Story ist korrigiert.
- Abweichungen: Zwei Reviewer haben Suchausgaben mit `head` gekürzt, einer mit `cut` und `tr`, einer
  `2>/dev/null` benutzt. Mein Auftrag hatte `head` ganz verboten; die Regel des Projekts erlaubt es als Filter
  auf Befehlsausgaben. Dazu einmal `sed` auf `/dev/null`, einmal `git ls-tree` und viermal `git grep` gegen
  `../jj` am Tag.
- Den Dart-Sprachserver haben zwei Reviewer je einmal benutzt, der dritte gar nicht.
- Nach den drei Läufen zeigte `git status` dieselben zwei geänderten Planungsdateien wie davor.
- Der Zuschnitt wich von meiner Ankündigung ab: Der zweite Reviewer las auch die Drag- und Toast-Tests, der
  dritte nur die Dateien mit bekannten Fehlern.

## 13. Entscheidungen nach der Prüfung der Tests (Ralph, 2026-12-01)

Acht Fragen waren nach §11 und §12 offen. In Epic 14 stehen die Antworten als 14.h bis 14.o.

| # | Frage | Entscheidung | Story |
|---|---|---|---|
| 14.h | T2: Was zeigt das Menü einer unveränderlichen Karte? | „Immutable · ‹Grund›", wie Story 10.15 und das Design-System. Den Grund liefert der vorhandene `ImmutableReasonBuilder`. | 14.17 |
| 14.i | T37: Welche Farbe hat das Konflikt-Zeichen einer Dateizeile? | `conflict`, auch für die Ordnerzeile und die Konflikt-Flag im Kopf des Inspektors. | 14.5 |
| 14.j | D31, N5: Meint ein Name, den Tag und Bookmark tragen, das Bookmark? | Nein, jjs Regel bleibt: Der Tag gewinnt. Settings und die Bookmark-Zeile zeigen einen Hinweis. | 14.17, 14.20 |
| 14.k | Sollen die Rust-Tests mit Mutationen geprüft werden? | Einmal messen, aber wiederholbar: als `cargo make`-Aufgabe, kein Wegwerfcode. | 14.23 (neu) |
| 14.l | P11: Welchen Commit trifft eine Bookmark-Zeile bei einem divergenten Change? | So, wie ein Nutzer der jj-CLI es erwartet: den Commit, auf dem das Bookmark liegt. | 14.17 |
| 14.m | Wie lange bleibt der Splash mindestens stehen? | 1 Sekunde, wie die Spec. | 14.20 |
| 14.n | Soll sich ein Allow im Push-Sheet zurücknehmen lassen? | Vertagt. Wenn 14.18 ansteht, zeige ich den Fall erst im Design; Ralph ist er noch nicht begegnet. | 14.18 |
| 14.o | Welchen Text zeigt ein Verb ohne Wirkung? | Den Wortlaut der CLI je Verb. | 14.17 |

Zu 14.l: Die frühere Regel „der erste Commit des Change im Layout" aus Story 10.14 (f) war mein Vorschlag
von damals. `Bookmark.target` trägt heute nur die Change-Id; die Story schlägt deshalb zuerst den kleinsten
Weg zum Commit vor.

Zu 14.o: Die Story listet die Wortlaute aus der CLI am gepinnten Tag auf. Die Liste muss bei jedem
Pin-Wechsel geprüft werden; das steht dann in den Pin-Schritten von `project-context.md`.

## 14. Was ein erneutes Komplettlesen vermeiden soll (2026-12-01)

Ralphs Frage: Was können wir tun, damit wir in drei Monaten nicht wieder den ganzen Code lesen müssen? Die
Antwort ist, die Eigenschaften prüfbar zu machen, die diese Review durch Lesen geprüft hat. Dann reichen der
Diff seit dem Stand `e1f92511` und einige Zahlen.

| Was geprüft werden soll | Womit | Im Gate | Story |
|---|---|---|---|
| Ein Test für einen Fix scheitert ohne den Fix | Regel in `project-context.md`; `/story-loop` schickt sie mit jedem Story-Lauf und prüft die Einträge im Spec | nein, im Story-Lauf | seit 2026-12-01 eingetragen |
| Eine Attrappe verhält sich wie das Echte | Dieselben Erwartungen laufen gegen Attrappe und echten Worker | ja | 14.24 |
| Fixtures sehen aus wie ein echtes Repository | Ein aufgezeichnetes Repository mit divergentem Change, verborgenem Commit, Tag und Bookmark mit einem Namen, Merge und Konflikt | ja | 14.24 |
| Die Rust-Tests bemerken eine Änderung am Code | `cargo make mutants` | nein, auf Abruf | 14.23 |
| Ein Orakel-Szenario endet so, wie sein Name sagt | Erwartetes Ergebnis je Szenario | ja | 14.21 |
| Ein Widget baut bei einer Interaktion nicht mehr neu als nötig | Widget-Test mit Obergrenze, über `debugOnRebuildDirtyWidget` | ja | 14.14 Punkt 4 |
| Neben einer Änderung wird nichts unnötig neu gemalt | Repaint-Rainbow zum Finden, `RepaintBoundary` nur bei einseitigem Malen, Widget-Test zum Festhalten | ja | 14.14 Punkt 5 |
| Die Frame-Zeiten bleiben im Rahmen | `cargo make perf` im Profile-Mode, Zahlen neben dem letzten Lauf | nein, auf Abruf | 14.14 Punkt 6 |

Zwei Abgrenzungen, die im Gespräch wichtig waren:

- Bauen und Malen sind verschiedene Phasen. Die Funde aus §4 betreffen das Bauen; eine `RepaintBoundary`
  ändert daran nichts. Sie trennt nur das Malen und lohnt, wenn eine Seite oft malt und die andere selten.
  Die App hat sie schon an den Graph-Karten, der Minimap, `ZsSheet` und `ZsCanvas`. Kandidaten sind die
  Daueranimationen (`ZsSpinner`, `ZsSkeleton`, `ZsProgressBar`) und der Hover im Diff. Beim Glas hilft sie
  nicht: Der Blur wird neu berechnet, sobald sich darunter etwas ändert.
- Zeiten gehören in den Profile-Mode, weil im Debug-Mode Asserts und der JIT mitlaufen. Ins Gate gehören sie
  nicht, weil sie von Lauf zu Lauf schwanken. Zähler für Rebuilds und Mal-Markierungen sind dagegen fest und
  laufen im Gate.

Nichts in diesem Abschnitt ist gemessen. Ob die Zähler in diesem Code stabil genug für das Gate sind, klärt
14.14 an einer Stelle, bevor es weitere schreibt.
