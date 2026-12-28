import AppKit
import CryptoKit

#if canImport(TikZDrawCore)
  import TikZDrawCore
#endif

extension Notification.Name { static let mathRendered = Notification.Name("TikZDrawMathRendered") }
@MainActor final class MathRenderer: ObservableObject {
  static let shared = MathRenderer()
  @Published var status = "数式はローカルTeXでプレビューします"
  private var cache: [String: CGPDFPage] = [:], failed = Set<String>(), pending = Set<String>()
  private let queue = DispatchQueue(label: "jp.tetsuosnd.tikzdraw.math", qos: .userInitiated)
  var isRendering: Bool { !pending.isEmpty }
  var texDirectory: String {
    get { NativePreferences.store.string(forKey: "native.texDirectory") ?? "/Library/TeX/texbin" }
    set {
      NativePreferences.store.set(newValue, forKey: "native.texDirectory")
      reset()
    }
  }
  var available: Bool { FileManager.default.isExecutableFile(atPath: texDirectory + "/pdflatex") }
  func reset() {
    cache = [:]
    failed = []
    status = available ? "TeXプレビューを更新しました" : "TeX未検出：数式ソースを表示します"
    NotificationCenter.default.post(name: .mathRendered, object: nil)
  }
  func image(_ text: String, size: Double, color: String, invalidate: (@Sendable () -> Void)?)
    -> CGPDFPage?
  {
    let source = text + "|" + number(size) + "|" + color + "|" + texDirectory
    let key = SHA256.hash(data: Data(source.utf8)).map { String(format: "%02x", $0) }.joined()
    if let p = cache[key] { return p }
    if failed.contains(key) || pending.contains(key) { return nil }
    guard available else {
      status = "TeX未検出：数式ソースを表示します（設定でTeXの場所を指定）"
      return nil
    }
    guard text.utf8.count <= 20000 else {
      failed.insert(key)
      status = "数式が長すぎるためソースを表示します"
      return nil
    }
    pending.insert(key)
    status = "数式プレビューを生成中…"
    let directory = texDirectory
    queue.async {
      let result: Result<Data, Error> = Result {
        try Self.compile(text, size: size, color: color, directory: directory)
      }
      DispatchQueue.main.async {
        self.pending.remove(key)
        switch result {
        case .success(let data):
          if let provider = CGDataProvider(data: data as CFData), let pdf = CGPDFDocument(provider),
            let page = pdf.page(at: 1)
          {
            self.cache[key] = page
            self.status = "数式：TeXプレビュー"
          } else {
            self.failed.insert(key)
            self.status = "PDFを読めないため数式ソースを表示します"
          }
        case .failure(let error):
          self.failed.insert(key)
          self.status = "数式ソースを表示：" + error.localizedDescription
        }
        NotificationCenter.default.post(name: .mathRendered, object: nil)
        invalidate?()
      }
    }
    return nil
  }
  nonisolated static func compile(_ text: String, size: Double, color: String, directory: String)
    throws -> Data
  {
    let temp = FileManager.default.temporaryDirectory.appendingPathComponent(
      "tikzdraw-math-" + UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: temp) }
    let japanese = text.unicodeScalars.contains { $0.value > 127 }
    let engine = directory + (japanese ? "/lualatex" : "/pdflatex")
    guard FileManager.default.isExecutableFile(atPath: engine) else {
      throw DrawingError("TeXエンジンが見つかりません")
    }
    let tex =
      "\\documentclass[border=0pt]{standalone}\n\(japanese ? "\\usepackage{luatexja}\n" : "")\\usepackage{amsmath,amssymb,xcolor}\n\\begin{document}\n\\definecolor{ink}{HTML}{\(color.dropFirst())}\\color{ink}\\fontsize{\(number(size))}{\(number(size*1.2))}\\selectfont $\(text)$\n\\end{document}\n"
    try tex.write(to: temp.appendingPathComponent("formula.tex"), atomically: true, encoding: .utf8)
    let log = temp.appendingPathComponent("output.txt")
    FileManager.default.createFile(atPath: log.path, contents: nil)
    let handle = try FileHandle(forWritingTo: log)
    defer { try? handle.close() }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: engine)
    process.arguments = [
      "-no-shell-escape", "-interaction=nonstopmode", "-halt-on-error", "formula.tex",
    ]
    process.currentDirectoryURL = temp
    var env = ProcessInfo.processInfo.environment
    env["PATH"] = directory + ":/usr/bin:/bin"
    env["openin_any"] = "p"
    env["openout_any"] = "p"
    env["TEXMFVAR"] = temp.appendingPathComponent("tex-cache").path
    env["TEXMFCACHE"] = temp.appendingPathComponent("tex-cache").path
    process.environment = env
    process.standardOutput = handle
    process.standardError = handle
    try process.run()
    let deadline = Date().addingTimeInterval(20)
    while process.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.05) }
    if process.isRunning {
      process.terminate()
      Thread.sleep(forTimeInterval: 0.15)
      if process.isRunning { kill(process.processIdentifier, SIGKILL) }
      process.waitUntilExit()
      throw DrawingError("TeXの処理がタイムアウトしました")
    }
    guard process.terminationStatus == 0 else { throw DrawingError("TeXエラー。数式の構文を確認してください") }
    return try Data(contentsOf: temp.appendingPathComponent("formula.pdf"))
  }
}
