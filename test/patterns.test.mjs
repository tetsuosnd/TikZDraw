import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import {
  newDocument,
  makeShape,
  parseDocument,
  serializeDocument,
  exportTex,
  exportTikz,
} from '../core/document.mjs';
import { importTex } from '../core/import-tex.mjs';
import { DEFAULT_PATTERN, requiredLibraries } from '../core/patterns.mjs';
import { hatchExample } from '../core/examples-patterns.mjs';
test('old project files keep ordinary fills and require no patterns library', async () => {
  const doc = parseDocument(
    await readFile(new URL('../examples/circle-tangent.tikzdraw', import.meta.url), 'utf8'),
  );
  assert.ok(doc.elements.every((e) => e.style.pattern === undefined));
  assert.deepEqual(requiredLibraries(doc), ['arrows.meta']);
  assert.doesNotMatch(exportTex(doc), /patterns.meta/);
  assert.equal(doc.elements.find((e) => e.type === 'circle').style.fill, '#eff7f5');
});
test('new shapes own independent copies of nested pattern settings', () => {
  const style = { pattern: { ...DEFAULT_PATTERN } },
    points = [
      { x: 10, y: 10 },
      { x: 50, y: 30 },
    ];
  const a = makeShape('rect', points, style),
    b = makeShape('rect', points, style);
  a.style.pattern.angle = -45;
  assert.equal(b.style.pattern.angle, 45);
  assert.equal(style.pattern.angle, 45);
});
test('all presets and fillable geometries survive JSON and TeX source round trips', () => {
  const doc = hatchExample();
  assert.deepEqual(parseDocument(serializeDocument(doc)), doc);
  for (const source of [exportTikz(doc), exportTex(doc)])
    assert.equal(exportTikz(importTex(source)), exportTikz(doc));
});
test('physical hatch spacing, width, angle and color are emitted separately from outlines', () => {
  const doc = newDocument();
  doc.elements.push(
    makeShape(
      'rect',
      [
        { x: 10, y: 10 },
        { x: 50, y: 40 },
      ],
      {
        stroke: '#226b61',
        width: 1.2,
        pattern: { ...DEFAULT_PATTERN, color: '#cc4455', angle: -30, distance: 3, width: 0.6 },
      },
    ),
  );
  const tex = exportTex(doc);
  assert.match(tex, /arrows.meta,patterns.meta/);
  assert.ok(
    tex.includes('pattern={Lines[angle=-30,distance=3mm,line width=0.6pt]},pattern color=td1'),
  );
  assert.ok(tex.includes('line width=1.2pt'));
  assert.ok(tex.includes('{CC4455}'));
});
test('changing pattern options in TeX changes the actual imported style', () => {
  const doc = hatchExample();
  const changed = exportTex(doc).replace(
    'angle=45,distance=2mm,line width=0.4pt',
    'angle=27,distance=3.2mm,line width=0.7pt',
  );
  const p = importTex(changed).elements[0].style.pattern;
  assert.equal(p.angle, 27);
  assert.equal(p.distance, 3.2);
  assert.equal(p.width, 0.7);
});
test('invalid pattern fields fail validation rather than silently changing the fill', () => {
  for (const mutate of [
    (p) => (p.kind = 'execute'),
    (p) => (p.color = 'red'),
    (p) => (p.angle = 181),
    (p) => (p.angle = NaN),
    (p) => (p.distance = 0),
    (p) => (p.width = -1),
  ]) {
    const doc = hatchExample();
    mutate(doc.elements[0].style.pattern);
    assert.throws(() => serializeDocument(doc));
  }
  const doc = hatchExample();
  doc.elements[0].style.pattern = null;
  assert.throws(() => serializeDocument(doc));
});
test('source import rejects unsupported pattern names and options', () => {
  const source = exportTikz(hatchExample());
  for (const bad of [
    source.replace('Lines[', 'Stars['),
    source.replace('distance=2mm', 'xshift=2mm'),
    source.replace('distance=2mm', 'distance=0mm'),
  ])
    assert.throws(() => importTex(bad));
});
test('unit-bearing hand-written pattern options and default pattern colors are interpreted', () => {
  const doc = importTex(
    '\\begin{tikzpicture}\\draw[color=blue,pattern={Hatch[angle=45,distance=0.2cm,line width=1pt]}] (0,0) rectangle (3,2);\\end{tikzpicture}',
  );
  assert.deepEqual(doc.elements[0].style.pattern, {
    ...DEFAULT_PATTERN,
    kind: 'hatch',
    color: '#0000ff',
    angle: 45,
    distance: 2,
    width: 1,
  });
});
test('pattern data is sanitized and removing it restores an ordinary fill', () => {
  const doc = hatchExample();
  doc.elements[0].style.pattern.unexpected = 'ignored';
  const loaded = parseDocument(serializeDocument(doc));
  assert.equal(loaded.elements[0].style.pattern.unexpected, undefined);
  loaded.elements = loaded.elements.slice(0, 1);
  delete loaded.elements[0].style.pattern;
  loaded.elements[0].style.fill = '#cc4455';
  assert.doesNotMatch(exportTex(loaded), /patterns.meta|pattern=/);
  assert.match(exportTex(loaded), /fill=td1/);
});
