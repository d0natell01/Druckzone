# Druckzone

🇩🇪 [Deutsch](#deutsch) · 🇬🇧 [English](#english)

<p align="center">
  <img src="docs/screenshot.png" alt="Druckzone" width="343">
</p>

---

## Deutsch

Ein kleines Ablagefeld für den Windows-Desktop: Dateien oder ganze Ordner hineinziehen, und sie werden nacheinander auf dem Standarddrucker gedruckt. Kein Druckbefehl pro Datei mehr.

Das ganze Tool ist eine einzige Datei (`Druckzone.cmd`, PowerShell + WPF). Es wird nichts installiert.

### Funktionen

- **Stapeldruck per Drag-and-drop** – beliebig viele Dateien oder Ordner auf das Feld ziehen.
- **Warteschlange** – alle Dateien erscheinen in einer Liste und werden der Reihe nach gedruckt. Während des Druckens können weitere hinzugefügt werden.
- **Anzeige des aktuellen Dokuments** – mit Fortschritt (z. B. `DRUCKE 3/12`).
- **Originale bleiben unberührt** – die Dateien werden weder verschoben noch kopiert oder gelöscht.
- **Gedruckte Einträge verschwinden** aus der Liste, Fehler bleiben mit Begründung stehen.
- **Blendet sich aus**, wenn die Maus darüberfährt (Klicks gehen dann auf das Fenster dahinter). Beim Hineinziehen von Dateien bleibt es sichtbar.
- **Autostart** – trägt sich beim ersten Start in den Windows-Autostart ein; im Feld abschaltbar.
- **Immer im Vordergrund**, startet nur einmal.

### Voraussetzungen

- Windows 10 oder 11 mit Windows PowerShell 5.1 (bereits enthalten)
- Ein eingerichteter Standarddrucker
- Für PDF: ein PDF-Programm mit Druckfunktion als Standardprogramm (z. B. Adobe Acrobat Reader). Microsoft Edge allein kann nicht per Befehl drucken.

### Verwendung

1. `Druckzone.cmd` herunterladen und z. B. auf dem Desktop speichern.
2. Per Doppelklick starten. Das Feld erscheint unten rechts.
3. Dateien oder Ordner auf das Feld ziehen.

| Aktion | Bedienung |
| --- | --- |
| Feld mit der Maus bedienen (verschieben, Knöpfe) | `Strg` halten und mit der Maus hineinfahren |
| Fehler-Einträge entfernen | `leeren` |
| Autostart ein/aus | `autostart: an/aus` |
| Beenden | `x` |

### So wird gedruckt

- **Bilder** (JPG, PNG, BMP, GIF, TIFF) druckt das Tool selbst, auf die Seite eingepasst.
- **Alle anderen Dateien** (PDF, Word, Excel, Text …) werden über die Druckfunktion des zugeordneten Programms gedruckt, das dafür kurz geöffnet wird.
- Reagiert ein Programm nicht, geht es nach spätestens 40 Sekunden mit der nächsten Datei weiter (`$WaitSeconds` im Skript).

### Fehlersuche

Erscheint das Feld nicht, schreibt das Tool den Fehler in `Druckzone.cmd.fehler.txt` neben der Datei.

---

## English

A small drop zone for the Windows desktop: drag files or whole folders onto it and they are printed one after another on the default printer. No more print command per file.

The whole tool is a single file (`Druckzone.cmd`, PowerShell + WPF). Nothing gets installed.

### Features

- **Batch printing by drag and drop** – drop any number of files or folders onto the zone.
- **Queue** – every file shows up in a list and is printed in order. More files can be added while printing.
- **Current document display** – with progress (e.g. `DRUCKE 3/12`).
- **Originals stay untouched** – files are not moved, copied or deleted.
- **Printed entries disappear** from the list; failures stay, with the reason.
- **Hides on hover** – when the mouse moves over it, the zone turns invisible and clicks pass through to the window behind. It stays visible while you drag files in.
- **Autostart** – registers itself in the Windows Startup folder on first run; can be switched off in the zone.
- **Always on top**, single instance.

### Requirements

- Windows 10 or 11 with Windows PowerShell 5.1 (included)
- A default printer
- For PDF: a PDF application with a print command set as the default app (e.g. Adobe Acrobat Reader). Microsoft Edge alone cannot print on command.

### Usage

1. Download `Druckzone.cmd` and save it, e.g. on the desktop.
2. Double-click it. The zone appears at the bottom right.
3. Drag files or folders onto the zone.

| Action | How |
| --- | --- |
| Use the zone with the mouse (move it, buttons) | Hold `Ctrl` while moving the mouse into it |
| Remove failed entries | `leeren` |
| Toggle autostart | `autostart: an/aus` |
| Quit | `x` |

The interface is in German.

### How printing works

- **Images** (JPG, PNG, BMP, GIF, TIFF) are printed by the tool itself, scaled to fit the page.
- **All other files** (PDF, Word, Excel, text …) are printed through the print command of the associated application, which opens briefly.
- If an application does not respond, the tool moves on to the next file after 40 seconds at most (`$WaitSeconds` in the script).

### Troubleshooting

If the zone does not appear, the tool writes the error to `Druckzone.cmd.fehler.txt` next to the file.

---

## Lizenz / License

[MIT](LICENSE)
