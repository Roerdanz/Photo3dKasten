// Zugriff auf den Rechenkern im Web Worker.

let modulePromise;

function loadModule() {
  modulePromise ??= fetch("LithoWeb.wasm").then(async (response) => {
    if (!response.ok) throw new Error(`LithoWeb.wasm: HTTP ${response.status}`);
    return WebAssembly.compile(await response.arrayBuffer());
  });
  return modulePromise;
}

export class EngineCancelled extends Error {}

export class Engine {
  #worker = null;
  #calls = new Map();
  #nextID = 1;
  #sentPhotos = new Set();

  async #start() {
    const module = await loadModule();
    if (this.#worker) return;
    const worker = new Worker("worker.js");
    worker.onmessage = ({ data }) => this.#receive(data);
    worker.onerror = (event) => this.#fail(new Error(event.message || "Der Rechenkern konnte nicht starten."));
    worker.postMessage({ type: "start", id: 0, module });
    this.#worker = worker;
  }

  #receive(message) {
    if (message.type === "crash") {
      this.#fail(new Error(message.message));
      return;
    }
    const call = this.#calls.get(message.id);
    if (!call) return;
    switch (message.type) {
      case "data":
        call.onData?.(message.name, message.data);
        break;
      case "progress":
        call.onProgress?.(message.done, message.total);
        break;
      case "reply":
        this.#calls.delete(message.id);
        if (message.reply.error) call.reject(new Error(message.reply.error));
        else call.resolve(message.reply);
    }
  }

  #fail(error) {
    this.#worker?.terminate();
    this.#worker = null;
    this.#sentPhotos.clear();
    const calls = [...this.#calls.values()];
    this.#calls.clear();
    for (const call of calls) call.reject(error);
  }

  /** Bricht alles Laufende sofort ab und gibt den Speicher frei. */
  stop() {
    this.#fail(new EngineCancelled("Abgebrochen"));
  }

  /** Überträgt nur Fotos, die der Worker noch nicht kennt, und vergisst entfernte. */
  #syncPhotos(photos) {
    const wanted = new Set(photos.map((p) => p.id));
    for (const id of this.#sentPhotos) {
      if (wanted.has(id)) continue;
      this.#worker.postMessage({ type: "remove-photo", id: 0, photoID: id });
      this.#sentPhotos.delete(id);
    }
    for (const p of photos) {
      if (this.#sentPhotos.has(p.id)) continue;
      this.#worker.postMessage({ type: "photo", id: 0, photoID: p.id, width: p.width, height: p.height, gray: p.gray });
      this.#sentPhotos.add(p.id);
    }
  }

  /**
   * @param request Anfrage wie in LithoWeb/Requests.swift
   * @param options.pixels Fotos, deren Pixel gebraucht werden (`null` = keine)
   */
  async call(request, { pixels = null, onData, onProgress } = {}) {
    await this.#start();
    if (pixels) this.#syncPhotos(pixels);
    const id = this.#nextID++;
    return new Promise((resolve, reject) => {
      this.#calls.set(id, { resolve, reject, onData, onProgress });
      this.#worker.postMessage({ type: "call", id, request });
    });
  }
}
