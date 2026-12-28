import XCTest

@testable import TikZDrawCore

final class CompatibilityTests: XCTestCase {
  func testMalformedJSONCannotRepairInvalidFieldsSilently() throws {
    var d = Drawing()
    d.elements = [DrawingElement(.feynman, [Point(10, 10), Point(30, 10)])]
    var object = try JSONSerialization.jsonObject(with: d.encoded()) as! [String: Any]
    var elements = object["elements"] as! [[String: Any]]
    elements[0]["points"] = [["x": 10, "y": 10], ["x": 30, "y": 10]]
    object["elements"] = elements
    XCTAssertThrowsError(try Drawing.decode(JSONSerialization.data(withJSONObject: object)))
    object = try JSONSerialization.jsonObject(with: d.encoded()) as! [String: Any]
    elements = object["elements"] as! [[String: Any]]
    var style = elements[0]["style"] as! [String: Any]
    style["pattern"] = NSNull()
    elements[0]["style"] = style
    object["elements"] = elements
    XCTAssertThrowsError(try Drawing.decode(JSONSerialization.data(withJSONObject: object)))
  }
  func testCompleteLegacyCatalogMatchesByteForByte() throws {
    let url = Bundle.module.url(
      forResource: "catalog", withExtension: "tikzdraw", subdirectory: "Fixtures")!
    let d = try Drawing.decode(Data(contentsOf: url))
    XCTAssertEqual(d.elements.count, 41)
    for ext in ["tikz", "tex"] {
      let source = try String(
        contentsOf: url.deletingPathExtension().appendingPathExtension(ext), encoding: .utf8)
      XCTAssertEqual(try ext == "tikz" ? TikZExporter.picture(d) : TikZExporter.document(d), source)
      XCTAssertEqual(
        try TikZExporter.picture(TikZImporter.parse(source)), try TikZExporter.picture(d))
    }
  }
  let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
  func examples() throws -> [URL] {
    try FileManager.default.contentsOfDirectory(
      at: root.appendingPathComponent("examples"), includingPropertiesForKeys: nil
    ).filter { $0.pathExtension == "tikzdraw" }.sorted { $0.path < $1.path }
  }
  func testEveryLegacyFileRoundTripsAsJSONAndProducesIdenticalTikZ() throws {
    let files = try examples()
    XCTAssertEqual(files.count, 6)
    for file in files {
      let d = try Drawing.decode(Data(contentsOf: file))
      XCTAssertEqual(try Drawing.decode(d.encoded()), d, file.lastPathComponent)
      let expected = try String(
        contentsOf: file.deletingPathExtension().appendingPathExtension("tikz"), encoding: .utf8)
      XCTAssertEqual(try TikZExporter.picture(d), expected, file.lastPathComponent)
      let expectedTex = try String(
        contentsOf: file.deletingPathExtension().appendingPathExtension("tex"), encoding: .utf8)
      XCTAssertEqual(try TikZExporter.document(d), expectedTex, file.lastPathComponent)
    }
  }
  func testEveryLegacyTeXImportsWithAllPropertiesAndExportsIdentically() throws {
    for file in try examples() {
      for ext in ["tex", "tikz"] {
        let source = try String(
          contentsOf: file.deletingPathExtension().appendingPathExtension(ext), encoding: .utf8)
        let d = try TikZImporter.parse(source)
        let original = try Drawing.decode(Data(contentsOf: file))
        XCTAssertEqual(
          try TikZExporter.picture(d), try TikZExporter.picture(original),
          file.lastPathComponent + ext)
      }
    }
  }
  func testHandWrittenUnitsSourceEditsAndInvalidSyntax() throws {
    var d = try TikZImporter.parse(
      #"\begin{circuitikz}[american]\draw (0,0) to[R,l={$R$}] (3,0);\end{circuitikz}"#)
    XCTAssertEqual(d.elements[0].points[1].x - d.elements[0].points[0].x, 30)
    XCTAssertEqual(d.elements[0].component, "R")
    let source = try TikZExporter.picture(d).replacingOccurrences(of: "to[R,", with: "to[L,")
    d = try TikZImporter.parse(source)
    XCTAssertEqual(d.elements[0].component, "L")
    for s in [
      #"\draw[rotate=30] (0,0)--(1,1);"#, #"\draw (0,0)--(1,1)"#, #"\input{secret}"#,
      #"\foreach \x in {1,2} {}"#, #"\unknown;"#, #"\draw[pattern={Stars}] (0,0) rectangle (1,1);"#,
    ] {
      XCTAssertThrowsError(
        try TikZImporter.parse("\\begin{tikzpicture}" + s + "\\end{tikzpicture}"))
    }
  }
  func testValidationRejectsMalformedFiles() throws {
    var d = Drawing()
    d.elements = [DrawingElement(.rect, [Point(10, 10), Point(50, 40)])]
    d.elements.append(d.elements[0])
    XCTAssertThrowsError(try d.encoded())
    d.elements.removeLast()
    d.elements[0].style.pattern = Hatch()
    d.elements[0].style.pattern?.distance = 0
    XCTAssertThrowsError(try d.encoded())
    d.elements[0].style.pattern = nil
    d.elements[0].points[0].x = .nan
    XCTAssertThrowsError(try d.encoded())
  }
  func testBlankSmallPageTextEscapesMathAndGeometry() throws {
    var d = Drawing()
    d.page.width = 10
    d.page.height = 15
    XCTAssertEqual(try TikZImporter.parse(TikZExporter.document(d)).page, d.page)
    var a = DrawingElement(.text, [Point(2, 3)])
    a.text = "50% & A_B {x} \\ path\nline 2"
    var b = a
    b.id = "b"
    b.math = true
    b.text = "\\frac{a_1}{b^2}"
    d.elements = [a, b]
    XCTAssertEqual(
      try TikZExporter.picture(TikZImporter.parse(TikZExporter.document(d))),
      try TikZExporter.picture(d))
    var line = DrawingElement(.line, [Point(1, 2), Point(5, 2)])
    line.resize(width: 10, height: 4)
    XCTAssertEqual(line.points[1], Point(11, 6))
    line.translate(2, 3)
    XCTAssertEqual(line.points[0], Point(3, 5))
    let ps = linearControls(Point(10, 20), Point(70, 50))
    XCTAssertEqual(cubicPoint(ps, 0.5), Point(40, 35))
  }
}
