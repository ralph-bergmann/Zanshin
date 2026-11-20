# Drehbuch: Zanshin-Vorschauvideo

Fassung 6, „Ein Repository wächst". 67 Sekunden, 1920×1080, englische Texte, Sprecher, Musik und Geräusche.
Die Zahlen dazu stehen in `SPEC.md`.

## Die Geschichte

Ralphs Vorgabe: Es begann mit einer Idee, einem leeren Repo. Es werden immer mehr Commits, der Graph wächst
und verzweigt sich, Bookmarks kommen dazu, dann Teammitglieder. Man liest deren Code, führt alles zusammen,
es knallt, man behebt den Konflikt. Am Ende steht ein Release-Tag. Abblende: Zanshin, the remaining mind, ein
Jujutsu-Client.

Der Film erzählt das am erfundenen Projekt `tidewatch` (Gezeiten-Vorhersage in Rust) mit drei erfundenen
Personen: Mika Aalto (aus deren Sicht erzählt wird), Jonas Lindqvist, Noor Haddad. Das Repository wächst über
sechs Wochen auf 31 Änderungen: ein Stamm, zwei Seitenzweige, die zurückgeführt werden, dann zwei offene
Zweige (`forecast`, `units`).

## Der Takt

Die Musik läuft mit 100 Schlägen pro Minute: ein Schlag 0,6 s, ein Takt 2,4 s. Jeder Schnitt und jede Karte
liegt auf einem Schlag oder einem halben. Die Musik gibt drei feste Punkte vor:

| Zeit | Musik | Bild |
| --- | --- | --- |
| 38,4 s | der Einschlag | das Loslassen beim Verschieben: Konflikt |
| 45,6 s | die Auflösung | die Konflikt-Zeichen verschwinden |
| 60,0 s | der letzte Akkord | „A Jujutsu client", dann „Coming soon" |

## Ablauf

Die Textzeile sagt, was der Sprecher sagt, und beginnt mit ihm. „Bookmarks keep track" ist die einzige Zeile
ohne Stimme.

| Zeit | Takt | Bild | Textzeile und Sprecher | Geräusch |
| --- | --- | --- | --- | --- |
| 0–4,8 | 1–2 | Terminal auf Schwarz: `jj git init tidewatch`, jj antwortet. | It began with an idea | Tippen |
| 4,8–9,6 | 3–4 | Die Zeile weicht der ersten Karte: eine leere Arbeitskopie. Sie liegt schräg auf einer Fläche, groß im Vordergrund; daneben steht „Week 1" auf dem Grund. Ihre Beschreibung wird getippt. | One change | Karte, Tippen |
| 9,6–15 | 5–7 | Der Überflug beginnt. Eine Linie zeichnet sich nach hinten, an ihrem Ende landet die nächste Änderung: alle zwei Schläge eine. `main` folgt. | Then another · And another | je Karte ein Schlag |
| 15–18,9 | 7–8 | Woche 2 und 3, jeden Schlag eine Änderung: `charts` zweigt ab und wird zurückgeführt, Jonas kommt dazu (blauer statt goldener Ring). | It grew, and branched out · Then others joined in | je Karte ein Schlag |
| 18,9–24 | 8–10 | Woche 3 bis 6, jeden halben Schlag eine Änderung. Die Kamera hängt zurück: Die neuen Karten landen unscharf in der Ferne und werden scharf, wenn sie näher kommen. Noors Zweig, dann `forecast` und `units`. | Week after week · Bookmarks keep track | jeden Schlag einer |
| 24,3–25,9 | 11 | Die Kamera richtet sich auf, bis sie senkrecht von oben schaut. Um den Graphen steht jetzt das Fenster der App. | | Wind |
| 26,4–28,8 | 12 | Die Musik hält inne. Klick auf Noors Änderung: Der Inspector zeigt ihren Diff. | You read their work | Klick |
| 28,8–30 | 13 | Mika zieht den Rand des Inspectors auf; die Dateiliste wächst mit. | | Klick |
| 30–33 | 13–14 | Klick auf „Side by side": alt links, neu rechts. Die Kamera geht nah an den Diff. | Side by side, line by line | Klick |
| 33–35,85 | 14–15 | Klick auf „Viewed": Der Diff klappt weg, die Datei bekommt ihren Haken. Klick auf die nächste Datei. Der Inspector schließt. | | Klick, Klick, Klick |
| 36–38,4 | 16 | Die Musik zieht an. Mika zieht `forecast` auf `main`; das Menü zeigt `jj rebase -s kvnwlwlz -o xmquvpon`. | And you bring it all together | Klick |
| 38,4–40,8 | 17 | Loslassen auf dem Einschlag: Die Karten ordnen sich neu, drei Konflikt-Zeichen schlagen ein, das Bild bebt. | Conflict (rot); Sprecher: „A conflict." | Einschlag |
| 40,8–43,2 | 18 | Stille. Nah an den drei Karten: jj hat den Rebase beendet, der Konflikt liegt in den Änderungen. Doppelklick: Die Arbeitskopie sitzt auf der ersten. | In Jujutsu, a conflict doesn't stop you | Doppelklick |
| 43,2–45,6 | 19 | Der Inspector zeigt die Konflikt-Marken, dann die behobene Datei. | Resolve it once | Klick |
| 45,6–48 | 20 | Auf der Auflösung der Musik verschwinden die drei Zeichen nacheinander, von unten nach oben. | And everything above follows | |
| 48–52,8 | 21–22 | `release: 1.0.0` landet; `main` zieht nach; auf Takt 22 schlägt der Tag `v1.0.0` ein, auf „version one". | And one day: version one | Karte, Karte, Stempel |
| 52,8–55,2 | 23 | Die Kamera fährt zurück, das Fenster kippt und versinkt über einer See aus den drei Wellen der Marke. | | Wind |
| 55,2–60 | 24–25 | Die Marke zeichnet sich, dann der Schriftzug, 残心 und „the remaining mind". | Sprecher: „Zanshin. The remaining mind." | |
| 60–67 | 26–28 | „A Jujutsu client"; auf das gesprochene „Coming soon" (61,7 s) landet die goldene Marke; darunter „Jujutsu (jj) is a Git-compatible version control system". Abblende. | Sprecher: „A Jujutsu client. Coming soon." | |

## Der Überflug

Vorbild ist das Titelbild von Joshua Lymans Artikel „Demystifying Jujutsu (jj) Workspaces": der Graph liegt
wie auf einem Tisch, flach von vorn gesehen, und wächst vom Vordergrund in die Tiefe.

Im Film stehen die Karten dort, wo die App sie zeigt, wenn alle da sind. So endet der Flug ohne Schnitt in der
App. Bis dahin weicht das Bild von der App ab, und das ist gewollt:

- Die App zeigt die neueste Änderung oben und schiebt die alten nach unten. Im Flug bleibt jede Karte liegen,
  und die Kamera fliegt weiter.
- Die App hat keine Punkte auf dem Grund, keine Schatten, keine Wochen-Marken und keine Schärfentiefe. Im Flug
  ist scharf, wohin die Kamera schaut; was in der Ferne liegt oder unter der Kamera durchzieht, ist unscharf.
- Die Linien zeichnen sich; in der App stehen sie sofort.

Der Flug wird schneller: Die erste Woche nimmt zehn Sekunden, die letzten vier nehmen fünf. Das soll sich
anfühlen wie Zeit, die vergeht, nicht wie zwei Tage Arbeit.

## Was stimmt und woher es kommt

| Aussage im Film | Quelle |
| --- | --- |
| Die Arbeitskopie ist eine Änderung (`@`), auch leer und ohne Beschreibung. | jj; Karte aus dem UI-Kit |
| Die Change-ID ist ein Wort: der eindeutige Anfang fett, der Rest blass, ohne Lücke. | jj (`shortest()`); Design-System `ChangeId` |
| Der Inspector lässt sich am Rand breiter ziehen; der Diff steht untereinander oder nebeneinander; eine Datei lässt sich als gesehen markieren. | UI-Kit (`inspector.jsx`) |
| Ziehen auf eine Änderung öffnet ein Menü; „Move here" ist `jj rebase -s … -o …`. | UI-Kit, `app/lib/l10n/app_en.arb` (`menuRebaseOnto`) |
| Ein Rebase mit Konflikt läuft durch; der Konflikt liegt in den Änderungen, auch in denen darüber. | jj; `pushHelpConflicts` in `app_en.arb` |
| Die Konflikt-Marken im Diff. | jj 0.47, Format wie in der Datei |
| Wird die unterste Änderung behoben, sind die darüber wieder sauber. | jj: Nachfahren werden neu aufgesetzt |
| Tags hängen als Marke an der Unterkante der Karte. | Design-System, `ChangeCard` (`tags`) |
| „A Jujutsu client". | Zeile im Startbild der App (`splashTagline`) |

Der Film zeigt nicht: das Fetch (die Änderungen der anderen sind einfach da), den Editor, in dem der Konflikt
behoben wird, und die Geste, die den Tag setzt.

Eine Ungenauigkeit im Flug: Kommt eine Änderung von Jonas oder Noor auf den Stamm, bleibt Mikas Arbeitskopie
auf ihrer letzten Änderung darunter stehen, und die zeigt die Schraffur einer unveränderlichen Änderung. jj
hätte dort eine neue, leere Arbeitskopie angelegt. Die Karten ziehen in einer halben Sekunde vorbei.

## Sprecher

Eine Aufnahme (ElevenLabs, Stimme George, Modell Eleven v4), `assets/audio/voice.mp3`. Jede Zeile ist ein
`<audio>`-Clip in `index.html`, der seine Stelle aus der Aufnahme spielt. Unter der Stimme sinkt die Musik auf
etwa die Hälfte; für den Einschlag und die Auflösung kommt sie hoch.

| Ab | Zeile |
| --- | --- |
| 0,7 s | It began with an idea. |
| 7,6 s | One change. |
| 9,8 s | Then another. |
| 11,0 s | And another. |
| 14,6 s | It grew, and branched out. |
| 17,9 s | Then others joined in. |
| 20,3 s | Week after week. |
| 26,9 s | You read their work. |
| 30,3 s | Side by side, line by line. |
| 36,2 s | And you bring it all together. |
| 39,0 s | A conflict. |
| 41,1 s | In Jujutsu, it doesn't stop you. |
| 43,9 s | Resolve it once. |
| 45,9 s | And everything above follows. |
| 48,95 s | And one day: version one. |
| 56,2 s | Zanshin. The remaining mind. |
| 60,05 s | A Jujutsu client. Coming soon. |

## Kritik an den früheren Fassungen

- **Fassung 3 („Same repo, same move", der erste Film):** ein Vergleich Git gegen jj an einem einzigen Fall,
  dem Konflikt beim Rebase. Ralph: gut gemacht, aber zu sehr auf ein Thema. Der Konflikt ist jetzt ein Kapitel
  von acht.
- **Fassung 4:** dieselbe Geschichte wie jetzt, der Graph aber flach wie in der App, neue Karten oben, alte
  rutschen nach unten. Richtig, aber ohne Tiefe. Ersetzt durch den Überflug.
- **Die Textleiste** war eine dunkle Insel und fiel kaum auf. Jetzt ist sie golden wie das `@` der App.
- **Fassung 5:** der Überflug über 16 Änderungen in 24 Sekunden, ohne Sprecher. Ralph: sieht sehr gut aus,
  aber das Projekt wirkt nach zwei Tagen fertig; der Inspector kommt zu kurz; die Ferne soll unscharf sein;
  die Change-ID hatte eine Lücke. Jetzt 31 Änderungen über sechs Wochen in 19 Sekunden, Schärfentiefe, der
  Inspector neun Sekunden lang mit Diff nebeneinander, die ID als ein Wort (im Design-System behoben).
