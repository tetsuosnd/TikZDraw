import CoreGraphics
import Foundation

// Balanced groups and ordered options are parsed, never executed by a TeX engine.
final class TexReader {
  let chars: [Character]
  var i = 0
  init(_ text: String) { chars = Array(text) }
  var remaining: String { String(chars.dropFirst(i)) }
  func ws() { while i < chars.count && chars[i].isWhitespace { i += 1 } }
  func starts(_ word: String) -> Bool {
    ws()
    return remaining.hasPrefix(word)
  }
  func word(_ word: String) throws {
    ws()
    try require(remaining.hasPrefix(word), "「\(word)」が必要です。")
    i += word.count
  }
  func group(_ open: Character = "{", _ close: Character = "}") throws -> String {
    ws()
    try require(i < chars.count && chars[i] == open, "\(open) が必要です。")
    i += 1
    let start = i
    var depth = 1
    while i < chars.count {
      if chars[i] == "\\" {
        i += 2
        continue
      }
      if chars[i] == open { depth += 1 }
      if chars[i] == close {
        depth -= 1
        if depth == 0 {
          let s = String(chars[start..<i])
          i += 1
          return s
        }
      }
      i += 1
    }
    throw DrawingError("\(close) が閉じていません。")
  }
  func optional() throws -> String {
    ws()
    return i < chars.count && chars[i] == "[" ? try group("[", "]") : ""
  }
  func statement() throws -> String {
    let start = i
    var braces = 0
    var brackets = 0
    while i < chars.count {
      let c = chars[i]
      if c == "\\" {
        i += 2
        continue
      }
      if c == "{" { braces += 1 }
      if c == "}" { braces -= 1 }
      if c == "[" { brackets += 1 }
      if c == "]" { brackets -= 1 }
      if c == ";" && braces == 0 && brackets == 0 {
        let s = String(chars[start..<i])
        i += 1
        return s
      }
      i += 1
    }
    throw DrawingError("文末の ; がありません。")
  }
  func done() throws {
    ws()
    try require(i == chars.count, "未対応の構文: \(remaining.prefix(65))")
  }
}
func captures(_ pattern: String, _ text: String) -> [String]? {
  guard let regex = try? NSRegularExpression(pattern: pattern),
    let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
  else { return nil }
  return (0..<m.numberOfRanges).map { n in
    Range(m.range(at: n), in: text).map { String(text[$0]) } ?? ""
  }
}
func matches(_ pattern: String, _ text: String) -> Bool { captures(pattern, text) != nil }
func unbrace(_ s: String) -> String {
  s.hasPrefix("{") && s.hasSuffix("}") ? String(s.dropFirst().dropLast()) : s
}
func splitTex(_ s: String) -> [String] {
  let cs = Array(s)
  var out: [String] = []
  var start = 0
  var a = 0
  var b = 0
  var i = 0
  while i < cs.count {
    let c = cs[i]
    if c == "\\" {
      i += 2
      continue
    }
    if c == "{" { a += 1 }
    if c == "}" { a -= 1 }
    if c == "[" { b += 1 }
    if c == "]" { b -= 1 }
    if c == "," && a == 0 && b == 0 {
      out.append(String(cs[start..<i]))
      start = i + 1
    }
    i += 1
  }
  out.append(String(cs[start...]))
  return out.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
}
typealias TexOptions = [(String, String)]
func options(_ s: String) -> TexOptions {
  splitTex(s).map { item in
    if let i = item.firstIndex(of: "=") {
      return (
        String(item[..<i]).trimmingCharacters(in: .whitespaces),
        String(item[item.index(after: i)...]).trimmingCharacters(in: .whitespaces)
      )
    }
    return (item, "")
  }
}
func optionMap(_ opts: TexOptions) -> [String: String] {
  Dictionary(opts, uniquingKeysWith: { $1 })
}
func mathContent(_ s: String) -> String {
  let t = unbrace(s).trimmingCharacters(in: .whitespacesAndNewlines)
  return t.hasPrefix("$") && t.hasSuffix("$") ? String(t.dropFirst().dropLast()) : t
}
func uncomment(_ text: String) -> String {
  text.components(separatedBy: "\n").map { line in
    let cs = Array(line)
    for i in cs.indices where cs[i] == "%" {
      var n = 0
      var j = i - 1
      while j >= 0 && cs[j] == "\\" {
        n += 1
        j -= 1
      }
      if n % 2 == 0 { return String(cs.prefix(i)) }
    }
    return line
  }.joined(separator: "\n")
}
func plainContent(_ s: String) throws -> String {
  var t = s.replacingOccurrences(of: "\\textbackslash{}", with: "\u{0}").replacingOccurrences(
    of: "\\textasciicircum{}", with: "^"
  ).replacingOccurrences(of: "\\textasciitilde{}", with: "~")
  let cs = Array(t)
  var out = ""
  var i = 0
  while i < cs.count {
    if cs[i] == "\\" {
      try require(i + 1 < cs.count && "\\{}%$&#_".contains(cs[i + 1]), "通常文字のTeXコマンドは読み込めません。")
      i += 1
      out += cs[i] == "\\" ? "\n" : String(cs[i])
    } else {
      out.append(cs[i])
    }
    i += 1
  }
  t = out.replacingOccurrences(of: "\u{0}", with: "\\")
  return t
}

public enum TikZImporter {
  public static func parse(_ source: String, name: String = "ソースから読み込んだ図") throws -> Drawing {
    do { return try Parser(source, name: name).parse() } catch {
      throw DrawingError("\(error.localizedDescription) 図は変更していません。")
    }
  }
}
private final class Parser {
  var source: String
  var d = Drawing()
  var r: TexReader
  var xunit = 10.0, yunit = 10.0
  var bbox: CGRect?
  var vertices: [String: Point] = [:]
  var lastVertex: Int?
  struct Context {
    var standard = "european"
    var size = 14.0
    var width = 0.4
  }
  var context = Context()
  var stack: [(String, Context)] = []
  var colors = [
    "black": "#000000", "white": "#ffffff", "red": "#ff0000", "blue": "#0000ff", "green": "#00ff00",
    "gray": "#808080", "orange": "#ff8000", "brown": "#bf8040", "magenta": "#ff00ff",
  ]
  init(_ s: String, name: String) throws {
    try require(s.utf8.count <= 2_000_000, "ソースは2 MB以下にしてください。")
    source = uncomment(s)
    r = TexReader("")
    d.name = name
    try require(
      !matches(
        #"\\(?:foreach|def|edef|gdef|newcommand|renewcommand|input|include|tikzset|draw\s*plot)\b"#,
        source), "マクロ定義・繰り返し・外部入力・独自スタイル・plot は読み込めません。")
    let regex = try NSRegularExpression(pattern: #"\\begin\{(tikzpicture|circuitikz)\}"#)
    let found = regex.matches(in: source, range: NSRange(source.startIndex..., in: source))
    try require(found.count == 1, "tikzpicture または circuitikz 環境を1つ指定してください。")
    let m = found[0]
    let env = String(source[Range(m.range(at: 1), in: source)!])
    let after = Range(m.range, in: source)!.upperBound
    guard let end = source.range(of: "\\end{\(env)}", range: after..<source.endIndex) else {
      throw DrawingError("図の環境が閉じていません。")
    }
    r = TexReader(String(source[after..<end.lowerBound]))
  }
  func length(_ s: String, _ base: Double = 1) throws -> Double {
    guard
      let m = captures(
        #"^(-?(?:\d+(?:\.\d*)?|\.\d+))\s*(mm|cm|pt)?$"#,
        s.trimmingCharacters(in: .whitespacesAndNewlines)), let n = Double(m[1])
    else { throw DrawingError("未対応の長さ \(s)") }
    return n * (m[2] == "cm" ? 10 : m[2] == "pt" ? texPointMM : m[2] == "mm" ? 1 : base)
  }
  func color(_ s: String) throws -> String {
    if let c = colors[s] { return c }
    try require(isHexColor(s), "未対応の色 \(s)")
    return s
  }
  func coordinate(_ q: TexReader) throws -> Point {
    let v = try q.group("(", ")").trimmingCharacters(in: .whitespaces)
    if let p = vertices[v] { return p }
    let a = splitTex(v)
    try require(a.count == 2, "未定義の座標 \(v)")
    return try Point(length(a[0], xunit), length(a[1], yunit))
  }
  @discardableResult func add(
    _ type: ShapeKind, _ p: [Point], _ style: Style? = nil,
    _ edit: ((inout DrawingElement) -> Void)? = nil
  ) -> Int {
    var s = style ?? Style()
    if style == nil { s.stroke = "#000000" }
    var e = DrawingElement(type, p, style: s)
    edit?(&e)
    d.elements.append(e)
    return d.elements.count - 1
  }
  func parseStyle(_ opts: TexOptions) throws -> (Style, TexOptions) {
    var s = Style()
    s.stroke = "#000000"
    s.width = context.width
    var other: TexOptions = []
    var pattern: String?
    var patternColor: String?
    var currentColor = "#000000"
    for (k, v) in opts {
      switch k {
      case "draw", "color":
        s.stroke = try color(v)
        if k == "color" { currentColor = s.stroke }
      case "fill": s.fill = try v == "none" ? "none" : color(v)
      case "pattern": pattern = v
      case "pattern color": patternColor = try color(v)
      case "line width": s.width = try length(v, texPointMM) / texPointMM
      case "dashed", "dotted": s.dash = k
      case "->", "-{Latex}": s.arrow = "end"
      case "<-", "{Latex}-": s.arrow = "start"
      case "<->", "{Latex}-{Latex}": s.arrow = "both"
      case "line cap", "line join": if v != "round" { other.append((k, v)) }
      default: other.append((k, v))
      }
    }
    if let pattern {
      guard let m = captures(#"^(Lines|Hatch)(?:\[([\s\S]*)\])?$"#, unbrace(pattern)) else {
        throw DrawingError("パターンは Lines または Hatch で指定してください。")
      }
      var h = Hatch()
      h.kind = m[1] == "Lines" ? "lines" : "hatch"
      h.angle = 0
      h.distance = 3 * texPointMM
      h.width = s.width
      h.color = patternColor ?? currentColor
      for (k, v) in options(m[2]) {
        switch k {
        case "angle":
          guard let a = Double(v) else { throw DrawingError("角度が不正です。") }
          h.angle = a
        case "distance": h.distance = try length(v)
        case "line width": h.width = try rounded(length(v) / texPointMM)
        default: throw DrawingError("未対応のパターン設定 \(k)")
        }
      }
      h.distance = rounded(h.distance)
      s.pattern = h
    } else {
      try require(patternColor == nil, "pattern color には pattern の指定が必要です。")
    }
    return (s, other)
  }
  func parse() throws -> Drawing {
    for (k, v) in try options(r.optional()) {
      if k == "x" {
        xunit = try length(v)
      } else if k == "y" {
        yunit = try length(v)
      } else if ["american", "european"].contains(k) {
        context.standard = k
      } else {
        try require(
          (["line cap", "line join"].contains(k) && v == "round")
            || (k == "voltage dir" && v == "RP"), "未対応の図オプション \(k)")
      }
    }
    try require(xunit > 0 && yunit > 0, "x と y の単位は正の値にしてください。")
    while true {
      r.ws()
      if r.i >= r.chars.count { break }
      guard let m = captures(#"^\\([a-zA-Z]+)"#, r.remaining) else {
        throw DrawingError("未対応の入力 \(r.remaining.prefix(45))")
      }
      r.i += m[0].count
      let command = m[1]
      switch command {
      case "begin":
        let env = try r.group()
        let opts = try options(r.optional())
        try require(["scope", "feynhand"].contains(env), "未対応の環境 \(env)")
        stack.append((env, context))
        for (k, v) in opts {
          if ["american", "european"].contains(k) {
            context.standard = k
          } else {
            try require(k == "voltage dir" && v == "RP", "未対応のscope設定 \(k)")
          }
        }
        continue
      case "end":
        let env = try r.group()
        guard let frame = stack.popLast(), frame.0 == env else { throw DrawingError("環境の対応が不正です。") }
        context = frame.1
        continue
      case "definecolor":
        let key = try r.group()
        let model = try r.group()
        let hex = try r.group()
        try require(
          model == "HTML" && matches(#"^\w+$"#, key) && isHexColor("#" + hex), "HTML 6桁の色だけを読み込めます。"
        )
        colors[key] = "#" + hex.lowercased()
        continue
      case "setlength":
        try require(r.group() == "\\feynhandlinesize", "対応していない長さの設定です。")
        context.width = try length(r.group(), texPointMM) / texPointMM
        continue
      case "ctikzset":
        for (k, v) in try options(r.group()) {
          try require(k == "bipoles/length", "未対応の回路設定 \(k)")
          context.size = try length(v)
        }
        continue
      default: break
      }
      try require(
        ["draw", "path", "propag", "propagator", "vertex", "node"].contains(command),
        "未対応のコマンド \\\(command)")
      let q = try TexReader(r.statement())
      let opts = try options(q.optional())
      if command == "vertex" {
        try vertex(q, opts)
        continue
      }
      if command == "node" {
        try node(q, opts)
        continue
      }
      let a = try coordinate(q)
      q.ws()
      if command == "path" {
        try require(opts.count == 1 && opts[0].0 == "use as bounding box", "未対応のpath操作です。")
        try q.word("rectangle")
        let b = try coordinate(q)
        try q.done()
        bbox = CGRect(
          x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
        continue
      }
      let (s, other) = try parseStyle(opts)
      if command == "propag" || command == "propagator" {
        try propagator(q, other, a, s)
        continue
      }
      try require(other.isEmpty, "未対応の描画設定 \(other.first?.0 ?? "")")
      try draw(q, a, s)
    }
    try require(stack.isEmpty, "scope または feynhand 環境が閉じていません。")
    try require(!d.elements.isEmpty || bbox != nil, "読み込める図形がありません。")
    if bbox == nil {
      let ps = d.elements.flatMap(\.points)
      let xs = ps.map(\.x)
      let ys = ps.map(\.y)
      bbox = CGRect(
        x: xs.min()! - 18, y: ys.min()! - 18, width: xs.max()! - xs.min()! + 36,
        height: ys.max()! - ys.min()! + 36)
      d.page.width = max(40, bbox!.width)
      d.page.height = max(40, bbox!.height)
    } else {
      d.page.width = bbox!.width
      d.page.height = bbox!.height
    }
    for i in d.elements.indices {
      d.elements[i].points = d.elements[i].points.map {
        Point(rounded($0.x - bbox!.minX), rounded(bbox!.maxY - $0.y))
      }
    }
    return try d.validated()
  }
  func vertex(_ q: TexReader, _ opts: TexOptions) throws {
    let id = try q.group("(", ")")
    try q.word("at")
    let p = try coordinate(q)
    if q.starts("{") { try require(q.group().isEmpty, "頂点内の文字は別のラベルで指定してください。") }
    try q.done()
    vertices[id] = p
    lastVertex = nil
    if !opts.isEmpty {
      let (s, other) = try parseStyle(opts)
      var kind = "dot"
      var size = 2.0
      for (k, v) in other {
        if vertexStyles.contains(k) {
          kind = k
        } else if k == "minimum size" {
          size = try length(v)
        } else {
          try require(k == "inner sep" && v == "0pt", "未対応の頂点設定 \(k)")
        }
      }
      lastVertex = add(.vertex, [p], s) {
        $0.vertexStyle = kind
        $0.size = size
      }
    }
  }
  func node(_ q: TexReader, _ opts: TexOptions) throws {
    try q.word("at")
    let p = try coordinate(q)
    let content = try q.group()
    try q.done()
    let data = optionMap(opts)
    let (s, _) = try parseStyle(opts.filter { ["draw", "color", "line width"].contains($0.0) })
    if opts.contains(where: { ["circ", "ocirc"].contains($0.0) }) {
      try require(
        content.isEmpty
          && opts.allSatisfy {
            ["circ", "ocirc", "draw", "color", "line width", "minimum size", "inner sep"].contains(
              $0.0)
          }, "未対応の接続点設定です。")
      let size = try data["minimum size"].map { try length($0) } ?? 1.6
      add(.junction, [p], s) {
        $0.size = size
        $0.open = data["ocirc"] != nil
      }
      return
    }
    if let last = lastVertex, data["above right"] != nil, p == d.elements[last].points[0] {
      try require(opts.allSatisfy { ["above right", "text"].contains($0.0) }, "未対応の頂点ラベル設定です。")
      d.elements[last].label = mathContent(content)
      lastVertex = nil
      return
    }
    try require(
      opts.allSatisfy {
        ["text", "anchor", "inner sep", "outer sep", "align", "font"].contains($0.0)
      }, "未対応のラベル設定です。")
    var fontSize = 10.0
    if let f = data["font"] {
      guard let m = captures(#"^\\fontsize\{([\d.]+)\}\{[\d.]+\}\\selectfont$"#, f),
        let n = Double(m[1])
      else { throw DrawingError("フォントは \\fontsize の形式で指定してください。") }
      fontSize = n
    }
    if let a = data["align"] { try require(a == "center", "ラベルのalignはcenterにしてください。") }
    for k in ["inner sep", "outer sep"] {
      if let v = data[k] { try require(length(v) == 0, "ラベルの余白は0ptにしてください。") }
    }
    let isMath = content.hasPrefix("$") && content.hasSuffix("$")
    let text = try isMath ? String(content.dropFirst().dropLast()) : plainContent(content)
    var style = s
    if let c = data["text"] { style.stroke = try color(c) }
    add(.text, [p], style) {
      $0.text = text
      $0.math = isMath
      $0.fontSize = fontSize
      $0.anchor = data["anchor"] ?? "center"
    }
  }
  func propagator(_ q: TexReader, _ opts: TexOptions, _ a: Point, _ s: Style) throws {
    var e = DrawingElement(.feynman, [a, a], style: s)
    var particle: String?
    for (k, v) in opts {
      if particles.contains(where: { $0.0 == k }) {
        particle = k
      } else if matches(#"^(rev)?mom'?$"#, k) {
        e.momentumReverse = k.hasPrefix("rev")
        e.momentumSide = k.hasSuffix("'") ? "right" : "left"
        var t = unbrace(v)
        if t.hasPrefix("[") {
          let reader = TexReader(t)
          for (key, value) in try options(reader.optional()) {
            try require(
              key == "arrow style" && color(unbrace(value)) == s.stroke, "運動量矢印は伝播線と同じ色を指定してください。")
          }
          t = reader.remaining
        }
        e.momentum = mathContent(t)
      } else {
        throw DrawingError("未対応の伝播線設定 \(k)")
      }
    }
    guard let particle else { throw DrawingError("伝播線の粒子の種類が必要です。") }
    e.particle = particle
    if q.starts("to") {
      try q.word("to")
      let edge = try options(q.optional())
      let b = try coordinate(q)
      e.points = linearControls(a, b)
      for (k, v) in edge {
        try require(["edge label", "edge label'"].contains(k), "未対応の伝播線経路設定 \(k)")
        e.label = mathContent(v)
        e.labelSide = k.hasSuffix("'") ? "right" : "left"
      }
    } else {
      try q.word("..")
      try q.word("controls")
      let c1 = try coordinate(q)
      try q.word("and")
      let c2 = try coordinate(q)
      try q.word("..")
      e.points = [a, c1, c2, try coordinate(q)]
    }
    if q.starts("node") {
      try q.word("node")
      for (k, v) in try options(q.optional()) {
        if k == "auto" {
          try require(["left", "right"].contains(v), "ラベルの側が不正です。")
          e.labelSide = v
        } else if k == "text" {
          _ = try color(v)
        } else {
          try require(
            (k == "pos" && v == "0.5") || (k == "inner sep" && v == "2pt"), "未対応の線ラベル設定 \(k)")
        }
      }
      e.label = mathContent(try q.group())
    }
    try q.done()
    d.elements.append(e)
  }
  func draw(_ q: TexReader, _ a: Point, _ s: Style) throws {
    if q.starts("to") {
      try q.word("to")
      let opts = try options(q.optional())
      let b = try coordinate(q)
      var e = DrawingElement(.circuit, [a, b], style: s)
      e.standard = context.standard
      e.size = context.size
      var component: String?
      for (k, v) in opts {
        if components.contains(where: { $0.0 == k }) {
          component = k
        } else if ["l", "l^", "l_"].contains(k) {
          e.label = mathContent(v)
          e.labelSide = k == "l_" ? "right" : "left"
        } else if k == "v^" {
          e.voltage = mathContent(v)
        } else if k == "i>_" {
          e.current = mathContent(v)
        } else if k == "invert" {
          e.invert = true
        } else if terminals.contains(k) && k != "none" {
          e.terminals = k
        } else {
          throw DrawingError("未対応の回路部品設定 \(k)")
        }
      }
      guard let component else { throw DrawingError("回路部品の種類が必要です。") }
      e.component = component
      try q.done()
      d.elements.append(e)
    } else if q.starts("node") {
      try q.word("node")
      let data = try optionMap(options(q.optional()))
      let content = try q.group()
      try q.done()
      try require(
        data["ground"] != nil && content.isEmpty
          && data.keys.allSatisfy { ["ground", "rotate"].contains($0) }, "未対応の線上ノードです。")
      let rotation = Double(data["rotate"] ?? "0") ?? .nan
      try require(rotation.isFinite && rotation.rounded() == rotation, "接地の角度が不正です。")
      let normalized = Int(rotation.truncatingRemainder(dividingBy: 360))
      add(.ground, [a], s) { $0.rotation = (((-normalized) % 360) + 360) % 360 }
    } else if q.starts("rectangle") {
      try q.word("rectangle")
      add(.rect, [a, try coordinate(q)], s)
      try q.done()
    } else if q.starts("circle") {
      try q.word("circle")
      let data = try optionMap(options(q.optional()))
      try require(data.count == 1 && data["radius"] != nil, "円はradiusで指定してください。")
      let rad = try length(data["radius"]!, xunit)
      add(.circle, [a, Point(a.x + rad, a.y)], s)
      try q.done()
    } else if q.starts("ellipse") {
      try q.word("ellipse")
      let data = try optionMap(options(q.optional()))
      try require(
        data.count == 2 && data["x radius"] != nil && data["y radius"] != nil,
        "楕円はx radius / y radiusで指定してください。")
      let rx = try length(data["x radius"]!, xunit)
      let ry = try length(data["y radius"]!, yunit)
      add(.ellipse, [Point(a.x - rx, a.y - ry), Point(a.x + rx, a.y + ry)], s)
      try q.done()
    } else if q.starts("arc") {
      try q.word("arc")
      let data = try optionMap(options(q.optional()))
      try require(
        data.count == 3 && ["radius", "start angle", "end angle"].allSatisfy { data[$0] != nil },
        "円弧のradius / start angle / end angleが必要です。")
      guard let start = Double(data["start angle"]!), let end = Double(data["end angle"]!) else {
        throw DrawingError("円弧の角度が不正です。")
      }
      let rad = try length(data["radius"]!, xunit)
      let c = Point(a.x - rad * cos(start * .pi / 180), a.y - rad * sin(start * .pi / 180))
      add(.arc, [c, Point(c.x + rad, c.y)], s) {
        $0.startAngle = start
        $0.endAngle = end
      }
      try q.done()
    } else if q.starts("..") {
      try q.word("..")
      try q.word("controls")
      let c1 = try coordinate(q)
      try q.word("and")
      let c2 = try coordinate(q)
      try q.word("..")
      add(.bezier, [a, c1, c2, try coordinate(q)], s)
      try q.done()
    } else {
      var ps = [a]
      while q.starts("--") {
        try q.word("--")
        ps.append(try coordinate(q))
      }
      try require(ps.count >= 2, "直線の終点が必要です。")
      try q.done()
      add(ps.count == 2 ? .line : .polyline, ps, s)
    }
  }
}
