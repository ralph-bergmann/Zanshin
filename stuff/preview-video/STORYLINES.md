# Storylines

Die Ideen für das Zanshin-Vorschauvideo. Gebaut ist **D**. Die anderen bleiben hier stehen, damit ein späterer
Durchgang wechseln oder mischen kann.

Zielgruppe aller: Entwickler, vor allem Git-Nutzer, die jj nicht kennen. Plattform: LinkedIn, Reddit (läuft
meist ohne Ton an).

## D — „Ein Repository wächst" (gebaut)

- **Idee (Ralph):** Es begann mit einer Idee. Aus einer Änderung werden viele, der Graph verzweigt sich, andere
  kommen dazu, man liest ihre Arbeit, führt zusammen, es knallt, man behebt es, am Ende steht ein Tag.
- **Form:** ein Überflug über den wachsenden Graphen (schräg, wie auf einem Tisch), der in der App landet;
  danach die App von oben. Eine goldene Textzeile pro Kapitel.
- **Die ersten zwei Sekunden:** ein Terminal auf Schwarz, `jj git init tidewatch` wird getippt, darunter
  „It began with an idea".
- **Look:** Nacht-Indigo und Gold; Karten und Fenster aus dem UI-Kit des Design-Systems.
- **Ton:** Musik mit Einschlag beim Konflikt und Auflösung danach; ein Schlag je Karte.

## A — „Same repo, same move" (der erste Film, ersetzt)

- **Idee:** Eine Aufgabe, zweimal. Ein Commit soll im Stapel nach unten. In Git heißt das stash, `rebase -i`,
  Konflikt, Stopp. In jj und Zanshin: ziehen, fertig, rückgängig machbar.
- **Warum ersetzt:** gut gemacht, aber ein einziges Thema (der Konflikt beim Rebase).
- **Wo er ist:** der Film liegt als `renders/zanshin-preview-v1.mp4` und seine Quellen als
  `renders/zanshin-preview-v1-sources.tgz` auf Ralphs Rechner. Beides ist nicht im Repo.

## B — „The shape of history"

- **Idee:** Der Commit-Graph ist die Erklärung. Die Kamera fliegt durch einen 3D-Graphen; jeder Halt zeigt eine
  jj-Regel (Arbeitskopie ist ein Commit, Nachfahren folgen, Konflikte liegen im Commit, alles ist rückholbar).
- **Was davon in D steckt:** der Flug.
- **Warum nicht allein:** schön, aber abstrakt, und die App kommt zu spät.

## C — „Unlearn"

- **Idee:** Git-Vokabeln werden durchgestrichen: `stash`, `rebase --continue`, `reflog`. Daneben steht, was jj
  stattdessen tut. Schnitt auf jeden Takt, dazwischen kurze Details aus der App.
- **Warum nicht:** schnell und laut, passt schlecht zur Marke („quiet, exact, a little dry"), und die App ist
  nur Beiwerk.
