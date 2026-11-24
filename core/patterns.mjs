// Physical dimensions follow PGF patterns.meta (Lines / Hatch).
export const FILLABLE_TYPES = ['rect', 'circle', 'ellipse', 'polyline', 'arc', 'bezier'];
export const isFillable = (type) => FILLABLE_TYPES.includes(type);
export const DEFAULT_PATTERN = {
  kind: 'lines',
  color: '#263544',
  angle: 45,
  distance: 2,
  width: 0.4,
};
export const PATTERN_PRESETS = {
  northeast: { label: '右上がり斜線', kind: 'lines', angle: 45 },
  northwest: { label: '右下がり斜線', kind: 'lines', angle: -45 },
  vertical: { label: '縦線', kind: 'lines', angle: 90 },
  horizontal: { label: '横線', kind: 'lines', angle: 0 },
  grid: { label: '格子', kind: 'hatch', angle: 0 },
  crosshatch: { label: '交差ハッチ', kind: 'hatch', angle: 45 },
};
export function patternPreset(p) {
  return (
    Object.keys(PATTERN_PRESETS).find(
      (k) => PATTERN_PRESETS[k].kind === p.kind && PATTERN_PRESETS[k].angle === p.angle,
    ) || `${p.kind}-custom`
  );
}
export function validatePattern(p, check, finite) {
  check(
    p &&
      typeof p === 'object' &&
      ['lines', 'hatch'].includes(p.kind) &&
      typeof p.color === 'string' &&
      /^#[\da-f]{6}$/i.test(p.color) &&
      finite(p.angle, -180, 180) &&
      finite(p.distance, 0.2, 50) &&
      finite(p.width, 0.05, 5),
    'ハッチの種類・色・角度・間隔・線幅が不正です。',
  );
}
export const copyPattern = (p) => ({
  kind: p.kind,
  color: p.color,
  angle: p.angle,
  distance: p.distance,
  width: p.width,
});
export const patternId = (p) =>
  `fill-${p.kind}-${p.color.slice(1)}-${p.angle}-${p.distance}-${p.width}`.replaceAll('.', 'd');
export function patternTikz(p, name, num) {
  return `pattern={${p.kind === 'lines' ? 'Lines' : 'Hatch'}[angle=${num(p.angle)},distance=${num(p.distance)}mm,line width=${num(p.width)}pt]},pattern color=${name(p.color)}`;
}
export function requiredLibraries(doc) {
  return [
    'arrows.meta',
    ...(doc.elements.some((e) => isFillable(e.type) && e.style.pattern) ? ['patterns.meta'] : []),
  ];
}
export function parsePattern(value, { unbrace, options, length, fail, defaultWidth }) {
  const expression = unbrace(value);
  if (typeof expression !== 'string') fail('pattern の値を指定してください');
  const match = expression.match(/^(Lines|Hatch)(?:\[([\s\S]*)\])?$/);
  if (!match) fail('パターンは Lines または Hatch で指定してください');
  const p = {
    ...DEFAULT_PATTERN,
    kind: match[1] === 'Lines' ? 'lines' : 'hatch',
    angle: 0,
    distance: length('3pt'),
    width: defaultWidth,
  };
  for (const [key, v] of options(match[2] || '')) {
    if (key === 'angle') p.angle = Number(v);
    else if (key === 'distance') p.distance = length(v);
    else if (key === 'line width') p.width = Math.round(((length(v) * 72.27) / 25.4) * 1e4) / 1e4;
    else fail(`未対応のパターン設定 ${key}`);
  }
  p.distance = Math.round(p.distance * 1e4) / 1e4;
  return p;
}
