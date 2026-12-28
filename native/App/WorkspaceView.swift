import AppKit
import SwiftUI

#if canImport(TikZDrawCore)
  import TikZDrawCore
#endif

struct WorkspaceView: View {
  @ObservedObject var session: EditorSession
  @ObservedObject var math = MathRenderer.shared
  @State var showPalettes = false
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Image(systemName: "pencil.and.outline").font(.title2).foregroundStyle(.tint)
        Text("TikZ Draw").font(.headline)
        Text("Native").font(.caption).foregroundStyle(.secondary)
        Spacer()
        Text(session.drawing.name).foregroundStyle(.secondary)
        Spacer()
        Button("開く", systemImage: "folder") { NSDocumentController.shared.openDocument(nil) }
        Button("保存", systemImage: "square.and.arrow.down") { session.document?.save(nil) }
        Button("TikZ 書き出し", systemImage: "arrow.up.right") { session.document?.exportTikZ(nil) }
          .buttonStyle(.borderedProminent)
      }.padding(12)
      Divider()
      HSplitView {
        sidebar.frame(minWidth: 155, idealWidth: 175, maxWidth: 220)
        VStack(spacing: 0) {
          HStack {
            Toggle("グリッド", isOn: $session.gridVisible)
            Toggle("吸着", isOn: $session.snap)
            Spacer()
            Button {
              session.canvas?.fit()
            } label: {
              Image(systemName: "arrow.up.left.and.arrow.down.right")
            }.help("用紙全体を表示")
            Button {
              session.zoom = max(0.15, session.zoom / 1.15)
            } label: {
              Image(systemName: "minus.magnifyingglass")
            }
            Text("\(Int(session.zoom*100))% ").monospacedDigit().frame(width: 50)
            Button {
              session.zoom = min(4, session.zoom * 1.15)
            } label: {
              Image(systemName: "plus.magnifyingglass")
            }
          }.toggleStyle(.checkbox).controlSize(.small).padding(10)
          Divider()
          VSplitView {
            CanvasContainer(session: session).frame(minHeight: 230)
            sourcePanel.frame(minHeight: 150, idealHeight: 210, maxHeight: 500)
          }
        }.frame(minWidth: 450)
        InspectorView(session: session).frame(minWidth: 270, idealWidth: 300, maxWidth: 360)
      }
      Divider()
      HStack {
        Text(session.message).lineLimit(2).textSelection(.enabled)
        Spacer()
        Text(math.status).foregroundStyle(.secondary).lineLimit(1)
        Text("mm / TeX pt").foregroundStyle(.secondary)
      }.font(.caption).padding(.horizontal, 12).padding(.vertical, 7)
    }.frame(minWidth: 1100, minHeight: 700)
      .background(Color(nsColor: .windowBackgroundColor))
  }
  var sidebar: some View {
    VStack(alignment: .leading, spacing: 8) {
      Button("追加パレット…") { showPalettes.toggle() }.popover(isPresented: $showPalettes) {
        VStack(alignment: .leading, spacing: 14) {
          Text("追加パレット").font(.headline)
          Toggle("Feynman 図", isOn: $session.feynmanEnabled)
          Toggle("回路図", isOn: $session.circuitEnabled)
          Text("表示設定はこのMacに保存されます。").font(.caption).foregroundStyle(.secondary)
        }.padding(20).frame(width: 260)
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 3) {
          Text("通常作図").font(.caption).foregroundStyle(.secondary).padding(.vertical, 8)
          ForEach(
            [
              ("select", "選択", "cursorarrow"), ("line", "直線", "line.diagonal"),
              ("arrow", "矢印", "arrow.up.right"),
              ("polyline", "折れ線", "point.topleft.down.to.point.bottomright.curvepath"),
              ("rect", "長方形", "rectangle"), ("circle", "円", "circle"), ("ellipse", "楕円", "oval"),
              ("arc", "円弧", "circle.lefthalf.filled"),
              ("bezier", "ベジェ曲線", "point.topleft.down.to.point.bottomright.curvepath"),
              ("text", "文字", "textformat"), ("math", "数式", "function"),
            ], id: \.0
          ) { id, title, icon in toolButton(id, title, icon) }
          if session.feynmanEnabled {
            Divider().padding(.vertical, 8)
            Text("Feynman 図").font(.caption).foregroundStyle(.secondary)
            Picker("経路", selection: $session.geometry) {
              Text("直線").tag("straight")
              Text("曲線").tag("curve")
              Text("ループ").tag("loop")
            }.labelsHidden()
            ForEach(particles, id: \.0) { id, title in
              toolButton("feynman:" + id, title, "waveform.path")
            }
            ForEach(vertexStyles, id: \.self) { id in
              toolButton(
                "vertex:" + id,
                ["dot": "点", "ringdot": "白抜き点", "crossdot": "交差付き点", "blob": "有効頂点"][id]!,
                "circle.inset.filled")
            }
          }
          if session.circuitEnabled {
            Divider().padding(.vertical, 8)
            Text("回路図").font(.caption).foregroundStyle(.secondary)
            ForEach(components, id: \.0) { id, title in
              toolButton("circuit:" + id, title, "bolt.horizontal")
            }
            toolButton("ground", "接地", "arrow.down.to.line")
            toolButton("junction", "接続点", "circle.fill")
          }
        }
      }
      Divider()
      Menu("作図例を開く") {
        Button("円と接線") { session.loadSample("circle-tangent") }
        Button("ハッチ") { session.loadSample("hatches") }
        Button("Feynman 図") { session.loadSample("feynman") }
        Button("回路図") { session.loadSample("circuit") }
        Button("混在図") { session.loadSample("mixed") }
      }.disabled(session.sourceEditing)
      DisclosureGroup("図形一覧") {
        ScrollView {
          LazyVStack(alignment: .leading) {
            ForEach(Array(session.drawing.elements.enumerated()), id: \.element.id) { index, e in
              Button(
                "\(index+1)  \(e.type.label)\(e.type == .text ? "："+String(e.text.prefix(12)) : "")"
              ) {
                session.selection = [e.id]
                session.tool = "select"
              }.buttonStyle(.plain).foregroundStyle(
                session.selection.contains(e.id) ? Color.accentColor : Color.primary
              ).padding(.vertical, 3)
            }
          }
        }.frame(maxHeight: 170)
      }.font(.caption)
    }.padding(10)
  }
  func toolButton(_ id: String, _ title: String, _ icon: String) -> some View {
    Button {
      session.setTool(id)
    } label: {
      Label(title, systemImage: icon).frame(maxWidth: .infinity, alignment: .leading).padding(
        .vertical, 5
      ).padding(.horizontal, 6).background(
        session.tool == id ? Color.accentColor.opacity(0.14) : Color.clear
      ).clipShape(RoundedRectangle(cornerRadius: 5))
    }.buttonStyle(.plain).disabled(session.sourceEditing).accessibilityIdentifier("tool-" + id)
  }
  var sourcePanel: some View {
    VStack(spacing: 0) {
      HStack {
        Picker("ソース形式", selection: $session.sourceKind) {
          Text("TikZ ソース").tag("tikz")
          Text("単体 TeX").tag("tex")
        }.pickerStyle(.segmented).labelsHidden().frame(width: 230).disabled(session.sourceEditing)
        Spacer()
        Button("コピー") { session.copySource() }
        if session.sourceEditing {
          Button("取消") { session.cancelSource() }
          Button("図に反映") { session.applySource() }.buttonStyle(.borderedProminent)
        } else {
          Button("ソースを編集") { session.beginSource() }
        }
        Button("書き出し") { session.document?.exportFile(session.sourceKind) }
      }.controlSize(.small).padding(9)
      Divider()
      SourceTextView(
        text: Binding(
          get: { session.sourceEditing ? session.sourceText : session.source },
          set: {
            session.sourceText = $0
            session.sourceChanged()
          }), editable: session.sourceEditing)
    }
  }
}
struct InspectorView: View {
  @ObservedObject var session: EditorSession
  var target: DrawingElement? { session.selected.first }
  var style: Style { target?.style ?? session.defaultStyle }
  var fillStyle: Style {
    session.selected.first(where: { $0.type.fillable })?.style ?? session.defaultStyle
  }
  func editFill(_ body: (inout Style) -> Void) {
    if session.selection.isEmpty {
      body(&session.defaultStyle)
    } else {
      session.updateSelected("領域の塗り") { if $0.type.fillable { body(&$0.style) } }
    }
  }
  func textBinding(_ key: WritableKeyPath<DrawingElement, String>) -> Binding<String> {
    Binding(
      get: { target?[keyPath: key] ?? "" },
      set: { v in session.updateSelected("プロパティ") { $0[keyPath: key] = v } })
  }
  func boolBinding(_ key: WritableKeyPath<DrawingElement, Bool>) -> Binding<Bool> {
    Binding(
      get: { target?[keyPath: key] ?? false },
      set: { v in session.updateSelected("プロパティ") { $0[keyPath: key] = v } })
  }
  func shapeNumber(_ key: WritableKeyPath<DrawingElement, Double>, _ low: Double, _ high: Double)
    -> Binding<
      Double
    >
  {
    Binding(
      get: { target?[keyPath: key] ?? low },
      set: { v in
        guard v.isFinite else { return }
        session.updateSelected("プロパティ") { $0[keyPath: key] = min(high, max(low, v)) }
      })
  }
  func styleNumber(_ key: WritableKeyPath<Style, Double>) -> Binding<Double> {
    Binding(
      get: { style[keyPath: key] },
      set: { v in
        guard v.isFinite else { return }
        session.setStyle { $0[keyPath: key] = min(20, max(0.1, v)) }
      })
  }
  func styleString(_ key: WritableKeyPath<Style, String>) -> Binding<String> {
    Binding(get: { style[keyPath: key] }, set: { v in session.setStyle { $0[keyPath: key] = v } })
  }
  func colorBinding(_ key: WritableKeyPath<Style, String>) -> Binding<Color> {
    Binding(
      get: { Color(nsColor: NSColor(hex: style[keyPath: key])) },
      set: { v in session.setStyle { $0[keyPath: key] = NSColor(v).hex } })
  }
  func hatchNumber(_ key: WritableKeyPath<Hatch, Double>, _ low: Double, _ high: Double) -> Binding<
    Double
  > {
    Binding(
      get: { fillStyle.pattern?[keyPath: key] ?? low },
      set: { v in
        guard v.isFinite else { return }
        editFill {
          if $0.pattern != nil { $0.pattern![keyPath: key] = min(high, max(low, v)) }
        }
      })
  }
  var body: some View {
    Form {
      Section("プロパティ \(session.selection.count>1 ? "（複数選択）" : "")") {
        if let e = target {
          Text(e.type.label).font(.headline)
          geometryFields(e)
        } else {
          TextField(
            "図の名前",
            text: Binding(
              get: { session.drawing.name },
              set: { v in session.change("図の名前") { $0.name = String(v.prefix(200)) } }))
          pageField("幅 / mm", \.width, 10, 2000)
          pageField("高さ / mm", \.height, 10, 2000)
          pageField("グリッド / mm", \.grid, 0.1, 100)
        }
      }
      Section(target == nil ? "新しく描く図形" : "線と塗り") {
        ColorPicker("線の色", selection: colorBinding(\.stroke), supportsOpacity: false)
        num("線幅 / pt", styleNumber(\.width))
        Picker("線種", selection: styleString(\.dash)) {
          Text("実線").tag("solid")
          Text("破線").tag("dashed")
          Text("点線").tag("dotted")
        }
        Picker("矢印", selection: styleString(\.arrow)) {
          Text("なし").tag("none")
          Text("終点").tag("end")
          Text("始点").tag("start")
          Text("両端").tag("both")
        }
        if target == nil || session.selected.contains(where: { $0.type.fillable }) { fillFields }
      }
      if let e = target {
        if e.type == .text {
          Section("文字・数式") {
            TextField("ラベル", text: textBinding(\.text), axis: .vertical).lineLimit(2...6)
              .accessibilityIdentifier("label-text")
            Toggle("LaTeX 数式", isOn: boolBinding(\.math))
            num("文字サイズ / pt", shapeNumber(\.fontSize, 4, 100))
            Picker("基準位置", selection: textBinding(\.anchor)) {
              Text("中央").tag("center")
              Text("左端").tag("west")
              Text("右端").tag("east")
            }
            if e.math {
              Text("$ は不要です。TeXがなければソースを表示します。").font(.caption).foregroundStyle(.secondary)
            }
          }
        }
        if [.feynman, .vertex, .circuit, .ground, .junction].contains(e.type) { specialFields(e) }
        Section {
          HStack {
            Button("複製") { session.duplicate() }
            Button("削除", role: .destructive) { session.deleteSelection() }
          }
        }
      }
    }.formStyle(.grouped).disabled(session.sourceEditing)
  }
  @ViewBuilder func geometryFields(_ e: DrawingElement) -> some View {
    num(
      "X / mm",
      Binding(
        get: { e.bounds.minX },
        set: { v in session.updateSelected("位置") { $0.translate(v - e.bounds.minX, 0) } }))
    num(
      "Y / mm",
      Binding(
        get: { e.bounds.minY },
        set: { v in session.updateSelected("位置") { $0.translate(0, v - e.bounds.minY) } }))
    if !e.type.pointType {
      num(
        "幅 / mm",
        Binding(
          get: { e.bounds.width },
          set: { v in
            session.updateSelected("サイズ") { $0.resize(width: max(0, v), height: e.bounds.height) }
          }))
      num(
        "高さ / mm",
        Binding(
          get: { e.bounds.height },
          set: { v in
            session.updateSelected("サイズ") { $0.resize(width: e.bounds.width, height: max(0, v)) }
          }))
    }
    if e.type == .arc {
      num("開始角 / °", shapeNumber(\.startAngle, -360, 360))
      num("終了角 / °", shapeNumber(\.endAngle, -360, 360))
    }
  }
  func pageField(
    _ title: String, _ key: WritableKeyPath<Page, Double>, _ low: Double, _ high: Double
  ) -> some View {
    num(
      title,
      Binding(
        get: { session.drawing.page[keyPath: key] },
        set: { v in
          guard v.isFinite else { return }
          session.change("用紙") { $0.page[keyPath: key] = min(high, max(low, v)) }
        }))
  }
  func num(_ title: String, _ value: Binding<Double>) -> some View {
    TextField(title, value: value, format: .number.precision(.fractionLength(0...4)))
      .textFieldStyle(.roundedBorder)
  }
  var fillMode: String {
    fillStyle.pattern != nil ? "pattern" : fillStyle.fill == "none" ? "none" : "solid"
  }
  var fillFields: some View {
    Group {
      Picker(
        "塗り方式",
        selection: Binding(
          get: { fillMode },
          set: { mode in
            if session.selection.isEmpty {
              setFill(mode, &session.defaultStyle)
            } else {
              session.updateSelected("塗り方式") { e in if e.type.fillable { setFill(mode, &e.style) } }
            }
          })
      ) {
        Text("塗りなし").tag("none")
        Text("単色").tag("solid")
        Text("ハッチパターン").tag("pattern")
      }.accessibilityIdentifier("fill-mode")
      if fillMode == "solid" {
        ColorPicker(
          "塗りの色",
          selection: Binding(
            get: { Color(nsColor: NSColor(hex: fillStyle.fill)) },
            set: { value in editFill { $0.fill = NSColor(value).hex } }), supportsOpacity: false)
      }
      if let h = fillStyle.pattern {
        Picker(
          "ハッチの種類",
          selection: Binding(
            get: { Hatch.presets.firstIndex { $0.1 == h.kind && $0.2 == h.angle } ?? -1 },
            set: { v in
              guard Hatch.presets.indices.contains(v) else { return }
              editFill {
                $0.pattern?.kind = Hatch.presets[v].1
                $0.pattern?.angle = Hatch.presets[v].2
              }
            })
        ) {
          ForEach(Hatch.presets.indices, id: \.self) { i in Text(Hatch.presets[i].0).tag(i) }
          Text("任意角").tag(-1)
        }
        Picker(
          "構成",
          selection: Binding(
            get: { h.kind }, set: { v in editFill { $0.pattern?.kind = v } })
        ) {
          Text("平行線").tag("lines")
          Text("交差線").tag("hatch")
        }
        ColorPicker(
          "ハッチの色",
          selection: Binding(
            get: { Color(nsColor: NSColor(hex: h.color)) },
            set: { v in editFill { $0.pattern?.color = NSColor(v).hex } }),
          supportsOpacity: false)
        num("角度 / °", hatchNumber(\.angle, -180, 180))
        num("間隔 / mm", hatchNumber(\.distance, 0.2, 50))
        num("ハッチ線幅 / pt", hatchNumber(\.width, 0.05, 5))
      }
    }
  }
  func setFill(_ mode: String, _ s: inout Style) {
    if mode == "pattern" {
      s.fill = "none"
      if s.pattern == nil {
        s.pattern = Hatch()
        s.pattern?.color = s.stroke
      }
    } else {
      s.pattern = nil
      s.fill = mode == "solid" ? (s.fill == "none" ? "#e5f1ea" : s.fill) : "none"
    }
  }
  @ViewBuilder func specialFields(_ e: DrawingElement) -> some View {
    Section("専門図形") {
      if e.type == .feynman {
        Picker("粒子", selection: textBinding(\.particle)) {
          ForEach(particles, id: \.0) { id, label in Text(label).tag(id) }
        }
        TextField("粒子名 / LaTeX", text: textBinding(\.label))
        side("ラベルの側", textBinding(\.labelSide))
        TextField("運動量 / LaTeX", text: textBinding(\.momentum))
        side("運動量の側", textBinding(\.momentumSide))
        Toggle("運動量の反転", isOn: boolBinding(\.momentumReverse))
      }
      if e.type == .vertex {
        Picker("頂点", selection: textBinding(\.vertexStyle)) {
          ForEach(vertexStyles, id: \.self) { Text($0).tag($0) }
        }
        num("サイズ / mm", shapeNumber(\.size, 0.5, 20))
        TextField("ラベル / LaTeX", text: textBinding(\.label))
      }
      if e.type == .circuit {
        Picker("部品", selection: textBinding(\.component)) {
          ForEach(components, id: \.0) { id, label in Text(label).tag(id) }
        }
        Picker("記号規格", selection: textBinding(\.standard)) {
          Text("米式").tag("american")
          Text("欧式").tag("european")
        }
        num("部品サイズ / mm", shapeNumber(\.size, 4, 40))
        TextField("部品名 / LaTeX", text: textBinding(\.label))
        side("ラベルの側", textBinding(\.labelSide))
        TextField("電圧 / LaTeX", text: textBinding(\.voltage))
        TextField("電流 / LaTeX", text: textBinding(\.current))
        Toggle("部品を反転", isOn: boolBinding(\.invert))
        Picker("端子", selection: textBinding(\.terminals)) {
          ForEach(terminals, id: \.self) { Text($0 == "none" ? "なし" : $0).tag($0) }
        }
      }
      if e.type == .ground {
        Picker(
          "回転 / °",
          selection: Binding(
            get: { e.rotation }, set: { v in session.updateSelected("接地の向き") { $0.rotation = v } })
        ) { ForEach([0, 90, 180, 270], id: \.self) { Text("\($0)").tag($0) } }
      }
      if e.type == .junction {
        num("サイズ / mm", shapeNumber(\.size, 0.5, 10))
        Toggle("白抜き端子", isOn: boolBinding(\.open))
      }
      Text("画面は編集用の概略です。最終出力はTeXで確認してください。").font(.caption).foregroundStyle(.secondary)
    }
  }
  func side(_ title: String, _ value: Binding<String>) -> some View {
    Picker(title, selection: value) {
      Text("左側").tag("left")
      Text("右側").tag("right")
    }
  }
}

struct SourceTextView: NSViewRepresentable {
  @Binding var text: String
  var editable: Bool
  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeNSView(context: Context) -> NSScrollView {
    let view = NSTextView()
    view.isRichText = false
    view.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
    view.textContainerInset = NSSize(width: 12, height: 10)
    view.isAutomaticQuoteSubstitutionEnabled = false
    view.isAutomaticDashSubstitutionEnabled = false
    view.isAutomaticTextReplacementEnabled = false
    view.isContinuousSpellCheckingEnabled = false
    view.allowsUndo = true
    view.delegate = context.coordinator
    view.setAccessibilityIdentifier("source-editor")
    let scroll = NSScrollView()
    scroll.hasVerticalScroller = true
    scroll.documentView = view
    view.autoresizingMask = [.width]
    return scroll
  }
  func updateNSView(_ scroll: NSScrollView, context: Context) {
    context.coordinator.parent = self
    guard let view = scroll.documentView as? NSTextView else { return }
    if view.string != text { view.string = text }
    view.isEditable = editable
    view.backgroundColor = editable ? NSColor.textBackgroundColor : NSColor.controlBackgroundColor
  }
  final class Coordinator: NSObject, NSTextViewDelegate {
    var parent: SourceTextView
    init(_ parent: SourceTextView) { self.parent = parent }
    func textDidChange(_ notification: Notification) {
      if let view = notification.object as? NSTextView, parent.editable {
        parent.text = view.string
      }
    }
  }
}
