# TikZ Draw 開発案内

Swift / SwiftUI / AppKit / Core Graphics のmacOSネイティブ作図アプリ。UI・文書は日本語、識別子は英語。
`AGENTS.md` はこのファイルへの相対symlinkとする。

## 実行と検証

`native/TikZDraw.xcodeproj` をXcodeで開き、Scheme「TikZDrawNative」を実行する。
`native/scripts/build.sh` で `dist/TikZ Draw Native.app` を生成する。
ルートで `make install` を実行すると `/Applications/TikZ Draw Native.app` へインストールする。
開発環境はXcode 27.3、対象はmacOS 13以降のApple Silicon。
Xcodeの選択はコマンド内のDEVELOPER_DIRで行い、システムのxcode-select設定を変えない。

- `swift test --package-path native`：既存保存形式とTeX出力・読込の互換性。
- `native/scripts/test.sh`：コア検査、Releaseビルド、実アプリのマウス・キー・保存・数式PDFの検査。
- 数式の実検査には `/Library/TeX/texbin` のpdfLaTeXが必要。日本語プレビューにはLuaLaTeXとluatexjaも使う。
- 検査は設定・クリップボード・復旧データを分離し、ウインドウを作業領域外に置く。

## 構造

| 場所                                | 役割                                                             |
| ----------------------------------- | ---------------------------------------------------------------- |
| `native/Sources/TikZDrawCore/`      | Codableモデル、検証、幾何、TikZ出力、直接解析                    |
| `native/App/DrawingDocument.swift`  | NSDocument、読込・保存・下書き復旧・書き出し                     |
| `native/App/EditorSession.swift`    | 編集状態とUndo/Redo                                              |
| `native/App/DrawingCanvas.swift`    | 入力・選択・制御点・ズーム                                       |
| `native/App/DrawingRenderer.swift`  | Core Graphicsによる通常図形・専門図形・ハッチ                    |
| `native/App/WorkspaceView.swift`    | SwiftUIのパレット・プロパティ・ソース欄                          |
| `native/App/MathRenderer.swift`     | 非同期TeX→PDF数式表示                                            |
| `native/Tests/`                     | 既存作図例と全種類の互換性                                       |
| `core/`, `ui/`, `desktop/`, `test/` | 旧Electron版の参照実装と基準検査。ネイティブアプリには同梱しない |

最新状態は `SESSION.md`、設計判断は `DESIGN.md`、引き継ぎは `handovers/`。
再開時はそれらと最新の引き継ぎを読む。ネイティブ版の詳細は `native/README.md`。
パッケージの出典と逆解析の範囲は `docs/package-support.md`。
専門パレットは初期状態で非表示。表示設定は図面とは別のローカル設定。
旧 `.tikzdraw` の互換性を維持し、任意マクロを黙って落としたり元のTeXにJSONを上書きしたりしない。
ソース下書きはプロジェクトの `nativeSourceDraft` へ保存し、TikZ出力に隠しメタデータは埋め込まない。
