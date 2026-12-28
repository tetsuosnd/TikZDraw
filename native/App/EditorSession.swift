import AppKit
import Combine

#if canImport(TikZDrawCore)
  import TikZDrawCore
#endif

@MainActor final class EditorSession: ObservableObject {
  @Published var drawing = Drawing()
  @Published var selection = Set<String>()
  @Published var tool = "select"
  @Published var defaultStyle = Style()
  @Published var geometry = "straight"
  @Published var gridVisible = true
  @Published var snap = true
  @Published var zoom = 1.0
  @Published var sourceEditing = false
  @Published var sourceText = ""
  @Published var sourceKind = "tikz"
  @Published var message = "クリックして選択・ドラッグで作図"
  @Published var feynmanEnabled = NativePreferences.store.bool(forKey: "native.feynman") {
    didSet { NativePreferences.store.set(feynmanEnabled, forKey: "native.feynman") }
  }
  @Published var circuitEnabled = NativePreferences.store.bool(forKey: "native.circuit") {
    didSet { NativePreferences.store.set(circuitEnabled, forKey: "native.circuit") }
  }
  weak var document: DrawingDocument?
  weak var canvas: DrawingCanvas?
  var undoManager: UndoManager { document?.undoManager ?? fallbackUndo }
  private let fallbackUndo = UndoManager()
  var sourceBaseline = ""
  var selected: [DrawingElement] { drawing.elements.filter { selection.contains($0.id) } }
  var source: String {
    (try? sourceKind == "tex" ? TikZExporter.document(drawing) : TikZExporter.picture(drawing))
      ?? ""
  }
  func report(_ error: Error) { message = error.localizedDescription }
  func commit(_ next: Drawing, name: String, before: Drawing? = nil) {
    let old = before ?? drawing
    do { _ = try next.validated() } catch {
      drawing = old
      report(error)
      return
    }
    guard next != old else { return }
    let needsGroup = undoManager.groupingLevel == 0
    if needsGroup { undoManager.beginUndoGrouping() }
    undoManager.registerUndo(withTarget: self) { target in target.commit(old, name: name) }
    undoManager.setActionName(name)
    if needsGroup { undoManager.endUndoGrouping() }
    drawing = next
    selection.formIntersection(Set(next.elements.map(\.id)))
    document?.writeRecovery()
  }
  func change(_ name: String, _ body: (inout Drawing) -> Void) {
    guard !sourceEditing else { return }
    var next = drawing
    body(&next)
    commit(next, name: name)
  }
  func updateSelected(_ name: String, _ body: (inout DrawingElement) -> Void) {
    change(name) { d in
      for i in d.elements.indices where selection.contains(d.elements[i].id) {
        body(&d.elements[i])
      }
    }
  }
  func setStyle(_ body: (inout Style) -> Void) {
    if selection.isEmpty { body(&defaultStyle) } else { updateSelected("線と塗り") { body(&$0.style) } }
  }
  func deleteSelection() {
    updateAndClear("削除") { $0.elements.removeAll { selection.contains($0.id) } }
  }
  private func updateAndClear(_ name: String, _ body: (inout Drawing) -> Void) {
    change(name, body)
    selection = []
  }
  func duplicate() {
    guard !sourceEditing else { return }
    var copies = selected
    for i in copies.indices {
      copies[i].id = UUID().uuidString
      copies[i].translate(5, 5)
    }
    change("複製") { $0.elements += copies }
    selection = Set(copies.map(\.id))
  }
  func move(_ dx: Double, _ dy: Double) { updateSelected("移動") { $0.translate(dx, dy) } }
  func setTool(_ id: String) {
    guard !sourceEditing else { return }
    canvas?.cancelGesture()
    tool = id
    message = "\(toolLabel(id)) — 用紙で作図"
  }
  func toolLabel(_ id: String) -> String {
    if id == "select" { return "選択" }
    if id == "math" { return "数式" }
    if id == "arrow" { return "矢印" }
    let parts = id.split(separator: ":").map(String.init)
    if parts.count == 2 {
      if parts[0] == "feynman" { return particles.first { $0.0 == parts[1] }?.1 ?? id }
      if parts[0] == "circuit" { return components.first { $0.0 == parts[1] }?.1 ?? id }
      if parts[0] == "vertex" { return "頂点：" + parts[1] }
    }
    return ShapeKind(rawValue: parts[0])?.label ?? id
  }
  func newShape(_ a: Point, _ end: Point) -> DrawingElement {
    let parts = tool.split(separator: ":").map(String.init)
    let kind = ShapeKind(rawValue: parts[0]) ?? (tool == "math" ? .text : .line)
    var s = defaultStyle
    if tool == "arrow" { s.arrow = "end" }
    var p = kind.pointType ? [a] : [a, end]
    if kind == .bezier {
      let dx = end.x - a.x
      let dy = end.y - a.y
      p = [
        a, Point(a.x + dx / 3 - dy * 0.25, a.y + dy / 3 + dx * 0.25),
        Point(a.x + 2 * dx / 3 - dy * 0.25, a.y + 2 * dy / 3 + dx * 0.25), end,
      ]
    }
    if kind == .feynman {
      p = linearControls(a, end)
      if geometry == "curve" {
        for i in [1, 2] {
          p[i].x -= (end.y - a.y) * 0.35
          p[i].y += (end.x - a.x) * 0.35
        }
      }
      if geometry == "loop" {
        let dx = abs(end.x - a.x) > 1 ? end.x - a.x : 18
        let dy = abs(end.y - a.y) > 1 ? end.y - a.y : -30
        p = [a, Point(a.x + dx * 1.6, a.y + dy * 1.6), Point(a.x - dx * 1.6, a.y + dy * 1.6), a]
      }
    }
    var e = DrawingElement(kind, p, style: s)
    if kind == .feynman, parts.count > 1 { e.particle = parts[1] }
    if kind == .vertex, parts.count > 1 { e.vertexStyle = parts[1] }
    if kind == .circuit, parts.count > 1 { e.component = parts[1] }
    if tool == "math" {
      e.math = true
      e.text = "x^2"
    }
    return e
  }
  func beginSource() {
    canvas?.cancelGesture()
    sourceText = source
    sourceBaseline = sourceText
    sourceEditing = true
    message = "ソースを編集し「図に反映」を押してください"
  }
  func sourceChanged() {
    document?.updateChangeCount(.changeDone)
    document?.writeRecovery()
  }
  @discardableResult func applySource() -> Bool {
    do {
      let next = try TikZImporter.parse(sourceText, name: drawing.name)
      let old = drawing
      sourceEditing = false
      commit(next, name: "ソースの反映", before: old)
      if next == old { document?.updateChangeCount(.changeDone) }
      selection = []
      message = "ソースを図に反映しました"
      return true
    } catch {
      report(error)
      return false
    }
  }
  func cancelSource() {
    sourceEditing = false
    sourceText = ""
    document?.updateChangeCount(.changeDone)
    document?.writeRecovery()
    message = "ソース編集を取り消しました"
  }
  func copySource() {
    NativePreferences.pasteboard.clearContents()
    NativePreferences.pasteboard.setString(sourceEditing ? sourceText : source, forType: .string)
  }
  func loadSample(_ name: String) {
    guard
      let url = Bundle.main.url(
        forResource: name, withExtension: "tikzdraw", subdirectory: "Samples")
    else {
      message = "作図例が見つかりません"
      return
    }
    do {
      let d = try Drawing.decode(Data(contentsOf: url))
      change("作図例") { $0 = d }
      selection = []
      canvas?.fit()
      message = "「\(d.name)」の作図例を開きました"
    } catch { report(error) }
  }
  func copyShapes() {
    guard !sourceEditing else { return }
    var d = drawing
    d.elements = selected
    if let data = try? d.encoded() {
      NativePreferences.pasteboard.clearContents()
      NativePreferences.pasteboard.setData(
        data, forType: NSPasteboard.PasteboardType("jp.tetsuosnd.tikzdraw.shapes"))
    }
  }
  func pasteShapes() {
    guard !sourceEditing,
      let data = NativePreferences.pasteboard.data(
        forType: NSPasteboard.PasteboardType("jp.tetsuosnd.tikzdraw.shapes")),
      let d = try? Drawing.decode(data)
    else { return }
    var copies = d.elements
    for i in copies.indices {
      copies[i].id = UUID().uuidString
      copies[i].translate(5, 5)
    }
    change("ペースト") { $0.elements += copies }
    selection = Set(copies.map(\.id))
  }
}
