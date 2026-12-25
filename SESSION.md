# 現在状態（2026-12-25）

GitHub 向けの入口を README.md に集約した。ダウンロード・画面例・使い方・主要機能・
開発手順を掲載し、README.ja.md は README.md への案内として残した。
文書のみの更新で、配布版は v0.3.0 のまま。

v0.3.0 を実装した。macOS、Electron 45.4.1、日本語 UI。
通常作図に加えて tikz-feynhand / circuitikz の図形とソース読込・編集を扱う。
領域にはハッチパターンを指定できる。
更新した .app は `dist/TikZ Draw.app`。remote は `tetsuosnd/TikZDraw`。
2026-12-03 の GitHub API 確認ではリポジトリは public。ローカルの private 表記は旧状態だった。
v0.3.0 の配布先は https://github.com/tetsuosnd/TikZDraw/releases/tag/v0.3.0 。
Apple Silicon・macOS 13以降用の ZIP と SHA256SUMS.txt を登録した。
配布元ソースは 02fabf59ebc4cb029d5b1e7fdc9523410dcf9480。

## ユーザーが承認した仕様

- フェルミオン・反フェルミオン・スカラー・光子・グルーオン・ゴースト、
  頂点、曲線・ループ、粒子名・運動量を描画・編集・保存・TeX 出力する。
- 抵抗・コンデンサ・コイル・電源・電池・ダイオード・LED・スイッチ・配線・接地・接続点、
  部品名・電流・電圧・端子、米式／欧式を扱う。
- 通常作図がデフォルト。両専門パレットは初期状態で非表示。
  「追加パレット…」と「表示」メニューで個別に切替し、マシンに設定を保存する。
- パレットの表示状態に関係なく、図面の専門図形を表示・編集・保存する。
- アプリの出力と同じ構文の TikZ/TeX を読み込み、ソース編集から図へ反映する。
  未対応構文では図と編集中ソースを保持する。反映は 1 回の Undo で戻せる。
- TeX の読込後の保存は .tikzdraw の保存先を尋ね、TeX ファイルへ JSON を上書きしない。
- 旧版の通常図形ファイルを読み込める。専門図形を含む図は v0.2 以降で使う。
- 塗り方式は「塗りなし／単色／ハッチパターン」。6 種類のプリセットと、
  ハッチの色・角度・間隔（mm）・線幅（pt）を設定する。
- 長方形・円・楕円・折れ線・円弧・ベジェ曲線の領域を塗れる。
  開いた経路は始点と終点を結んだ領域を塗り、輪郭は開いた経路を保つ。
- ハッチ設定は JSON 保存・TikZ 出力・ソース読込・Undo/Redo で保持する。
  patterns.meta は使用時のみ指定する。旧ファイルはそのまま読める。

## 検証

| 検査 | 結果 | 実測 |
|---|---|---|
| npm test | 33 件 PASS（従来 24 件＋ハッチの独立性・全形状・ソース往復・不正設定等） | 0.274 s |
| npm run test:desktop | 25 件 PASS（従来 20 件＋ハッチの操作・保存・出力・反映・取消・表示） | 17.146 s |
| npm run test:tex | 12 件 PASS（従来 10 件＋全ハッチ・日本語ハッチ） | 全体 10.402 s |
| npm run build:mac | .app 生成・ad-hoc 署名検証 | 1.295 s |
| 完成した .app の起動検査 | 同梱ファイル・sandbox・KaTeX・IPC を確認、version 0.3.0 | 2.495 s |
| npm run format:check | PASS | — |

TeX 出力はエラー・Overfull・Missing character を検査し、Poppler で表示も確認した。
6 種類のハッチを画面と英語・日本語 PDF で確認した。
検証用画像は test-output/、代表画面は assets/、生成 PDF と出力例は examples/。

## 対応範囲

詳細は docs/package-support.md。対応する数値座標・明示した経路を直接解析する。
任意マクロ・独自スタイル・繰り返し・外部入力・plot・自動配置は逆解析しない。
SVG と KaTeX は編集用の概略表示で、実 TeX と字形・寸法・ラベル配置が完全には一致しない。
Windows 配布、Developer ID 署名・公証、WinTpic 形式の読込は対象外。
