import AppKit
import SwiftUI
import UniformTypeIdentifiers

#if canImport(TikZDrawCore)
  import TikZDrawCore
#endif

extension UTType {
  static let tikzDrawing = UTType(exportedAs: "jp.tetsuosnd.tikzdraw", conformingTo: .json)
}
@MainActor final class DrawingDocument: NSDocument {
  let session = EditorSession()
  var recoveryID = UUID().uuidString
  override init() {
    super.init()
    undoManager = UndoManager()
    session.document = self
    fileType = UTType.tikzDrawing.identifier
  }
  override class var autosavesInPlace: Bool { true }
  override func data(ofType typeName: String) throws -> Data {
    let data = try session.drawing.encoded()
    if session.sourceEditing {
      guard session.sourceText.utf8.count <= 2_000_000 else {
        throw DrawingError("ソースは2 MB以下にしてください。")
      }
      var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
      object["nativeSourceDraft"] = ["kind": session.sourceKind, "text": session.sourceText]
      return try JSONSerialization.data(
        withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }
    return data
  }
  override func read(from data: Data, ofType typeName: String) throws {
    let drawing = try Drawing.decode(data)
    let object = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    var source: String?
    var kind = "tikz"
    if let value = object?["nativeSourceDraft"] {
      guard let draft = value as? [String: String], let text = draft["text"], let k = draft["kind"],
        ["tikz", "tex"].contains(k), text.utf8.count <= 2_000_000
      else { throw DrawingError("ソース下書きの形式が不正です。") }
      source = text
      kind = k
    }
    // NSDocument's synchronous reader runs on the main thread; concurrent reads are disabled.
    MainActor.assumeIsolated {
      session.drawing = drawing
      session.sourceEditing = source != nil
      session.sourceText = source ?? ""
      session.sourceKind = kind
    }
  }
  override class func canConcurrentlyReadDocuments(ofType typeName: String) -> Bool { false }
  override func makeWindowControllers() {
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1380, height: 900),
      styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false
    )
    window.minSize = NSSize(width: 1100, height: 740)
    window.title = "TikZ Draw"
    window.titlebarAppearsTransparent = true
    window.center()
    let host = NSHostingView(rootView: WorkspaceView(session: session))
    window.contentView = host
    let controller = NSWindowController(window: window)
    addWindowController(controller)
  }
  override func close() {
    removeRecovery()
    super.close()
  }
  override func save(_ sender: Any?) {
    super.save(sender)
    if !isDocumentEdited { removeRecovery() }
  }
  @objc func exportTikZ(_ sender: Any?) { exportFile("tikz") }
  @objc func exportTeX(_ sender: Any?) { exportFile("tex") }
  @objc func exportPDF(_ sender: Any?) {
    guard !session.sourceEditing else {
      session.message = "ソースを図に反映してからPDFを書き出してください"
      return
    }
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.pdf]
    panel.nameFieldStringValue = session.drawing.name + ".pdf"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try session.canvas?.pdfData().write(to: url, options: .atomic)
      session.message = "編集画面のPDFを書き出しました"
    } catch { session.report(error) }
  }
  func exportFile(_ kind: String) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [UTType(filenameExtension: kind) ?? .plainText]
    panel.nameFieldStringValue = session.drawing.name + "." + kind
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      let text: String
      if session.sourceEditing {
        guard session.sourceKind == kind else { throw DrawingError("編集中のソースと同じ形式を選ぶか、図に反映してください。") }
        text = session.sourceText
      } else {
        text =
          try kind == "tex"
          ? TikZExporter.document(session.drawing) : TikZExporter.picture(session.drawing)
      }
      try text.write(to: url, atomically: true, encoding: .utf8)
      session.message = "\(url.lastPathComponent) を書き出しました"
    } catch { session.report(error) }
  }
  @objc func duplicateShapes(_ sender: Any?) { session.duplicate() }
  @objc func delete(_ sender: Any?) { session.deleteSelection() }
  @objc func selectAll(_ sender: Any?) {
    guard !session.sourceEditing else { return }
    session.selection = Set(session.drawing.elements.map(\.id))
  }
  @objc func copy(_ sender: Any?) { session.copyShapes() }
  @objc func cut(_ sender: Any?) {
    session.copyShapes()
    session.deleteSelection()
  }
  @objc func paste(_ sender: Any?) { session.pasteShapes() }
  @objc func fitDrawing(_ sender: Any?) { session.canvas?.fit() }
  @objc func toggleFeynman(_ sender: Any?) { session.feynmanEnabled.toggle() }
  @objc func toggleCircuit(_ sender: Any?) { session.circuitEnabled.toggle() }
  @objc func undoEdit(_ sender: Any?) { if !session.sourceEditing { undoManager?.undo() } }
  @objc func redoEdit(_ sender: Any?) { if !session.sourceEditing { undoManager?.redo() } }
  override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
    if item.action == #selector(toggleFeynman(_:)) {
      (item as? NSMenuItem)?.state = session.feynmanEnabled ? .on : .off
    }
    if item.action == #selector(toggleCircuit(_:)) {
      (item as? NSMenuItem)?.state = session.circuitEnabled ? .on : .off
    }
    if [
      #selector(delete(_:)), #selector(duplicateShapes(_:)), #selector(cut(_:)),
      #selector(copy(_:)),
    ].contains(item.action) {
      return !session.sourceEditing && !session.selection.isEmpty
    }
    if item.action == #selector(undoEdit(_:)) {
      return !session.sourceEditing && undoManager?.canUndo == true
    }
    if item.action == #selector(redoEdit(_:)) {
      return !session.sourceEditing && undoManager?.canRedo == true
    }
    return super.validateUserInterfaceItem(item)
  }
  struct Recovery: Codable {
    var drawing: Drawing
    var source: String?
    var sourceKind: String
    var originalPath: String?
  }
  static var recoveryFolder: URL {
    if let output = NativePreferences.testOutput {
      return output.appendingPathComponent("Recovery", isDirectory: true)
    }
    return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("TikZDrawNative/Recovery", isDirectory: true)
  }
  func writeRecovery() {
    do {
      try FileManager.default.createDirectory(
        at: Self.recoveryFolder, withIntermediateDirectories: true)
      let state = Recovery(
        drawing: session.drawing, source: session.sourceEditing ? session.sourceText : nil,
        sourceKind: session.sourceKind, originalPath: fileURL?.path)
      let data = try JSONEncoder().encode(state)
      try data.write(
        to: Self.recoveryFolder.appendingPathComponent(recoveryID + ".json"), options: .atomic)
    } catch { session.message = "復旧用ドラフトを保存できませんでした：" + error.localizedDescription }
  }
  func removeRecovery() {
    try? FileManager.default.removeItem(
      at: Self.recoveryFolder.appendingPathComponent(recoveryID + ".json"))
  }
}
@MainActor final class DrawingDocumentController: NSDocumentController {
  override func openDocument(_ sender: Any?) {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.tikzDrawing, .json, .plainText]
    panel.allowsMultipleSelection = true
    guard panel.runModal() == .OK else { return }
    for url in panel.urls {
      openDocument(withContentsOf: url, display: true) { _, _, error in
        if let error { NSApp.presentError(error) }
      }
    }
  }
  override func openDocument(
    withContentsOf url: URL, display displayDocument: Bool,
    completionHandler: @escaping (NSDocument?, Bool, Error?) -> Void
  ) {
    if ["tex", "tikz"].contains(url.pathExtension.lowercased()) {
      do {
        let size = (try url.resourceValues(forKeys: [.fileSizeKey])).fileSize ?? 0
        guard size <= 2_000_000 else { throw DrawingError("ソースは2 MB以下にしてください。") }
        let text = try String(contentsOf: url, encoding: .utf8)
        let drawing = try TikZImporter.parse(
          text, name: url.deletingPathExtension().lastPathComponent)
        let doc = DrawingDocument()
        doc.session.drawing = drawing
        doc.updateChangeCount(.changeDone)
        addDocument(doc)
        noteNewRecentDocumentURL(url)
        doc.makeWindowControllers()
        if displayDocument { doc.showWindows() }
        completionHandler(doc, false, nil)
      } catch { completionHandler(nil, false, error) }
    } else {
      super.openDocument(
        withContentsOf: url, display: displayDocument, completionHandler: completionHandler)
    }
  }
  override func documentClass(forType typeName: String) -> AnyClass? { DrawingDocument.self }
  override var defaultType: String? { UTType.tikzDrawing.identifier }
  override func makeUntitledDocument(ofType typeName: String) throws -> NSDocument {
    DrawingDocument()
  }
  override func makeDocument(withContentsOf url: URL, ofType typeName: String) throws -> NSDocument
  { try DrawingDocument(contentsOf: url, ofType: typeName) }
  func recoverDrafts() {
    guard
      let files = try? FileManager.default.contentsOfDirectory(
        at: DrawingDocument.recoveryFolder, includingPropertiesForKeys: nil), !files.isEmpty
    else { return }
    let alert = NSAlert()
    alert.messageText = "前回の未保存ドラフトを復元しますか？"
    alert.informativeText = "\(files.count)件の復旧用ドラフトがあります。"
    alert.addButton(withTitle: "復元")
    alert.addButton(withTitle: "後で")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    for file in files {
      do {
        let state = try JSONDecoder().decode(
          DrawingDocument.Recovery.self, from: Data(contentsOf: file))
        let doc = DrawingDocument()
        doc.session.drawing = try state.drawing.validated()
        doc.recoveryID = file.deletingPathExtension().lastPathComponent
        doc.session.sourceKind = state.sourceKind
        if let source = state.source {
          doc.session.sourceText = source
          doc.session.sourceEditing = true
        }
        addDocument(doc)
        doc.updateChangeCount(.changeDone)
        doc.makeWindowControllers()
        doc.showWindows()
      } catch { NSApp.presentError(error) }
    }
  }
}
