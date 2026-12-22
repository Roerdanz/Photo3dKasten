# Photo3dKasten

App für **Mac und Windows**, die aus Fotos **Lithophanien** für den 3D-Druck erzeugt: dunkle Bildstellen werden dick, helle dünn. Gegen das Licht gehalten erscheint das Foto. Ausgelegt auf Prusa MK4 / MK4S + MMU3 und PrusaSlicer.

## Stand: Etappe 5 – Einzelstück und Serie

**Serienmodus** (neu in Etappe 5)
- Oben links „Serie“ wählen: Jedes geladene Foto wird ein eigenes Stück mit denselben Einstellungen bzw. derselben Vorlage (flaches Bild oder ganze Lampe samt Sockel und Deckel)
- Ausschnitt und Helligkeit lassen sich weiterhin je Foto anpassen (Foto in der Liste auswählen, die Vorschau zeigt es)
- Aufteilung **„Druckplatten füllen“** (so wenige Platten wie möglich, eine 3MF je Platte) oder **„Eine Datei pro Foto“**
- Format bei flachen Bildern: fest, **hoch/quer drehen** (Hochformat-Fotos bekommen z. B. 100 × 150 statt 150 × 100) oder Höhe aus dem Foto
- Mehrere Exemplare je Foto; die App zeigt vorab, wie viele Dateien entstehen
- Export in einen neuen Ordner mit Fortschrittsanzeige und Abbrechen


**Sockel, Deckel und Lichtquelle** (für runde und eckige Lampen)
- Lichtquelle wählbar: **LED-Teelicht** (Ø 38 mm, Standard), **USB-LED** (Streifen oder Puck), Fassung **E14** oder **E27**
- **Sockel erzeugen:** Fußplatte mit Steckring für den Schirm (bei Steckplatten eine Randleiste außen), Mulde fürs Teelicht bzw. Säule für die USB-LED bzw. Loch für das M10-Gewinderohr der Fassung mit Aussparung für die Mutter; Kabelkanal nach hinten
- Unter „Erweitert: Maße der Lichtquelle“ lassen sich Durchmesser und Höhe des Leuchtmittels, Mulde, Säule und Loch an die gekaufte Lichtquelle anpassen
- **Deckel erzeugen:** Platte mit Lüftungsloch (Größe einstellbar, 0 = geschlossen) und Steckring nach innen
- Sockel und Deckel kommen mit in die 3MF, auf dem Bett angeordnet, mit eigenen Einstellungen (25 % Infill, 0,2 mm Schichten); die 3D-Vorschau zeigt die zusammengebaute Lampe
- Prüfung: passt das Leuchtmittel hinein, genug Abstand zum Schirm (mind. 3 mm, bei Netzspannung 12 mm), ragt es oben heraus, Sicherheitshinweis für E14/E27 und Tipp PETG statt PLA

**Eckiger Lampenschirm**
- Quadermantel mit einem Foto pro Seite (vorne, rechts, hinten, links; weniger Fotos werden wiederholt)
- Bauart **Ein Stück**: geschlossener Schirm mit massiven Ecken, Relief außen, glatte Innenseite zum Aufstecken auf einen Sockel
- Bauart **Steckplatten**: vier flache Platten plus vier Eckpfosten mit Nuten; die Platten werden von oben eingeschoben. Die 3MF enthält alle acht Teile auf dem Bett angeordnet, mit passenden Einstellungen je Teil (Platten 100 % Infill, Pfosten 30 %)
- Vorlagen „Lampe eckig 12 cm“ und „Lampe eckig Steckplatten 10 × 10 × 15 cm“

**Runder Lampenschirm**
- Zylindermantel mit Relief außen und glatter Innenwand, wird auf einen vorhandenen oder den generierten Sockel gesteckt
- Ein Foto rundum oder mehrere Fotos nebeneinander (Reihenfolge änderbar, Ausschnitt sowie Helligkeit, Kontrast und Gamma pro Foto), dazwischen ein schmaler Steg; die Naht liegt hinten
- Maße: Sockel-Durchmesser (plus 0,4 mm Spiel), Höhe, Rand oben, Steckrand unten
- Vorlagen „Lampe rund 12 cm“, „Lampe rund 15 cm“, „Windlicht rund 9 cm“
- Prüfung gegen Druckraum, Hinweise zu Passung und Wärme (nur LED-Licht)

**Flaches Bild**

- Fotos per **Drag & Drop**, **Datei öffnen** (⌘O) oder **Fotos-Mediathek**, auch mehrere auf einmal
- Größe frei oder per Vorlage (80×60 bis 200×150 mm), Höhe optional automatisch aus dem Foto
- Dicke min./max. (Standard 0,8 / 3,0 mm), Rahmen, Ausschnitt mit Zoom und verschiebbarem Rahmen
- **Erweitert:** Helligkeit, Kontrast, Gamma, Negativ, Glättung, Auflösung, Spiegeln, Rahmendicke, Filament-Vorlagen (weißes PLA, weißes PETG, naturfarbenes PLA)
- Vorschau: Foto mit Ausschnitt, **„Im Licht“** (simuliert die beleuchtete Lithophanie) und **3D-Modell** zum Drehen
- Prüfung gegen den Druckraum (250 × 210 × 220 mm) und Erfahrungswerte
- Export als **3MF** (PrusaSlicer übernimmt 100 % Infill, 0,1 mm Schichthöhe und bei stehendem Druck einen 5-mm-Brim als Objekteinstellungen; Drucker- und Filamentprofil bleiben deine) oder **STL**
- Eigene Vorlagen speichern (z. B. „Bild 10×15 Oma“)

## Windows: App laden und starten

1. **Photo3dKasten.exe** laden: [direkt hier](https://github.com/Roerdanz/Photo3dKasten/releases/download/neueste/Photo3dKasten.exe) (oder auf GitHub rechts unter **Releases**). Läuft unter Windows 10 und 11 (64 Bit), es wird nichts installiert.
2. Doppelklicken. Beim **ersten Start** warnt Windows („Der Computer wurde durch Windows geschützt“), weil die App keine gekaufte Signatur hat: auf **Weitere Informationen** und dann **Trotzdem ausführen** klicken.
3. Für ein Update die neue EXE laden und die alte ersetzen. Eigene Vorlagen bleiben erhalten.

Die Windows-App nutzt denselben Rechenkern wie die Mac-App und hat dieselben Funktionen. Unterschiede: Statt der Fotos-Mediathek öffnet man Dateien (JPEG, PNG, WebP und HEIC vom iPhone, kein TIFF), und eigene Vorlagen werden je Rechner gespeichert. Ist PrusaSlicer installiert, öffnet sich die 3MF direkt darin.

## Mac: App ohne Xcode starten (empfohlen)

1. Auf GitHub rechts unter **Releases** „Photo3dKasten – neueste Version“ öffnen und **Photo3dKasten.zip** laden: [direkt hier](https://github.com/Roerdanz/Photo3dKasten/releases/download/neueste/Photo3dKasten.zip).
2. Die ZIP im Finder doppelklicken, **Photo3dKasten.app** in den Ordner **Programme** ziehen.
3. Beim **ersten Start** meldet macOS, dass die App nicht von einem verifizierten Entwickler stammt (sie ist nicht bei Apple registriert):
   - App doppelklicken, Meldung mit **Fertig** bzw. **OK** schließen.
   - **Systemeinstellungen → Datenschutz & Sicherheit** öffnen, nach unten scrollen: bei „Photo3dKasten wurde blockiert“ auf **Dennoch öffnen** klicken und mit Passwort bzw. Touch ID bestätigen.
   - Ab dann startet die App normal per Doppelklick.
   - Alternative für Terminal-Freunde: `xattr -dr com.apple.quarantine /Applications/Photo3dKasten.app`
4. Für ein Update einfach die neue ZIP laden und die alte App ersetzen (danach ggf. Schritt 3 wiederholen).

Zwischenstände aus Pull Requests gibt es ebenfalls fertig gebaut: im Pull Request unter **Checks → Build → Artifacts** (dafür bei GitHub angemeldet sein).

## Mac: App öffnen und starten (Xcode)

Einmalig:

1. **Xcode** aus dem App Store installieren und einmal starten (es installiert beim ersten Start noch Komponenten, einfach bestätigen).
2. Das Projekt herunterladen: auf GitHub oben grün **Code → Download ZIP**, entpacken. (Oder mit GitHub Desktop klonen.)

Dann jedes Mal:

3. Im entpackten Ordner **`Photo3dKasten.xcodeproj`** doppelklicken. Xcode öffnet das Projekt.
4. Oben in der Mitte der Xcode-Leiste muss **Photo3dKasten → My Mac** stehen.
5. Auf den **▶︎-Knopf** (oben links) klicken oder **⌘R** drücken. Beim ersten Mal dauert das Bauen ein, zwei Minuten, danach öffnet sich die App.
6. Beenden mit ⌘Q (oder in Xcode den ■-Knopf).

Tipps:

- Fragt Xcode nach einem „Team“ oder „Signing“: Das Projekt ist auf **„Sign to Run Locally“** eingestellt und braucht kein Apple-Entwicklerkonto. Falls doch eine Meldung kommt: links das blaue Projekt-Symbol anklicken → Target *Photo3dKasten* → **Signing & Capabilities** → bei *Signing Certificate* „Sign to Run Locally“ wählen.
- Die App dauerhaft behalten: in Xcode **Product → Show Build Folder in Finder**, dort unter `Products/Release` die `Photo3dKasten.app` in den Programme-Ordner ziehen.
- Nach einem Update einfach die neue Version herunterladen und wieder mit ▶︎ starten.

## Bedienung in Kürze

1. Oben links die Form wählen: „Flaches Bild“, „Lampe rund“ oder „Lampe eckig“.
2. Foto(s) ins Fenster ziehen. Links Größe, Dicke und Rand einstellen. In der Ansicht **„Foto & Ausschnitt“** den hellen Rahmen mit der Maus verschieben, Zoom links.
3. Bei Lampen unter **„Sockel & Licht“** die Lichtquelle wählen und bei Bedarf Sockel und Deckel einschalten.
4. In **„Im Licht“** prüfen (bei Lampen abgewickelt), im **3D-Modell** zusammengebaut drehen, wie es beleuchtet aussehen wird.
5. **Exportieren → 3MF** (⌘E). Ist PrusaSlicer installiert, öffnet sich die Datei direkt darin.

Drucktipps: stehend drucken liefert die feinsten Details (Brim ist schon gesetzt), weißes PLA, 100 % Infill. Für ein neues Filament lohnt ein kleiner Testdruck (Vorlage „Klein 80 × 60“), danach Min./Max.-Dicke anpassen.

## Aufbau

```
Photo3dKasten.xcodeproj   Xcode-Projekt (öffnen!)
Photo3dKasten/            SwiftUI-Oberfläche (macOS 14+)
LithoCore/                Rechenkern als Swift-Paket, ohne Apple-Oberflächen-Frameworks
  Sources/LithoCore/
    GrayImage.swift         Graustufenbild, Zuschnitt, Skalierung, Glättung
    Settings.swift          Einstellungen, Tonwertkurve, Filamente, Drucker
    FlatLithophane.swift    Layout, Fotos → Dickenkarte, flaches 3D-Netz
    CylinderLithophane.swift  Röhren-Netz (rund und eckig), Zylindermantel
    BoxLithophane.swift     Quader: Seiten, ein Stück, Steckplatten, Anordnung auf dem Bett
    Extrusion.swift         Körper aus 2D-Umrissen (Eckpfosten, Platten, Ringe)
    Lamp.swift              Lichtquellen, Sockel, Deckel, Prüfung von Licht und Abstand
    Mesh.swift              Dreiecksnetz, Prüfungen (dicht, Volumen)
    Validation.swift        Hinweise zu Druckraum und Dicken
    STLWriter.swift         binäre STL
    ThreeMFWriter.swift     3MF mit PrusaSlicer-Objekteinstellungen
    ZipWriter.swift         ZIP-Container für 3MF
    Series.swift            Serienmodus: viele Fotos, Verteilung auf Druckplatten
    Templates.swift         Vorlagen
  Tests/                  automatische Tests (`swift test --package-path LithoCore`)
LithoWeb/                 Brücke: übersetzt LithoCore für die Windows-App nach WebAssembly
Web/                      Oberfläche der Windows-App (HTML/JavaScript, ohne Framework)
Windows/                  Windows-Programm (C#, WebView2): Fenster, Speicherdialoge, PrusaSlicer
```

GitHub Actions baut bei jedem Pull Request beide Apps, testet den Rechenkern auf dem Mac und unter Linux und startet die Windows-App auf einem echten Windows zum Selbsttest (Fotos laden, flach, Lampe und Serie exportieren). `LithoCore` nutzt bewusst nur Foundation (kein AppKit, SceneKit o. Ä.), damit beide Apps denselben Kern verwenden.

### Windows-App selbst bauen

Der Kern braucht Swift 6.1 mit dem [WebAssembly-SDK von SwiftWasm](https://github.com/swiftwasm/swift/releases/tag/swift-wasm-6.1-RELEASE) (Linux oder Mac), der Rest Node.js und das .NET-10-SDK:

```
swift build --package-path LithoWeb -c release --swift-sdk 6.1-RELEASE-wasm32-unknown-wasi
cd Web && npm ci && node build.mjs && cd ..
dotnet publish Windows/Photo3dKasten.csproj -c Release -o publish
```

HEIC-Fotos liest die Windows-App mit [libheif](https://github.com/strukturag/libheif) (LGPL-3.0, über [libheif-js](https://github.com/catdad-experiments/libheif-js)).

## Fahrplan

| Etappe | Inhalt |
| --- | --- |
| 1 ✅ | Flache Lithophanie, Vorschau, STL/3MF-Export, Vorlagen |
| 2 ✅ | Lampenschirm als Zylindermantel (ein oder mehrere Fotos rundum), einteilig zum Aufstecken |
| 3 ✅ | Quadermantel mit einem Foto pro Seite, als Stück oder als Steckplatten |
| 4 ✅ | Generierter Sockel und Deckel mit Kabeldurchführung; Lichtquellen LED-Teelicht (Ø 38 mm), USB-LED-Streifen, E14/E27 mit Mindestabstand und Wärmehinweis für PLA |
| 5 ✅ | Serienmodus: Stapelverarbeitung mehrerer Fotos mit einer Vorlage, mehrere Objekte pro 3MF |
| 6 ✅ | Windows-App mit demselben Rechenkern |
| später | Farb-Lithophanie (CMYK-Schichten) für die MMU3; Druckaufträge direkt über PrusaLink / Prusa Connect |

Die Architektur ist darauf vorbereitet: Dickenkarte und Netzaufbau sind getrennt (Zylinder und Quader bekommen eigene Netz-Bauer), der 3MF-Schreiber kann mehrere Objekte mit eigenen Einstellungen aufnehmen, und Druckerprofile sind eigene Typen.
