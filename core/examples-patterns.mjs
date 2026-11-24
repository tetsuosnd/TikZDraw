import { newDocument, makeShape } from './document.mjs';
import { DEFAULT_PATTERN, PATTERN_PRESETS } from './patterns.mjs';
export function hatchExample(japanese = false) {
  const doc = newDocument();
  doc.name = japanese ? 'ハッチパターン' : 'Hatch patterns';
  const shapes = [
    [
      'rect',
      [
        { x: 10, y: 10 },
        { x: 50, y: 40 },
      ],
    ],
    [
      'circle',
      [
        { x: 80, y: 25 },
        { x: 95, y: 25 },
      ],
    ],
    [
      'ellipse',
      [
        { x: 110, y: 10 },
        { x: 150, y: 40 },
      ],
    ],
    [
      'polyline',
      [
        { x: 10, y: 90 },
        { x: 30, y: 60 },
        { x: 50, y: 90 },
        { x: 10, y: 90 },
      ],
    ],
    [
      'arc',
      [
        { x: 80, y: 85 },
        { x: 95, y: 85 },
      ],
    ],
    [
      'bezier',
      [
        { x: 110, y: 85 },
        { x: 110, y: 55 },
        { x: 150, y: 55 },
        { x: 150, y: 85 },
      ],
    ],
  ];
  const keys = Object.keys(PATTERN_PRESETS),
    labels = ['NE lines', 'NW lines', 'Vertical', 'Horizontal', 'Grid', 'Crosshatch'];
  shapes.forEach(([type, points], i) => {
    const preset = PATTERN_PRESETS[keys[i]],
      shape = makeShape(type, points, {
        pattern: {
          ...DEFAULT_PATTERN,
          kind: preset.kind,
          angle: preset.angle,
          color: i % 2 ? '#226b61' : '#263544',
        },
      });
    shape.id = `hatch-${i + 1}`;
    doc.elements.push(shape);
    const label = makeShape('text', [{ x: 30 + (i % 3) * 50, y: i < 3 ? 47 : 96 }]);
    label.id = `hatch-label-${i + 1}`;
    label.text = japanese ? preset.label : labels[i];
    label.fontSize = 10;
    doc.elements.push(label);
  });
  return doc;
}
