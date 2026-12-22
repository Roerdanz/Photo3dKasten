// Bausteine der Einstellungsspalte. Jeder Baustein liefert ein Element mit `sync()`,
// das ihn an den aktuellen Zustand anpasst.

export function element(tag, attributes = {}, ...children) {
  const node = document.createElement(tag);
  for (const [key, value] of Object.entries(attributes)) {
    if (key.startsWith("on")) node.addEventListener(key.slice(2), value);
    else if (key in node && key !== "list") node[key] = value;
    else node.setAttribute(key, value);
  }
  node.append(...children);
  return node;
}

export const formatNumber = (value, digits = 0) =>
  value.toLocaleString("de-DE", { minimumFractionDigits: digits, maximumFractionDigits: digits });

const resolve = (value) => (typeof value === "function" ? value() : value);

function withSync(node, sync) {
  node.sync = sync;
  return node;
}

/** Zeigt den Baustein nur, wenn `condition` gilt. */
export function when(condition, node) {
  const inner = node.sync;
  node.sync = () => {
    node.hidden = !condition();
    if (!node.hidden) inner?.();
  };
  return node;
}

export function container(node, children) {
  node.append(...children);
  return withSync(node, () => children.forEach((c) => c.sync?.()));
}

/** Abschnitt mit Überschrift, Karte und optionaler Erklärung. */
export function group(title, children, note) {
  const heading = element("h2");
  const card = container(element("div", { className: "card" }), children);
  const footer = element("p", { className: "note" });
  return withSync(element("section", { className: "group" }, heading, card, footer), () => {
    heading.textContent = resolve(title) ?? "";
    heading.hidden = !heading.textContent;
    card.sync();
    footer.textContent = resolve(note) ?? "";
    footer.hidden = !footer.textContent;
  });
}

export function text(content, className = "note") {
  const node = element("p", { className });
  return withSync(node, () => { node.textContent = resolve(content); });
}

export function readout(title, value) {
  const output = element("span", { className: "value" });
  return withSync(element("div", { className: "row" }, element("span", {}, title), output),
    () => { output.textContent = value(); });
}

export function button(title, action, enabled = () => true) {
  const node = element("button", { type: "button", textContent: title, onclick: action });
  return withSync(element("div", { className: "row" }, node), () => { node.disabled = !enabled(); });
}

export function toggle(title, get, set) {
  const input = element("input", { type: "checkbox", onchange: () => set(input.checked) });
  return withSync(element("label", { className: "row" }, element("span", {}, title), input),
    () => { input.checked = get(); });
}

function numberInput(range, step, get, set) {
  const [min, max] = range;
  const input = element("input", {
    type: "number", min, max, step,
    onchange: () => {
      const value = input.valueAsNumber;
      if (Number.isFinite(value)) set(Math.min(max, Math.max(min, value)));
      else input.value = get();
    },
  });
  return input;
}

const rounded = (value) => Math.round(value * 1000) / 1000;

export function number(title, range, step, unit, get, set, enabled = () => true) {
  const input = numberInput(range, step, get, set);
  const label = element("span");
  return withSync(
    element("label", { className: "row" }, label,
      element("span", { className: "field" }, input, element("span", { className: "unit" }, unit))),
    () => {
      label.textContent = resolve(title);
      input.disabled = !enabled();
      // Nicht überschreiben, während jemand tippt
      if (document.activeElement !== input || input.valueAsNumber !== rounded(get())) input.value = rounded(get());
    });
}

export function slider(title, [min, max], step, unit, digits, get, set, enabled = () => true) {
  const output = element("span", { className: "value" });
  const input = element("input", { type: "range", min, max, step, oninput: () => set(input.valueAsNumber) });
  return withSync(
    element("label", { className: "slider" },
      element("span", { className: "row" }, element("span", {}, title), output), input),
    () => {
      input.disabled = !enabled();
      input.value = get();
      output.textContent = `${formatNumber(get(), digits)} ${unit}`.trim();
    });
}

/** Auswahlliste; `options` sind {id, name}. */
export function choice(title, options, get, set) {
  const select = element("select", { onchange: () => set(options[select.selectedIndex].id) },
    ...options.map((o) => element("option", {}, o.name)));
  const label = element("span");
  return withSync(element("label", { className: "row" }, label, select), () => {
    label.textContent = resolve(title);
    select.selectedIndex = options.findIndex((o) => o.id === get());
  });
}

/** Umschalter mit nebeneinanderliegenden Knöpfen. */
export function segmented(label, options, get, set, node = element("div", { className: "segmented", role: "radiogroup" })) {
  node.setAttribute("aria-label", label);
  const buttons = options.map((o) =>
    element("button", { type: "button", role: "radio", textContent: o.name, onclick: () => set(o.id) }));
  node.append(...buttons);
  return withSync(node, () => {
    options.forEach((o, i) => buttons[i].setAttribute("aria-checked", String(o.id === get())));
  });
}

export function disclosure(title, children) {
  const node = element("details", {}, element("summary", {}, title));
  return container(node, children);
}

/** Baustein, dessen Inhalt bei jeder Änderung neu aufgebaut wird (für Listen). */
export function dynamic(build) {
  const node = element("div");
  return withSync(node, () => node.replaceChildren(...build()));
}
