# 現在状態（2026-12-28）

ユーザー指定によりmake installのデフォルト配置先を `~/Applications/TikzDraw.app` へ変更した。
インストールスクリプト単体でも同じ配置先を使う。共有フォルダへ入れる場合はAPPLICATIONS_DIR=/Applicationsを明示する。

v0.4.2ではアプリ名をユーザー指定のTikzDraw.appへ統一した。
表示名、メニュー、Xcodeの成果物名、インストール先、配布ZIPを揃え、内部のbundle IDと設定保存先は維持する。
配布先は https://github.com/tetsuosnd/TikZDraw/releases/tag/v0.4.2 。
改名後のSwift検査7件と実操作25項目はPASS。日本語数式はLuaLaTeXのフォント名DB初期化が20秒の上限を超えたため未完了。
エンジンのログで初期化処理を確認した。改名に伴う数式コードの変更はなく、時間上限も変更していない。

v0.4.1では、ユーザーが選択したA案（ベジェ曲線と制御点）をアプリアイコンに採用した。
原画はassets/native-icon.png。ビルド時に標準サイズのICNSを生成する。
配布先は https://github.com/tetsuosnd/TikZDraw/releases/tag/v0.4.1 。
以下の機能検査はv0.4.0で実施した記録で、v0.4.1はアイコン・ビルド・署名・インストールを確認した。

v0.4.0 Nativeを実装した。Xcode 27.3、Swift、SwiftUI、AppKit、Core Graphics。
`native/TikZDraw.xcodeproj` のScheme「TikZDrawNative」を実行する。
`native/scripts/build.sh` で `dist/TikZ Draw Native.app` を生成する。
配布先は https://github.com/tetsuosnd/TikZDraw/releases/tag/v0.4.0 。
対象はApple Silicon、macOS 13以降。ad-hoc署名で、Developer ID署名・公証は未実施。

このMacでは `make install` を実行し、`/Applications/TikZ Draw Native.app` へv0.4.0をインストール済み。
署名とビルド元の実行ファイルのSHA-256一致を確認した。インストール全体は7.794秒。
ルートのMakefileから再実行でき、保存先はAPPLICATIONS_DIRで変更できる。

GitHubのREADMEをネイティブ版向けに整理した。ダウンロード版とmake installを冒頭に置き、
TeXが必要な機能、下書きの保存、専門パレット、Makefileの開発コマンドを案内する。

## 承認された移行範囲

通常図形、制御点、複数選択、グリッド吸着、ハッチ、文字・数式、Undo/Redo、
オプション表示のFeynHand・CircuiTikZ、JSON保存、TikZ/TeX出力、対応ソースの直接解析・編集をSwiftへ移植した。
既存 `.tikzdraw` を読める。アプリの実行にElectron・Node.js・WebViewは不要。
数式はローカルTeX→PDFを非同期で描画し、TeX未導入やエラーならソースを表示する。
基本作図・保存・TeX出力にはTeX環境は不要。

## 保存と下書き

NSDocumentで保存・自動保存・複数文書を管理する。TeXを開いた場合は新しい未保存文書にする。
ソースの「図に反映」は1回のUndo対象。未対応構文では図とソースを保持する。
未反映ソースは `.tikzdraw` の任意フィールド `nativeSourceDraft` に保存・復元する。
保存や自動保存で下書きを図へ反映しない。旧版は図形を読めるが下書きは復元できない。
クラッシュ時のドラフトはApplication SupportのTikZDrawNative/Recoveryに保存する。

## 検証

| 検査                | 結果                                                                                                                                  | 実測                                                                      |
| ------------------- | ------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------- |
| Swift / XCTest      | 7件PASS。6保存例＋全種類41図形のJSON往復、TikZ/単体TeXの旧版とのバイト一致、直接読込、未対応構文、不正JSON、単位と幾何                | XCTest 0.128 s                                                            |
| Release版の実操作   | 26項目PASS。マウスで全ツール、制御点、Undo/Redo、選択、コピー、保存、ソース反映と下書き、専門パレット、TeX読込、英語・日本語の数式PDF | `native/scripts/test.sh` 全体35.124 s（Swift検査＋Releaseビルド＋実操作） |
| ネイティブ出力のTeX | 伝播線全種・回路部品全種・頂点等の単体TeXをpdfLaTeXでコンパイル。エラー・Overfull・Missing characterなし                              | 1.023 s                                                                   |
| 画面とPDF           | ハッチ・Feynman図・回路図のネイティブ画面、編集画面PDF、数式PDFを表示確認                                                             | —                                                                         |
| 配布物              | Releaseビルド、ad-hoc署名、ZIP展開後の署名と実行権限を確認                                                                            | —                                                                         |

検査ログはtest-output/、代表画面はassets/native-*.png。
操作検査は設定・クリップボード・復旧データを隔離し、作業領域外のウインドウで行う。

## 対応範囲と参照

通常作図が初期表示で、専門パレットは個別に有効化する。
任意マクロ・独自スタイル・繰り返し・外部入力・plot・自動配置の逆解析は対象外。
専門記号や波線は概略表示。最終的なTeXの見た目は書き出したソースをコンパイルして確認する。
Windows/Intel配布・Apple公証は実施していない。

現行の開発案内はCLAUDE.mdとnative/README.md、設計はDESIGN.md、
ソース対応範囲はdocs/package-support.md。旧Electron実装は参照用として残し、配布アプリへ含めない。
