// Fenster: Vorschau, Knöpfe, Drag & Drop und Tastenkürzel.

import { formatNumber, segmented } from "./controls.js";
import { connectHost } from "./host.js";
import { Model, plural } from "./model.js";
import { buildPanel } from "./panel.js";
import { Viewer3D } from "./viewer3d.js";

const $ = (id) => document.getElementById(id);
const model = new Model();
const VIEWS = [
  { id: "photo", name: "Foto & Ausschnitt" },
  { id: "backlit", name: "Im Licht" },
  { id: "model", name: "3D-Modell" },
];

function showError(message) {
  const dialog = $("message");
  dialog.querySelector("p").textContent = message;
  if (!dialog.open) dialog.showModal();
}

// Vorschau

let viewer;

/** Zeigt die Lithophanie in warmweißem Licht. */
function drawBacklit({ backlit, backlitWidth: width, backlitHeight: height }) {
  const canvas = $("backlit");
  canvas.width = width;
  canvas.height = height;
  const gray = new Uint8Array(backlit);
  const image = new ImageData(width, height);
  for (let i = 0, p = 0; i < gray.length; i++, p += 4) {
    image.data[p] = gray[i];
    image.data[p + 1] = gray[i] * 0.9;
    image.data[p + 2] = gray[i] * 0.75;
    image.data[p + 3] = 255;
  }
  canvas.getContext("2d").putImageData(image, 0, 0);
}

function showPreview() {
  if (!model.preview) return;
  drawBacklit(model.preview);
  try {
    viewer ??= new Viewer3D($("model"));
    viewer.setMesh(model.preview);
  } catch (error) {
    console.error(error);
  }
}

function layoutCrop() {
  const photo = model.selectedPhoto;
  const view = $("view-photo");
  if (!photo || view.hidden) return;
  if ($("crop-image").src !== photo.url) $("crop-image").src = photo.url;
  const width = view.clientWidth - 32;
  const height = view.clientHeight - 32;
  const scale = Math.min(width / photo.width, height / photo.height);
  $("crop-frame").style.width = `${photo.width * scale}px`;
  $("crop-frame").style.height = `${photo.height * scale}px`;
  const r = model.cropRect;
  const percent = (v) => `${v * 100}%`;
  Object.assign($("crop-box").style,
    { left: percent(r.x), top: percent(r.y), width: percent(r.width), height: percent(r.height) });
}

function setUpCropDrag() {
  const frame = $("crop-frame");
  let start = null;
  frame.addEventListener("pointerdown", (e) => {
    frame.setPointerCapture(e.pointerId);
    const r = model.cropRect;
    start = { x: e.clientX, y: e.clientY,
      crop: { ...model.selectedPhoto.crop, centerX: r.x + r.width / 2, centerY: r.y + r.height / 2 } };
  });
  frame.addEventListener("pointermove", (e) => {
    if (!start) return;
    model.moveCrop(start.crop, (e.clientX - start.x) / frame.clientWidth, (e.clientY - start.y) / frame.clientHeight);
  });
  for (const type of ["pointerup", "pointercancel"]) frame.addEventListener(type, () => { start = null; });
}

// Fußzeile

function summary() {
  const { info, settings: s, photos } = model;
  if (!photos.length || !info) return "";
  const f = formatNumber;
  const parts = [];
  switch (s.shape) {
    case "flat":
      parts.push(`${f(info.widthMM)} × ${f(info.heightMM)} mm, ${f(s.minThicknessMM, 1)}–${f(info.totalThicknessMM, 1)} mm dick`);
      parts.push(model.meta.orientations.find((o) => o.id === s.orientation).name);
      break;
    case "cylinder":
      parts.push(`Ø ${f(info.sizeX)} mm außen, Ø ${f(s.cylinder.baseDiameterMM + s.cylinder.clearanceMM, 1)} mm innen, ${f(info.sizeZ)} mm hoch`);
      parts.push(model.seriesMode ? "1 Foto rundum je Lampe" : `${plural(photos.length, "Foto", "Fotos")} rundum`);
      break;
    case "box":
      parts.push(`${f(info.sizeX)} × ${f(info.sizeY)} × ${f(info.sizeZ)} mm`);
      parts.push(s.box.construction === "panels" ? "4 Platten + 4 Eckpfosten" : "ein Stück");
  }
  if (model.seriesMode) parts.push(`Serie: ${plural(photos.length, "Foto", "Fotos")}`);
  return parts.join("  ·  ");
}

const CAPTIONS = {
  flat: "",
  cylinder: "Abgewickelt: So sieht der Schirm rundum aus (Naht links und rechts).",
  box: "Abgewickelt: vorne, rechts, hinten, links.",
};

let panel;
let views;

function sync() {
  const hasPhotos = model.photos.length > 0;
  panel?.sync();
  views?.sync();
  $("views").hidden = !hasPhotos;
  $("placeholder").hidden = hasPhotos;
  for (const { id } of VIEWS) $(`view-${id}`).hidden = !hasPhotos || model.view !== id;
  $("caption").textContent = CAPTIONS[model.settings.shape];
  $("busy").hidden = !model.isUpdating;
  $("summary").textContent = summary();
  $("status").textContent = model.status;
  $("progress").hidden = $("cancel").hidden = model.seriesProgress === null;
  $("progress").value = model.seriesProgress ?? 0;
  $("export").disabled = $("export-stl").disabled = !model.canExport;
  $("export").textContent = model.seriesMode ? "Serie exportieren …" : "3MF exportieren …";
  $("export-stl").hidden = model.seriesMode;
  layoutCrop();
}

// Eingaben

function setUpInput() {
  const input = $("file-input");
  const openPhotos = () => input.click();
  $("open").addEventListener("click", openPhotos);
  input.addEventListener("change", async () => {
    const files = [...input.files];
    input.value = "";
    await model.addFiles(files);
  });
  $("export").addEventListener("click", () => model.export("3mf"));
  $("export-stl").addEventListener("click", () => model.export("stl"));
  $("cancel").addEventListener("click", () => model.cancelSeries());

  addEventListener("keydown", (e) => {
    if (!e.ctrlKey && !e.metaKey) return;
    if (e.key === "o") openPhotos();
    else if (e.key === "e") document.activeElement.blur(), model.export("3mf");
    else return;
    e.preventDefault();
  });

  let depth = 0;
  const highlight = (on) => $("stage").classList.toggle("dropping", on);
  addEventListener("dragenter", (e) => { e.preventDefault(); highlight(++depth > 0); });
  addEventListener("dragleave", () => { highlight(--depth > 0); });
  addEventListener("dragover", (e) => e.preventDefault());
  addEventListener("drop", (e) => {
    e.preventDefault();
    depth = 0;
    highlight(false);
    if (e.dataTransfer.files.length) model.addFiles([...e.dataTransfer.files]);
  });
  new ResizeObserver(layoutCrop).observe($("stage"));
}

try {
  model.onError = showError;
  await connectHost();
  await model.start();
  panel = buildPanel($("panel"), model);
  views = segmented("Ansicht", VIEWS, () => model.view, (id) => { model.view = id; sync(); }, $("views"));
  setUpCropDrag();
  setUpInput();
  model.onChange = sync;
  model.onPreview = showPreview;
  sync();
  document.body.dataset.ready = "true";
  if (new URLSearchParams(location.search).has("selbsttest")) {
    (await import("./selftest.js")).run(model);
  }
} catch (error) {
  console.error(error);
  showError(`Die App konnte nicht starten: ${error.message}`);
}
