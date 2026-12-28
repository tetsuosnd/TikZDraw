// Development-only baseline from the Electron v0.3 model. Native runtime and tests use no JavaScript.
import { mkdir, writeFile } from 'node:fs/promises';
import {
  newDocument,
  makeShape,
  serializeDocument,
  exportTikz,
  exportTex,
} from '../../core/document.mjs';
import { PARTICLES, COMPONENTS, VERTICES } from '../../core/specials.mjs';
const doc = newDocument();
doc.name = 'Native compatibility catalog';
doc.page = { width: 200, height: 200, grid: 5 };
const a = { x: 20, y: 20 },
  b = { x: 60, y: 40 };
function add(type, points, extra = {}, style = {}) {
  const e = Object.assign(makeShape(type, points, style), extra);
  e.id = 'catalog-' + doc.elements.length;
  doc.elements.push(e);
}
for (const type of ['line', 'rect', 'circle', 'ellipse', 'arc', 'bezier', 'polyline']) {
  const points =
    type === 'bezier'
      ? [a, { x: 30, y: 50 }, { x: 50, y: 10 }, b]
      : type === 'polyline'
        ? [a, b, { x: 80, y: 50 }]
        : [a, b];
  add(type, points, type === 'arc' ? { startAngle: -75, endAngle: 210 } : {}, {
    stroke: '#cc4455',
    width: 1.2,
    dash: 'dashed',
    arrow: 'both',
    fill: type === 'line' ? 'none' : '#eff7f5',
  });
  if (type !== 'line')
    add(
      type,
      points,
      {},
      {
        pattern: {
          kind: type === 'bezier' ? 'hatch' : 'lines',
          angle: -27,
          distance: 3.2,
          width: 0.7,
          color: '#226b61',
        },
      },
    );
}
add('text', [a], { text: '50% & A_B {x} \\ path\nline 2', anchor: 'east', fontSize: 16 });
add('text', [b], { text: '\\frac{a_1}{b^{2}}', math: true, anchor: 'west' });
for (const particle of Object.keys(PARTICLES))
  add(
    'feynman',
    [a, { x: 20, y: 65 }, { x: 60, y: 65 }, b],
    {
      particle,
      label: '\\bar{f}',
      labelSide: 'right',
      momentum: 'k-q',
      momentumSide: 'left',
      momentumReverse: true,
    },
    { stroke: '#226b61', width: 1.2 },
  );
for (const vertexStyle of Object.keys(VERTICES))
  add('vertex', [a], { vertexStyle, size: 3, label: 'v' });
for (const component of Object.keys(COMPONENTS))
  add('circuit', [a, b], {
    component,
    standard: 'european',
    label: 'R_1',
    voltage: 'U',
    current: 'I',
    invert: true,
    labelSide: 'right',
    terminals: 'o-*',
    size: 14,
  });
for (const rotation of [0, 90, 180, 270]) add('ground', [a], { rotation });
for (const open of [false, true]) add('junction', [b], { open, size: 2.5 });
const out = new URL('../Tests/TikZDrawCoreTests/Fixtures/', import.meta.url);
await mkdir(out, { recursive: true });
for (const [ext, data] of [
  ['tikzdraw', serializeDocument(doc)],
  ['tikz', exportTikz(doc)],
  ['tex', exportTex(doc)],
])
  await writeFile(new URL('catalog.' + ext, out), data);
console.log(`${doc.elements.length} native compatibility fixture elements`);
