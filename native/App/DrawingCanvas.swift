import AppKit
import Combine
import SwiftUI

#if canImport(TikZDrawCore)
  import TikZDrawCore
#endif

struct CanvasContainer: NSViewRepresentable {
  @ObservedObject var session: EditorSession
  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSScrollView()
    scroll.hasVerticalScroller = true
    scroll.hasHorizontalScroller = true
    scroll.autohidesScrollers = true
    scroll.drawsBackground = true
    let canvas = DrawingCanvas(session: session)
    scroll.documentView = canvas
    scroll.contentView.postsBoundsChangedNotifications = true
    canvas.refreshFrame()
    return scroll
  }
  func updateNSView(_ view: NSScrollView, context: Context) {
    (view.documentView as? DrawingCanvas)?.refreshFrame()
  }
}
@MainActor final class DrawingCanvas: NSView {
  let session: EditorSession
  var subscriptions = Set<AnyCancellable>()
  var dragStart: Point?, before: Drawing?, handle: (String, Int)?, angleHandle: (String, Bool)?,
    marquee: CGRect?, previousSelection = Set<String>(), ghost: DrawingElement?, poly: [Point] = [],
    polyHover: Point?
  var moved = false
  var exporting = false
  var scale: Double { 72 / 25.4 * session.zoom }
  var pageRect: CGRect {
    let s = session.drawing.page
    return CGRect(
      x: max(40, (bounds.width - s.width * scale) / 2),
      y: max(40, (bounds.height - s.height * scale) / 2), width: s.width * scale,
      height: s.height * scale)
  }
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  init(session: EditorSession) {
    self.session = session
    super.init(frame: NSRect(x: 0, y: 0, width: 900, height: 600))
    session.canvas = self
    session.objectWillChange.receive(on: RunLoop.main).sink { [weak self] _ in
      self?.needsDisplay = true
    }.store(in: &subscriptions)
    NotificationCenter.default.publisher(for: .mathRendered).sink { [weak self] _ in
      self?.needsDisplay = true
    }.store(in: &subscriptions)
    NotificationCenter.default.publisher(for: NSView.frameDidChangeNotification).sink {
      [weak self] n in
      guard let self, let view = n.object as? NSClipView,
        view === self.enclosingScrollView?.contentView
      else { return }
      self.refreshFrame()
    }.store(in: &subscriptions)
    setAccessibilityIdentifier("drawing-canvas")
    setAccessibilityRole(.group)
    setAccessibilityLabel("作図キャンバス")
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
  func refreshFrame() {
    let size = enclosingScrollView?.contentSize ?? NSSize(width: 900, height: 600)
    let p = session.drawing.page
    let next = NSSize(
      width: max(size.width, p.width * scale + 80), height: max(size.height, p.height * scale + 80))
    if frame.size != next { setFrameSize(next) }
    enclosingScrollView?.contentView.postsFrameChangedNotifications = true
    needsDisplay = true
  }
  func fit() {
    guard let size = enclosingScrollView?.contentSize else { return }
    session.zoom = max(
      0.15,
      min(
        4,
        min(
          (size.width - 80) / (session.drawing.page.width * 72 / 25.4),
          (size.height - 80) / (session.drawing.page.height * 72 / 25.4))))
    refreshFrame()
  }
  func location(_ event: NSEvent, snap: Bool = true) -> Point {
    let p = convert(event.locationInWindow, from: nil)
    let rect = pageRect
    var q = Point((p.x - rect.minX) / scale, (p.y - rect.minY) / scale)
    if snap && session.snap && !event.modifierFlags.contains(.option) {
      let grid = session.drawing.page.grid
      q = Point((q.x / grid).rounded() * grid, (q.y / grid).rounded() * grid)
    }
    return Point(rounded(q.x), rounded(q.y))
  }
  override func draw(_ dirtyRect: NSRect) {
    guard let c = NSGraphicsContext.current?.cgContext else { return }
    NSColor.windowBackgroundColor.setFill()
    bounds.fill()
    let rect = pageRect
    c.setFillColor(NSColor.white.cgColor)
    c.saveGState()
    c.setShadow(
      offset: CGSize(width: 0, height: 2), blur: 10,
      color: NSColor.black.withAlphaComponent(0.1).cgColor)
    c.fill(rect)
    c.restoreGState()
    c.saveGState()
    c.translateBy(x: rect.minX, y: rect.minY)
    c.scaleBy(x: scale, y: scale)
    c.clip(
      to: CGRect(x: 0, y: 0, width: session.drawing.page.width, height: session.drawing.page.height)
    )
    if session.gridVisible && !exporting { drawGrid(c) }
    for e in session.drawing.elements {
      DrawingRenderer.draw(e, in: c, page: session.drawing.page, math: MathRenderer.shared)
    }
    if !exporting {
      if let ghost {
        c.saveGState()
        c.setAlpha(0.6)
        DrawingRenderer.draw(ghost, in: c, page: session.drawing.page, math: MathRenderer.shared)
        c.restoreGState()
      }
      if !poly.isEmpty {
        var e = DrawingElement(
          .polyline, poly + (polyHover.map { [$0] } ?? []), style: session.defaultStyle)
        if e.points.count == 1 { e.points.append(e.points[0]) }
        DrawingRenderer.draw(e, in: c, page: session.drawing.page, math: MathRenderer.shared)
      }
      drawSelection(c)
    }
    c.restoreGState()
  }
  func drawGrid(_ c: CGContext) {
    let p = session.drawing.page
    let g = p.grid
    guard g * scale >= 3 else { return }
    c.saveGState()
    c.setStrokeColor(NSColor(hex: "#dbe4df").cgColor)
    c.setLineWidth(0.5 / scale)
    for x in stride(from: 0, through: p.width, by: g) {
      c.move(to: CGPoint(x: x, y: 0))
      c.addLine(to: CGPoint(x: x, y: p.height))
    }
    for y in stride(from: 0, through: p.height, by: g) {
      c.move(to: CGPoint(x: 0, y: y))
      c.addLine(to: CGPoint(x: p.width, y: y))
    }
    c.strokePath()
    c.restoreGState()
  }
  func drawSelection(_ c: CGContext) {
    c.saveGState()
    defer { c.restoreGState() }
    c.setStrokeColor(NSColor.controlAccentColor.cgColor)
    c.setLineWidth(1 / scale)
    c.setLineDash(phase: 0, lengths: [4 / scale, 3 / scale])
    for e in session.selected { c.stroke(e.bounds.insetBy(dx: -1, dy: -1)) }
    c.setLineDash(phase: 0, lengths: [])
    if session.selected.count == 1, let e = session.selected.first {
      let size = 7 / scale
      for p in e.points {
        c.setFillColor(NSColor.white.cgColor)
        let r = CGRect(x: p.x - size / 2, y: p.y - size / 2, width: size, height: size)
        c.fillEllipse(in: r)
        c.strokeEllipse(in: r)
      }
      if e.type == .arc {
        for angle in [e.startAngle, e.endAngle] {
          let p = e.arcPoint(angle)
          c.setFillColor(NSColor.systemOrange.cgColor)
          c.fillEllipse(in: CGRect(x: p.x - size / 2, y: p.y - size / 2, width: size, height: size))
        }
      }
      if [.bezier, .feynman].contains(e.type) {
        c.setLineDash(phase: 0, lengths: [2 / scale, 2 / scale])
        DrawingRenderer.line(e.points[0], e.points[1], c)
        DrawingRenderer.line(e.points[2], e.points[3], c)
      }
    }
    if let marquee {
      c.setFillColor(NSColor.controlAccentColor.withAlphaComponent(0.1).cgColor)
      c.fill(marquee)
      c.stroke(marquee)
    }
  }
  func hit(_ p: Point) -> DrawingElement? {
    session.drawing.elements.reversed().first { e in
      if [.text, .vertex, .junction, .ground, .circuit].contains(e.type) {
        return e.bounds.insetBy(dx: -2, dy: -2).contains(p.cg)
      }
      let path = DrawingRenderer.path(e)
      let stroke = path.copy(
        strokingWithWidth: max(6 / scale, e.style.width * texPointMM + 3 / scale), lineCap: .round,
        lineJoin: .round, miterLimit: 10)
      return stroke.contains(p.cg)
        || (e.type.fillable && (e.style.fill != "none" || e.style.pattern != nil)
          && path.contains(p.cg))
    }
  }
  override func mouseDown(with event: NSEvent) {
    window?.makeFirstResponder(self)
    pointerDown(
      location(event), raw: location(event, snap: false),
      shift: event.modifierFlags.contains(.shift), clicks: event.clickCount)
  }
  func pointerDown(_ p: Point, raw: Point, shift: Bool = false, clicks: Int = 1) {
    guard !session.sourceEditing else { return }
    dragStart = p
    before = session.drawing
    moved = false
    previousSelection = session.selection
    if session.tool == "select" {
      if let e = session.selected.first, session.selected.count == 1 {
        if e.type == .arc {
          if raw.distance(to: e.arcPoint(e.startAngle)) < 7 / scale {
            angleHandle = (e.id, true)
            return
          }
          if raw.distance(to: e.arcPoint(e.endAngle)) < 7 / scale {
            angleHandle = (e.id, false)
            return
          }
        }
        if let i = e.points.indices.first(where: { raw.distance(to: e.points[$0]) < 7 / scale }) {
          handle = (e.id, i)
          return
        }
      }
      if let e = hit(raw) {
        if shift {
          if session.selection.contains(e.id) {
            session.selection.remove(e.id)
          } else {
            session.selection.insert(e.id)
          }
        } else if !session.selection.contains(e.id) {
          session.selection = [e.id]
        }
      } else {
        if !shift { session.selection = [] }
        previousSelection = session.selection
        marquee = CGRect(origin: raw.cg, size: .zero)
        dragStart = raw
      }
    } else if session.tool == "polyline" {
      if clicks > 1 {
        finishPolyline()
        return
      }
      if poly.last?.distance(to: p) ?? 1 > 0.01 { poly.append(p) }
      polyHover = p
      needsDisplay = true
    } else {
      let e = session.newShape(p, p)
      if e.type.pointType {
        session.change("\(e.type.label)を追加") { $0.elements.append(e) }
        session.selection = [e.id]
        session.tool = "select"
        before = nil
        dragStart = nil
      } else {
        ghost = e
      }
    }
    needsDisplay = true
  }
  override func mouseDragged(with event: NSEvent) {
    pointerDragged(
      location(event), raw: location(event, snap: false),
      shift: event.modifierFlags.contains(.shift), option: event.modifierFlags.contains(.option))
  }
  func pointerDragged(_ p: Point, raw: Point, shift: Bool = false, option: Bool = false) {
    guard !session.sourceEditing, let start = dragStart, let old = before else { return }
    moved = true
    if ghost != nil {
      var end = p
      if shift && [.rect, .ellipse].contains(ghost!.type) {
        let n = max(abs(p.x - start.x), abs(p.y - start.y))
        end = Point(start.x + (p.x >= start.x ? n : -n), start.y + (p.y >= start.y ? n : -n))
      }
      if shift && ghost!.type == .line {
        let angle = (atan2(p.y - start.y, p.x - start.x) / (.pi / 4)).rounded() * (.pi / 4)
        let len = start.distance(to: p)
        end = Point(start.x + len * cos(angle), start.y + len * sin(angle))
      }
      ghost = session.newShape(start, end)
    } else if let (id, isStart) = angleHandle,
      let i = session.drawing.elements.firstIndex(where: { $0.id == id })
    {
      let c = session.drawing.elements[i].points[0]
      let angle = atan2(c.y - raw.y, raw.x - c.x) * 180 / .pi
      let v = option ? angle : (angle / 5).rounded() * 5
      if isStart {
        session.drawing.elements[i].startAngle = v
      } else {
        session.drawing.elements[i].endAngle = v
      }
    } else if let (id, index) = handle,
      let i = session.drawing.elements.firstIndex(where: { $0.id == id })
    {
      session.drawing = old
      let original = session.drawing.elements[i].points[index]
      session.drawing.elements[i].points[index] = p
      if index == 0 && [.circle, .arc].contains(session.drawing.elements[i].type) {
        session.drawing.elements[i].points[1] = old.elements[i].points[1].offset(
          p.x - original.x, p.y - original.y)
      }
    } else if marquee != nil {
      marquee = CGRect(
        x: min(start.x, raw.x), y: min(start.y, raw.y), width: abs(raw.x - start.x),
        height: abs(raw.y - start.y))
    } else {
      session.drawing = old
      for i in session.drawing.elements.indices
      where session.selection.contains(session.drawing.elements[i].id) {
        session.drawing.elements[i].translate(p.x - start.x, p.y - start.y)
      }
    }
    needsDisplay = true
  }
  override func mouseUp(with event: NSEvent) { pointerUp(location(event)) }
  func pointerUp(_ p: Point) {
    defer {
      dragStart = nil
      before = nil
      handle = nil
      angleHandle = nil
      marquee = nil
      ghost = nil
      needsDisplay = true
    }
    guard !session.sourceEditing else { return }
    if let ghost, let start = dragStart, start.distance(to: p) > 0.05 {
      var d = session.drawing
      d.elements.append(ghost)
      session.commit(d, name: "\(ghost.type.label)を追加", before: before)
      session.selection = [ghost.id]
    } else if let marquee {
      session.selection = previousSelection.union(
        session.drawing.elements.filter { marquee.contains($0.bounds) }.map(\.id))
    } else if moved, let old = before {
      session.commit(
        session.drawing, name: handle != nil || angleHandle != nil ? "制御点の編集" : "移動", before: old)
    }
  }
  override func mouseMoved(with event: NSEvent) {
    if !poly.isEmpty {
      polyHover = location(event)
      needsDisplay = true
    }
  }
  override func updateTrackingAreas() {
    super.updateTrackingAreas()
    trackingAreas.forEach(removeTrackingArea)
    addTrackingArea(
      NSTrackingArea(
        rect: bounds, options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect], owner: self,
        userInfo: nil))
  }
  func finishPolyline() {
    if poly.count >= 2 {
      let e = DrawingElement(.polyline, poly, style: session.defaultStyle)
      session.change("折れ線を追加") { $0.elements.append(e) }
      session.selection = [e.id]
    }
    poly = []
    polyHover = nil
    before = nil
    dragStart = nil
    needsDisplay = true
  }
  func cancelGesture() {
    if let before { session.drawing = before }
    before = nil
    dragStart = nil
    ghost = nil
    handle = nil
    angleHandle = nil
    marquee = nil
    poly = []
    polyHover = nil
    needsDisplay = true
  }
  override func keyDown(with event: NSEvent) {
    guard !session.sourceEditing else {
      super.keyDown(with: event)
      return
    }
    switch event.keyCode {
    case 53: cancelGesture()
    case 36: finishPolyline()
    case 51, 117: session.deleteSelection()
    case 123: session.move(event.modifierFlags.contains(.shift) ? -10 : -1, 0)
    case 124: session.move(event.modifierFlags.contains(.shift) ? 10 : 1, 0)
    case 125: session.move(0, event.modifierFlags.contains(.shift) ? 10 : 1)
    case 126: session.move(0, event.modifierFlags.contains(.shift) ? -10 : -1)
    default:
      let shortcuts = [
        "v": "select", "l": "line", "a": "arrow", "p": "polyline", "r": "rect", "c": "circle",
        "e": "ellipse", "q": "arc", "b": "bezier", "t": "text", "m": "math",
      ]
      if let key = event.charactersIgnoringModifiers, let t = shortcuts[key] {
        session.setTool(t)
      } else {
        super.keyDown(with: event)
      }
    }
  }
  override func magnify(with event: NSEvent) {
    session.zoom = max(0.15, min(4, session.zoom * (1 + event.magnification)))
    refreshFrame()
  }
  func pdfData() -> Data {
    let d = session.drawing
    let page = CGRect(
      x: 0, y: 0, width: d.page.width * 72 / 25.4, height: d.page.height * 72 / 25.4)
    let data = NSMutableData()
    var media = page
    guard let consumer = CGDataConsumer(data: data as CFMutableData),
      let c = CGContext(consumer: consumer, mediaBox: &media, nil)
    else { return Data() }
    c.beginPDFPage(nil)
    c.translateBy(x: 0, y: page.height)
    c.scaleBy(x: 72 / 25.4, y: -72 / 25.4)
    c.setFillColor(NSColor.white.cgColor)
    c.fill(CGRect(x: 0, y: 0, width: d.page.width, height: d.page.height))
    for e in d.elements { DrawingRenderer.draw(e, in: c, page: d.page, math: MathRenderer.shared) }
    c.endPDFPage()
    c.closePDF()
    return data as Data
  }
}
