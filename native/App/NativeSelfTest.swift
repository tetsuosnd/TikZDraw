import AppKit

#if canImport(TikZDrawCore)
  import TikZDrawCore
#endif

@MainActor enum NativeSelfTest {
  static func run(output: URL) async -> Bool {
    var count = 0
    func expect(_ ok: Bool, _ title: String) throws {
      if !ok { throw DrawingError("FAIL: " + title) }
      count += 1
      print("[\(count)] PASS: \(title)")
    }
    let doc = DrawingDocument()
    let session = doc.session
    NSDocumentController.shared.addDocument(doc)
    doc.makeWindowControllers()
    guard let window = doc.windowControllers.first?.window else {
      print("FAIL: no window")
      return false
    }
    window.setFrameOrigin(NSPoint(x: -10000, y: -10000))
    window.orderFront(nil)
    defer {
      doc.updateChangeCount(.changeCleared)
      doc.close()
      NSDocumentController.shared.removeDocument(doc)
      NativePreferences.store.removePersistentDomain(forName: NativePreferences.suiteName)
    }
    do {
      try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
      await settle()
      window.contentView?.layoutSubtreeIfNeeded()
      guard let canvas = session.canvas else { throw DrawingError("Canvas was not installed") }
      session.undoManager.groupsByEvent = false
      func reset() {
        canvas.cancelGesture()
        session.drawing = Drawing()
        session.selection = []
        session.sourceEditing = false
        session.defaultStyle = Style()
        session.undoManager.removeAllActions()
        doc.updateChangeCount(.changeCleared)
      }
      func event(_ type: NSEvent.EventType, _ p: Point, flags: NSEvent.ModifierFlags = [])
        -> NSEvent
      {
        let r = canvas.pageRect
        let local = CGPoint(x: r.minX + p.x * canvas.scale, y: r.minY + p.y * canvas.scale)
        let point = canvas.convert(local, to: nil)
        return NSEvent.mouseEvent(
          with: type, location: point, modifierFlags: flags, timestamp: 0,
          windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1,
          pressure: 1)!
      }
      func draw(_ tool: String, _ a: Point, _ b: Point, flags: NSEvent.ModifierFlags = []) {
        session.setTool(tool)
        canvas.mouseDown(with: event(.leftMouseDown, a, flags: flags))
        canvas.mouseDragged(with: event(.leftMouseDragged, b, flags: flags))
        canvas.mouseUp(with: event(.leftMouseUp, b, flags: flags))
      }
      try expect(
        !session.feynmanEnabled && !session.circuitEnabled, "specialty palettes default to hidden")
      for tool in ["line", "arrow", "rect", "circle", "ellipse", "arc", "bezier"] {
        draw(tool, Point(10, 10), Point(50, 35))
      }
      try expect(
        session.drawing.elements.count == 7 && session.drawing.elements[1].style.arrow == "end",
        "native mouse events create all drag-based ordinary shapes")
      await settle()
      try expect(doc.isDocumentEdited, "native document marks drawing edits as unsaved")
      session.tool = "polyline"
      for p in [Point(20, 50), Point(40, 60), Point(60, 50)] {
        canvas.mouseDown(with: event(.leftMouseDown, p))
        canvas.mouseUp(with: event(.leftMouseUp, p))
      }
      canvas.finishPolyline()
      try expect(
        session.drawing.elements.last?.points.count == 3,
        "polyline click sequence commits on Return/double-click path")
      session.tool = "math"
      canvas.mouseDown(with: event(.leftMouseDown, Point(80, 30)))
      canvas.mouseUp(with: event(.leftMouseUp, Point(80, 30)))
      try expect(
        session.selected.first?.math == true && session.tool == "select",
        "math label insertion selects editable native inspector target")
      session.selection = [session.drawing.elements[2].id]
      canvas.mouseDown(with: event(.leftMouseDown, Point(10, 10)))
      canvas.mouseDragged(with: event(.leftMouseDragged, Point(15, 20)))
      canvas.mouseUp(with: event(.leftMouseUp, Point(15, 20)))
      try expect(
        session.drawing.elements[2].points[0] == Point(15, 20),
        "control handles edit actual rectangle geometry")
      let changed = session.drawing
      doc.undoEdit(nil)
      try expect(
        session.drawing.elements[2].points[0] == Point(10, 10),
        "NSDocument Undo restores control point edits")
      doc.redoEdit(nil)
      try expect(session.drawing == changed, "NSDocument Redo restores the exact drawing")
      reset()
      draw("line", Point(11.1, 12.2), Point(31.2, 33.3))
      try expect(
        session.drawing.elements[0].points == [Point(10, 10), Point(30, 35)],
        "grid snapping uses mm coordinates")
      draw("rect", Point(60, 10), Point(85, 20), flags: [.shift])
      try expect(
        session.drawing.elements.last!.bounds.width == session.drawing.elements.last!.bounds.height,
        "Shift constrains native rectangle proportions")
      reset()
      draw("line", Point(10, 10), Point(40, 10))
      session.tool = "select"
      canvas.mouseDown(with: event(.leftMouseDown, Point(25, 10)))
      canvas.mouseDragged(with: event(.leftMouseDragged, Point(35, 20)))
      canvas.mouseUp(with: event(.leftMouseUp, Point(35, 20)))
      try expect(
        session.drawing.elements[0].points == [Point(20, 20), Point(50, 20)],
        "selection hit testing and drag move a whole object")
      reset()
      draw("rect", Point(20, 20), Point(40, 40))
      draw("circle", Point(65, 35), Point(75, 35))
      session.tool = "select"
      canvas.mouseDown(with: event(.leftMouseDown, Point(5, 5)))
      canvas.mouseDragged(with: event(.leftMouseDragged, Point(90, 60)))
      canvas.mouseUp(with: event(.leftMouseUp, Point(90, 60)))
      try expect(session.selection.count == 2, "marquee selects multiple native shapes")
      session.copyShapes()
      session.pasteShapes()
      try expect(
        session.drawing.elements.count == 4 && Set(session.drawing.elements.map(\.id)).count == 4,
        "native pasteboard duplicates with independent IDs")
      session.deleteSelection()
      try expect(session.drawing.elements.count == 2, "delete removes selection")
      doc.undoEdit(nil)
      try expect(session.drawing.elements.count == 4, "Undo restores deleted selection data")
      session.selection = [session.drawing.elements[0].id]
      session.setStyle {
        $0.pattern = Hatch()
        $0.pattern?.angle = -27
        $0.pattern?.distance = 3.2
        $0.pattern?.width = 0.7
        $0.pattern?.color = "#cc4455"
      }
      let saved = try doc.data(ofType: UTTypeName)
      let savedURL = output.appendingPathComponent("roundtrip.tikzdraw")
      try doc.write(to: savedURL, ofType: UTTypeName)
      let reopened = try DrawingDocument(contentsOf: savedURL, ofType: UTTypeName)
      try expect(
        try Drawing.decode(saved) == reopened.session.drawing
          && reopened.session.drawing.elements[0].style.pattern?.distance == 3.2,
        "NSDocument write/read preserves editable hatches")
      reopened.close()
      let beforeSource = session.drawing
      session.beginSource()
      session.sourceText = session.sourceText.replacingOccurrences(
        of: "angle=-27", with: "angle=32")
      session.sourceChanged()
      try expect(
        session.applySource() && session.drawing.elements[0].style.pattern?.angle == 32,
        "source edits regenerate native shapes")
      doc.undoEdit(nil)
      try expect(session.drawing == beforeSource, "source application is one undoable edit")
      session.beginSource()
      let beforeInvalid = session.drawing
      session.sourceText = session.sourceText.replacingOccurrences(
        of: "pattern={Lines", with: "pattern={Stars")
      session.sourceChanged()
      try expect(
        !session.applySource() && session.sourceEditing && session.drawing == beforeInvalid,
        "unsupported source leaves drawing and draft intact")
      let draftDocument = DrawingDocument()
      try draftDocument.read(from: doc.data(ofType: UTTypeName), ofType: UTTypeName)
      try expect(
        draftDocument.session.sourceEditing
          && draftDocument.session.sourceText == session.sourceText
          && draftDocument.session.drawing == session.drawing,
        "native saves preserve invalid source drafts without applying or losing them")
      draftDocument.close()
      let recovery = try JSONDecoder().decode(
        DrawingDocument.Recovery.self,
        from: Data(
          contentsOf: DrawingDocument.recoveryFolder.appendingPathComponent(
            doc.recoveryID + ".json")))
      try expect(
        recovery.source == session.sourceText && recovery.drawing == session.drawing,
        "recovery stores invalid source separately from the diagram")
      session.cancelSource()
      reset()
      session.feynmanEnabled = true
      session.circuitEnabled = true
      session.geometry = "curve"
      for particle in particles { draw("feynman:" + particle.0, Point(10, 20), Point(60, 20)) }
      for component in components { draw("circuit:" + component.0, Point(10, 60), Point(60, 60)) }
      for tool in ["vertex:crossdot", "ground", "junction"] {
        session.tool = tool
        canvas.mouseDown(with: event(.leftMouseDown, Point(80, 50)))
        canvas.mouseUp(with: event(.leftMouseUp, Point(80, 50)))
      }
      let all = session.drawing
      session.feynmanEnabled = false
      session.circuitEnabled = false
      try expect(
        session.drawing == all && all.elements.count == 19,
        "all specialist tools create native elements and palette hiding preserves them")
      let tex = try TikZExporter.document(all)
      try tex.write(
        to: output.appendingPathComponent("native-specials.tex"), atomically: true, encoding: .utf8)
      try expect(
        try TikZExporter.picture(TikZImporter.parse(tex)) == TikZExporter.picture(all),
        "native specialists export and reimport actual TeX syntax")
      let sourceURL = output.appendingPathComponent("source.tex")
      try tex.write(to: sourceURL, atomically: true, encoding: .utf8)
      var imported: NSDocument?
      var importError: Error?
      (NSDocumentController.shared as? DrawingDocumentController)?.openDocument(
        withContentsOf: sourceURL, display: false
      ) { doc, _, error in
        imported = doc
        importError = error
      }
      try expect(
        importError == nil && imported?.fileURL == nil,
        "opening TeX creates an untitled project without overwriting its source")
      imported?.updateChangeCount(.changeCleared)
      imported?.close()
      let mathData = try await Task.detached {
        try MathRenderer.compile(
          #"\frac{a_1}{b^2}+\alpha"#, size: 12, color: "#226b61", directory: "/Library/TeX/texbin")
      }.value
      try mathData.write(to: output.appendingPathComponent("native-formula.pdf"))
      try expect(
        CGPDFDocument(CGDataProvider(data: mathData as CFData)!)?.numberOfPages == 1,
        "real TeX formulas render to native PDF without WebView")
      let japaneseMath = try await Task.detached {
        try MathRenderer.compile(
          #"\text{電圧}\,V"#, size: 12, color: "#263544", directory: "/Library/TeX/texbin")
      }.value
      try japaneseMath.write(to: output.appendingPathComponent("native-formula-japanese.pdf"))
      try expect(
        CGPDFDocument(CGDataProvider(data: japaneseMath as CFData)!)?.numberOfPages == 1,
        "Japanese formulas render with LuaLaTeX and luatexja")
      guard
        let sample = Bundle.main.url(
          forResource: "hatches", withExtension: "tikzdraw", subdirectory: "Samples")
      else { throw DrawingError("Missing bundled samples") }
      session.drawing = try Drawing.decode(Data(contentsOf: sample))
      session.selection = []
      session.gridVisible = false
      session.tool = "select"
      session.canvas?.fit()
      await settle()
      session.selection = [session.drawing.elements[0].id]
      await settle()
      try canvas.pdfData().write(to: output.appendingPathComponent("native-hatches.pdf"))
      try screenshot(window, output.appendingPathComponent("native-hatches.png"))
      session.feynmanEnabled = true
      session.loadSample("feynman")
      await settle()
      await waitForMath()
      try screenshot(window, output.appendingPathComponent("native-feynman.png"))
      session.circuitEnabled = true
      session.loadSample("circuit")
      await settle()
      await waitForMath()
      try screenshot(window, output.appendingPathComponent("native-circuit.png"))
      let report = "PASS: \(count) native integration checks\n"
      try report.write(
        to: output.appendingPathComponent("result.txt"), atomically: true, encoding: .utf8)
      print(report)
      return true
    } catch {
      print(error.localizedDescription)
      try? error.localizedDescription.write(
        to: output.appendingPathComponent("failure.txt"), atomically: true, encoding: .utf8)
      return false
    }
  }
  static let UTTypeName = "jp.tetsuosnd.tikzdraw"
  static func settle() async { try? await Task.sleep(nanoseconds: 350_000_000) }
  static func waitForMath() async {
    let end = Date().addingTimeInterval(30)
    while MathRenderer.shared.isRendering && Date() < end { await settle() }
    await settle()
  }
  static func screenshot(_ window: NSWindow, _ url: URL) throws {
    guard let view = window.contentView else { throw DrawingError("Missing view") }
    view.layoutSubtreeIfNeeded()
    view.displayIfNeeded()
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
      throw DrawingError("Missing bitmap")
    }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    guard let data = bitmap.representation(using: .png, properties: [:]) else {
      throw DrawingError("Missing PNG")
    }
    try data.write(to: url)
  }
}
