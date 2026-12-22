// Speichern von Dateien: in der Windows-App über deren Dialoge, sonst als normaler Browser-Download.

const webview = window.chrome?.webview;
const waiting = new Map();
export const hostInfo = { isApp: Boolean(webview), hasPrusaSlicer: false };

webview?.addEventListener("message", ({ data }) => {
  waiting.get(data.type)?.(data);
  waiting.delete(data.type);
});

function ask(message, answerType) {
  return new Promise((resolve) => {
    waiting.set(answerType, resolve);
    webview.postMessage(message);
  });
}

function download(blob, name) {
  const link = document.createElement("a");
  link.href = URL.createObjectURL(blob);
  link.download = name;
  link.click();
  setTimeout(() => URL.revokeObjectURL(link.href), 60_000);
}

export async function connectHost() {
  if (webview) Object.assign(hostInfo, await ask({ type: "hello" }, "hello"));
}

/** Fragt nach dem Speicherort einer Datei. `null` = abgebrochen. */
export async function chooseFile(name) {
  if (!webview) return { name };
  const answer = await ask({ type: "choose-file", name }, "target");
  return answer.ok ? answer : null;
}

/** Fragt nach dem Ordner für eine Serie; darin wird ein neuer Unterordner angelegt. */
export async function chooseFolder(name) {
  if (!webview) return { name };
  const answer = await ask({ type: "choose-folder", name }, "target");
  return answer.ok ? answer : null;
}

/** Speichert eine Datei am gewählten Ort. */
export async function saveFile(blob, name) {
  if (!webview) return download(blob, name);
  await ask({ type: "next-file", name }, "ready");
  const saved = new Promise((resolve) => waiting.set("saved", resolve));
  download(blob, name);
  const answer = await saved;
  if (!answer.ok) throw new Error(answer.message);
}

/** Zeigt das Ergebnis: in PrusaSlicer oder im Explorer. */
export function reveal(openInPrusaSlicer) {
  webview?.postMessage({ type: "reveal", slicer: Boolean(openInPrusaSlicer) });
}
