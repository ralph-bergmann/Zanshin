# Was als Nächstes kommt

Stand 2026-12-02. Die Stories stehen im Ticket-Baum (`_bmad-output/initiative-zanshin/tickets/`); diese
Datei sagt nur, in welcher Reihenfolge sie dran sind. Der `/story-loop` liest sie, wenn er ohne Stories
aufgerufen wird, und hakt eine Story ab, sobald sie `done` ist.

So ist die Liste zu lesen: von oben nach unten abarbeiten. Hinter „Braucht“ stehen Stories, die vorher
fertig sein müssen. Alles andere ist eine Empfehlung; der Grund steht dabei. Innerhalb eines Blocks ist
die Reihenfolge frei, soweit kein „Braucht“ dagegen steht.

## Vorab, keine Story: Design-Runde mit Ralph

Drei Punkte, am 2026-12-01 entschieden (überall Claudes Vorschlag A). Die Entscheidungen stehen in den
Stories und in den Notes des Epics.

- [x] Wie der Graph einen ausgefallenen Watcher zeigt (Entscheidung 14.c): 14.4 Punkt 4.
- [x] Der Hinweis, wenn ein Tag den Namen eines Bookmarks trägt (14.j): 14.17 Punkt 4, 14.20 Punkt 3.
- [x] Ein Allow im Push-Sheet zurücknehmen (14.n): 14.18 Punkt 6.

## Epic 14: Funde des Code-Reviews vom 2026-11-30

### Block 1: was Nutzer am stärksten trifft

- [x] **14.3** Projekt schließen und wechseln, Clone, Menü. Enthält den einzigen schweren Fund (A1).
- [x] **14.18** Push-Sheet: Allow, Rename, Tasten. Heute lässt sich ein Change ohne Beschreibung nicht pushen.
- [x] **14.20** Settings: Was eine Seite schreibt, liest jj auch so. Heute scheitert ein Name mit Klammer.
- [x] **14.29** Eine Remote-Abfrage beim Öffnen hält das Projekt nicht fest. Heute hängt ein Projekt mit
  unerreichbarem Remote nach dem App-Start 75 s, auch der Wechsel (Lücke in 14.3s A1).

### Block 2: die Prüfwerkzeuge schärfen, bevor die übrigen Fixes ihre Nachweise schreiben

- [x] **14.8** Das Gate sieht das Lint-Plugin, Swift und neue Advisories.
- [x] **14.21** Parity-Orakel: erwartetes Ergebnis je Szenario, mehr Aspekte. Vor 14.1 und 14.2, deren
  Szenarien das nutzen.
- [x] **14.23** Mutationstests für zanshin-jj als `cargo make mutants`. Vor 14.9 bis 14.11, die sich auf
  die Rust-Tests stützen.
- [x] **14.24** Attrappen gegen das Echte prüfen; ein Fixture-Repository wie ein echtes (divergenter
  Change, Tag und Bookmark mit einem Namen, Konflikt). Braucht 14.3, 14.18 und 14.20 für die ersten
  Fälle. Vor 14.4, 14.5, 14.17 und 14.19, die das Fixture nutzen.

### Block 3: die übrigen Fixes

- [x] **14.1** jj lesen wie die CLI. Braucht 14.21.
- [x] **14.2** jj schreiben wie die CLI. Braucht 14.21.
- [x] **14.7** Brücke und FFI: Reihenfolge beim Schließen, Prüfungen, Log.
- [x] **14.4** Graph: Scrollen, Ziehen und Neuladen kreuzen sich nicht.
- [x] **14.5** Inspektor: Was er zeigt, schickt er auch.
- [x] **14.28** Projektwechsel mit offenem Inspektor ohne Assertion (roter Fehlerkasten im Debug-Build).
  Erst nachstellen. Am besten nach 14.5, das den Inspektor anfasst.
- [x] **14.32** Ein unberührter Composer schreibt nicht über eine neuere Beschreibung. Erst nachstellen.
  Braucht 14.5.
- [x] **14.33** Eine Rail-Vorschau, die beim Schließen offen war, kommt im nächsten Projekt nicht wieder.
  Erst nachstellen. Braucht 14.28.
- [x] **14.34** Eine kopierte geänderte Zeile im Unified-Diff ist eine Zeile der Datei, nicht alt und neu
  zusammengeklebt. Erst nachstellen. Braucht 14.5.
- [x] **14.36** Eine Diff-Auswahl beginnt und endet in beiden Ansichten gleich: Drag-Start vor dem Text, Auswahl
  beim Wechsel der Ansicht. Braucht 14.34.
- [x] **14.37** Eine Diff-Auswahl enthält kein Zeichen, das man nicht sieht (Drag-Ende, rechter Rand, Doppelklick;
  bei seitlich gescrolltem Diff). Erst nachstellen. Braucht 14.36.
- [x] **14.35** Jede Seite eines Side-by-side-Diffs kann für sich horizontal scrollen (Schalter, wie
  IntelliJs „Synchronize Scrolling“). Vorher: wo der Schalter sitzt, mit Ralph im Design.
- [x] **14.38** Ein Drag aus dem rechten Rand der linken Zelle wählt aus, und der Scrollbalken bleibt beim Umschalten
  von „Scroll sides together“. Braucht 14.35 und 14.37.
- [x] **14.39** Über dem ganzen Text einer Diff-Zeile zeigt die Maus den Textzeiger, nicht den Pfeil, auch seitlich
  gescrollt. Braucht 14.38.
- [x] **14.40** Der Text einer Side-by-side-Zelle scrollt in einem eigenen Viewport, statt verschoben gezeichnet zu werden
  (Umbau ohne Verhaltensänderung). Braucht 14.39. Gleich danach, solange die Diff-Auswahl frisch ist.
- [x] **14.41** Eine Unified-Zeile ist eine Zelle über die volle Breite, auf dem Viewport aus 14.40: ein Weg für beide
  Ansichten. Braucht 14.40.
- [x] **14.42** VoiceOver erreicht Diff-Text, der seitlich aus dem Bild gescrollt ist (Regression aus 14.41). Braucht 14.41.
- [x] **14.43** Lückenbänder und kurze Texte scrollen in beiden Diff-Ansichten gleich; „zusammen“ ohne äußeren Pin.
  Braucht 14.41.
- [x] **14.44** Lückenbänder stehen fest; das Mausrad über einem Band scrollt den Code darunter, der Text kürzt sich vor
  „Show all“. Nimmt Punkt 1 von 14.43 zurück. Braucht 14.43. Gleich danach, solange der Diff frisch ist.
- [x] **14.46** jj auf 0.48.0 heben. Vor 14.17, damit deren Punkt zu `--allow-backwards` nicht umsonst gebaut wird
  (0.48.0 verschiebt Bookmarks rückwärts mit Warnung).
- [x] **14.17** Karten-, Bookmark- und Ref-Aktionen treffen den gemeinten Commit. Braucht 14.46.
- [x] **14.45** Kleinkram aus 14.17 und Card-Menu-Tests, die an einer falschen Aktion scheitern (aus 14.17
  abgetrennt). Braucht 14.17.
- [x] **14.6** Zs-Controls und Fensterrahmen: Tastatur, Fokus, Hover; ein deaktiviertes Control behält seinen
  Fokus (aus dem Refine von 14.19).
- [x] **14.19** Rail-Panels: Flyout, Bookmark-Zeilen, Undo-Timeline. Braucht 14.6.
- [x] **14.47** Breiten von Panel und Inspector, wenn beide offen sind (aus 14.19 abgetrennt). Neues
  Breitenmodell: beide Seiten machen Platz und merken sich ihre Breite; Fenstergröße ändert beide anteilig.
- [x] **14.48** Ein nicht gezeigter Eltern-Commit wird über seine Commit-ID gefunden (`Change` bekommt die
  Commit-IDs der Eltern).
- [x] **14.49** Das Verstecken der Toolbar eines Fensters lässt die anderen Fenster in Ruhe. Erst
  reproduzieren.
- [x] **14.50** Die Toasts von Abandon und op restore sagen auch in den restlichen Fällen, was die CLI sagt.
- [x] **14.51** Graph-Toasts: Die Ablehnung eines unveränderlichen Commits beginnt mit dem Satz der CLI; mehrzeilige
  Warnungen und breite Ablehnungen sind ganz lesbar.
- [x] **14.52** Ein kaputtes `templates.op_summary` oder `templates.commit_summary` wird vor jedem Befehl abgelehnt, wie
  in der CLI.
- [x] **14.53** Eine Change-ID sieht überall gleich aus: eindeutiger Anfang fett und `/n`, wenn sie divergent oder
  versteckt ist. Ein gemeinsamer Baustein statt rund eines Dutzends eigener.
- [x] **14.54** Jeder Toast geht von allein; eine Glocke unten links behält alle Meldungen. Braucht 14.51 und 14.53.
- [x] **14.55** Die Fehlerkarte im Graph nennt auch in den restlichen Fällen Einstellung und Datei: ungültiges TOML,
  fehlende Namen unter `immutable_heads()`, Fehler beim Auswerten. Die letzten beiden erst reproduzieren.
- [x] **14.57** Die Ampelknöpfe reagieren auch auf Bedienungshilfen wie VoiceOver. Die Fehlerkarte im Graph liest sich
  gut vor, und jjs Markierung steht unter der richtigen Stelle. In der Glockenliste bricht „Happened 3 times“ nicht um.
  Ein Toast, der geht, behält seine Knöpfe, bis er weg ist.
- [x] **14.61** Sieben kleine Mängel aus den App-Checks: letzte Diff-Zeile unter dem Scrollbalken, ✓ am lokalen
  Bookmark, Flyout beim Projektwechsel, Markierung in langen Menüs, Pille über dem Flyout, Zähler ohne
  Tausendertrennzeichen, zu breite Zeilen im UI-Kit.
- [x] **14.60** Tab geht in jeder Insel in der sichtbaren Reihenfolge: Ziehkanten nach dem Inhalt, die Pille „Working
  copy“ nicht mittendrin, geänderte Timeline-Zeilen an ihrem Platz. Erst nachstellen. Am besten vor 14.27.
- [x] **14.62** Öffnet ein Projekt wegen einer ungültigen jj-Config nicht, führt die Meldung mit einem Knopf zur Datei.
  Erst nachstellen.
- [x] **14.63** Ein kaputtes Revset zeigt sich dort, wo es steht: Settings lehnt es ab, die Fehlerkarte zu `revsets.log`
  nennt die Datei, eine gespeicherte Suche lässt den Graph nicht leer. Den ersten und dritten Punkt erst nachstellen.
- [x] **14.64** Toasts, die Hinweise in Bookmarks und Tags und der Absorb-Tooltip nennen jjs Grund in Worten statt als
  Diagramm.
- [x] **14.65** Fetch und Push sagen nur dann „No remote“, wenn das Projekt keins hat, nicht bei einer kaputten jj-Config.
  Ihre Tooltips lassen den Namen des Remotes nie leer.
- [x] **14.66** VoiceOver bekommt das Alter eines Commits auch im Inspector in Worten. Die Inspector-Tests lassen keine
  Temp-Ordner zurück; das erst nachstellen.
- [x] **14.67** Reload fragt auch die Remotes, ohne etwas herunterzuladen. „Up to date“ kommt nur, wenn sie geantwortet
  haben, sonst nennt Reload den Grund. Die Prüfung läuft auch beim Öffnen eines Projekts. Ein zweiter Klick bricht
  Reload und Fetch ab. Am Ende ein Check mit gesperrtem 1Password (Ralph).
- [x] **14.68** Ein laufender Push lässt sich abbrechen. Die Meldung sagt, dass der Server einen Teil schon haben kann.
  Braucht 14.67.
- [x] **14.69** Ein Tooltip mit jjs Diagramm ist breit genug, dass die Markierung unter der richtigen Stelle steht. Erst
  nachstellen.
- [x] **14.70** Die Glockenliste nennt nach Fetch und Reload die geänderten Bookmarks und Tags beim Namen, mit neu,
  geändert oder gelöscht. Der Toast bleibt, wie er ist.
- [x] **14.27** Return geht an den Default-Button, Leertaste bedient das Control (macOS-Regel). Am besten
  nach 14.6, das dieselben Controls anfasst. Vor 14.71 und 14.26, deren Sheets seinen Default-Button nutzen.
- [x] **14.71** Wer ein Projekt schließt, wechselt oder die App beendet, während ein Push oder Fetch läuft, wird gefragt:
  „Cancel“, „Stop and Close“ oder „Wait and Close“. Scheitert die Operation beim Warten, zeigt dasselbe Sheet den Fehler
  mit „Keep Open“, „Retry“ und „Close Anyway“. Braucht 14.68, am besten nach 14.27.
- [x] **14.26** Beenden während eines Clones fragt nach (⌘Q). Heute bricht ⌘Q den Clone ab. Nutzt das Sheet von 14.71;
  das Schließen-Sheet des Projects-Fensters bekommt dieselben Knöpfe. Braucht 14.71.
- [x] **14.73** Verlassen tut nicht mehr so, als stoppe es die Dry Runs des Push-Fensters: `cancelDryRuns` und der
  Teil von `_cancelChecks` gehen, die Doku sagt, was passiert. Ändert kein Verhalten. Braucht 14.71.
- [x] **14.74** Wer im Projects-Fenster ein Projekt öffnet, während dort ein Clone läuft, wird gefragt („Cancel“,
  „Stop and Open“, „Wait and Open“), statt dass das Fenster schließt und der Clone ohne Fenster weiterläuft; läuft
  dazu ein Push oder Fetch, fragt ein Sheet für alle. Braucht 14.26.
- [x] **14.75** Ein Fetch aus dem Push-Fenster ersetzt im Leave-Sheet nicht den Fehler des Pushs; der Fehler bleibt,
  bis der Nutzer wählt. Braucht 14.71.
- [x] **14.76** Return bedient den Default-Button auch in den übrigen Formularen mit goldenem Primary
  (Remotes-Formular, Inspector, Config-Seite, Fehlerkarte, Ref-Popover); jede Stelle erst nachstellen. Dazu: Während
  ein Textfeld eine IME-Eingabe zusammensetzt, gehört Return der Eingabemethode, nicht dem Button (heute startet ein
  Return im Clone-Formular den Clone). Braucht 14.27.
- [x] **14.77** Eine Bestätigung, die ein anderes Fenster verdecken kann (Push- und Configurations-Fenster schweben),
  wird ein eigenes Dialogfenster, das vorne bleibt und die übrigen Fenster sperrt; alle acht `ZsConfirmDialog`
  wechseln. Fragt das Beenden mehrmals, fragt das vordere Fenster zuerst, und jedes fragende Fenster kommt nach
  vorne. Braucht 14.71 und 14.26.
- [x] **14.78** Ein Fenster mit ungespeicherten Änderungen zeigt das wie unter macOS üblich: Punkt im Schließen-Knopf,
  Markierung im Window-Menü (Settings-Config-Datei, Configurations-Entwurf).
- [x] **14.79** Eine veraltete Prüfung im Push-Fenster lässt Push nicht mehr gesperrt („checking“), wenn der Befehl
  auf den schon geprüften zurückwechselt. Aus dem Closing-Run von 14.73.
- [x] **14.80** Entfällt (Ralph, 2026-12-12): Nach Cancel im Open-Sheet geht kein Projekt auf, wie heute; das geklonte
  steht in der Liste.
- [x] **14.81** Add directory während eines Clones prüft erst den Ordner; das Open-Sheet fragt nur, wenn er als
  Projekt aufgeht, ein Init- oder Convert-Angebot kommt davor. Braucht 14.74.
- [x] **14.82** Eine Fehlermeldung im Projects-Fenster („Clone failed“ usw.) sieht wie ein Fehler aus: Alert-Icon,
  Fehlerfarbe, blass roter Hintergrund. Bisher graue Schrift, leicht zu übersehen.
- [x] **14.83** Das Push-Fenster springt nicht mehr, wenn es nach einer Bestätigung zum ersten Mal aktiv wird: ein
  schon gezeigtes Fenster wird nicht neu zentriert. Braucht 14.77.
- [x] **14.84** Schließen, Wechseln und Beenden fragen nach behaltenen Inspector-Entwürfen; Entwürfe verschwundener
  Changes fallen beim Reload weg. Wortlaut der Frage beim Verfeinern. Braucht 14.78 und 14.77.
- [x] **14.85** Der Commit-/Split-Button im Composer des Inspectors folgt der Default-Button-Regel. Braucht 14.76.
- [x] **14.86** Bug: Bei offener Bestätigung holen Klick, ⌘` und Window-Menü kein anderes Fenster der App nach vorne;
  die Fenstereinträge im Window-Menü sind gesperrt (app-modal wie unter macOS). Braucht 14.77.
- [x] **14.87** Der Titel des Settings-Fensters nennt sein Projekt: „alpha Settings“ statt „alpha“. Titel der anderen
  Tabs beim Verfeinern.
- [x] **14.88** Bug: Nach einem Klick ins Projektfenster oder ⌘´ bei offener Bestätigung gehen die Tasten ans
  Projektfenster; Esc schließt die Bestätigung nicht mehr. Braucht 14.86.
- [x] **14.89** Design System aufräumen: Prüfsummen im Bundle-Kopf, Fehlerstelle von zkCheckToml, example.com statt
  echter Adresse im Kit. Braucht 14.87.
- [x] **14.90** Bug: Nach ⌘´ und dem Schließen eines Fensters wird ein verdecktes Fenster aktiv (Haken im
  Window-Menü, ⌘W schließt es) statt des vordersten, wie bei TextEdit.
- [x] **14.91** Bug: Auf deutschem Layout zoomt ⌘´ (echte Tastatur) die App, statt das Fenster zu wechseln; der
  Zoom-In-Handler hält die Tottaste ´ für ⌘=.
- [x] **14.95** Wächst das Push- oder Settings-Fenster, bleiben seine Knöpfe auf dem Bildschirm. Vorgezogen: Auf dem
  Laptop-Display liegen „Cancel“ und „Push“ bei langer Liste unter dem Rand (nachgestellt 2026-12-12). Braucht 14.83.
- [x] **14.92** Bug: Nach dem Schließen macht Flutters Fokus-Anfrage weiter ein verdecktes Fenster aktiv (der Fix von
  14.90 greift nicht); Miniprojekt in `stuff/close-focus-repro/`.
- [x] **14.93** Geänderter Text im Squash-Formular zählt als ungesicherte Beschreibung: Punkt im Schließen-Knopf und
  Rückfrage beim Verlassen. Braucht 14.84.
- [x] **14.94** Klonen, Anlegen und Umwandeln fragen einmal nach ungesicherten Beschreibungen, und keine geht beim
  Wechsel verloren. Zeitpunkt der Frage beim Verfeinern. Braucht 14.84.
- [x] **14.96** Hat „Discard“ im Composer den Tastaturfokus, zeigt die Befehlszeile, was Return ausführt, statt
  `jj restore`. Braucht 14.85.
- [x] **14.97** Fünf kleine Reste aus 14.79 bis 14.85: behaltene Beschreibungen ohne Karte, Stopp bei Reload,
  Clone-Warnungen, stehen gebliebene Fehlermeldung, Tasten-Doku. Braucht 14.79, 14.81, 14.82, 14.84 und 14.85.
- [x] **14.98** Das Squash-Formular behält geänderten Text, wenn eine Operation ankommt oder jj den Squash ablehnt.
  Welche Operationen es offen lassen, beim Verfeinern. Braucht 14.93.
- [x] **14.99** Ein neues Projekt, das nur in die Liste kommt, behält Wechselfrage, Track-Angebot und jjs Warnungen;
  dazu `AppWindows.attached` löschen. Braucht 14.92, 14.94 und 14.97.
- [x] **14.100** Die Meldung nach einem Push fasst ab drei übersprungenen Bookmarks mit demselben Grund in einer Zeile
  zusammen; die Glockenliste behält alle Zeilen von jj. Der Wortlaut beim Verfeinern.
- [x] **14.72** Die Namenszeilen der Glockenliste brechen nicht um und scrollen seitwärts, mit einem Leerzeichen statt
  jjs Auffüllung (Variante D der Studie). Braucht 14.70.
- [x] **14.25** Undo und Redo wirken nur, wenn ein Projektfenster vorne ist. Heute macht ⌘Z im
  Projects-Fenster `jj undo` im Projekt.
- [x] **14.56** Design-System: Change-IDs auch in Menü, Push-Dialog und UI-Kit mit echtem Präfix und `/n`; das Bundle
  passt zu seinen Quellen. Nicht eilig.
- [x] **14.102** Eine neue Meldung im Projects-Fenster verdrängt keine ungelesenen Warnungen. Wie das Fenster mehrere
  Meldungen zeigt, beim Verfeinern. Braucht 14.99.
- [x] **14.103** Der Push-Toast fasst auch Bookmarks zusammen, deren Commits nicht fertig sind (ohne Beschreibung oder
  Autor, mit Konflikt). Der Wortlaut beim Verfeinern. Braucht 14.100.
- [x] **14.104** Das Gate merkt, wenn das Bundle des Design-Systems veraltet ist; die Render-Prüfungen liegen im Repo;
  die ungenutzte Adherence-Liste geht. Braucht 14.56.
- [x] **14.105** Acht kleine Fehler im Design-System: zwei Textlücken im Menü-Abschnitt, sechs Fehler im UI-Kit. Nicht
  eilig. Braucht 14.25, 14.56 und 14.104.
- [x] **14.106** Fehler im Projects-Fenster kommen als Dialog, jjs Warnungen zu einem neuen Projekt als Toast im
  Projektfenster; die Meldungen über der Liste entfallen. Offene Fragen zum Toast beim Verfeinern. Braucht 14.99 und
  14.102.
- [x] **14.107** Namen von Bookmarks und Tags hinter der Glocke sind Links zu ihrem Commit, im Stil der
  Parent-Change-ID im Inspector. Braucht 14.70 und 14.72.
- [x] **14.108** „Ignore…“ im Dateimenü des Inspectors: schreibt eine Ignore-Regel und beendet das Tracking, mit
  Warnung bei schon committeten Dateien. Der Dialog ist Variante A der Ignore Study.
- [x] **14.109** Ausprobieren (Spike): Kann der Dart-MCP Marionette ersetzen, was muss dafür in die App, und geht das
  Verbinden ohne Blick ins Log? Ergebnis: Marionette bleibt, das Verbinden geht ohne Log.
- [x] **14.110** Zanshin prüft die Remotes nur noch von selbst, wenn es vorn ist, und beim Zurückkommen sofort. So
  erscheint der 1Password-Dialog, den 1Password bei Anfragen im Hintergrund unterdrückt.
- [x] **14.111** Reste aus 14.106 bis 14.108: drei Punkte am Ignore-Dialog (auch `*.g.dart` als Vorschlag), Namen in
  Anführungszeichen wie bei jj, Menüs per ⌃↩ und VoiceOver, Settings vorne nach dem letzten Fehlerdialog, ein
  zufällig scheiternder Test. Nicht eilig. Braucht 14.106, 14.107 und 14.108.
- [x] **14.113** Reste aus 14.111: Der nächste Fehlerdialog wartet, bis Projects wieder vorn ist, statt Settings zu
  verdecken; eine verlinkte `.gitignore` wird abgelehnt, egal was angehakt ist; ⌃↩ öffnet das Menü auch in der
  echten App. Als Nächstes. Braucht 14.111.
- [x] **14.114** Bookmarks und Tags stehen in der Oberfläche überall ohne Anführungszeichen (`fix/#123@origin`); ein
  kopierter Name kommt so in die Zwischenablage, dass er in einem jj-Befehl gilt. Nicht eilig. Braucht 14.111.
- [x] **14.115** Ein Klon oder neues Repository, das fertig wird, während ein anderes Fenster aktiv ist, wechselt dort
  nicht das Projekt und holt keine Fragen nach vorn (Regel „Ein Dialog gehört zu seinem Fenster“). Braucht 14.113.
- [x] **14.116** ⌃↩ fügt im einzeiligen Suchfeld keinen Zeilenumbruch mehr ein und öffnet auf dem ✕-Knopf nicht das
  About-Fenster (Befunde des App-Checks von 14.113). Braucht 14.113.
- [x] **14.117** Nur noch eine Funktion schreibt einen Namen für jj-Befehle und Revsets, und eine `name@remote`
  (`remoteBookmarkSymbol` und `trunkChoice` zusammengelegt). Nicht eilig. Braucht 14.114.
- [x] **14.118** Das Push-Fenster öffnet ohne Pause, zeigt die Bookmarks sofort und kann pushen, bevor der Trockenlauf
  antwortet. Braucht 14.101. Am 2026-12-16 gemessen: keine Pause mehr.
- [x] **14.119** Eine Commit-ID sieht überall gleich aus (eindeutiger Anfang fett), wie die Change-ID seit 14.53. In den
  Peeks an Karte, Stack-Liste und Parent-Link kopiert ein Klick auf eine ID sie; der Knopf „Copy change id“ entfällt.
- [x] **14.120** Das Settings-Fenster öffnet in der Größe, die es zuletzt hatte, und ändert sie nicht mehr von selbst,
  wie das Push-Fenster ab 14.118. Nicht eilig. Braucht 14.118.
- [x] **14.121** Drei kleine Fehler: Beim Verlassen eines Projekts pusht „Retry“ wieder, auch nach einem Retry, der
  nicht pushen konnte; in den jj-log-Konfigurationen steht „Copied“ nur beim kopierten Befehl; im Push-Fenster
  springt die Liste nicht mehr, wenn der Trockenlauf antwortet. Nicht eilig.
- [x] **14.122** Im Push-Fenster sind Ziel und Modus sofort wählbar, und die Haken erscheinen mit dem ersten
  Trockenlauf statt nach allen fünf. Nicht eilig. Braucht 14.118.
- [x] **14.123** Im Push-Fenster steht „new on origin, at …“ statt „add to …“ und „delete on origin, was at …“ statt
  „delete from …“. Nicht eilig.
- [x] **14.124** Im Push-Fenster steht bei einem gelöschten Bookmark nur noch, was der Push tut, und eine lange Zeile
  bricht um, statt abgeschnitten zu werden. Vor 14.125, weil ein Klick sonst das falsche Bookmark treffen kann.
- [x] **14.125** In den Settings bleiben auf der Seite „Config file“ der Editor und die Knöpfe auch im niedrigen Fenster
  erreichbar, wenn jj das Speichern ablehnt. Nicht eilig.
- [x] **14.126** Im Push-Fenster ändert ein Häkchen nur noch die eigene Zeile, und eine kleine Checkbox legt ein Bookmark
  auf einem zweiten Remote an. Dazu zwei genauere Tooltips und „Fetch“ statt „Track“. Nicht eilig.
- [x] **14.127** In den Settings federt auf der Seite „Config file“ der Editor auch im niedrigen Fenster weich zurück, wenn
  man über das Ende des Textes hinaus wischt. Bisher springt er. Nur optisch, nicht eilig.
- [x] **14.128** Drei kleine Schönheitsfehler im Push-Fenster: eine Leerzeile zu viel nach gits Fehlertext, „their refs“
  bei nur einem Remote, eine eingerückte Zeile bei einem gesperrten Bookmark. Nur optisch, nicht eilig.
- [x] **14.129** Im Diff federt der Text beim waagerechten Scrollen auch am linken Ende, bisher nur am rechten. Nur
  optisch, nicht eilig.
- [x] **14.130** Nach einem fehlgeschlagenen Fetch oder Push nennt die Meldung gits Grund statt nur jjs Vorspann. Dazu
  keine Leerzeile mehr vor einem Hinweis von jj im Push-Fenster und beim Undo. Nicht eilig.
- [x] **14.131** Zwei Klicks im Diff markieren das Falsche: rechts neben einem kurzen Text der rechten Seite, und auf der
  Nummer einer Zeile, deren Text weggescrollt ist. Nicht eilig.
- [x] **14.132** Alle Texte der App haben typografische Anführungszeichen und Apostrophe, und ein Test achtet darauf. Mit
  14.130, 14.131 und 14.133 der Probelauf für die neuen Prüfer im Story-Loop.
- [x] **14.133** Die Texte der App benutzen die Wörter aus dem Glossar. Braucht 14.132.
- [x] **14.134** Ungesicherter Text auf der Seite „Config file“ geht nicht mehr verloren, wenn das Fenster Projects als
  letztes schließt. Als Nächstes.
- [x] **14.135** Solange ein Dialog offen ist, kommen Klicks, VoiceOver, Menüpunkte wie ⌘F und Ordner aus dem Finder nicht
  mehr an den Fenstern dahinter an.
- [x] **14.136** ⌃↩ bestätigt und öffnet nichts mehr, sondern öffnet das Kontextmenü; Tab hält in der Dateiliste nicht
  mehr an jeder Checkbox. Als Nächstes, weil ⌃↩ heute löschen kann.
- [x] **14.137** Wer ein Bookmark rückwärts verschiebt, erfährt es überall vorher, auch mit VoiceOver.
- [ ] **14.138** Das Fenster Projects zeigt seine Dialoge im richtigen Moment: nicht über den Einstellungen, sofort nach
  einem Drop aus dem Finder, nicht im Hintergrund. Nach „Wait and Close“ kommt Zanshin nicht mehr von selbst nach vorn.
- [ ] **14.139** Eine geänderte jj-Einstellung kommt in jedem Fenster an, auch wenn sie außerhalb von Zanshin geändert
  wurde.
- [ ] **14.147** Ein Popover für Bookmark oder Tag schließt sich, wenn sein Change verschwunden ist, statt auf einen alten
  Commit zu wirken.
- [ ] **14.148** VoiceOver erreicht alle Fenster von Zanshin. Heute bekommt es nur die drei Fensterknöpfe. Dazu kommen
  Ansagen an, und offene Menüs und Popovers sind erreichbar.
- [ ] **14.149** Was VoiceOver vorliest, versteht man auch, ohne den Bildschirm zu sehen: ein Satz pro Karte, neue und
  gelöschte Zeilen im Diff, die Auswahl per Pfeiltasten, Suchfeld, Dateien, Umschalter und Hinweise. Braucht 14.148.
- [ ] **14.140** Kleine Schönheitsfehler: blasse Commit-IDs, der Mauszeiger auf kopierbaren IDs, eine Trennlinie zu viel
  im Ignore-Dialog, dazu Reste im Design-System. Nur optisch, nicht eilig.
- [ ] **14.141** Dateien mit Code, der aus jj übertragen ist, nennen beide Lizenzen und die Herkunft. Nicht eilig, aber
  vor einer Veröffentlichung.
- [ ] **14.142** Das Push-Fenster warnt nicht mehr vor einem Fehler, den es seit 14.46 nicht mehr gibt: Ein Remote, an den
  nichts geht, lässt den Push nicht scheitern.
- [ ] **14.143** Scheitert ein Fetch oder Push über ssh, sagt die App warum, zum Beispiel dass der Server den Schlüssel
  ablehnt. Braucht 14.130.
- [ ] **14.144** Ein Druck auf einen Scrollbalken nimmt einem Textfeld nicht mehr den Fokus, und eine andere Code-Schrift
  verschiebt nicht mehr, was im Diff markiert ist.
- [ ] **14.145** Ein gescheiterter Fetch sagt, dass ein Fetch gescheitert ist. Dazu fünf kleine Texte aus dem Probelauf
  des Story-Loops. Nicht eilig.
- [ ] **14.146** Der Katalog zeigt an vier Stellen wieder, was die App wirklich sagt und tut. Nicht eilig, aber gut vor
  dem nächsten Loop, der diese Stellen berührt.

### Block 4: Tests nachziehen

- [ ] **14.112** Untersuchen (Spike): Warum scheitert `unsaved_drafts_leave_test.dart`, wenn nebenher andere Testläufe
  laufen? Zu knappe Zeit im Test oder ein Fehler der App beim getippten Text. Am besten vor dem nächsten großen Loop.
- [ ] **14.22** Tests scheitern an dem, was ihr Name sagt. Nach 14.3, 14.4, 14.5 und 14.17 bis 14.20,
  damit sie keinen Test umschreibt, den ein Fix gerade ändert. Vor 14.13, das sich auf diese Tests stützt.
- [ ] **14.30** Das Parity-Orakel vergleicht mehr Aspekte (Vorgänger, Signaturen, Art der Ablehnung,
  Executable-Bit, fehlende Verben). Braucht 14.1 und 14.2.
- [ ] **14.58** Ein Test findet jedes Bedienelement ohne VoiceOver-Namen. Zeilen in Bookmarks, Tags und Projects
  verlieren ihr zweites, namenloses Element.
- [x] **14.59** Ein direktes `flutter test` schreibt nicht mehr in die echte jj-Config. Am besten vor dem nächsten
  großen Loop, weil jeder Lauf dort Ordner hinterlässt.
- [ ] **14.150** Untersuchen (Spike): Kann ein Test die ganze App in echten Fenstern starten und bedienen? Dann könnte er
  einen Teil von `docs/app-check.md` übernehmen. Nicht eilig. Nicht im `/story-loop`, weil sich dabei Fenster auf Ralphs
  Bildschirm öffnen.

### Block 5: Umbauten ohne Verhaltensänderung

- [ ] **14.9** Rust-Edition 2024 und Lints für die unsafe- und Panic-Regeln.
- [ ] **14.10** zanshin-ffi: eine Aufruf-Hülle, ein Request-Leser, kleinere Dateien. Braucht 14.9.
  Am besten nach 14.7, das dieselben Dateien korrigiert.
- [ ] **14.11** zanshin-jj: repo.rs und config.rs teilen. Braucht 14.9, 14.1 und 14.2.
- [ ] **14.12** zanshin_core: Ein Verb steht an weniger Stellen. Am besten nach 14.7.
- [ ] **14.13** Die größten App-Dateien teilen. Braucht 14.4, 14.5, 14.17, 14.18 und 14.19. Am besten
  auch nach 14.20, weil 14.13 dessen Quoting-Regel an eine Stelle legt.
- [ ] **14.15** zanshin_ui: Token-Tabellen aus dem DS, doppelte Zustandsmaschinen zusammenlegen.
  Braucht 14.6.

### Block 6: messen und dokumentieren

- [ ] **14.14** Erst messen, dann Rebuilds, Kopien und verworfene Arbeit streichen. Braucht 14.12 und
  14.13. Dazu Rebuild-Grenzen als Tests, der Mal-Umfang (RepaintBoundary) und `cargo make perf`.
- [ ] **14.16** Die Dokumente sagen, was der Code tut. Zuletzt, weil der Kommentar-Durchgang (14.b) jede
  Datei anfasst. Die Isolate.run-Regel braucht den Benchmark aus 14.14. Punkt 7 ist seit 2026-12-01
  erledigt: Die vier Testregeln stehen in project-context.md, und der story-loop verlangt zu jeder
  Verhaltensänderung einen Test, der ohne sie rot war.

### Epic 15: jj-0.48-Funktionen (nach Epic 14)

- [ ] **15.1** Ein Push ohne Push-Sheet beachtet `git.confirm-before-push`; Settings zeigt und ändert die
  Einstellung.
- [ ] **15.2** Interdiff nimmt je Seite ein Revset wie jj 0.48 (nur Backend, Oberfläche später).
- [ ] **15.3** Graph-Linien bekommen je Lane eine Farbe aus `graph line0`..`line11`. Braucht zuerst eine
  Design-Runde mit Ralph.
- [ ] **15.4** Settings ändert die Farben der Graph-Linien (`[colors]`). Braucht 15.3.

## Als Letztes an einem Tag, vor dem Push: Ralph ruft sie selbst auf

- [x] **14.101** Live messen, was das Push-Fenster beim Öffnen aufhält: Zanshin im Profile-Modus starten, mit
  Computer Use steuern, Ablauf aufzeichnen, dann das Zanshin-Repo pushen. Braucht die noch nicht gepushten
  Commits des Tages und Ralph am Mac, also nicht im `/story-loop`.

## Irgendwann, ohne Termin

- [ ] **14.31** Der volle Mutationslauf von zanshin-jj (etwa 5 Tage). Ralph startet ihn; vorher den
  Copy-Modus mit mindestens 10 GB frei prüfen. Braucht 14.23.
- [ ] **8.1** Ein unsigniertes `Zanshin.app` für die lokale Entwicklung mit `cargo make build`.
