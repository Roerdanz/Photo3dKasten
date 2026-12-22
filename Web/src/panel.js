// Linke Spalte: einfache Grundeinstellungen, darunter ausklappbar „Erweitert“. Entspricht SettingsPanel.swift.

import {
  button, choice, container, disclosure, dynamic, element, formatNumber, group, number, readout, segmented, slider,
  text, toggle, when,
} from "./controls.js";
import { hostInfo } from "./host.js";
import { isNeutral, newTone, plural } from "./model.js";

const RESOLUTIONS = [
  { id: 0.1, name: "0,10 mm (sehr fein, große Datei)" },
  { id: 0.15, name: "0,15 mm (fein)" },
  { id: 0.2, name: "0,20 mm (empfohlen)" },
  { id: 0.3, name: "0,30 mm" },
  { id: 0.5, name: "0,50 mm (schnell)" },
];

export function buildPanel(root, model) {
  const { meta } = model;
  const isFlat = () => model.settings.shape === "flat";
  const isCylinder = () => model.settings.shape === "cylinder";
  const isBox = () => model.settings.shape === "box";
  const isPanels = () => isBox() && model.settings.box.construction === "panels";
  const isOnePiece = () => isBox() && !isPanels();

  /** Zahlenfeld für ein Feld von `target()`. */
  const field = (title, target, key, range, step, enabled) =>
    number(title, range, step, "mm", () => target()[key], (v) => { target()[key] = v; model.changed(); }, enabled);

  const toneControls = (tone) => {
    const set = (key) => (v) => { tone()[key] = v; model.changed(); };
    return [
      slider("Helligkeit", [-0.5, 0.5], 0.01, "", 2, () => tone().brightness, set("brightness")),
      slider("Kontrast", [0.3, 2.5], 0.05, "", 2, () => tone().contrast, set("contrast")),
      slider("Gamma (Mitteltöne)", [0.4, 2.5], 0.05, "", 2, () => tone().gamma, set("gamma")),
      toggle("Negativ (hell und dunkel tauschen)", () => tone().invert, set("invert")),
    ];
  };

  // Form und Modus

  const shape = group(null, [
    segmented("Form", meta.shapes, () => model.settings.shape, (v) => { model.settings.shape = v; model.changed(); }),
    segmented("Modus", [{ id: false, name: "Einzelstück" }, { id: true, name: "Serie" }],
      () => model.seriesMode, (v) => { model.seriesMode = v; model.changed({ now: true }); }),
  ]);

  // Serie

  const seriesNote = () => {
    const { layout, sizeMode } = model.seriesOptions;
    let note = isFlat()
      ? "Jedes Foto wird ein eigenes Bild mit den Einstellungen unten."
      : "Jedes Foto wird eine eigene Lampe (eckig: dasselbe Foto auf allen Seiten).";
    note += layout === "fillPlates"
      ? " Die Teile werden auf möglichst wenige Druckplatten verteilt, je Platte eine 3MF."
      : " Jedes Stück kommt in eine eigene 3MF.";
    if (isFlat()) {
      note += {
        fixed: " Alle Bilder bekommen genau das eingestellte Format, Fotos werden passend beschnitten.",
        rotate: " Hochformat-Fotos bekommen das gedrehte Format.",
        fromPhoto: " Die Breite ist fest, die Höhe richtet sich nach dem Foto (kein Beschnitt).",
      }[sizeMode];
    }
    return `${note} Ausschnitt und Helligkeit kannst du je Foto anpassen: Foto in der Liste auswählen. Gespeichert wird in einen neuen Ordner.`;
  };
  const setSeries = (key) => (v) => { model.seriesOptions[key] = v; model.changed({ now: true }); };
  const series = when(() => model.seriesMode, group("Serie", [
    choice("Aufteilung", meta.seriesLayouts, () => model.seriesOptions.layout, setSeries("layout")),
    when(isFlat, choice("Format", meta.seriesSizeModes, () => model.seriesOptions.sizeMode, setSeries("sizeMode"))),
    number("Exemplare je Foto", [1, 20], 1, "", () => model.seriesOptions.copies,
      (v) => setSeries("copies")(Math.round(v))),
    when(() => model.photos.length > 0, readout("Ergebnis", () =>
      `${plural(model.photos.length * model.seriesOptions.copies, "Stück", "Stücke")} in ${plural(model.info?.fileCount ?? 0, "Datei", "Dateien")}`)),
  ], seriesNote));

  // Fotos

  const photoRow = (photo, index) => element("div", {
    className: `photo${photo.id === model.selectedID ? " selected" : ""}${model.isUsed(photo) ? "" : " unused"}`,
  },
    element("button", {
      type: "button", className: "pick", "aria-pressed": String(photo.id === model.selectedID),
      onclick: () => model.select(photo),
    },
      element("img", { src: photo.url, alt: "" }),
      element("span", {},
        element("span", { className: "name", title: photo.name }, photo.name),
        element("small", {}, `${photo.width} × ${photo.height} px${photo.tone ? " · eigene Helligkeit" : ""}`))),
    element("button", { type: "button", className: "icon", title: "Nach vorne", disabled: index === 0,
      onclick: () => model.movePhoto(photo, -1) }, "▲"),
    element("button", { type: "button", className: "icon", title: "Nach hinten",
      disabled: index === model.photos.length - 1, onclick: () => model.movePhoto(photo, 1) }, "▼"),
    element("button", { type: "button", className: "icon", title: "Foto entfernen",
      onclick: () => model.removePhoto(photo) }, "✕"));

  const photos = group("Fotos", [
    dynamic(() => (model.photos.length
      ? model.photos.map(photoRow)
      : [element("p", { className: "note" }, "Noch kein Foto. Ins Fenster ziehen oder oben rechts öffnen.")])),
  ], () => {
    if (model.seriesMode) return "Serie: Jedes Foto wird ein eigenes Stück. Die Vorschau zeigt das ausgewählte.";
    return {
      flat: "Für das flache Bild wird das ausgewählte Foto verwendet.",
      cylinder: "Alle Fotos werden in dieser Reihenfolge nebeneinander rundum gelegt, das erste beginnt hinten an der Naht.",
      box: "Foto 1 vorne, 2 rechts, 3 hinten, 4 links. Bei weniger Fotos werden sie reihum wiederholt.",
    }[model.settings.shape];
  });

  // Foto anpassen

  const hasTone = () => Boolean(model.selectedPhoto?.tone);
  const photoTone = when(() => model.selectedPhoto, group(() => `Foto anpassen: ${model.selectedPhoto.name}`, [
    toggle("Eigene Helligkeit für dieses Foto", hasTone, (on) => {
      model.selectedPhoto.tone = on ? { ...model.settings.tone } : null;
      model.changed({ now: true });
    }),
    ...toneControls(() => model.selectedPhoto.tone).map((c) => when(hasTone, c)),
  ], "Ohne eigene Werte gilt die gemeinsame Einstellung unter „Erweitert“."));

  // Vorlagen

  const templatePicker = dynamic(() => {
    const user = model.userTemplates;
    const all = [...meta.templates, ...user];
    const select = element("select", {
      "aria-label": "Vorlage anwenden",
      onchange: () => model.applyTemplate(all[select.selectedIndex - 1]),
    }, element("option", { disabled: true, selected: true }, "Vorlage anwenden …"),
      element("optgroup", { label: "Mitgeliefert" }, ...meta.templates.map((t) => element("option", {}, t.name))));
    if (user.length) {
      select.append(element("optgroup", { label: "Eigene" }, ...user.map((t) => element("option", {}, t.name))));
    }
    select.style.maxWidth = "100%";
    return [element("div", { className: "row" }, select)];
  });
  const templateDelete = when(() => model.userTemplates.length > 0, dynamic(() => {
    const user = model.userTemplates;
    const select = element("select", {
      "aria-label": "Eigene Vorlage löschen",
      onchange: () => model.deleteTemplate(user[select.selectedIndex - 1].id),
    }, element("option", { disabled: true, selected: true }, "Eigene Vorlage löschen …"),
      ...user.map((t) => element("option", {}, t.name)));
    select.style.maxWidth = "100%";
    return [element("div", { className: "row" }, select)];
  }));
  const templateName = element("input", {
    type: "text", placeholder: "Name, z. B. „Bild 10×15 Oma“", "aria-label": "Name der neuen Vorlage",
    oninput: () => { templateSave.disabled = !templateName.value.trim(); },
  });
  const templateSave = element("button", { type: "submit", disabled: true }, "Speichern");
  const templates = group("Vorlage", [
    templatePicker,
    element("form", {
      className: "row",
      onsubmit: (event) => {
        event.preventDefault();
        model.saveTemplate(templateName.value.trim());
        templateName.value = "";
        templateSave.disabled = true;
      },
    }, templateName, templateSave),
    templateDelete,
  ]);

  // Größe

  const settings = () => model.settings;
  const flatSize = when(isFlat, group("Größe", [
    field("Breite", settings, "widthMM", [20, 250], 5),
    when(() => !model.seriesMode, toggle("Höhe aus dem Foto übernehmen", () => model.keepPhotoAspect,
      (v) => { model.keepPhotoAspect = v; model.changed(); })),
    field("Höhe", settings, "heightMM", [20, 250], 5,
      () => (model.seriesMode ? model.seriesOptions.sizeMode !== "fromPhoto" : !model.keepPhotoAspect)),
    field("Rand", settings, "borderWidthMM", [0, 20], 0.5),
  ]));

  const cylinder = () => model.settings.cylinder;
  const cylinderSize = when(isCylinder, group("Lampenschirm", [
    field("Sockel-Durchmesser", cylinder, "baseDiameterMM", [30, 200], 1),
    field("Höhe", cylinder, "heightMM", [30, 220], 5),
    field("Rand oben", cylinder, "rimTopMM", [0, 20], 0.5),
    field("Rand unten (Steckrand)", cylinder, "rimBottomMM", [0, 30], 0.5),
    field("Steg zwischen Fotos", cylinder, "ribWidthMM", [0, 10], 0.5),
    readout("Außendurchmesser", () => (model.info ? `${formatNumber(model.info.sizeX, 1)} mm` : "")),
  ], "Sockel-Durchmesser: Außenmaß des Sockels oder Steckrings, auf den der Schirm gesteckt wird. Am besten mit dem Messschieber messen."));

  const box = () => model.settings.box;
  const outerSize = () => {
    const i = model.info;
    return i ? `${formatNumber(i.sizeX)} × ${formatNumber(i.sizeY)} × ${formatNumber(i.sizeZ)} mm` : "";
  };
  const boxSize = when(isBox, group("Lampenschirm eckig", [
    segmented("Bauart", meta.constructions, () => box().construction,
      (v) => { box().construction = v; model.changed(); }),
    field(() => (isPanels() ? "Innen Breite" : "Sockel Breite"), box, "baseWidthMM", [30, 240], 1),
    field(() => (isPanels() ? "Innen Tiefe" : "Sockel Tiefe"), box, "baseDepthMM", [30, 200], 1),
    field("Höhe", box, "heightMM", [30, 220], 5),
    field("Rand oben", box, "rimTopMM", [0, 20], 0.5),
    field(() => (isPanels() ? "Rand unten" : "Rand unten (Steckrand)"), box, "rimBottomMM", [0, 30], 0.5),
    when(isOnePiece, field("Ecken", box, "cornerMM", [0, 20], 0.5)),
    when(isPanels, field("Eckpfosten", box, "postSizeMM", [6, 30], 0.5)),
    when(isPanels, field("Nuttiefe", box, "slotDepthMM", [1, 8], 0.5)),
    when(isPanels, field("Spiel in der Nut", box, "slotClearanceMM", [0, 1], 0.05)),
    readout("Außenmaß", outerSize),
  ], () => (isPanels()
    ? "Vier flache Platten und vier Eckpfosten mit Nuten. Die Platten werden von oben in die Pfosten geschoben. Alles passt meist auf eine Druckplatte."
    : "Ein Stück mit massiven Ecken, wird auf einen Sockel gesteckt. Sockelmaß außen messen, die App rechnet 0,4 mm Spiel dazu.")));

  // Sockel und Licht

  const lamp = () => model.settings.lamp;
  const light = () => meta.lights.find((l) => l.id === lamp().lightSource);
  const isMains = () => ["e14", "e27"].includes(lamp().lightSource);
  const OVERRIDES = ["bulbDiameter", "bulbHeight", "holderDiameter", "holeDiameter"];
  const resetLight = () => OVERRIDES.forEach((name) => delete lamp()[`${name}OverrideMM`]);
  /** Maß der Lichtquelle: eigener Wert oder Standard der gewählten Lichtquelle. */
  const lightField = (title, name, range, step) => number(title, range, step, "mm",
    () => lamp()[`${name}OverrideMM`] ?? light()[`${name}MM`],
    (v) => { lamp()[`${name}OverrideMM`] = v; model.changed(); });
  const lampNote = () => {
    let note = {
      ledTealight: "Der Sockel hat eine Mulde für ein LED-Teelicht.",
      usbLED: "Der Sockel hat eine Säule für LED-Streifen oder einen LED-Puck. Das Kabel läuft durch die Säule und einen Kanal unten im Sockel nach hinten.",
    }[lamp().lightSource] ?? (isBox()
      ? "Die Fassung wird in den Ständer des Sockels geklebt, das Kabel läuft durch einen offenen Kanal nach hinten."
      : "Die Fassung wird mit Gewinderohr (M10) und Mutter durch den Sockel geschraubt, das Kabel läuft durch einen Kanal nach hinten.");
    note += lamp().generateBase || lamp().generateLid
      ? " Sockel und Deckel kommen mit in die Exportdatei, mit 25 % Füllung und 0,2 mm Schichten."
      : " Ohne eigenen Sockel wird der Schirm auf einen vorhandenen Sockel gesteckt.";
    return note;
  };
  const lampGroup = when(() => !isFlat(), group("Sockel & Licht", [
    choice("Lichtquelle", meta.lights, () => lamp().lightSource, (id) => {
      lamp().lightSource = id;
      resetLight(); // eigene Maße gelten nur für die alte Lichtquelle
      model.changed();
    }),
    toggle("Sockel erzeugen", () => lamp().generateBase, (v) => { lamp().generateBase = v; model.changed(); }),
    toggle("Deckel erzeugen", () => lamp().generateLid, (v) => { lamp().generateLid = v; model.changed(); }),
    when(() => lamp().generateLid, field("Lüftungsloch im Deckel", lamp, "ventDiameterMM", [0, 60], 5)),
    disclosure("Erweitert: Maße der Lichtquelle", [
      lightField("Leuchtmittel Ø", "bulbDiameter", [10, 120], 1),
      lightField("Leuchtmittel Höhe", "bulbHeight", [5, 250], 1),
      when(() => lamp().lightSource === "ledTealight", lightField("Mulde innen Ø", "holderDiameter", [10, 120], 0.5)),
      when(() => lamp().lightSource === "usbLED", lightField("Säule Ø", "holderDiameter", [12, 80], 1)),
      when(() => lamp().lightSource === "usbLED", lightField("Kabelloch Ø", "holeDiameter", [4, 30], 0.5)),
      when(() => isMains() && isBox(), lightField("Fassung außen Ø", "holderDiameter", [14, 60], 0.5)),
      when(() => isMains() && !isBox(), lightField("Loch für Gewinderohr Ø", "holeDiameter", [4, 30], 0.5)),
      button("Standardmaße", () => { resetLight(); model.changed(); },
        () => OVERRIDES.some((name) => lamp()[`${name}OverrideMM`] != null)),
      text("Mit dem Messschieber an der gekauften Lichtquelle messen. Für die Mulde 1 bis 2 mm mehr als das Teelicht nehmen."),
    ]),
  ], lampNote));

  // Dicke, Ausschnitt, Druck

  const thickness = group("Dicke", [
    choice("Filament", meta.filaments, () => model.settings.filamentID, (id) => model.applyFilament(id)),
    slider("Min. Dicke (hell)", [0.4, 2.5], 0.1, "mm", 1, () => model.settings.minThicknessMM,
      (v) => { model.settings.minThicknessMM = v; model.changed(); }),
    slider("Max. Dicke (dunkel)", [1.5, 6], 0.1, "mm", 1, () => model.settings.maxThicknessMM,
      (v) => { model.settings.maxThicknessMM = v; model.changed(); }),
  ], "Dunkle Bildstellen werden dick, helle dünn. Die Filament-Werte sind Startwerte, nach einem Testdruck gern anpassen.");

  const crop = group("Ausschnitt", [
    slider("Zoom", [1, 4], 0.05, "×", 2, () => model.selectedPhoto?.crop.zoom ?? 1,
      (v) => { model.selectedPhoto.crop.zoom = v; model.changed(); }, () => Boolean(model.selectedPhoto)),
    button("Ausschnitt zurücksetzen", () => model.resetCrop(), () => {
      const c = model.selectedPhoto?.crop;
      return Boolean(c) && (c.zoom !== 1 || c.centerX !== 0.5 || c.centerY !== 0.5);
    }),
  ], "Gilt für das ausgewählte Foto. In der Ansicht „Foto & Ausschnitt“ den hellen Rahmen mit der Maus verschieben.");

  const print = group("Druck", [
    choice("Drucker", meta.printers, () => model.printerID, (id) => { model.printerID = id; model.changed(); }),
    when(() => isFlat() || isPanels(), choice(() => (isFlat() ? "Ausrichtung" : "Platten drucken"), meta.orientations,
      () => model.settings.orientation, (v) => { model.settings.orientation = v; model.changed(); })),
    when(() => !isFlat() && !isPanels(), readout("Ausrichtung", () => "Stehend, Öffnung unten")),
    when(() => hostInfo.hasPrusaSlicer, toggle("3MF danach in PrusaSlicer öffnen", () => model.openInPrusaSlicer,
      (v) => { model.openInPrusaSlicer = v; })),
  ]);

  // Erweitert

  const heading = (title) => element("h3", {}, title);
  const advanced = group(null, [disclosure("Erweitert", [
    heading("Helligkeit & Kontrast (alle Fotos)"),
    ...toneControls(() => model.settings.tone),
    button("Kurve zurücksetzen", () => { model.settings.tone = newTone(); model.changed(); },
      () => !isNeutral(model.settings.tone)),
    heading("Feinheit"),
    slider("Glättung", [0, 1], 0.05, "mm", 2, () => model.settings.smoothingMM,
      (v) => { model.settings.smoothingMM = v; model.changed(); }),
    choice("Auflösung", RESOLUTIONS, () => model.settings.resolutionMM,
      (v) => { model.settings.resolutionMM = v; model.changed(); }),
    toggle("Bild spiegeln", () => model.settings.mirror, (v) => { model.settings.mirror = v; model.changed(); }),
    heading("Rahmen"),
    toggle("Rahmen/Ränder so dick wie Max. Dicke", () => model.settings.borderThicknessMM == null, (on) => {
      if (on) delete model.settings.borderThicknessMM;
      else model.settings.borderThicknessMM = model.settings.maxThicknessMM;
      model.changed();
    }),
    when(() => model.settings.borderThicknessMM != null,
      slider("Rahmendicke", [1, 8], 0.1, "mm", 1, () => model.settings.borderThicknessMM,
        (v) => { model.settings.borderThicknessMM = v; model.changed(); })),
  ])]);

  // Hinweise

  const issues = when(() => model.info?.issues.length > 0, group("Hinweise", [
    dynamic(() => model.info.issues.map((i) =>
      element("div", { className: `issue ${i.severity}` }, element("span", {}, i.message)))),
  ]));

  return container(root, [
    shape, series, photos, photoTone, templates, flatSize, cylinderSize, boxSize, lampGroup, thickness, crop, print,
    advanced, issues,
  ]);
}
