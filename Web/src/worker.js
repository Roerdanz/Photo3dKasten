// Führt den Rechenkern (LithoCore als WebAssembly) abseits der Oberfläche aus.

let exports;
let currentID = 0;
let reply = null;
const decoder = new TextDecoder();
const encoder = new TextEncoder();

// Zeiger sind vorzeichenlose 32-Bit-Werte, JavaScript bekommt sie vorzeichenbehaftet.
const bytesAt = (pointer, length) => new Uint8Array(exports.memory.buffer, pointer >>> 0, length >>> 0);
const textAt = (pointer, length) => decoder.decode(bytesAt(pointer, length));

const host = {
  result(pointer, length) {
    reply = JSON.parse(textAt(pointer, length));
  },
  emit(namePointer, nameLength, pointer, length) {
    const data = bytesAt(pointer, length).slice().buffer;
    postMessage({ type: "data", id: currentID, name: textAt(namePointer, nameLength), data }, [data]);
  },
  progress(done, total) {
    postMessage({ type: "progress", id: currentID, done, total });
  },
};

// Kleinster WASI-Unterbau: Uhr, Zufall und Fehlerausgabe. Dateien braucht der Kern nicht.
const WASI_BADF = 8;
const WASI_NOSYS = 52;
const CLOCK_REALTIME = 0;
const wasi = {
  clock_res_get(_clock, out) {
    new DataView(exports.memory.buffer).setBigUint64(out >>> 0, 1000n, true);
    return 0;
  },
  clock_time_get(clock, _precision, out) {
    const milliseconds = clock === CLOCK_REALTIME ? Date.now() : performance.now();
    new DataView(exports.memory.buffer).setBigUint64(out >>> 0, BigInt(Math.round(milliseconds * 1e6)), true);
    return 0;
  },
  random_get(pointer, length) {
    for (let i = 0; i < length; i += 65536) {
      crypto.getRandomValues(bytesAt(pointer + i, Math.min(65536, length - i)));
    }
    return 0;
  },
  environ_sizes_get(count, size) {
    const view = new DataView(exports.memory.buffer);
    view.setUint32(count >>> 0, 0, true);
    view.setUint32(size >>> 0, 0, true);
    return 0;
  },
  environ_get: () => 0,
  fd_prestat_get: () => WASI_BADF,
  fd_write(_fd, vectors, count, written) {
    const view = new DataView(exports.memory.buffer);
    let total = 0;
    let text = "";
    for (let i = 0; i < count; i++) {
      const pointer = view.getUint32((vectors >>> 0) + 8 * i, true);
      const length = view.getUint32((vectors >>> 0) + 8 * i + 4, true);
      text += textAt(pointer, length);
      total += length;
    }
    view.setUint32(written >>> 0, total, true);
    console.error(text);
    return 0;
  },
  proc_exit(code) {
    throw new Error(`Rechenkern beendet (${code})`);
  },
};

function start(module) {
  const imports = { host, wasi_snapshot_preview1: {} };
  for (const { module: from, name } of WebAssembly.Module.imports(module)) {
    if (from === "wasi_snapshot_preview1") {
      imports[from][name] = wasi[name] ?? (() => WASI_NOSYS);
    }
  }
  exports = new WebAssembly.Instance(module, imports).exports;
  exports._initialize();
}

function withBytes(bytes, action) {
  const pointer = exports.litho_alloc(bytes.length);
  bytesAt(pointer, bytes.length).set(bytes);
  try {
    action(pointer);
  } finally {
    exports.litho_free(pointer);
  }
}

onmessage = ({ data: message }) => {
  currentID = message.id;
  try {
    switch (message.type) {
      case "start":
        start(message.module);
        break;
      case "photo":
        withBytes(message.gray, (p) => exports.litho_set_photo(message.photoID, message.width, message.height, p));
        break;
      case "remove-photo":
        exports.litho_remove_photo(message.photoID);
        break;
      case "call": {
        reply = null;
        const json = encoder.encode(JSON.stringify(message.request));
        withBytes(json, (p) => exports.litho_call(p, json.length));
        if (!reply) throw new Error("Der Rechenkern hat nicht geantwortet.");
        postMessage({ type: "reply", id: message.id, reply });
        break;
      }
    }
  } catch (error) {
    // Nach einem Absturz (z. B. zu wenig Speicher) ist die Instanz unbrauchbar.
    console.error(error);
    postMessage({ type: "crash", id: message.id, message: String(error?.message ?? error) });
  }
};
