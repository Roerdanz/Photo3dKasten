// Zustand der App: Fotos, Einstellungen, Vorschau und Export. Entspricht AppModel.swift der Mac-App.

import { Engine, EngineCancelled } from "./engine.js";
import { importPhoto } from "./image-import.js";
import { chooseFile, chooseFolder, hostInfo, reveal, saveFile } from "./host.js";
import { compressZip } from "./zip.js";

const TEMPLATE_KEY = "photo3dkasten.vorlagen";
const MAX_BOX_PHOTOS = 4;

const newCrop = () => ({ zoom: 1, centerX: 0.5, centerY: 0.5 });
export const newTone = () => ({ brightness: 0, contrast: 1, gamma: 1, invert: false });
export const isNeutral = (t) => t.brightness === 0 && t.contrast === 1 && t.gamma === 1 && !t.invert;
export const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`;

/** Ausschnitt in normierten Koordinaten, wie CropSettings.rect im Kern. */
export function cropRect(crop, imageAspect, targetAspect) {
  let width = 1;
  let height = 1;
  if (imageAspect > targetAspect) width = targetAspect / imageAspect;
  else height = imageAspect / targetAspect;
  const zoom = Math.max(1, crop.zoom);
  width /= zoom;
  height /= zoom;
  const place = (center, size) => Math.max(0, Math.min(1 - size, center - size / 2));
  return { x: place(crop.centerX, width), y: place(crop.centerY, height), width, height };
}

export class Model {
  meta;
  photos = [];
  selectedID = null;
  settings;
  keepPhotoAspect = true;
  printerID;
  seriesMode = false;
  seriesOptions;
  openInPrusaSlicer = true;

  view = "backlit";
  info = null;
  preview = null;
  isUpdating = false;
  isExporting = false;
  seriesProgress = null;
  status = "";

  /** Wird nach jeder Änderung aufgerufen. */
  onChange = () => {};
  onPreview = () => {};
  onError = () => {};

  #engine = new Engine();
  #exporter = new Engine(); // eigene Instanz: Vorschau bleibt bedienbar, Speicher wird danach frei
  #nextPhotoID = 1;
  #previewTimer;
  #previewRunning = false;
  #previewWanted = false;
  #infoVersion = 0;

  async start() {
    this.meta = await this.#engine.call({ op: "meta" });
    this.settings = structuredClone(this.meta.settings);
    this.seriesOptions = structuredClone(this.meta.seriesOptions);
    this.printerID = this.meta.printers[0].id;
    await this.#updateInfo();
  }

  // Fotos

  get selectedIndex() { return this.photos.findIndex((p) => p.id === this.selectedID); }
  get selectedPhoto() { return this.photos[this.selectedIndex] ?? null; }

  /** Fotos, die in das Modell eingehen (wie Request.activePhotos im Kern). */
  get activePhotos() {
    if (this.seriesMode || this.settings.shape === "flat") return this.selectedPhoto ? [this.selectedPhoto] : [];
    return this.settings.shape === "box" ? this.photos.slice(0, MAX_BOX_PHOTOS) : this.photos;
  }

  isUsed(photo) { return this.seriesMode || this.activePhotos.includes(photo); }

  async addFiles(files) {
    for (const file of files) {
      try {
        const photo = await importPhoto(file);
        this.photos.push({
          ...photo,
          id: this.#nextPhotoID++,
          name: (file.name ?? "Foto").replace(/\.[^.]+$/, "") || "Foto",
          crop: newCrop(),
          tone: null,
        });
        this.selectedID = this.photos.at(-1).id;
        this.status = "";
      } catch (error) {
        console.error(error);
        this.onError(`„${file.name}“ konnte nicht gelesen werden. Unterstützt werden JPEG, PNG, WebP und HEIC (iPhone).`);
      }
    }
    this.changed({ now: true });
  }

  removePhoto(photo) {
    const index = this.photos.indexOf(photo);
    if (index < 0) return;
    this.photos.splice(index, 1);
    URL.revokeObjectURL(photo.url);
    if (this.selectedID === photo.id) {
      this.selectedID = this.photos[Math.min(index, this.photos.length - 1)]?.id ?? null;
    }
    this.changed({ now: true });
  }

  movePhoto(photo, offset) {
    const index = this.photos.indexOf(photo);
    const target = index + offset;
    if (index < 0 || !this.photos[target]) return;
    [this.photos[index], this.photos[target]] = [this.photos[target], photo];
    this.changed({ now: true });
  }

  select(photo) {
    if (this.selectedID === photo.id) return;
    this.selectedID = photo.id;
    this.changed({ now: true });
  }

  // Ausschnitt und Helligkeit des ausgewählten Fotos

  get cropRect() {
    const photo = this.selectedPhoto;
    if (!photo || !this.info) return { x: 0, y: 0, width: 1, height: 1 };
    return cropRect(photo.crop, photo.width / photo.height, this.info.regionAspect);
  }

  /** Verschiebt den Ausschnitt ausgehend von `start` um Anteile der Bildgröße. */
  moveCrop(start, dx, dy) {
    const photo = this.selectedPhoto;
    if (!photo || !this.info) return;
    photo.crop = { ...start, centerX: start.centerX + dx, centerY: start.centerY + dy };
    // Mittelpunkt auf den tatsächlich möglichen Bereich begrenzen
    const r = this.cropRect;
    photo.crop.centerX = r.x + r.width / 2;
    photo.crop.centerY = r.y + r.height / 2;
    this.changed();
  }

  resetCrop() {
    if (this.selectedPhoto) this.selectedPhoto.crop = newCrop();
    this.changed();
  }

  // Vorlagen

  get userTemplates() {
    try {
      return JSON.parse(localStorage.getItem(TEMPLATE_KEY)) ?? [];
    } catch {
      return [];
    }
  }

  set userTemplates(list) { localStorage.setItem(TEMPLATE_KEY, JSON.stringify(list)); }

  applyTemplate(template) {
    // Fehlende Felder älterer Vorlagen bekommen Standardwerte
    const fill = (defaults, saved) => {
      const result = { ...defaults, ...saved };
      for (const key of Object.keys(defaults)) {
        if (defaults[key] && typeof defaults[key] === "object") result[key] = fill(defaults[key], saved[key] ?? {});
      }
      return result;
    };
    this.settings = fill(structuredClone(this.meta.settings), structuredClone(template.settings));
    this.keepPhotoAspect = false;
    this.changed();
  }

  saveTemplate(name) {
    // Der Ausschnitt gehört zum Foto, nicht zur Vorlage
    const settings = { ...structuredClone(this.settings), crop: newCrop() };
    const list = this.userTemplates;
    const existing = list.find((t) => t.name === name);
    if (existing) existing.settings = settings;
    else list.push({ id: crypto.randomUUID(), name, settings });
    this.userTemplates = list;
    this.onChange();
  }

  deleteTemplate(id) {
    this.userTemplates = this.userTemplates.filter((t) => t.id !== id);
    this.onChange();
  }

  applyFilament(id) {
    const filament = this.meta.filaments.find((f) => f.id === id);
    this.settings.filamentID = id;
    this.settings.minThicknessMM = filament.minThicknessMM;
    this.settings.maxThicknessMM = filament.maxThicknessMM;
    this.changed();
  }

  // Vorschau

  get canExport() {
    return !this.isExporting && this.activePhotos.length > 0 && !this.info?.issues.some((i) => i.severity === "error");
  }

  /** Nach jeder Änderung an Fotos oder Einstellungen. */
  changed({ now = false } = {}) {
    if (this.keepPhotoAspect) this.#adjustHeightToPhoto();
    this.onChange();
    this.#updateInfo().catch((error) => this.#report(error));
    clearTimeout(this.#previewTimer);
    this.isUpdating = this.activePhotos.length > 0;
    // Verzögert, damit Schieberegler flüssig bleiben
    this.#previewTimer = setTimeout(() => this.#updatePreview(), now ? 0 : 250);
  }

  /** Setzt bei flachen Bildern die Höhe so, dass das ganze Foto ohne Beschnitt hineinpasst. */
  #adjustHeightToPhoto() {
    const photo = this.selectedPhoto;
    if (this.settings.shape !== "flat" || this.seriesMode || !photo) return;
    const border = this.settings.borderWidthMM;
    const innerWidth = Math.max(1, this.settings.widthMM - 2 * border);
    this.settings.heightMM = Math.round(((innerWidth * photo.height) / photo.width + 2 * border) * 10) / 10;
  }

  #request(op) {
    return {
      op,
      settings: this.settings,
      photos: this.photos.map(({ id, name, width, height, crop, tone }) =>
        ({ id, name, width, height, crop, ...(tone && { tone }) })),
      selected: this.selectedIndex >= 0 ? this.selectedIndex : undefined,
      printerID: this.printerID,
      seriesMode: this.seriesMode,
      seriesOptions: this.seriesOptions,
    };
  }

  async #updateInfo() {
    const version = ++this.#infoVersion;
    const info = await this.#engine.call(this.#request("info"));
    if (version !== this.#infoVersion) return;
    this.info = info;
    this.onChange();
  }

  async #updatePreview() {
    if (!this.activePhotos.length) {
      this.preview = null;
      this.isUpdating = false;
      this.onPreview();
      this.onChange();
      return;
    }
    // Höchstens eine Rechnung gleichzeitig; danach gleich mit dem neuesten Stand
    this.#previewWanted = true;
    if (this.#previewRunning) return;
    this.#previewRunning = true;
    try {
      while (this.#previewWanted && this.activePhotos.length) {
        this.#previewWanted = false;
        const data = {};
        const reply = await this.#engine.call(this.#request("preview"), {
          pixels: this.activePhotos,
          onData: (name, buffer) => { data[name] = buffer; },
        });
        if (!this.#previewWanted && this.activePhotos.length) {
          this.preview = { ...reply, ...data };
          this.onPreview();
        }
      }
    } catch (error) {
      this.#report(error);
    } finally {
      this.#previewRunning = false;
      this.isUpdating = false;
      this.onChange();
    }
  }

  #report(error) {
    if (error instanceof EngineCancelled) return;
    console.error(error);
    this.onError(`Der Rechenkern meldet einen Fehler: ${error.message}`);
  }

  // Export

  async #updatedInfo() {
    await this.#updateInfo(); // Zahlenfelder können gerade erst übernommen worden sein
    return this.info;
  }

  async export(format) {
    if (this.seriesMode) return this.exportSeries();
    const { fileName } = await this.#updatedInfo();
    if (!this.canExport) return;
    // Stand der Einstellungen beim Klick, der Speicherdialog kann lange offen sein
    const request = structuredClone(this.#request(format === "stl" ? "stl" : "threeMF"));
    const pixels = this.activePhotos;
    this.isExporting = true;
    this.onChange();
    try {
      const target = await chooseFile(`${fileName}.${format}`);
      if (!target) return;
      this.status = `Exportiere ${target.name} …`;
      this.onChange();
      let data;
      await this.#exporter.call(request, { pixels, onData: (_name, buffer) => { data = buffer; } });
      const blob = format === "3mf" ? await compressZip(data) : new Blob([data], { type: "application/octet-stream" });
      await saveFile(blob, target.name);
      this.status = `Gespeichert: ${target.name}`;
      reveal(format === "3mf" && this.openInPrusaSlicer && hostInfo.hasPrusaSlicer);
    } catch (error) {
      this.status = "";
      this.onError(`Export fehlgeschlagen: ${error.message}`);
    } finally {
      this.#exporter.stop();
      this.isExporting = false;
      this.onChange();
    }
  }

  /** Exportiert alle Fotos als Serie in einen neuen Unterordner. */
  async exportSeries() {
    const { seriesTitle } = await this.#updatedInfo();
    if (!this.canExport) return;
    const request = structuredClone(this.#request("series"));
    const pixels = [...this.photos];
    this.isExporting = true;
    this.onChange();
    let count = 0;
    let folder;
    let saving = Promise.resolve();
    try {
      const now = new Date();
      const pad = (n) => String(n).padStart(2, "0");
      const stamp = `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())} ${pad(now.getHours())}.${pad(now.getMinutes())}`;
      folder = await chooseFolder(`${seriesTitle} ${stamp}`);
      if (!folder) return;
      this.seriesProgress = 0;
      this.status = "Serie wird gerechnet …";
      this.onChange();
      const fail = (error) => { this.#exporter.stop(); throw error; };
      await this.#exporter.call(request, {
        pixels,
        onData: (name, buffer) => {
          saving = saving.then(async () => {
            await saveFile(await compressZip(buffer), name);
            count += 1;
          }).catch(fail);
          saving.catch(() => {}); // wird unten ausgewertet
        },
        onProgress: (done, total) => {
          this.seriesProgress = total ? done / total : 0;
          this.status = `Serie: ${done} von ${total} Stücken`;
          this.onChange();
        },
      });
      await saving;
      this.status = `Serie gespeichert: ${plural(count, "Datei", "Dateien")} in „${folder.name}“`;
      reveal(false);
    } catch (error) {
      const saveError = await saving.then(() => null, (e) => e);
      if (error instanceof EngineCancelled && !saveError) {
        this.status = `Serie abgebrochen: ${plural(count, "Datei", "Dateien")} in „${folder.name}“`;
        if (count) reveal(false);
      } else {
        this.status = "";
        this.onError(`Serien-Export fehlgeschlagen: ${(saveError ?? error).message}`);
      }
    } finally {
      this.#exporter.stop();
      this.isExporting = false;
      this.seriesProgress = null;
      this.onChange();
    }
  }

  cancelSeries() {
    this.#exporter.stop();
  }
}
