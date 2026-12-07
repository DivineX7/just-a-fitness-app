# Umsetzungsplan für die Fitness-App

Die erste Version soll die Einträge im Studio beschleunigen. Du kannst dein Training starten, Sätze eintragen und beim nächsten Mal sehen, was du am selben Gerät geschafft hast. Die App läuft ab dem ersten Start im Flugmodus und speichert ihre Daten auf dem Handy. Training, Suche und Sicherung funktionieren ohne Konto und ohne Berechtigungen für Standort, Kontakte oder die gesamte Fotobibliothek. Die Kamera wird erst geöffnet, wenn du aktiv ein Gerätefoto aufnimmst.

## Material Design und intuitive Bedienung

Die App verwendet Googles **Material 3**. Beim ersten Öffnen soll eine Person ohne Einweisung ein Training starten, eine Übung finden, einen Satz speichern und ihn später korrigieren können.

- Die Hauptnavigation und wichtige Aktionen haben klare Bezeichnungen wie **Training**, **Übung suchen** und **Satz speichern**. Pro Ansicht ist die wichtigste Aktion hervorgehoben.
- Eingabefelder zeigen ihre Bezeichnung und Einheit auch bei ausgefüllten Werten. Nach dem Speichern zeigt die App den erfassten Satz und seinen Status. Fehlermeldungen nennen die betroffene Eingabe.
- Wichtige Tippflächen sind mindestens 48 dp breit und hoch. Text und Symbole haben einen gut lesbaren Kontrast. Die Kernabläufe funktionieren auch auf schmalen Displays mit großer Schrift.
- Bei der Abnahme erhält eine Person, die die App zum ersten Mal nutzt, nur das Ziel der Aufgabe. Wir prüfen, ob sie den Ablauf ohne Hinweise abschließt und erkennt, dass der Satz gespeichert wurde.

## 1. Trainingspläne und Geräte

- Du erstellst einen Plan mit frei benennbaren Trainingstagen wie „Oberkörper A“ oder „Beine“. Pro Übung hinterlegst du Sätze, Wiederholungen und optional ein Zielgewicht.
- Ein mitgelieferter Katalog deckt gängige Kraftübungen und Gerätetypen ab. Bei **Übung oder Gerät suchen** findest du Übungen über deutsche und englische Namen, geläufige Synonyme und Gerätetypen. Die Suche findet auch eigene Gerätenamen sowie eingetragene Hersteller oder Modelle. Du kannst einen Treffer direkt zum Plan oder laufenden Training hinzufügen.
- Ein konkretes Gerät kann mehreren Übungen zugeordnet sein. „Latzug – Studio A“ und „Latzug – Studio B“ haben für dieselbe Übung jeweils eigene letzte Werte und einen eigenen Verlauf. Beim Umbenennen bleibt der bisherige Verlauf erhalten.
- Falls kein Treffer passt, kannst du direkt aus der Suche **Eigenes Gerät hinzufügen** oder **Eigene Übung hinzufügen** wählen. Zum Speichern genügt ein Name. Hersteller, Modell, Zuordnung zu einer Katalogübung und Notizen etwa zu Griff oder Sitzposition sind freiwillig. Das Gerät ist sofort im laufenden Training nutzbar.

### Quelle für den Offlinekatalog

[OpenExerciseDB](https://rfivesix.github.io/OpenExerciseDB/exercise-search.html) ist der bevorzugte Kandidat. Zum geprüften Stand enthält der Katalog 868 aktive Übungseinträge mit deutschen und englischen Namen sowie Angaben zum Equipment. Die Ausrüstung ist teilweise grob klassifiziert. So steht bei der Beinpresse nur „Machine“. Wir ergänzen gängige Gerätetypen, die passenden Übungen und Suchbegriffe wie „Pec Deck“ für „Butterfly-Maschine“. Konkrete Studiogeräte werden als eigene Einträge erfasst. Vor der Übernahme prüfen wir die Gerätezuordnungen und übernehmen die [Lizenz- und Quellenangaben](https://github.com/rfivesix/OpenExerciseDB/blob/main/LICENSE.md). Eine geprüfte Katalogversion wird mit der App ausgeliefert.

### Foto für ein eigenes Gerät

Im Gerätedialog kannst du **Foto aufnehmen** oder **Bild auswählen** antippen. Die Auswahl läuft über den Systemdialog für Fotos oder Dateien. Die App erhält das ausgewählte Bild und speichert eine eigene verkleinerte Kopie ohne Standort-Metadaten im privaten App-Speicher. Aufnahme und Import lokal verfügbarer Dateien funktionieren im Flugmodus. Du kannst das Gerätefoto später austauschen oder entfernen.

Android kann dafür die [Systemkamera](https://developer.android.com/privacy-and-security/minimize-permission-requests) öffnen. Auf dem iPhone erscheint die [Kameraabfrage](https://developer.apple.com/documentation/avfoundation/requesting-authorization-to-capture-and-save-media) beim ersten Antippen der Aufnahme. Das Gerät lässt sich auch bei abgelehnter Kamerafreigabe speichern und verwenden.

## 2. Training erfassen

- Du startest einen Trainingstag aus deinem Plan oder beginnst ein freies Training.
- Pro Satz siehst du die Werte vom letzten Training am selben Gerät. Gibt es mehrere Trainingstage mit dieser Übung, verwendet die App bevorzugt den letzten Durchlauf desselben Tags. So bekommst du am leichten Tag passende Vorschläge.
- Gewicht und Wiederholungen sind vorausgefüllt und direkt änderbar. **Ein Tipp bestätigt und speichert den Satz.** Zusätzliche Sätze und Geräte kannst du während des Trainings hinzufügen.
- Gespeicherte Sätze lassen sich korrigieren. Beim Bestätigen eines Satzes kann ein optionaler Pausentimer starten. Die Pause lässt sich verlängern oder überspringen.
- Über **Gerät für heute tauschen** wählst du für die verbleibenden Sätze eine Alternative. Der Verlauf ordnet jeden erfassten Satz dem Gerät zu, an dem du ihn ausgeführt hast.
- Die App merkt sich dein laufendes Training auch nach einem Neustart. Im Verlauf siehst du die tatsächlich absolvierten Sätze. Änderungen am Plan gelten für künftige Einheiten.

## 3. Sicherungscode und Gerätewechsel

| Auswahl | Was der Code enthält | Was beim Import passiert |
|---|---|---|
| **Nur Plan** | Trainingstage, Zielwerte und die verwendeten eigenen Übungen und Geräte | Der Plan wird als zusätzlicher Plan übernommen. |
| **Plan und Verlauf** | Alle Pläne, eigenen Übungen, Geräte und protokollierten Sätze | Die App stellt die Sicherung nach Vorschau und Bestätigung wieder her. |

Du tippst auf **Code kopieren** und fügst ihn auf dem Zielgerät ein. Der Code enthält die Daten selbst in einem kompakten, versionierten Format. Eine Prüfsumme hilft, beschädigte Kopien vor dem Import zu erkennen. Die App zeigt vorher an, welche Pläne, Geräte und Einheiten sie übernehmen kann.

Die beiden kopierbaren Codes enthalten die Trainings- und Gerätedaten als Text. Für die Mitnahme der Gerätefotos ist zusätzlich eine lokale **Sicherungsdatei mit Fotos** vorgesehen. Beim Export zeigt die App an, ob Fotos enthalten sind.

## 4. Reihenfolge der Umsetzung

1. **Handy-Grundversion.** Lokaler Speicher, durchsuchbarer Offlinekatalog, eigene Geräte mit optionaler Fotoaufnahme und Dateiauswahl sowie Trainingsplan.
2. **Trainingsablauf.** Schnelle Satzeingabe, Werte vom letzten Mal, Fortsetzen nach Neustart und Verlauf pro Gerät.
3. **Sicherung und Abnahme.** Beide Codevarianten und die Sicherungsdatei mit Fotos auf einer frischen Installation im Flugmodus importieren. Zusätzlich testen wir die Suche auf Deutsch und Englisch, die Neuanlage aus der Suche, Aufnahme und lokale Dateiauswahl, eine abgelehnte Kamerafreigabe, einen beschädigten Code und zwei gleichartige Geräte mit getrennten Verläufen.
4. **Weitere Plattformen.** Ich würde Flutter als gemeinsame technische Grundlage verwenden. Wir testen zuerst auf deinem Handytyp und übernehmen dasselbe Sicherungsformat später auf die zweite Handyplattform und in den Browser. Die Browserversion wird einmal geladen und ist anschließend offline nutzbar.

Die erste Version ist fertig, wenn du **im Flugmodus eine Übung findest, ein Studio-Gerät samt Foto anlegst, ein Training erfasst und es nach einem Neustart fortsetzt.** In einer frischen Installation lassen sich Plan, Geräte und Verlauf per Code wiederherstellen. Mit der Sicherungsdatei lassen sich auch die Gerätefotos übernehmen.
