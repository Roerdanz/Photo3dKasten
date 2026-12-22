// Selbsttest für die automatische Prüfung unter Windows: Photo3dKasten.exe --selbsttest <Ordner>
// Lädt ein gezeichnetes Foto und exportiert flach (3MF und STL), eine Lampe mit Sockel und eine Serie.

function testPhoto(width, height) {
  const canvas = new OffscreenCanvas(width, height);
  const context = canvas.getContext("2d");
  const sky = context.createLinearGradient(0, 0, width, height);
  sky.addColorStop(0, "#fff");
  sky.addColorStop(1, "#234");
  context.fillStyle = sky;
  context.fillRect(0, 0, width, height);
  context.fillStyle = "#c63";
  context.beginPath();
  context.arc(width * 0.4, height * 0.5, Math.min(width, height) * 0.3, 0, 7);
  context.fill();
  return canvas.convertToBlob({ type: "image/jpeg" });
}

const idle = async (model) => {
  do await new Promise((resolve) => setTimeout(resolve, 100)); while (model.isUpdating);
};

export async function run(model) {
  const errors = [];
  model.onError = (message) => errors.push(message);
  const check = (condition, message) => { if (!condition) errors.push(message); };
  const send = (message) => window.chrome?.webview?.postMessage(message);
  try {
    await model.addFiles([
      new File([await testPhoto(800, 600)], "Test quer äöü.jpg"),
      new File([await testPhoto(600, 800)], "Test hoch.jpg"),
    ]);
    await idle(model);
    check(model.preview?.triangles.byteLength > 0, "Keine 3D-Vorschau");

    await model.export("3mf");
    check(model.status.startsWith("Gespeichert"), `3MF: ${model.status}`);
    await model.export("stl");
    check(model.status.startsWith("Gespeichert"), `STL: ${model.status}`);

    model.settings.shape = "box";
    model.settings.lamp.generateBase = true;
    model.settings.lamp.lightSource = "e14";
    model.view = "model";
    model.changed({ now: true });
    await idle(model);
    await model.export("3mf");
    check(model.status.startsWith("Gespeichert"), `Lampe: ${model.status}`);

    model.settings.shape = "flat";
    model.seriesMode = true;
    model.seriesOptions.layout = "onePerFile";
    model.changed({ now: true });
    await idle(model);
    await model.export("3mf");
    check(model.status.startsWith("Serie gespeichert: 2 Dateien"), `Serie: ${model.status}`);

    model.seriesMode = false;
    model.settings.shape = "box";
    model.changed({ now: true });
    await idle(model);
  } catch (error) {
    errors.push(String(error?.stack ?? error));
  }
  document.body.dataset.selftest = errors.length ? errors.join("\n") : "ok";
  send({ type: "selftest", errors });
}
