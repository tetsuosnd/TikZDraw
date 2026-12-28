import AppKit
import CoreGraphics

#if canImport(TikZDrawCore)
  import TikZDrawCore
#endif

extension NSColor {
  convenience init(hex: String) {
    let n = UInt32(hex.dropFirst(), radix: 16) ?? 0x263544
    self.init(
      srgbRed: Double((n >> 16) & 255) / 255, green: Double((n >> 8) & 255) / 255,
      blue: Double(n & 255) / 255, alpha: 1)
  }
  var hex: String {
    let c = usingColorSpace(.sRGB) ?? self
    return String(
      format: "#%02x%02x%02x", Int((c.redComponent * 255).rounded()),
      Int((c.greenComponent * 255).rounded()), Int((c.blueComponent * 255).rounded()))
  }
}
@MainActor enum DrawingRenderer {
  static func path(_ e: DrawingElement) -> CGPath {
    let p = e.points
    let path = CGMutablePath()
    switch e.type {
    case .rect:
      path.addRect(
        CGRect(
          x: min(p[0].x, p[1].x), y: min(p[0].y, p[1].y), width: abs(p[1].x - p[0].x),
          height: abs(p[1].y - p[0].y)))
    case .circle: path.addEllipse(in: e.bounds)
    case .ellipse: path.addEllipse(in: e.bounds)
    case .arc:
      path.addArc(
        center: p[0].cg, radius: e.radius, startAngle: -e.startAngle * .pi / 180,
        endAngle: -e.endAngle * .pi / 180, clockwise: e.endAngle > e.startAngle)
    case .bezier, .feynman:
      path.move(to: p[0].cg)
      path.addCurve(to: p[3].cg, control1: p[1].cg, control2: p[2].cg)
    case .line, .polyline: path.addLines(between: p.map(\.cg))
    default: break
    }
    return path
  }
  static func draw(
    _ e: DrawingElement, in c: CGContext, page: Page, math: MathRenderer?,
    invalidate: (@Sendable () -> Void)? = nil
  ) {
    c.saveGState()
    defer { c.restoreGState() }
    c.setStrokeColor(NSColor(hex: e.style.stroke).cgColor)
    c.setFillColor(NSColor(hex: e.style.stroke).cgColor)
    c.setLineWidth(e.style.width * texPointMM)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    if [.feynman, .vertex, .circuit, .ground, .junction].contains(e.type) {
      special(e, c, math, invalidate)
      return
    }
    if e.type == .text {
      label(
        e.text, at: e.points[0], size: e.fontSize, color: e.style.stroke, anchor: e.anchor,
        math: e.math, c: c, renderer: math, invalidate: invalidate)
      return
    }
    let p = path(e)
    if e.type.fillable {
      if let h = e.style.pattern {
        c.saveGState()
        c.addPath(p)
        c.clip()
        let t = CGAffineTransform(translationX: 0, y: page.height).rotated(by: -h.angle * .pi / 180)
        c.concatenate(t)
        let box = e.bounds.applying(t.inverted()).insetBy(dx: -h.distance, dy: -h.distance)
        c.setStrokeColor(NSColor(hex: h.color).cgColor)
        c.setLineWidth(h.width * texPointMM)
        c.setLineCap(.butt)
        for y in stride(
          from: floor(box.minY / h.distance) * h.distance, through: box.maxY, by: h.distance)
        {
          c.move(to: CGPoint(x: box.minX, y: y))
          c.addLine(to: CGPoint(x: box.maxX, y: y))
        }
        if h.kind == "hatch" {
          for x in stride(
            from: floor(box.minX / h.distance) * h.distance, through: box.maxX, by: h.distance)
          {
            c.move(to: CGPoint(x: x, y: box.minY))
            c.addLine(to: CGPoint(x: x, y: box.maxY))
          }
        }
        c.strokePath()
        c.restoreGState()
      } else if e.style.fill != "none" {
        c.setFillColor(NSColor(hex: e.style.fill).cgColor)
        c.addPath(p)
        c.fillPath()
        c.setFillColor(NSColor(hex: e.style.stroke).cgColor)
      }
    }
    if e.style.dash == "dashed" { c.setLineDash(phase: 0, lengths: [2, 1.3]) }
    if e.style.dash == "dotted" { c.setLineDash(phase: 0, lengths: [0, 1.3]) }
    c.addPath(p)
    c.strokePath()
    c.setLineDash(phase: 0, lengths: [])
    if [.line, .polyline, .arc, .bezier].contains(e.type) {
      let ps = sample(e)
      if ["end", "both"].contains(e.style.arrow), ps.count > 1 {
        arrow(
          ps.last!, dx: ps.last!.x - ps[ps.count - 2].x, dy: ps.last!.y - ps[ps.count - 2].y, c: c)
      }
      if ["start", "both"].contains(e.style.arrow), ps.count > 1 {
        arrow(ps[0], dx: ps[0].x - ps[1].x, dy: ps[0].y - ps[1].y, c: c)
      }
    }
  }
  static func sample(_ e: DrawingElement) -> [Point] {
    if [.bezier, .feynman].contains(e.type) {
      return (0...200).map { cubicPoint(e.points, Double($0) / 200) }
    }
    if e.type == .arc {
      return (0...120).map {
        e.arcPoint(e.startAngle + (e.endAngle - e.startAngle) * Double($0) / 120)
      }
    }
    return e.points
  }
  static func line(_ a: Point, _ b: Point, _ c: CGContext) {
    c.move(to: a.cg)
    c.addLine(to: b.cg)
    c.strokePath()
  }
  static func arrow(_ p: Point, dx: Double, dy: Double, size: Double = 1.4, c: CGContext) {
    let len = max(hypot(dx, dy), 0.001)
    let tx = dx / len
    let ty = dy / len
    c.saveGState()
    c.setLineDash(phase: 0, lengths: [])
    c.move(to: CGPoint(x: p.x + tx * size, y: p.y + ty * size))
    c.addLine(
      to: CGPoint(x: p.x - tx * size - ty * size * 0.5, y: p.y - ty * size + tx * size * 0.5))
    c.addLine(
      to: CGPoint(x: p.x - tx * size + ty * size * 0.5, y: p.y - ty * size - tx * size * 0.5))
    c.closePath()
    c.fillPath()
    c.restoreGState()
  }
  static func label(
    _ text: String, at p: Point, size: Double = 10, color: String, anchor: String = "center",
    math: Bool = true, c: CGContext, renderer: MathRenderer?, invalidate: (@Sendable () -> Void)?
  ) {
    if text.isEmpty { return }
    if math, let result = renderer?.image(text, size: size, color: color, invalidate: invalidate) {
      let w = result.width * texPointMM
      let h = result.height * texPointMM
      let dx = anchor == "west" ? 0 : anchor == "east" ? -w : -w / 2
      c.saveGState()
      c.translateBy(x: p.x + dx, y: p.y + h / 2)
      c.scaleBy(x: texPointMM, y: -texPointMM)
      c.drawPDFPage(result)
      c.restoreGState()
      return
    }
    // Pending or unavailable TeX stays visible as its editable source.
    let font =
      NSFont(name: math ? "Times New Roman" : "Helvetica", size: size * texPointMM)
      ?? NSFont.systemFont(ofSize: size * texPointMM)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor(hex: color)]
    let s = NSAttributedString(string: text, attributes: attrs)
    let bounds = s.size()
    let dx = anchor == "west" ? 0 : anchor == "east" ? -bounds.width : -bounds.width / 2
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
    s.draw(at: CGPoint(x: p.x + dx, y: p.y - bounds.height / 2))
    NSGraphicsContext.restoreGraphicsState()
  }
  static func frame(_ ps: [Point], _ t: Double) -> (Point, Double, Double, Double, Double) {
    let q = cubicPoint(ps, t)
    let a = cubicPoint(ps, max(0, t - 0.001))
    let b = cubicPoint(ps, min(1, t + 0.001))
    let len = max(a.distance(to: b), 0.001)
    let tx = (b.x - a.x) / len
    let ty = (b.y - a.y) / len
    return (q, tx, ty, ty, -tx)
  }
  static func special(
    _ e: DrawingElement, _ c: CGContext, _ math: MathRenderer?,
    _ invalidate: (@Sendable () -> Void)?
  ) {
    let p = e.points
    let s = e.style
    func text(_ t: String, _ q: Point) {
      label(t, at: q, color: s.stroke, c: c, renderer: math, invalidate: invalidate)
    }
    if e.type == .feynman {
      if ["photon", "gluon"].contains(e.particle) {
        let frames = (0...200).map { frame(p, Double($0) / 200) }
        var distances = [0.0]
        for i in 1..<frames.count {
          distances.append(distances.last! + frames[i].0.distance(to: frames[i - 1].0))
        }
        let len = distances.last!
        let width = s.width * texPointMM
        let amp = (e.particle == "gluon" ? 3.0 : 1.5) * width
        let waves = max(1, (len / ((e.particle == "gluon" ? 8 : 7.5) * width)).rounded())
        for i in frames.indices {
          let (q, tx, ty, nx, ny) = frames[i]
          let u = len > 0 ? distances[i] / len : 0
          let phase = u * waves * 2 * .pi
          let taper = min(1, u * 10, (1 - u) * 10)
          let offset = sin(phase) * taper * amp
          let axial = e.particle == "gluon" ? cos(phase) * amp * 0.8 * taper : 0
          let pt = CGPoint(x: q.x + nx * offset + tx * axial, y: q.y + ny * offset + ty * axial)
          if i == 0 { c.move(to: pt) } else { c.addLine(to: pt) }
        }
        c.strokePath()
      } else {
        if e.particle == "scalar" { c.setLineDash(phase: 0, lengths: [1.6, 1.2]) }
        if e.particle == "ghost" { c.setLineDash(phase: 0, lengths: [0, 1.3]) }
        c.addPath(path(e))
        c.strokePath()
        c.setLineDash(phase: 0, lengths: [])
        if ["fermion", "anti fermion"].contains(e.particle) {
          let (q, tx, ty, _, _) = frame(p, 0.55)
          let sign = e.particle == "anti fermion" ? -1.0 : 1
          arrow(q, dx: tx * sign, dy: ty * sign, c: c)
        }
      }
      let (q, _, _, nx, ny) = frame(p, 0.5)
      let sign = e.labelSide == "left" ? 1.0 : -1
      text(e.label, q.offset(nx * 4 * sign, ny * 4 * sign))
      if !e.momentum.isEmpty {
        let sign = e.momentumSide == "left" ? 1.0 : -1
        let offset = 5 * sign
        let frames = [0.32, 0.4, 0.5, 0.6, 0.68].map { frame(p, $0) }
        c.saveGState()
        c.setLineWidth(0.18)
        for (i, f) in frames.enumerated() {
          let pt = f.0.offset(f.3 * offset, f.4 * offset)
          if i == 0 { c.move(to: pt.cg) } else { c.addLine(to: pt.cg) }
        }
        c.strokePath()
        let f = e.momentumReverse ? frames.first! : frames.last!
        let dir = e.momentumReverse ? -1.0 : 1
        arrow(f.0.offset(f.3 * offset, f.4 * offset), dx: f.1 * dir, dy: f.2 * dir, size: 0.7, c: c)
        c.restoreGState()
        text(e.momentum, q.offset(nx * (offset + 2.5 * sign), ny * (offset + 2.5 * sign)))
      }
    } else if e.type == .vertex || e.type == .junction {
      let q = p[0]
      let r = e.size / 2
      let open = e.open || ["ringdot", "crossdot"].contains(e.vertexStyle)
      let box = CGRect(x: q.x - r, y: q.y - r, width: 2 * r, height: 2 * r)
      c.setFillColor((open ? NSColor.white : NSColor(hex: s.stroke)).cgColor)
      c.fillEllipse(in: box)
      c.strokeEllipse(in: box)
      if e.vertexStyle == "crossdot" {
        line(q.offset(-r * 0.7, -r * 0.7), q.offset(r * 0.7, r * 0.7), c)
        line(q.offset(-r * 0.7, r * 0.7), q.offset(r * 0.7, -r * 0.7), c)
      }
      text(e.label, q.offset(r + 3, -r - 2))
    } else if e.type == .ground {
      c.translateBy(x: p[0].x, y: p[0].y)
      c.rotate(by: Double(e.rotation) * .pi / 180)
      line(Point(0, 0), Point(0, 2.5), c)
      for (y, w) in [(2.5, 2.5), (3.8, 1.6), (5.1, 0.7)] { line(Point(-w, y), Point(w, y), c) }
    } else if e.type == .circuit {
      circuit(e, c, math, invalidate)
    }
  }
  static func circuit(
    _ e: DrawingElement, _ c: CGContext, _ math: MathRenderer?,
    _ invalidate: (@Sendable () -> Void)?
  ) {
    let a = e.points[0]
    let b = e.points[1]
    let dx = b.x - a.x
    let dy = b.y - a.y
    let len = a.distance(to: b)
    let mid = Point((a.x + b.x) / 2, (a.y + b.y) / 2)
    let scale = e.size / 12
    let half = len / 2 / scale
    c.saveGState()
    c.translateBy(x: mid.x, y: mid.y)
    c.rotate(by: atan2(dy, dx))
    c.scaleBy(x: scale, y: scale)
    func line(_ x: Double, _ y: Double, _ xx: Double, _ yy: Double) {
      self.line(Point(x, y), Point(xx, yy), c)
    }
    func poly(_ pts: [Point]) {
      c.addLines(between: pts.map(\.cg))
      c.strokePath()
    }
    var edge = 4.8
    if e.component == "C" { edge = 0.6 }
    if ["V", "I", "nos"].contains(e.component) { edge = 3.6 }
    if ["D", "leD"].contains(e.component) { edge = 2.4 }
    if e.component == "battery1" { edge = 1.1 }
    if e.component == "short" {
      line(-half, 0, half, 0)
    } else {
      line(-half, 0, -edge, 0)
      line(edge, 0, half, 0)
      if e.invert { c.rotate(by: .pi) }
      switch e.component {
      case "R":
        if e.standard == "european" {
          c.stroke(CGRect(x: -4.8, y: -1.8, width: 9.6, height: 3.6))
        } else {
          poly([
            Point(-4.8, 0), Point(-4, -1.8), Point(-2.4, 1.8), Point(-0.8, -1.8), Point(0.8, 1.8),
            Point(2.4, -1.8), Point(4, 1.8), Point(4.8, 0),
          ])
        }
      case "C":
        line(-0.6, -3.6, -0.6, 3.6)
        line(0.6, -3.6, 0.6, 3.6)
      case "L":
        c.move(to: CGPoint(x: -4.8, y: 0))
        for x in stride(from: -4.8, to: 4.7, by: 2.4) {
          c.addCurve(
            to: CGPoint(x: x + 2.4, y: 0), control1: CGPoint(x: x, y: -4),
            control2: CGPoint(x: x + 2.4, y: -4))
        }
        c.strokePath()
      case "V", "I":
        c.strokeEllipse(in: CGRect(x: -3.6, y: -3.6, width: 7.2, height: 7.2))
        if e.component == "I" {
          line(-1.8, 0, 1.8, 0)
          arrow(Point(1.1, 0), dx: 1, dy: 0, size: 0.7, c: c)
        } else if e.standard == "european" {
          line(-3.6, 0, 3.6, 0)
        } else {
          line(-2.5, 0, -0.9, 0)
          line(1.7, -0.8, 1.7, 0.8)
          line(0.9, 0, 2.5, 0)
        }
      case "battery1":
        line(1.1, -3.6, 1.1, 3.6)
        line(-1.1, -1.8, -1.1, 1.8)
      case "D", "leD":
        poly([Point(-2.4, -2.4), Point(2.4, 0), Point(-2.4, 2.4), Point(-2.4, -2.4)])
        line(2.4, -2.4, 2.4, 2.4)
        if e.component == "leD" {
          for x in [0.0, 2] {
            line(x, -3, x + 1.5, -4.5)
            arrow(Point(x + 1.5, -4.5), dx: 1, dy: -1, size: 0.5, c: c)
          }
        }
      case "nos":
        line(-3.6, 0, 1.8, -2.5)
        c.setFillColor(NSColor.white.cgColor)
        for x in [-3.6, 3.6] {
          let r = CGRect(x: x - 0.4, y: -0.4, width: 0.8, height: 0.8)
          c.fillEllipse(in: r)
          c.strokeEllipse(in: r)
        }
      default: break
      }
    }
    c.restoreGState()
    c.setFillColor(NSColor(hex: e.style.stroke).cgColor)
    if e.terminals != "none" {
      for (pt, ch) in [(a, e.terminals.first!), (b, e.terminals.last!)] where ch == "*" || ch == "o"
      {
        let box = CGRect(x: pt.x - 0.65, y: pt.y - 0.65, width: 1.3, height: 1.3)
        c.setFillColor((ch == "o" ? NSColor.white : NSColor(hex: e.style.stroke)).cgColor)
        c.fillEllipse(in: box)
        c.strokeEllipse(in: box)
      }
    }
    let tx = len > 0 ? dx / len : 1
    let ty = len > 0 ? dy / len : 0
    let nx = ty
    let ny = -tx
    func text(_ t: String, _ dist: Double) {
      label(
        t, at: mid.offset(nx * dist, ny * dist), color: e.style.stroke, c: c, renderer: math,
        invalidate: invalidate)
    }
    text(e.label, (e.labelSide == "left" ? 1 : -1) * (e.size * 0.35 + 3))
    if !e.voltage.isEmpty {
      let offset = e.size * 0.35 + 6
      let pa = mid.offset(-tx * len * 0.3 + nx * offset, -ty * len * 0.3 + ny * offset)
      let pb = mid.offset(tx * len * 0.3 + nx * offset, ty * len * 0.3 + ny * offset)
      if e.standard == "american" {
        label("+", at: pa, color: e.style.stroke, c: c, renderer: math, invalidate: invalidate)
        label("-", at: pb, color: e.style.stroke, c: c, renderer: math, invalidate: invalidate)
      } else {
        self.line(pa, pb, c)
        arrow(pb, dx: tx, dy: ty, size: 0.7, c: c)
      }
      text(e.voltage, offset + 3)
    }
    if !e.current.isEmpty {
      let offset = -(e.size * 0.35 + 4)
      let pa = mid.offset(-tx * len * 0.2 + nx * offset, -ty * len * 0.2 + ny * offset)
      let pb = mid.offset(tx * len * 0.2 + nx * offset, ty * len * 0.2 + ny * offset)
      self.line(pa, pb, c)
      arrow(pb, dx: tx, dy: ty, size: 0.7, c: c)
      text(e.current, offset - 3)
    }
  }
}
extension CGPDFPage {
  fileprivate var width: Double { getBoxRect(.mediaBox).width }
  fileprivate var height: Double { getBoxRect(.mediaBox).height }
}
