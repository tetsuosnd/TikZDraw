import AppKit
import SwiftUI

#if canImport(TikZDrawCore)
  import TikZDrawCore
#endif

@main enum NativeMain {
  @MainActor static func main() {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { app.run() }
  }
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
  let documents = DrawingDocumentController()
  var settings: NSWindow?
  func applicationDidFinishLaunching(_ notification: Notification) {
    buildMenus()
    if let i = CommandLine.arguments.firstIndex(of: "--self-test"),
      CommandLine.arguments.count > i + 1
    {
      let out = CommandLine.arguments[i + 1]
      Task { @MainActor in
        let passed = await NativeSelfTest.run(output: URL(fileURLWithPath: out))
        exit(passed ? 0 : 1)
      }
      return
    }
    documents.recoverDrafts()
    if documents.documents.isEmpty { _ = try? documents.openUntitledDocumentAndDisplay(true) }
    NSApp.activate(ignoringOtherApps: true)
  }
  func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { false }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  @objc func showSettings(_ sender: Any?) {
    if settings == nil {
      let w = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 500, height: 250), styleMask: [.titled, .closable],
        backing: .buffered, defer: false)
      w.title = "TikZ Draw 設定"
      w.contentView = NSHostingView(rootView: NativeSettings())
      w.isReleasedWhenClosed = false
      w.center()
      settings = w
    }
    settings?.makeKeyAndOrderFront(nil)
  }
  @objc func undoAction(_ sender: Any?) {
    if let editor = NSApp.keyWindow?.firstResponder as? NSTextView {
      editor.undoManager?.undo()
    } else {
      (documents.currentDocument as? DrawingDocument)?.undoEdit(sender)
    }
  }
  @objc func redoAction(_ sender: Any?) {
    if let editor = NSApp.keyWindow?.firstResponder as? NSTextView {
      editor.undoManager?.redo()
    } else {
      (documents.currentDocument as? DrawingDocument)?.redoEdit(sender)
    }
  }
  @objc func showHelp(_ sender: Any?) {
    let alert = NSAlert()
    alert.messageText = "TikZ Draw の使い方"
    alert.informativeText =
      "左でツールを選び、用紙上でドラッグして作図します。\n\n選択：クリック／Shiftで複数選択、空白をドラッグして範囲選択。\n青い点：制御点。橙の点：円弧の端点角度。\n折れ線：クリックで点を追加し、ダブルクリックかReturnで確定。Escapeで取消。\nShift：線の角度や縦横比を拘束。Option：グリッド吸着を一時解除。\n矢印キー：1 mm移動、Shift併用で10 mm。\n\n図形を選択して右でプロパティを変更します。\nFeynman図・回路図は「追加パレット…」で表示できます。\nソースを編集する場合は「図に反映」で変更を確定します。\n\n保存：⌘S、TikZ出力：⌘E、単体TeX出力：⌘⇧E。"
    alert.runModal()
  }
  func buildMenus() {
    let main = NSMenu()
    func menu(_ title: String) -> NSMenu {
      let item = NSMenuItem()
      item.title = title
      let m = NSMenu(title: title)
      item.submenu = m
      main.addItem(item)
      return m
    }
    func item(
      _ m: NSMenu, _ title: String, _ action: Selector, _ key: String = "", shift: Bool = false,
      target: AnyObject? = nil
    ) {
      let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
      if shift { i.keyEquivalentModifierMask = [.command, .shift] }
      i.target = target
      m.addItem(i)
    }
    let app = menu("TikZ Draw")
    item(app, "TikZ Draw について", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
    app.addItem(.separator())
    item(app, "設定…", #selector(showSettings(_:)), ",", target: self)
    app.addItem(.separator())
    item(app, "TikZ Draw を隠す", #selector(NSApplication.hide(_:)), "h")
    item(app, "すべて表示", #selector(NSApplication.unhideAllApplications(_:)))
    app.addItem(.separator())
    item(app, "TikZ Draw を終了", #selector(NSApplication.terminate(_:)), "q")
    let file = menu("ファイル")
    item(file, "新規", #selector(NSDocumentController.newDocument(_:)), "n")
    item(file, "開く…", #selector(NSDocumentController.openDocument(_:)), "o")
    file.addItem(.separator())
    item(file, "保存", #selector(NSDocument.save(_:)), "s")
    item(file, "別名で保存…", #selector(NSDocument.saveAs(_:)), "s", shift: true)
    item(file, "閉じる", #selector(NSWindow.performClose(_:)), "w")
    file.addItem(.separator())
    item(file, "TikZ を書き出す…", #selector(DrawingDocument.exportTikZ(_:)), "e")
    item(file, "単体 TeX を書き出す…", #selector(DrawingDocument.exportTeX(_:)), "e", shift: true)
    item(file, "編集画面をPDFへ…", #selector(DrawingDocument.exportPDF(_:)))
    let edit = menu("編集")
    item(edit, "元に戻す", #selector(undoAction(_:)), "z", target: self)
    item(edit, "やり直す", #selector(redoAction(_:)), "z", shift: true, target: self)
    edit.addItem(.separator())
    item(edit, "カット", #selector(NSText.cut(_:)), "x")
    item(edit, "コピー", #selector(NSText.copy(_:)), "c")
    item(edit, "ペースト", #selector(NSText.paste(_:)), "v")
    item(edit, "すべて選択", #selector(NSText.selectAll(_:)), "a")
    item(edit, "複製", #selector(DrawingDocument.duplicateShapes(_:)), "d")
    item(edit, "削除", #selector(DrawingDocument.delete(_:)))
    let view = menu("表示")
    item(view, "用紙全体を表示", #selector(DrawingDocument.fitDrawing(_:)), "0")
    view.addItem(.separator())
    item(view, "Feynman 図パレット", #selector(DrawingDocument.toggleFeynman(_:)))
    item(view, "回路図パレット", #selector(DrawingDocument.toggleCircuit(_:)))
    let window = menu("ウインドウ")
    item(window, "最小化", #selector(NSWindow.performMiniaturize(_:)), "m")
    item(window, "すべてを手前に", #selector(NSApplication.arrangeInFront(_:)))
    NSApp.windowsMenu = window
    let help = menu("ヘルプ")
    item(help, "TikZ Draw の使い方", #selector(showHelp(_:)), target: self)
    NSApp.helpMenu = help
    NSApp.mainMenu = main
  }
}
struct NativeSettings: View {
  @ObservedObject var math = MathRenderer.shared
  @State var directory = MathRenderer.shared.texDirectory
  var body: some View {
    Form {
      Text("数式プレビュー").font(.headline)
      TextField("TeX の bin ディレクトリ", text: $directory)
      HStack {
        Button("フォルダを選択…") {
          let panel = NSOpenPanel()
          panel.canChooseDirectories = true
          panel.canChooseFiles = false
          if panel.runModal() == .OK, let url = panel.url { directory = url.path }
        }
        Button("適用") { math.texDirectory = directory }
      }
      Text(math.available ? "pdfLaTeX を検出しています" : "TeXを検出できません。数式はソースで表示します。").font(.caption)
      Text("通常作図・保存・TikZ出力にはTeXは不要です。日本語の数式ラベルにはLuaLaTeXとluatexjaも必要です。").font(.caption)
        .foregroundStyle(.secondary)
    }.padding(20).frame(width: 500)
  }
}
