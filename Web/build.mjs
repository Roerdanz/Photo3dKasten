// Stellt die Oberfläche nach Web/dist zusammen: Quellen, Rechenkern (WebAssembly) und HEIC-Leser.
// Aufruf: node build.mjs <Pfad zu LithoWeb.wasm>
import { cpSync, copyFileSync, mkdirSync, rmSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = dirname(fileURLToPath(import.meta.url));
const wasm = process.argv[2] ?? join(root, "../LithoWeb/.build/release/LithoWeb.wasm");
const dist = join(root, "dist");
const heif = join(root, "node_modules/libheif-js");

rmSync(dist, { recursive: true, force: true });
cpSync(join(root, "src"), dist, { recursive: true });
copyFileSync(wasm, join(dist, "LithoWeb.wasm"));
copyFileSync(join(root, "../Photo3dKasten/Assets.xcassets/AppIcon.appiconset/icon_128x128.png"), join(dist, "icon.png"));
mkdirSync(join(dist, "libheif"));
copyFileSync(join(heif, "libheif-wasm/libheif-bundle.mjs"), join(dist, "libheif/libheif-bundle.mjs"));
copyFileSync(join(heif, "LICENSE"), join(dist, "libheif/LICENSE"));
