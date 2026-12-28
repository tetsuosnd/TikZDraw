import AppKit

@MainActor enum NativePreferences {
  static var testing: Bool { CommandLine.arguments.contains("--self-test") }
  static let suiteName = "jp.tetsuosnd.tikzdraw.tests." + UUID().uuidString
  static let store: UserDefaults = testing ? UserDefaults(suiteName: suiteName)! : .standard
  static let pasteboard: NSPasteboard =
    testing ? NSPasteboard(name: NSPasteboard.Name(suiteName)) : .general
  static var testOutput: URL? {
    guard let i = CommandLine.arguments.firstIndex(of: "--self-test"),
      CommandLine.arguments.count > i + 1
    else { return nil }
    return URL(fileURLWithPath: CommandLine.arguments[i + 1])
  }
}
