# Druckzone

🇩🇪 [Deutsch](#deutsch) · 🇬🇧 [English](#english)

<p align="center">
  <img src="docs/screenshot.png" alt="Druckzone – bereit / idle" width="330">
  &nbsp;
  <img src="docs/screenshot-drucken.png" alt="Druckzone – beim Drucken / printing" width="330">
</p>

---

## Deutsch

Ein kleines Ablagefeld für den Windows-Desktop: Dateien oder ganze Ordner hineinziehen, und sie werden nacheinander gedruckt. Kein Druckbefehl pro Datei mehr. Auf Wunsch mehrere Felder, jedes mit eigenem Drucker.

Das ganze Tool ist eine einzige Datei (`Druckzone.cmd`, PowerShell + WPF). Es wird nichts installiert.

### Funktionen

- **Stapeldruck per Drag-and-drop** – beliebig viele Dateien oder Ordner auf das Feld ziehen.
- **Warteschlange** – alle Dateien erscheinen in einer Liste und werden der Reihe nach gedruckt. Während des Druckens können weitere hinzugefügt werden.
- **Anzeige des aktuellen Dokuments** – das Feld verfolgt die Windows-Druckwarteschlange und zeigt, welches Dokument der Drucker gerade druckt, mit Fortschritt (z. B. `DRUCKE 3/12`).
- **Druckerwahl pro Feld** – Standarddrucker oder ein fest gewählter Drucker.
- **Mehrere Felder** – z. B. eines für den Farb- und eines für den Schwarzweissdrucker. Je nachdem, wo die Datei abgelegt wird, druckt sie auf einem anderen Drucker.
- **PDF-Druck über SumatraPDF** (optional) – schnell und ohne aufgehende Fenster.
- **Druckerwarnung** – offline, kein Papier, Toner leer, Papierstau usw., soweit der Treiber es meldet.
- **Fehler wiederholen** – Klick auf einen `[FAIL]`-Eintrag druckt erneut.
- **Originale bleiben unberührt** – die Dateien werden weder verschoben noch kopiert oder gelöscht.
- **Gedruckte Einträge verschwinden** aus der Liste, sobald der Auftrag die Druckwarteschlange verlassen hat. Fehler bleiben mit Begründung stehen.
- **Blendet sich aus**, wenn die Maus darüberfährt (Klicks gehen dann auf das Fenster dahinter). Beim Hineinziehen von Dateien bleibt es sichtbar.
- **Symbol im Infobereich** (neben der Uhr) statt in der Taskleiste – Linksklick blendet das Feld aus/ein, Rechtsklick öffnet das Menü.
- **Autostart** – trägt sich beim ersten Start in den Windows-Autostart ein; im Feld abschaltbar.
- **Immer im Vordergrund**, Position und Drucker jedes Feldes werden gespeichert.

### Voraussetzungen

- Windows 10 oder 11 mit Windows PowerShell 5.1 (bereits enthalten)
- Mindestens ein eingerichteter Drucker
- Für PDF empfohlen: [SumatraPDF](https://www.sumatrapdfreader.org/) – installiert oder als portable `.exe` neben `Druckzone.cmd`. Es wird automatisch erkannt. Ohne SumatraPDF braucht es ein PDF-Programm mit Druckfunktion als Standardprogramm (z. B. Adobe Acrobat Reader); Microsoft Edge allein kann nicht per Befehl drucken.

### Verwendung

1. `Druckzone.cmd` herunterladen und z. B. auf dem Desktop speichern.
2. Per Doppelklick starten. Das Feld erscheint unten rechts.
3. Dateien oder Ordner auf das Feld ziehen.

| Aktion | Bedienung |
| --- | --- |
| Feld mit der Maus bedienen (verschieben, Knöpfe) | `Strg` halten und mit der Maus hineinfahren |
| Drucker des Feldes wählen | Klick auf `DRUCKER: …` oder Rechtsklick auf das Symbol neben der Uhr |
| Weiteres Feld hinzufügen | `+ feld` |
| Feld dauerhaft entfernen | Rechtsklick auf das Symbol → «Dieses Feld entfernen» |
| Fehlgeschlagenen Druck wiederholen | Klick auf den `[FAIL]`-Eintrag |
| Fehler-Einträge entfernen | `leeren` |
| Autostart ein/aus | `autostart: an/aus` |
| Feld schliessen | `x` |

Listenmarkierungen: `[ .. ]` wartet, `[ -> ]` wird gesendet, `[ >> ]` beim Drucker, `[FAIL]` Fehler.

### So wird gedruckt

- **Bilder** (JPG, PNG, BMP, GIF, TIFF) druckt das Tool selbst, auf die Seite eingepasst.
- **PDF** druckt SumatraPDF, falls vorhanden – auf jedem gewählten Drucker.
- **Alle anderen Dateien** (Word, Excel, Text …) werden über die Druckfunktion des zugeordneten Programms gedruckt, das dafür kurz geöffnet wird. Ein anderer als der Standarddrucker funktioniert nur, wenn das Programm «Drucken auf» (`printto`) unterstützt.
- Erscheint innerhalb von 40 Sekunden kein Druckauftrag, geht es mit der nächsten Datei weiter (`$WaitSeconds` im Skript).

Das Tool sieht die Druckwarteschlange von Windows, nicht den Speicher des Druckers. Lädt der Drucker ein Dokument komplett in den eigenen Speicher, gilt es für Windows als erledigt, bevor das Papier draussen ist.

Einstellungen liegen in `%APPDATA%\Druckzone` (eine Datei pro Feld).

### Fehlersuche

Erscheint das Feld nicht, schreibt das Tool den Fehler in `Druckzone.cmd.fehler.txt` neben der Datei.

---

## English

A small drop zone for the Windows desktop: drag files or whole folders onto it and they are printed one after another. No more print command per file. Optionally several zones, each with its own printer.

The whole tool is a single file (`Druckzone.cmd`, PowerShell + WPF). Nothing gets installed.

### Features

- **Batch printing by drag and drop** – drop any number of files or folders onto the zone.
- **Queue** – every file shows up in a list and is printed in order. More files can be added while printing.
- **Current document display** – the zone follows the Windows print queue and shows which document the printer is working on, with progress (e.g. `DRUCKE 3/12`).
- **Printer per zone** – the default printer or a fixed one.
- **Multiple zones** – e.g. one for the colour printer and one for the black-and-white printer. Where you drop the file decides where it prints.
- **PDF printing through SumatraPDF** (optional) – fast, no windows popping up.
- **Printer warnings** – offline, out of paper, out of toner, paper jam etc., as far as the driver reports them.
- **Retry failures** – click a `[FAIL]` entry to print it again.
- **Originals stay untouched** – files are not moved, copied or deleted.
- **Printed entries disappear** from the list once the job has left the print queue; failures stay, with the reason.
- **Hides on hover** – when the mouse moves over it, the zone turns invisible and clicks pass through to the window behind. It stays visible while you drag files in.
- **Notification-area icon** instead of a taskbar button – left click hides/shows the zone, right click opens the menu.
- **Autostart** – registers itself in the Windows Startup folder on first run; can be switched off in the zone.
- **Always on top**; position and printer of every zone are remembered.

### Requirements

- Windows 10 or 11 with Windows PowerShell 5.1 (included)
- At least one installed printer
- Recommended for PDF: [SumatraPDF](https://www.sumatrapdfreader.org/) – installed, or as a portable `.exe` next to `Druckzone.cmd`. It is detected automatically. Without SumatraPDF you need a PDF application with a print command as the default app (e.g. Adobe Acrobat Reader); Microsoft Edge alone cannot print on command.

### Usage

1. Download `Druckzone.cmd` and save it, e.g. on the desktop.
2. Double-click it. The zone appears at the bottom right.
3. Drag files or folders onto the zone.

| Action | How |
| --- | --- |
| Use the zone with the mouse (move it, buttons) | Hold `Ctrl` while moving the mouse into it |
| Choose the zone's printer | Click `DRUCKER: …` or right-click the notification-area icon |
| Add another zone | `+ feld` |
| Remove a zone permanently | Right-click the icon → «Dieses Feld entfernen» |
| Retry a failed print | Click the `[FAIL]` entry |
| Remove failed entries | `leeren` |
| Toggle autostart | `autostart: an/aus` |
| Close the zone | `x` |

List markers: `[ .. ]` waiting, `[ -> ]` being sent, `[ >> ]` at the printer, `[FAIL]` failed. The interface is in German.

### How printing works

- **Images** (JPG, PNG, BMP, GIF, TIFF) are printed by the tool itself, scaled to fit the page.
- **PDF** is printed by SumatraPDF if present – on any selected printer.
- **All other files** (Word, Excel, text …) are printed through the print command of the associated application, which opens briefly. A printer other than the default only works if the application supports "print to" (`printto`).
- If no print job shows up within 40 seconds, the tool moves on to the next file (`$WaitSeconds` in the script).

The tool sees the Windows print queue, not the printer's own memory. If the printer buffers a whole document, Windows reports it as done before the paper is out.

Settings are stored in `%APPDATA%\Druckzone` (one file per zone).

### Troubleshooting

If the zone does not appear, the tool writes the error to `Druckzone.cmd.fehler.txt` next to the file.

---

## Lizenz / License

[MIT](LICENSE)
