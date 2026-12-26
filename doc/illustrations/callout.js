// <call-out n="3" to="left">: a number and an arrow that ends at a control.
// `to` is where the arrow points: left, right, up or down. Place it with `style`.
// Every illustration uses this one, so all arrows look the same.
const ARROWS = {
  right: { box: "0 0 46 20", line: "M2 10h32", head: "M32 3l12 7-12 7z" },
  left: { box: "0 0 46 20", line: "M44 10H12", head: "M14 3L2 10l12 7z" },
  down: { box: "0 0 20 34", line: "M10 2v20", head: "M3 20l7 12 7-12z" },
  up: { box: "0 0 20 34", line: "M10 32V12", head: "M3 14L10 2l7 12z" },
};

customElements.define(
  "call-out",
  class extends HTMLElement {
    connectedCallback() {
      const { box, line, head } = ARROWS[this.getAttribute("to")];
      // The white copy underneath is the edge that separates it from any background.
      this.innerHTML = `<b>${this.getAttribute("n")}</b><svg viewBox="${box}">
        <path class="edge" d="${line}${head}"/><path class="line" d="${line}"/><path class="head" d="${head}"/></svg>`;
    }
  },
);
