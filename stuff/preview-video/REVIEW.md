# Review: Zanshin-Vorschauvideo

Stand 18.11.2026, Fassung 6, Render `renders/zanshin-preview.mp4` (67,0 s, 1920×1080, 30 fps, H.264 mit
AAC-Stereo, 35,6 MB). Der nächste Durchgang liest diese Notiz, bevor er etwas ändert.

## Entscheidungen

- **Geschichte:** Storyline D, „Ein Repository wächst" (Ralphs Vorgabe). Der erste Film (A) ist ersetzt.
- **Form:** erst ein Überflug über den wachsenden Graphen, schräg wie im Titelbild von Joshua Lymans
  Workspaces-Artikel (Ralphs Wunsch), dann die App von oben. Der Flug weicht von der App ab; `DREHBUCH.md`
  sagt, worin.
- **Umfang:** 31 Änderungen über sechs Wochen (Ralph: nicht zwei Tage, eher ein Monat oder mehr). Der Flug
  wird schneller, Wochen-Marken auf dem Grund zeigen die Zeit.
- **Schärfentiefe im Flug** (Ralphs Wunsch): scharf ist, wohin die Kamera schaut. Die Kamera hängt hinter der
  Spitze des Graphen zurück, damit neue Karten in der Ferne unscharf landen.
- **Inspector:** neun Sekunden statt vier, in vier Zuständen: Diff, breiter gezogen und nebeneinander, als
  gesehen markiert, nächste Datei.
- **Bildquelle:** Karten, Fenster und Inspector als HTML aus dem UI-Kit, auf 1920×1080.
- **Takt:** Die Musik (ElevenLabs, 100 BPM) gibt den Schnitt vor. Einschlag bei 38,4 s, Auflösung bei 45,6 s,
  letzter Akkord bei 60 s; jede Karte landet auf einem Schlag oder einem halben.
- **Sprecher:** 17 Einsätze aus einer Aufnahme; die Textzeilen sagen dasselbe.
- **Textzeile:** golden wie das `@` der App, statt der dunklen Insel des ersten Films.

## Geprüft

- `check`: ohne Fehler.
- Einzelbilder über den ganzen Film in der Vorschau (rund 40), dazu zwei Bilder aus der fertigen Datei; sie
  stimmen überein.
- Die Change-ID steht als ein Wort (die Lücke kam aus dem Design-System und ist dort behoben).
- Die Häkchen in der Dateiliste des Inspectors sind ganz (ebenfalls im Design-System behoben).
- Ton der fertigen Datei, gemessen: −14,1 LUFS, Spitze −1,0 dBTP.

## Nicht geprüft

- Claude hat den Film in Einzelbildern beurteilt und den Ton nur vermessen. Ralph hat ihn am 18.11.2026
  angehört: „Ton passt". Zum Tempo des schnellen Flugteils (18,9 bis 24 s, eine Karte alle 0,3 s) hat er
  nichts gesagt.
- Ob das UI-Kit der App in jedem Detail entspricht.
- Die Lizenz von Musik und Geräuschen (`README.md`).

## Schwächste Stellen

1. **Der schnelle Teil des Flugs** kann zu schnell sein, um einzelne Karten zu lesen. Das ist gewollt (Zeit
   vergeht), aber die Bookmarks `forecast` und `units` tauchen erst in den letzten zwei Sekunden auf.
2. **„Viewed" klappt den Diff weg:** Für 1,2 s steht ein fast leerer Inspector, bis die nächste Datei kommt.
3. **Im Flug steht Mikas Arbeitskopie manchmal auf einer schraffierten Karte** (`DREHBUCH.md`, „Was stimmt").
4. **Der Konflikt wird behauptet, nicht gezeigt:** Der Inspector wechselt von den Marken zur behobenen Datei,
   ohne dass man jemanden etwas tun sieht. Der Editor fehlt im Film.
5. **Das ganze Fenster** (53,6 bis 54 s) ist zu zwei Dritteln leer. Es steht nur eine halbe Sekunde, bevor es
   kippt.
6. **Handy-Breite:** Die Textzeilen sind lesbar, die Karten im Flug auch, der Diff im Inspector nur in der
   Nahaufnahme (31 bis 32,5 s).

## Warnungen, die bewusst bleiben

- `timeline_track_too_dense` (Textzeilen, Endkarte): je Zeile ein Clip in einer Datei ist hier übersichtlicher
  als sechzehn Dateien.
