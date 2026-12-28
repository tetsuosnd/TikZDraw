import CoreGraphics
import Foundation

public let texPointMM = 25.4 / 72.27
public func rounded(_ n: Double) -> Double { (n * 10000).rounded() / 10000 }
public func number(_ n: Double) -> String {
  let r = rounded(n)
  if r == 0 { return "0" }
  return r == r.rounded()
    ? String(format: "%.0f", locale: Locale(identifier: "en_US_POSIX"), r) : String(r)
}
public struct DrawingError: LocalizedError, Equatable {
  public let message: String
  public init(_ message: String) { self.message = message }
  public var errorDescription: String? { message }
}
func require(_ condition: Bool, _ message: String) throws {
  if !condition { throw DrawingError(message) }
}
func finite(_ n: Double, _ min: Double, _ max: Double) -> Bool {
  n.isFinite && n >= min && n <= max
}
public func isHexColor(_ s: String) -> Bool {
  s.range(of: "^#[0-9a-fA-F]{6}$", options: .regularExpression) != nil
}
public struct Point: Codable, Equatable, Sendable {
  public var x: Double
  public var y: Double
  public init(_ x: Double, _ y: Double) {
    self.x = x
    self.y = y
  }
  public var cg: CGPoint { CGPoint(x: x, y: y) }
  public func distance(to p: Point) -> Double { hypot(x - p.x, y - p.y) }
  public func offset(_ dx: Double, _ dy: Double) -> Point {
    Point(rounded(x + dx), rounded(y + dy))
  }
}
public struct Page: Codable, Equatable, Sendable {
  public var width = 160.0
  public var height = 100.0
  public var grid = 5.0
  public init() {}
}
public struct Hatch: Codable, Equatable, Sendable {
  public var kind = "lines"
  public var color = "#263544"
  public var angle = 45.0
  public var distance = 2.0
  public var width = 0.4
  public init() {}
  public static let presets: [(String, String, Double)] = [
    ("右上がり斜線", "lines", 45), ("右下がり斜線", "lines", -45), ("縦線", "lines", 90), ("横線", "lines", 0),
    ("格子", "hatch", 0), ("交差ハッチ", "hatch", 45),
  ]
}
public struct Style: Codable, Equatable, Sendable {
  public var stroke = "#263544"
  public var fill = "none"
  public var width = 0.8
  public var dash = "solid"
  public var arrow = "none"
  public var pattern: Hatch?
  public init() {}
  enum CodingKeys: String, CodingKey { case stroke, fill, width, dash, arrow, pattern }
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    stroke = try c.decode(String.self, forKey: .stroke)
    fill = try c.decode(String.self, forKey: .fill)
    width = try c.decode(Double.self, forKey: .width)
    dash = try c.decode(String.self, forKey: .dash)
    arrow = try c.decode(String.self, forKey: .arrow)
    if c.contains(.pattern) { pattern = try c.decode(Hatch.self, forKey: .pattern) }
  }
}
public enum ShapeKind: String, Codable, CaseIterable, Sendable {
  case line, polyline, rect, circle, ellipse, arc, bezier, text, feynman, vertex, circuit, ground,
    junction
  public var label: String {
    [
      "line": "直線", "polyline": "折れ線", "rect": "長方形", "circle": "円", "ellipse": "楕円", "arc": "円弧",
      "bezier": "ベジェ曲線", "text": "ラベル", "feynman": "伝播線", "vertex": "頂点", "circuit": "回路部品",
      "ground": "接地", "junction": "接続点",
    ][rawValue]!
  }
  public var fillable: Bool { [.rect, .circle, .ellipse, .arc, .bezier, .polyline].contains(self) }
  public var pointType: Bool { [.text, .vertex, .ground, .junction].contains(self) }
}
public let particles: [(String, String)] = [
  ("fermion", "フェルミオン"), ("anti fermion", "反フェルミオン"), ("scalar", "スカラー"), ("photon", "光子"),
  ("gluon", "グルーオン"), ("ghost", "ゴースト"),
]
public let components: [(String, String)] = [
  ("R", "抵抗"), ("C", "コンデンサ"), ("L", "コイル"), ("V", "電圧源"), ("I", "電流源"), ("battery1", "電池"),
  ("D", "ダイオード"), ("leD", "LED"), ("nos", "スイッチ"), ("short", "配線"),
]
public let vertexStyles = ["dot", "ringdot", "crossdot", "blob"]
public let terminals = ["none", "*-*", "o-o", "*-o", "o-*", "-*", "*-", "-o", "o-"]
public struct DrawingElement: Codable, Equatable, Identifiable, Sendable {
  public var id = UUID().uuidString
  public var type: ShapeKind
  public var points: [Point]
  public var style: Style
  public var text = "ラベル"
  public var math = false
  public var fontSize = 12.0
  public var anchor = "center"
  public var startAngle = 0.0
  public var endAngle = 180.0
  public var particle = "fermion"
  public var label = ""
  public var momentum = ""
  public var labelSide = "left"
  public var momentumSide = "right"
  public var momentumReverse = false
  public var vertexStyle = "dot"
  public var size = 2.0
  public var component = "R"
  public var standard = "american"
  public var voltage = ""
  public var current = ""
  public var invert = false
  public var terminals = "none"
  public var rotation = 0
  public var open = false
  public init(_ type: ShapeKind, _ points: [Point], style: Style = Style()) {
    self.type = type
    self.points = points
    self.style = style
    if type == .feynman && points.count == 2 { self.points = linearControls(points[0], points[1]) }
    if type == .circuit { size = 12 }
    if type == .junction { size = 1.6 }
  }
  enum CodingKeys: String, CodingKey {
    case id, type, points, style, text, math, fontSize, anchor, startAngle, endAngle, particle,
      label, momentum, labelSide, momentumSide, momentumReverse, vertexStyle, size, component,
      standard, voltage, current, invert, terminals, rotation, open
  }
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let rawPoints = try c.decode([Point].self, forKey: .points)
    self.init(
      try c.decode(ShapeKind.self, forKey: .type), rawPoints,
      style: try c.decode(Style.self, forKey: .style))
    points = rawPoints
    id = try c.decode(String.self, forKey: .id)
    switch type {
    case .text:
      text = try c.decode(String.self, forKey: .text)
      math = try c.decode(Bool.self, forKey: .math)
      fontSize = try c.decode(Double.self, forKey: .fontSize)
      anchor = try c.decode(String.self, forKey: .anchor)
    case .arc:
      startAngle = try c.decode(Double.self, forKey: .startAngle)
      endAngle = try c.decode(Double.self, forKey: .endAngle)
    case .feynman:
      particle = try c.decode(String.self, forKey: .particle)
      label = try c.decode(String.self, forKey: .label)
      momentum = try c.decode(String.self, forKey: .momentum)
      labelSide = try c.decode(String.self, forKey: .labelSide)
      momentumSide = try c.decode(String.self, forKey: .momentumSide)
      momentumReverse = try c.decode(Bool.self, forKey: .momentumReverse)
    case .vertex:
      vertexStyle = try c.decode(String.self, forKey: .vertexStyle)
      size = try c.decode(Double.self, forKey: .size)
      label = try c.decode(String.self, forKey: .label)
    case .circuit:
      component = try c.decode(String.self, forKey: .component)
      standard = try c.decode(String.self, forKey: .standard)
      size = try c.decode(Double.self, forKey: .size)
      label = try c.decode(String.self, forKey: .label)
      voltage = try c.decode(String.self, forKey: .voltage)
      current = try c.decode(String.self, forKey: .current)
      labelSide = try c.decode(String.self, forKey: .labelSide)
      invert = try c.decode(Bool.self, forKey: .invert)
      terminals = try c.decode(String.self, forKey: .terminals)
    case .ground: rotation = try c.decode(Int.self, forKey: .rotation)
    case .junction:
      size = try c.decode(Double.self, forKey: .size)
      open = try c.decode(Bool.self, forKey: .open)
    default: break
    }
  }
  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    try c.encode(type, forKey: .type)
    try c.encode(points, forKey: .points)
    try c.encode(style, forKey: .style)
    switch type {
    case .text:
      try c.encode(text, forKey: .text)
      try c.encode(math, forKey: .math)
      try c.encode(fontSize, forKey: .fontSize)
      try c.encode(anchor, forKey: .anchor)
    case .arc:
      try c.encode(startAngle, forKey: .startAngle)
      try c.encode(endAngle, forKey: .endAngle)
    case .feynman:
      try c.encode(particle, forKey: .particle)
      try c.encode(label, forKey: .label)
      try c.encode(momentum, forKey: .momentum)
      try c.encode(labelSide, forKey: .labelSide)
      try c.encode(momentumSide, forKey: .momentumSide)
      try c.encode(momentumReverse, forKey: .momentumReverse)
    case .vertex:
      try c.encode(vertexStyle, forKey: .vertexStyle)
      try c.encode(size, forKey: .size)
      try c.encode(label, forKey: .label)
    case .circuit:
      try c.encode(component, forKey: .component)
      try c.encode(standard, forKey: .standard)
      try c.encode(size, forKey: .size)
      try c.encode(label, forKey: .label)
      try c.encode(voltage, forKey: .voltage)
      try c.encode(current, forKey: .current)
      try c.encode(labelSide, forKey: .labelSide)
      try c.encode(invert, forKey: .invert)
      try c.encode(terminals, forKey: .terminals)
    case .ground: try c.encode(rotation, forKey: .rotation)
    case .junction:
      try c.encode(size, forKey: .size)
      try c.encode(open, forKey: .open)
    default: break
    }
  }
  public var radius: Double { points.count > 1 ? points[0].distance(to: points[1]) : 0 }
  public func arcPoint(_ angle: Double) -> Point {
    let a = angle * .pi / 180
    return Point(points[0].x + radius * cos(a), points[0].y - radius * sin(a))
  }
  public var bounds: CGRect {
    var pts = points
    if type == .circle || type == .arc {
      let p = points[0]
      let r = radius
      pts = [Point(p.x - r, p.y - r), Point(p.x + r, p.y + r)]
    }
    if type == .text {
      let p = points[0]
      let h = fontSize * texPointMM * 1.5
      let w = max(h, Double(text.count) * h * 0.55)
      let dx = anchor == "west" ? w / 2 : anchor == "east" ? -w / 2 : 0
      pts = [Point(p.x + dx - w / 2, p.y - h / 2), Point(p.x + dx + w / 2, p.y + h / 2)]
    }
    if type == .vertex || type == .junction {
      let p = points[0]
      pts = [Point(p.x - size / 2, p.y - size / 2), Point(p.x + size / 2, p.y + size / 2)]
    }
    if type == .ground {
      let p = points[0]
      let a = Double(rotation) * .pi / 180
      pts = [Point(-3, 0), Point(3, 0), Point(-3, 6), Point(3, 6)].map {
        Point(p.x + $0.x * cos(a) - $0.y * sin(a), p.y + $0.x * sin(a) + $0.y * cos(a))
      }
    }
    if type == .circuit {
      let a = points[0]
      let b = points[1]
      let len = max(a.distance(to: b), 0.001)
      let r = size * 0.35
      let c = Point((a.x + b.x) / 2, (a.y + b.y) / 2)
      pts += [-1.0, 1].flatMap { x in
        [-1.0, 1].map { y in
          Point(
            c.x + x * r * (b.x - a.x) / len - y * r * (b.y - a.y) / len,
            c.y + x * r * (b.y - a.y) / len + y * r * (b.x - a.x) / len)
        }
      }
    }
    let xs = pts.map(\.x)
    let ys = pts.map(\.y)
    return CGRect(
      x: xs.min() ?? 0, y: ys.min() ?? 0, width: (xs.max() ?? 0) - (xs.min() ?? 0),
      height: (ys.max() ?? 0) - (ys.min() ?? 0))
  }
  public mutating func translate(_ dx: Double, _ dy: Double) {
    points = points.map { $0.offset(dx, dy) }
  }
  public mutating func resize(width: Double, height: Double) {
    let b = bounds
    if type == .circle || type == .arc {
      let r = max(width, height) / 2
      points = [Point(b.minX + r, b.minY + r), Point(b.minX + 2 * r, b.minY + r)]
      return
    }
    points = points.enumerated().map { i, p in
      Point(
        rounded(
          b.minX
            + (b.width != 0
              ? (p.x - b.minX) * width / b.width
              : width * Double(i) / Double(max(1, points.count - 1)))),
        rounded(
          b.minY
            + (b.height != 0
              ? (p.y - b.minY) * height / b.height
              : height * Double(i) / Double(max(1, points.count - 1)))))
    }
  }
}
public func linearControls(_ a: Point, _ b: Point) -> [Point] {
  [
    a, Point(a.x + (b.x - a.x) / 3, a.y + (b.y - a.y) / 3),
    Point(a.x + 2 * (b.x - a.x) / 3, a.y + 2 * (b.y - a.y) / 3), b,
  ]
}
public func cubicPoint(_ p: [Point], _ t: Double) -> Point {
  let u = 1 - t
  return Point(
    u * u * u * p[0].x + 3 * u * u * t * p[1].x + 3 * u * t * t * p[2].x + t * t * t * p[3].x,
    u * u * u * p[0].y + 3 * u * u * t * p[1].y + 3 * u * t * t * p[2].y + t * t * t * p[3].y)
}
public struct Drawing: Codable, Equatable, Sendable {
  public var format = "tikz-draw"
  public var version = 1
  public var name = "無題"
  public var page = Page()
  public var elements: [DrawingElement] = []
  public init() {}
  public func validated() throws -> Drawing {
    try require(format == "tikz-draw" && version == 1, "TikZ Draw version 1 のファイルを選んでください。")
    try require(name.count <= 200, "図の名前が長すぎます。")
    try require(
      finite(page.width, 10, 2000) && finite(page.height, 10, 2000) && finite(page.grid, 0.1, 100),
      "用紙サイズまたはグリッドが不正です。")
    try require(elements.count <= 10000, "図形の数が多すぎます。")
    var ids = Set<String>()
    for e in elements {
      try require(e.id.count <= 100 && ids.insert(e.id).inserted, "図形のIDが不正または重複しています。")
      let count = e.type.pointType ? 1 : [.bezier, .feynman].contains(e.type) ? 4 : 2
      try require(
        e.type == .polyline ? (2...10000).contains(e.points.count) : e.points.count == count,
        "制御点の数が不正です。")
      try require(
        e.points.allSatisfy { finite($0.x, -10000, 10000) && finite($0.y, -10000, 10000) },
        "座標が不正です。")
      let s = e.style
      try require(
        isHexColor(s.stroke) && (s.fill == "none" || isHexColor(s.fill)) && finite(s.width, 0.1, 20)
          && ["solid", "dashed", "dotted"].contains(s.dash)
          && ["none", "end", "start", "both"].contains(s.arrow), "線または塗りの設定が不正です。")
      if let p = s.pattern {
        try require(
          ["lines", "hatch"].contains(p.kind) && isHexColor(p.color) && finite(p.angle, -180, 180)
            && finite(p.distance, 0.2, 50) && finite(p.width, 0.05, 5), "ハッチの設定が不正です。")
      }
      if e.type == .text {
        try require(
          e.text.count <= 10000 && finite(e.fontSize, 4, 100)
            && ["center", "west", "east"].contains(e.anchor), "ラベルの設定が不正です。")
      }
      if e.type == .arc {
        try require(
          finite(e.startAngle, -360, 360) && finite(e.endAngle, -360, 360)
            && abs(e.startAngle - e.endAngle) <= 360, "円弧の角度が不正です。")
      }
      let labels = [e.label, e.momentum, e.voltage, e.current]
      try require(labels.allSatisfy { $0.count <= 2000 }, "専門図形のラベルが長すぎます。")
      if e.type == .feynman {
        try require(
          particles.contains { $0.0 == e.particle } && ["left", "right"].contains(e.labelSide)
            && ["left", "right"].contains(e.momentumSide), "伝播線の設定が不正です。")
      }
      if e.type == .vertex {
        try require(vertexStyles.contains(e.vertexStyle) && finite(e.size, 0.5, 20), "頂点の設定が不正です。")
      }
      if e.type == .circuit {
        try require(
          components.contains { $0.0 == e.component }
            && ["american", "european"].contains(e.standard) && finite(e.size, 4, 40)
            && ["left", "right"].contains(e.labelSide) && terminals.contains(e.terminals),
          "回路部品の設定が不正です。")
      }
      if e.type == .ground { try require([0, 90, 180, 270].contains(e.rotation), "接地記号の向きが不正です。") }
      if e.type == .junction { try require(finite(e.size, 0.5, 10), "接続点の設定が不正です。") }
    }
    return self
  }
  public static func decode(_ data: Data) throws -> Drawing {
    try require(data.count <= 20_000_000, "ファイルは20 MB以下にしてください。")
    return try JSONDecoder().decode(Drawing.self, from: data).validated()
  }
  public func encoded() throws -> Data {
    _ = try validated()
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    var data = try encoder.encode(self)
    data.append(10)
    return data
  }
}
