# Zanshin-Vorschauvideo

Ein 67-Sekunden-Film für LinkedIn und Reddit, gebaut mit [HyperFrames](https://hyperframes.heygen.com): HTML,
CSS und eine Zeitleiste, die Bild für Bild gerendert wird. Er erzählt das Leben eines Repositorys, von der
ersten Änderung bis zum Release-Tag.

## Wo was steht

| Datei | Inhalt |
| --- | --- |
| `DREHBUCH.md` | Die Geschichte, Kapitel für Kapitel, mit allen Texten und ihren Quellen. |
| `SPEC.md` | Die Zahlen: Farben, Schriften, Bewegungen, Einstellungen, Prüfbilder. |
| `STORYLINES.md` | Die Ideen; gebaut ist D. |
| `REVIEW.md` | Was geprüft wurde, was nicht, und die schwächsten Stellen. |
| `index.html` | Die Wurzel: lädt Schriften, Kit und Skripte, hängt die Szenen ein und setzt Sprecher, Musik und Geräusche. |
| `compositions/open.html` | 0–5,6 s: das Terminal. |
| `compositions/app.html` | 0–55,8 s: der Überflug und die App. Das Skript dazu ist `lib/app-scene.js`. |
| `compositions/captions.html` | Die goldenen Textzeilen. |
| `compositions/outro.html` | 52,8–67 s: die See und die Endkarte. |
| `lib/app-scene.js` | Alles, was sich im Graphen und in der App bewegt; die Zeittabellen stehen oben. |
| `lib/film.js` | Gemeinsame Hilfsfunktionen (Takt, Zeitspuren, Titel). |
| `kit/` | Die App als HTML aus dem UI-Kit des Design-Systems; `kit/README.md` erklärt es. |
| `assets/audio/` | Sprecher, Musik und Geräusche. |
| `tools/` | Skripte: das Kit abgreifen und aufbereiten, Musik und Stimme mastern, den Ton vermessen. |

## Ändern

- **Text:** steht als normaler Text in `compositions/captions.html` und `compositions/outro.html`. Start und
  Dauer sind `data-start` und `data-duration` in Sekunden.
- **Zeitpunkte, Kamera, Cursor:** die Tabellen `T`, `FLIGHT`, `STEPS`, `APP_KEYS` und `CURSOR` am Anfang von
  `lib/app-scene.js`. `bar(n)` ist der Anfang von Takt n der Musik. Die Kamera des Überflugs rechnet
  `flightKeys()` aus den Plätzen der Karten; dort stehen Abstand, Zoom und Neigung.
- **Das Repository:** `kit/data-tidewatch.js`, danach das Kit neu abgreifen (`kit/README.md`).
- **Sprecher und Geräusche:** die `<audio>`-Zeilen in `index.html`. Jede steht auf dem Bild, das sie auslöst.
  Wer eine Sprecherzeile verschiebt, verschiebt auch ihre Textzeile (`compositions/captions.html`) und die
  Punkte der Musik-Absenkung (`data-automation` an `#music`).

Die HyperFrames-Befehle laufen über das Plugin. In Claude Code genügt `/hyperframes:hyperframes` mit dem Wunsch.
Von Hand:

```bash
node ~/.claude/plugins/cache/hyperframes/hyperframes/0.9.65/skills/hyperframes/scripts/plugin-cli.mjs check
```

```bash
node ~/.claude/plugins/cache/hyperframes/hyperframes/0.9.65/skills/hyperframes/scripts/plugin-cli.mjs preview --background
```

```bash
node ~/.claude/plugins/cache/hyperframes/hyperframes/0.9.65/skills/hyperframes/scripts/plugin-cli.mjs render --quality delivery -o renders/zanshin-preview.mp4
```

## Ton

Sprecher, Musik und Geräusche kommen von ElevenLabs (Flow „zanshin-preview-audio" im Konto, erzeugt über den
ElevenLabs-MCP-Server). Die Dateien liegen im Repo, weil ein neuer Lauf anders klingt.

| Datei | Modell | Auftrag |
| --- | --- | --- |
| `voice-source.mp3` | Eleven v4, Stimme George, 41 s | Die 16 Zeilen aus `DREHBUCH.md` als eine Aufnahme, mit Pausen dazwischen (Knoten „vo" im Flow). |
| `music-source.mp3` | Eleven Music v2.5, 68 s, instrumental | Instrumental cinematic electronic score at a steady 100 BPM, D minor resolving to D major. It opens sparse and quiet with a single soft felt piano motif over a warm analog pad. A plucked synth pulse and light crisp percussion enter and build layer by layer into a bright, flowing, confident groove. About two thirds through, a sudden deep impact hits and the music turns dark and tense: low strings, a dissonant drone, a nervous ticking pulse, no drums. The tension then releases into a warm, hopeful major-key lift with full strings and piano, and ends on one long sustained chord that fades out. Clean modern production, no vocals. |
| `sfx-type.mp3` | Sound Effects v3, 1,6 s | Soft mechanical keyboard typing, a short quick burst of keystrokes, close-mic, dry |
| `sfx-click.mp3` | 0,5 s | Single crisp computer mouse click, close-mic, dry |
| `sfx-crack.mp3` | 2 s | Deep sub boom impact with a sharp glassy crack on top, dry, short tail |
| `sfx-thump-1/2.mp3` | 1 s | Rubber stamp hitting a sheet of paper on a wooden desk, one firm thump at the start, close-mic, dry |
| `sfx-whoosh-1/2.mp3` | 1 s | Soft airy whoosh passing by, smooth and low, no hiss tail |

Vier Dinge dazu:

- **`music.mp3` ist die Musik im Film:** `music-source.mp3`, 4 dB lauter und mit einem Begrenzer, damit der
  Einschlag nicht übersteuert (`sh tools/master-music.sh`). Der fertige Film liegt bei −14,1 LUFS und einer
  Spitze von −1 dB.
- **`voice.mp3` ist die Stimme im Film:** `voice-source.mp3` ohne Rumpeln, verdichtet und 14 dB lauter
  (`sh tools/master-voice.sh`), −15,4 LUFS. Die Zeiten bleiben gleich: Jede Zeile in `index.html` spielt ihre
  Stelle aus dieser einen Datei (`data-media-start`). Wo eine Zeile in der Aufnahme liegt, zeigt
  `ffmpeg -i assets/audio/voice.mp3 -af silencedetect=noise=-38dB:d=0.25 -f null -`. Eine neue Aufnahme hat
  andere Pausen und braucht neue Werte.
- **Der Schnitt liegt auf der Musik.** `node tools/audio-envelope.mjs assets/audio/music.mp3` zeigt Takt für
  Takt, wie laut sie ist; daraus kommen der Einschlag (38,4 s), die Auflösung (45,6 s) und der letzte Akkord
  (60 s). Eine andere Musik braucht neue Zeiten in `lib/app-scene.js`.
- **Geräusche unter einer Sekunde kamen stumm an** (drei Versuche). Für kurze Schläge deshalb eine Sekunde
  bestellen und den Anfang mit `data-media-start` überspringen; `sh tools/audio-peaks.sh` zeigt, wo ein
  Geräusch einsetzt.

### Lizenz

Die Stimme entstand im bezahlten Tarif („Starter", seit 18.11.2026). Musik und Geräusche entstanden am selben
Tag davor, noch im kostenlosen Tarif; ElevenLabs verlangt dort eine Namensnennung und erlaubt keine
kommerzielle Nutzung. Offen ist, ob der Wechsel des Tarifs das für schon erzeugte Dateien ändert. Vor dem
Veröffentlichen in den Bedingungen nachlesen oder Musik und Geräusche im bezahlten Tarif neu erzeugen (eine
neue Musik hat andere Einsätze: siehe oben).
