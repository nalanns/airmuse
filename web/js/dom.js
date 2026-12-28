export const $ = id => document.getElementById(id);

export function el(tag, props = {}, ...children) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...children.filter(child => child !== null && child !== undefined));
  return node;
}

export function show(id) {
  for (const view of document.querySelectorAll("main > section")) view.hidden = view.id !== id;
}

export function rankingRow(rank, name, points, mine = false, away = false) {
  const row = el("li", { className: `row${mine ? " mine" : ""}${away ? " away" : ""}` },
    el("span", { className: "rank", textContent: rank }),
    el("span", { className: "name", textContent: name }),
    el("span", { className: "points", textContent: points }));
  return row;
}
