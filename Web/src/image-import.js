// Lädt Fotos (inklusive Kamera-Drehung und HEIC vom iPhone) und rechnet sie in Graustufen um.

/** Größere Fotos werden beim Laden verkleinert, wie in der Mac-App. */
const MAX_PIXELS = 3000;
const DISPLAY_PIXELS = 1600;
const HEIF_BRANDS = ["heic", "heix", "hevc", "hevx", "heim", "heis", "mif1", "msf1"];

async function isHEIF(blob) {
  const head = new TextDecoder("latin1").decode(await blob.slice(0, 12).arrayBuffer());
  return head.slice(4, 8) === "ftyp" && HEIF_BRANDS.includes(head.slice(8, 12));
}

let heifPromise;

async function decodeHEIF(blob) {
  heifPromise ??= import("./libheif/libheif-bundle.mjs").then((m) => m.default());
  const heif = await heifPromise;
  const images = new heif.HeifDecoder().decode(new Uint8Array(await blob.arrayBuffer()));
  if (!images.length) throw new Error("HEIC-Datei ohne Bild");
  const image = images[0];
  const pixels = new ImageData(image.get_width(), image.get_height());
  await new Promise((resolve, reject) => {
    image.display(pixels, (result) => (result ? resolve() : reject(new Error("HEIC nicht lesbar"))));
  });
  for (const i of images) i.free();
  return createImageBitmap(pixels);
}

function draw(source, limit) {
  const scale = Math.min(1, limit / Math.max(source.width, source.height));
  const canvas = document.createElement("canvas");
  canvas.width = Math.max(1, Math.round(source.width * scale));
  canvas.height = Math.max(1, Math.round(source.height * scale));
  const context = canvas.getContext("2d", { willReadFrequently: true });
  context.fillStyle = "#fff"; // transparente Bereiche werden weiß
  context.fillRect(0, 0, canvas.width, canvas.height);
  context.imageSmoothingQuality = "high";
  context.drawImage(source, 0, 0, canvas.width, canvas.height);
  return { canvas, context };
}

export async function importPhoto(blob) {
  const bitmap = (await isHEIF(blob)) ? await decodeHEIF(blob) : await createImageBitmap(blob);
  const { canvas, context } = draw(bitmap, MAX_PIXELS);
  bitmap.close();
  const { width, height } = canvas;
  const rgba = context.getImageData(0, 0, width, height).data;
  const gray = new Uint8Array(width * height);
  for (let i = 0, p = 0; i < gray.length; i++, p += 4) {
    gray[i] = Math.round(0.299 * rgba[p] + 0.587 * rgba[p + 1] + 0.114 * rgba[p + 2]);
  }
  const display = await new Promise((resolve) => draw(canvas, DISPLAY_PIXELS).canvas.toBlob(resolve, "image/jpeg", 0.9));
  return { width, height, gray, url: URL.createObjectURL(display) };
}
