# Music Quiz

Native SwiftUI-App auf Deutsch für iPhones ab iOS 17. Spiele analog mit eigenen Bingo-Tafeln oder digital mit Spielernamen, Punkten und Rangliste. Das Projekt verwendet Systemschrift, SF Symbols, ein eigenes App-Icon und lokale Speicherung für Einstellungen und Spielstände.

## Von Windows aufs iPhone

1. ZIP entpacken und den Inhalt des Ordners `MusicQuiz` in ein leeres GitHub-Repository übertragen. Der Ordner `.github` muss dabei an der Wurzel des Repositorys liegen. Mit Git für Windows geht das so. Ersetze die Beispieladresse durch deine eigene.

   ```powershell
   git init -b main
   git add .
   git commit -m "Music Quiz MVP"
   git remote add origin https://github.com/DEIN-NAME/DEIN-REPO.git
   git push -u origin main
   ```

2. Unter **Actions → iOS Build** den Lauf abwarten oder über **Run workflow** starten. Nach einem erfolgreichen Lauf das Artefakt **MusicQuiz-iOS-unsigned** herunterladen und `MusicQuiz-unsigned.ipa` aus dem Artefakt-ZIP entpacken. Standard-Runner sind für öffentliche Repositorys kostenlos. Private Repositorys verwenden das enthaltene Kontingent. [GitHub-Abrechnung](https://docs.github.com/en/actions/concepts/billing-and-usage)
3. AltStore Classic nach der Windows-Anleitung installieren. Anschließend die IPA aufs iPhone übertragen und in AltStore unter **My Apps → +** auswählen. Alternativ die IPA mit eingerichtetem SideStore installieren. Die kostenlose Signierung muss innerhalb von sieben Tagen erneuert werden. [AltStore für Windows](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows) · [AltStore-Aktualisierung](https://faq.altstore.io/altstore-classic/your-altstore) · [SideStore](https://docs.sidestore.io/docs/installation/install.html)
4. Zum Einstieg **Stiller Demomodus** wählen. Für Musik unter **Neues Spiel → Musikquelle** den Mediathekzugriff erlauben und eine Playlist oder Sammlung wählen.

Auf einem Mac lässt sich `MusicQuiz.xcodeproj` direkt ab Xcode 16 öffnen. Für ein Gerät das eigene **Personal Team** unter **Signing & Capabilities** wählen. Den sichtbaren App-Namen änderst du über `APP_DISPLAY_NAME` in den Build-Einstellungen.

## Spielen

- **Analoges Bingo** läuft ohne Spielerlisten oder Punkte, bis ihr die Partie im Menü beendet oder die spielbaren Songs der Quelle aufgebraucht sind. Die Fragefarben folgen den beiden Kategorienreihen der offiziellen Regeln. [HITSTER-Bingo-Spielregeln](https://hitstergame.com/de-ch/pages/spielregeln-bingo)
- **Digitales Punktespiel** vergibt je einen Punkt an die markierten Spieler, sobald ihr die Runde abschließt. Null richtige Antworten sind möglich. Die Rangliste vergibt bei Gleichstand denselben Platz. Übersprungene Songs zählen nicht als gewertete Runden.
- **Fertig** stoppt die Musik und startet den Countdown. Nach einem natürlich abgelaufenen Song beginnt der Countdown automatisch. Nach Zeitablauf müsst ihr die Lösung antippen. Beim Unterbrechen oder Schließen der Partie bleibt der Countdown an seine gespeicherte Endzeit gebunden.
- **Stiller Demomodus** nutzt dieselben Fragen, dieselbe Bedenkzeit und dieselbe Wertung. Die erste Phase wartet auf **Fertig**, weil in der Demo keine Musik läuft.

## Musik und Songdaten

Der anwendungseigene `MPMusicPlayerController` spielt Songs aus der freigegebenen iPhone-Mediathek. Die 17 Sammlungen gleichen 118 kuratierte Einträge über Titel und Interpret mit vorhandenen Mediathektiteln ab. Für weitere Titel füge eigene Musik oder Apple-Music-Titel in der Musik-App **zur Mediathek** hinzu und wähle anschließend die entsprechende Sammlung oder Playlist. Streaming hängt von iOS, dem Abonnement, der Region und der Verbindung ab. Bei Problemen kannst du den Song in Musik herunterladen oder ihn in der Partie überspringen. Das Projekt enthält Metadaten. Die Audiodateien und Cover stammen während des Spiels aus der freigegebenen Mediathek. [Apple MediaPlayer](https://developer.apple.com/documentation/mediaplayer/mpmusicplayercontroller)

Die App übernimmt aus MediaPlayer Titel, Interpret, Album, Genre, Laufzeit und verfügbares Cover. Für kuratierte Treffer sind das ursprüngliche Erscheinungsjahr und der Act-Typ hinterlegt. Bei anderen Songs kann MusicBrainz vor Spielbeginn pro Partie bis zu zehn Einträge ergänzen. Music Quiz nutzt nur eindeutige Treffer für die jeweilige Antwort, hält mindestens 1,1 Sekunden Abstand zwischen Anfragen und speichert erfolgreiche Daten lokal. Eine Mediathek-Veröffentlichungsangabe wird nicht als Beleg für das Originaljahr verwendet. Bei unbekanntem Jahr oder Act-Typ zieht die App eine beantwortbare Kategorie oder lässt den Song aus. Für Experten bleiben bei verlässlichem Titel und Interpreten mindestens diese beiden Fragen möglich. [MusicBrainz-Suche](https://musicbrainz.org/doc/MusicBrainz_API/Search) · [Abruflimits](https://musicbrainz.org/doc/MusicBrainz_API/Rate_Limiting)

Für MusicBrainz setzt der Workflow die Repository-URL als Kontakt im User-Agent. Für private Repositorys kann die Actions-Variable `MUSICBRAINZ_CONTACT` auf eine öffentlich erreichbare HTTPS-Kontaktseite gesetzt werden. Bei einem lokalen Xcode-Build kann derselbe Wert als Build-Einstellung gesetzt werden. Ohne Kontakt bleiben der kuratierte Bestand und vorhandene Metadaten nutzbar. Die Online-Ergänzung lässt sich in der App abschalten.

iOS kann über das Kontrollzentrum, den Sperrbildschirm oder verbundenes Audiozubehör Songinformationen anzeigen. Innerhalb des Spiels erscheinen diese erst nach Antippen von **Lösung anzeigen**.

## Prüfstand

Unter Windows wurden die Swift-Syntax, Xcode-Projektverweise, das gemeinsame Build-Scheme, die Ressourcen, die Kurationsdatei und der Workflow statisch geprüft. Der macOS-Build und die IPA-Erstellung benötigen einen Workflow-Lauf im Zielrepository. Installation, Mediathekzugriff, Streaming, Erkennung des Songendes und Audiounterbrechungen bleiben auf einem physischen iPhone zu prüfen.
