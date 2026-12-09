# Guides für Questkompass schreiben

Ein Guide ist einfacher Text. Du schreibst ihn in einem beliebigen Editor (oder nimmst ihn im Spiel mit „Aufnehmen“ auf) und gibst ihn als Text weiter. Wer ihn bekommt, öffnet in Questkompass **Funktionen > Guides**, klickt **Guide einfügen**, fügt den Text mit Strg+V ein und klickt **Übernehmen** und **Starten**.

## Aufbau

Oben stehen ein paar Angaben, darunter eine Zeile je Schritt. Groß- und Kleinschreibung ist egal, Zeilen mit `#` sind Kommentare.

```
Guide: Mulgore 1-6
Autor: Fareck
Stufe: 1-6
Karte: 1412
Beschreibung: Die ersten Quests rund um das Lager.

N Sprich mit dem Häuptling vor dem großen Zelt.
A 747 Die Jagd beginnt
C 747
G 52.4 81.6 Zurück ins Lager
T 747
S 6
```

| Zeile | Bedeutung | Fertig, wenn … |
|---|---|---|
| `Guide:` / `Titel:` | Name des Guides | – |
| `Autor:`, `Stufe:`, `Beschreibung:` | freiwillige Angaben | – |
| `Karte: 1412` | Karte für alle Koordinaten ohne eigene Karte | – |
| `A 747 Text` | Quest 747 annehmen | die Quest im Log ist |
| `C 747` | Quest 747 erledigen | alle Ziele fertig sind |
| `T 747` | Quest 747 abgeben | die Quest abgegeben ist |
| `G 45.2 61.0 Text` | zu Koordinaten gehen | du bis auf 15 Yards dort bist |
| `S 6` | bis Stufe 6 spielen | du Stufe 6 erreicht hast |
| `N Text` | Hinweis zum nächsten Schritt | – |

Jeder Quest-Schritt darf Koordinaten haben, dann zeigt der Pfeil dorthin: `T 747 @1412 44.5 60.2 Bei Häuptling Falkenwind`. Mit `@1412` gibst du die Karte an (die Nummer zeigt `/qk pos`).

Statt der Buchstaben gehen auch Wörter: `annehmen`, `erledigen`, `abgeben`, `gehe`, `stufe`, `hinweis` (oder englisch `accept`, `complete`, `turnin`, `goto`, `level`, `note`).

## Tipps

- Quest-Nummern findest du in Questkompass im Tooltip der Quest oder auf Datenbankseiten zu WoW Forever.
- Ist ein Schritt schon erledigt, springt der Guide von selbst weiter. Ein Rechtsklick auf die Guide-Zeile unter der Liste überspringt einen Schritt.
- Ein Guide mit demselben Titel ersetzt beim Einfügen den alten. So lassen sich Guides leicht aktualisieren.
- `/qk guide aufnehmen` schreibt beim Spielen mit, was du annimmst, erledigst und abgibst. Danach findest du den Guide unter Guides und kannst ihn mit „Als Text“ kopieren und überarbeiten.
