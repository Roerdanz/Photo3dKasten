// Komprimiert eine unkomprimierte ZIP-Datei (so liefert der Kern 3MF-Dateien) mit dem Deflate des Browsers.

const LOCAL = 0x04034b50;
const DIRECTORY = 0x02014b50;
const END = 0x06054b50;

async function deflate(bytes) {
  const stream = new Blob([bytes]).stream().pipeThrough(new CompressionStream("deflate-raw"));
  return new Uint8Array(await new Response(stream).arrayBuffer());
}

/** @param {ArrayBuffer} buffer ZIP ohne Kommentar und ZIP64 @returns {Promise<Blob>} */
export async function compressZip(buffer) {
  const view = new DataView(buffer);
  const end = buffer.byteLength - 22;
  if (end < 0 || view.getUint32(end, true) !== END) throw new Error("Unerwarteter Aufbau der 3MF-Datei");
  const count = view.getUint16(end + 10, true);
  const parts = [];
  const directory = [];
  let position = view.getUint32(end + 16, true);
  let offset = 0;

  for (let i = 0; i < count; i++) {
    if (view.getUint32(position, true) !== DIRECTORY) throw new Error("Unerwarteter Aufbau der 3MF-Datei");
    const nameLength = view.getUint16(position + 28, true);
    const entryLength = 46 + nameLength + view.getUint16(position + 30, true) + view.getUint16(position + 32, true);
    const entry = new Uint8Array(buffer.slice(position, position + entryLength));
    const entryView = new DataView(entry.buffer);
    const localStart = entryView.getUint32(42, true);
    if (view.getUint32(localStart, true) !== LOCAL) throw new Error("Unerwarteter Aufbau der 3MF-Datei");
    const localLength = 30 + view.getUint16(localStart + 26, true) + view.getUint16(localStart + 28, true);
    const local = new Uint8Array(buffer.slice(localStart, localStart + localLength));
    const localView = new DataView(local.buffer);

    let data = new Uint8Array(buffer, localStart + localLength, entryView.getUint32(20, true));
    if (entryView.getUint16(10, true) === 0) {
      const packed = await deflate(data);
      if (packed.length < data.length) {
        data = packed;
        entryView.setUint16(10, 8, true);
        entryView.setUint32(20, data.length, true);
        localView.setUint16(8, 8, true);
        localView.setUint32(18, data.length, true);
      }
    }
    entryView.setUint32(42, offset, true);
    parts.push(local, data);
    directory.push(entry);
    offset += local.length + data.length;
    position += entryLength;
  }

  const tail = new Uint8Array(buffer.slice(end));
  const tailView = new DataView(tail.buffer);
  tailView.setUint32(12, directory.reduce((sum, e) => sum + e.length, 0), true);
  tailView.setUint32(16, offset, true);
  return new Blob([...parts, ...directory, tail], { type: "application/octet-stream" });
}
