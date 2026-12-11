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
- **Anzeige des aktuellen Dokuments** – das Feld zeigt, welches Dokument der Drucker gerade wirklich druckt, mit Fortschritt (z. B. `DRUCKE 3/12`, `Seite 2/3`).
- **Rückmeldung direkt vom Drucker** – bei Netzwerkdruckern liest das Feld per SNMP den Seitenzähler. Ein Dokument bleibt in der Liste, bis seine Seiten gedruckt sind, nicht nur bis Windows es übergeben hat.
- **Seitenzahl pro Dokument** – in der Liste und als Summe der offenen Seiten.
- **Druckerwahl pro Feld** – Standarddrucker oder ein fest gewählter Drucker.
- **Mehrere Drucker in einem Feld** – jedes abgelegte Dokument wird gleichzeitig auf allen Druckern des Feldes gedruckt.
- **Mehrere Felder** – z. B. eines für den Farb- und eines für den Schwarzweissdrucker. Je nachdem, wo die Datei abgelegt wird, druckt sie auf einem anderen Drucker.
- **PDF-Druck über SumatraPDF** (optional) – schnell und ohne aufgehende Fenster.
- **Druckerwarnung** – offline, kein Papier, Toner leer, Papierstau usw., soweit der Treiber es meldet.
- **Fehler wiederholen** – Klick auf einen `[FAIL]`-Eintrag druckt erneut.
- **Originale bleiben unberührt** – die Dateien werden weder verschoben noch kopiert oder gelöscht.
- **Gedruckte Einträge verschwinden** aus der Liste, sobald sie gedruckt sind. Fehler bleiben mit Begründung stehen.
- **Blendet sich aus**, wenn die Maus darüberfährt (Klicks gehen dann auf das Fenster dahinter). Beim Hineinziehen von Dateien bleibt es sichtbar.
- **Symbol im Infobereich** (neben der Uhr) statt in der Taskleiste – Linksklick blendet das Feld aus/ein, Rechtsklick öffnet das Menü.
- **Autostart** – trägt sich beim ersten Start in den Windows-Autostart ein; im Feld abschaltbar.
- **Immer im Vordergrund**; das Tool startet so, wie es zuletzt eingerichtet war (Felder, Drucker, Positionen).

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
| Zweiten Drucker im selben Feld dazunehmen | Im Druckermenü unter «Zusätzlich gleichzeitig drucken auf» |
| Weiteres Feld hinzufügen | `+ feld` |
| Feld schliessen | `x` – laufen noch andere Felder, wird dieses Feld entfernt |
| Alle Felder beenden, Einrichtung behalten | Rechtsklick auf das Symbol → «Alle Felder beenden» |
| Drucker-IP von Hand festlegen | Rechtsklick auf das Symbol → «Drucker-Adresse (IP) festlegen …» |
| Fehlgeschlagenen Druck wiederholen | Klick auf den `[FAIL]`-Eintrag |
| Fehler-Einträge entfernen | `leeren` |
| Autostart ein/aus | `autostart: an/aus` |

Listenmarkierungen: `[ .. ]` wartet, `[ -> ]` wird gesendet, `[ >> ]` beim Drucker, `[FAIL]` Fehler.

### So wird gedruckt

- **Bilder** (JPG, PNG, BMP, GIF, TIFF) druckt das Tool selbst, auf die Seite eingepasst.
- **PDF** druckt SumatraPDF, falls vorhanden – auf jedem gewählten Drucker.
- **Alle anderen Dateien** (Word, Excel, Text …) werden über die Druckfunktion des zugeordneten Programms gedruckt, das dafür kurz geöffnet wird. Ein anderer als der Standarddrucker funktioniert nur, wenn das Programm «Drucken auf» (`printto`) unterstützt.
- Erscheint innerhalb von 40 Sekunden kein Druckauftrag, geht es mit der nächsten Datei weiter (`$WaitSeconds` im Skript).

### Woher das Feld weiss, was gedruckt ist

Windows meldet einen Auftrag als erledigt, sobald er im Speicher des Druckers liegt – oft lange bevor das Papier draussen ist. Das Feld fragt deshalb Netzwerkdrucker direkt per SNMP (v2c, Community `public`) nach dem Seitenzähler und ordnet die gedruckten Seiten den Dokumenten der Reihe nach zu. Die unterste Zeile im Feld zeigt, ob der Drucker antwortet.

- Die IP wird aus dem Windows-Druckeranschluss gelesen; sonst lässt sie sich von Hand eintragen.
- Seitenzahlen: PDF aus der Datei, Bilder 1 Seite, andere Dateien laut Druckertreiber.
- Drucken gleichzeitig andere Personen auf demselben Drucker, zählen deren Seiten mit, und Dokumente werden zu früh abgehakt.
- Ohne SNMP-Antwort (z. B. USB-Drucker) gilt ein Dokument als erledigt, sobald es die Windows-Warteschlange verlassen hat.

### Einstellungen und Diagnose

Einstellungen liegen in `%APPDATA%\Druckzone` (eine Datei pro Feld). Für die Fehlersuche: eine leere Datei `Druckzone-Protokoll-1.txt` neben `Druckzone.cmd` anlegen – solange sie existiert, schreibt Feld 1 dort ein Protokoll.

### Fehlersuche

Erscheint das Feld nicht, schreibt das Tool den Fehler in `Druckzone.cmd.fehler.txt` neben der Datei.

---

## English

A small drop zone for the Windows desktop: drag files or whole folders onto it and they are printed one after another. No more print command per file. Optionally several zones, each with its own printer.

The whole tool is a single file (`Druckzone.cmd`, PowerShell + WPF). Nothing gets installed.

### Features

- **Batch printing by drag and drop** – drop any number of files or folders onto the zone.
- **Queue** – every file shows up in a list and is printed in order. More files can be added while printing.
- **Current document display** – the zone shows which document the printer is really working on, with progress (e.g. `DRUCKE 3/12`, `Seite 2/3`).
- **Feedback straight from the printer** – for network printers the zone reads the page counter via SNMP. A document stays in the list until its pages are printed, not just until Windows has handed it over.
- **Page count per document** – in the list and as a total of open pages.
- **Printer per zone** – the default printer or a fixed one.
- **Several printers in one zone** – every dropped document is printed on all printers of the zone at the same time.
- **Multiple zones** – e.g. one for the colour printer and one for the black-and-white printer. Where you drop the file decides where it prints.
- **PDF printing through SumatraPDF** (optional) – fast, no windows popping up.
- **Printer warnings** – offline, out of paper, out of toner, paper jam etc., as far as the driver reports them.
- **Retry failures** – click a `[FAIL]` entry to print it again.
- **Originals stay untouched** – files are not moved, copied or deleted.
- **Printed entries disappear** from the list once they are printed; failures stay, with the reason.
- **Hides on hover** – when the mouse moves over it, the zone turns invisible and clicks pass through to the window behind. It stays visible while you drag files in.
- **Notification-area icon** instead of a taskbar button – left click hides/shows the zone, right click opens the menu.
- **Autostart** – registers itself in the Windows Startup folder on first run; can be switched off in the zone.
- **Always on top**; the tool starts the way it was last set up (zones, printers, positions).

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
| Add a second printer to the same zone | In the printer menu under «Zusätzlich gleichzeitig drucken auf» |
| Add another zone | `+ feld` |
| Close a zone | `x` – if other zones are still running, this zone is removed |
| Quit all zones, keep the setup | Right-click the icon → «Alle Felder beenden» |
| Set the printer's IP by hand | Right-click the icon → «Drucker-Adresse (IP) festlegen …» |
| Retry a failed print | Click the `[FAIL]` entry |
| Remove failed entries | `leeren` |
| Toggle autostart | `autostart: an/aus` |

List markers: `[ .. ]` waiting, `[ -> ]` being sent, `[ >> ]` at the printer, `[FAIL]` failed. The interface is in German.

### How printing works

- **Images** (JPG, PNG, BMP, GIF, TIFF) are printed by the tool itself, scaled to fit the page.
- **PDF** is printed by SumatraPDF if present – on any selected printer.
- **All other files** (Word, Excel, text …) are printed through the print command of the associated application, which opens briefly. A printer other than the default only works if the application supports "print to" (`printto`).
- If no print job shows up within 40 seconds, the tool moves on to the next file (`$WaitSeconds` in the script).

### How the zone knows what has been printed

Windows reports a job as done as soon as it sits in the printer's memory – often long before the paper is out. The zone therefore asks network printers directly via SNMP (v2c, community `public`) for their page counter and assigns the printed pages to the documents in order. The bottom line of the zone shows whether the printer answers.

- The IP is read from the Windows printer port; otherwise it can be entered by hand.
- Page counts: PDF from the file, images 1 page, other files as reported by the printer driver.
- If other people print on the same printer at the same time, their pages are counted too and documents are ticked off early.
- Without an SNMP answer (e.g. USB printers) a document counts as done once it has left the Windows queue.

### Settings and diagnostics

Settings are stored in `%APPDATA%\Druckzone` (one file per zone). For troubleshooting, create an empty file `Druckzone-Protokoll-1.txt` next to `Druckzone.cmd` – as long as it exists, zone 1 writes a log there.

### Troubleshooting

If the zone does not appear, the tool writes the error to `Druckzone.cmd.fehler.txt` next to the file.

---

## Lizenz / License

[MIT](LICENSE)
