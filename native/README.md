# TikZ Draw Native

Swift / SwiftUI / AppKit / Core Graphics で実装した macOS アプリです。
描画、図形モデル、TikZ出力、ソース読込までSwiftで動作し、アプリ実行時にNode.jsやWebViewは使いません。

## Xcodeで開く

`TikZDraw.xcodeproj` をXcodeで開き、Scheme「TikZDrawNative」、実行先「My Mac」を選んで実行します。
外部Swiftパッケージの取得は不要です。macOS 13以降を対象にし、開発時はXcode 27.3で確認しています。
ローカルビルドはad-hoc署名で、Developer IDやAppleの公証は設定していません。

コマンドラインでは、リポジトリのルートで次を実行します。

```sh
native/scripts/build.sh
```

`dist/TikZ Draw Native.app` を生成します。Apple Silicon向けです。
アイコンの原画は `assets/native-icon.png` で、ビルド時にmacOS用の `AppIcon.icns` を生成します。
Xcodeでアイコンを更新する場合は、先に `native/scripts/update-icon.sh` を実行してください。
スクリプトはXcode.appのDeveloperディレクトリをコマンド内で指定するため、システムのxcode-select設定を変えません。

リポジトリのルートで `make install` を実行すると、Releaseビルド後に
`/Applications/TikZ Draw Native.app` へインストールします。
保存先は `APPLICATIONS_DIR` で指定できます。既存アプリは終了してから更新します。
署名を検証したコピーを配置し、同じbundle IDの旧版があれば退避して保持します。

## 検証

```sh
# Swiftのモデル・保存・TikZ出力・読込の互換性
swift test --package-path native

# コア検査、Releaseビルド、実アプリの操作検査
native/scripts/test.sh
```

操作検査は作業領域外のウインドウを使います。設定・クリップボード・復旧ドラフトは検査用に分離しています。
数式のPDF検査には `/Library/TeX/texbin` のpdfLaTeX・LuaLaTeXとluatexjaが必要です。
結果と画面画像は `test-output/native-integration/` に生成します。
Xcodeでコア検査だけを実行する場合は、`Package.swift` を別途開いてテストできます。

## 構成

| 場所                                      | 役割                                          |
| ----------------------------------------- | --------------------------------------------- |
| `Sources/TikZDrawCore/Model.swift`        | Codableモデル・入力検証・幾何操作             |
| `Sources/TikZDrawCore/TikZExporter.swift` | 通常図形・専門図形・ハッチのTeX出力           |
| `Sources/TikZDrawCore/TikZReader.swift`   | 対応するTeX構文を直接解析                     |
| `App/DrawingDocument.swift`               | NSDocument、保存、開く、下書き復旧、書き出し  |
| `App/EditorSession.swift`                 | 編集状態とUndo/Redo                           |
| `App/DrawingCanvas.swift`                 | マウス・キー操作、選択、制御点、ズーム        |
| `App/DrawingRenderer.swift`               | Core Graphicsによる図形・専門記号・ハッチ描画 |
| `App/WorkspaceView.swift`                 | SwiftUIのパレット・インスペクタ・ソース編集欄 |
| `App/MathRenderer.swift`                  | ローカルTeXによる非同期PDF数式プレビュー      |
| `App/NativeSelfTest.swift`                | 実アプリのイベント・保存・数式検査            |
| `Tests/TikZDrawCoreTests/`                | 既存作図例・全種類の互換性検査                |

`Resources/Samples/` の作図例と検査用Fixturesは、移植時のElectron版v0.3を基準に固定しています。
`scripts/create-compatibility-fixtures.mjs` は基準例を生成する開発専用ツールで、通常のビルド・テストには不要です。
アプリの配布方法・使い方は[ルートのREADME](../README.md)、設計は[DESIGN.md](../DESIGN.md)を参照してください。
