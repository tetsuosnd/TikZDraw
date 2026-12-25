# TikZ Draw

**マウスで図を描き、LaTeX 原稿で使える TikZ ソースへ。**

TikZ Draw は、WinTpic のような操作感で作図する Electron デスクトップアプリです。
通常の図形に加え、ハッチによる塗りつぶし、Feynman 図、回路図、LaTeX 数式を扱えます。
対応する TikZ / TeX ソースを読み込み、図形として編集することもできます。

[macOS版をダウンロード](https://github.com/tetsuosnd/TikZDraw/releases/tag/v0.3.0) ·
[作図例](examples/) · [ソース読込の対応範囲](docs/package-support.md)

![TikZ Draw v0.3：ハッチとTikZソースを表示した編集画面](assets/hatches.png)

## ダウンロード

| 配布版               | 対応環境                              | ダウンロード                                                                                                |
| -------------------- | ------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| v0.3.0 / macOS arm64 | Apple Silicon（M1以降）、macOS 13以降 | [アプリZIP](https://github.com/tetsuosnd/TikZDraw/releases/download/v0.3.0/TikZ-Draw-0.3.0-macOS-arm64.zip) |

ZIP を展開し、`TikZ Draw.app` を「アプリケーション」フォルダなどに移して開いてください。
Developer ID 署名・Apple の公証は未実施のため、初回起動時に macOS の確認が必要な場合があります。
Intel Mac・Windows 用のバイナリは配布していません。
チェックサムは同じ Release の [SHA256SUMS.txt](https://github.com/tetsuosnd/TikZDraw/releases/download/v0.3.0/SHA256SUMS.txt) で確認できます。

作図・ソースの書き出しには TeX のインストールは不要です。
書き出したソースを PDF にコンパイルする場合は、TeX 環境が必要です。

## 主な機能

- **通常作図**：直線・矢印・折れ線・長方形・円・楕円・円弧・ベジェ曲線。
- **図形編集**：制御点・数値による位置や寸法の変更、複数選択、グリッド吸着、Undo/Redo。
- **線と塗り**：色・線幅・線種、単色塗り、6種類のハッチと角度・間隔の調整。
- **文字と数式**：文字ラベルと LaTeX 数式。編集中の数式は KaTeX で表示。
- **追加パレット**：tikz-feynhand による Feynman 図、circuitikz による回路図。
- **保存とソース編集**：再編集用ファイル、TikZ / 単体 TeX の出力、対応構文の読込・図への反映。

## 最初の図を描く

1. 左側で描画ツールを選び、用紙をクリックまたはドラッグして図形を配置します。
2. 図形を選択し、右のプロパティで位置・寸法・線・塗りを調整します。
3. 「保存」で再編集用の `.tikzdraw` を保存します。
4. 「TikZ 書き出し」で原稿に取り込む `.tikz` を保存します。
   単体文書の `.tex` は「ファイル」→「単体 TeX を書き出す…」で保存できます。

「サンプルの図を開く」で作図例を試せます。操作説明は左下の「使い方」にあります。

## ハッチによる塗りつぶし

図形を選択し、右の「塗り方式」を「ハッチパターン」にします。
右上がり斜線・右下がり斜線・縦線・横線・格子・交差ハッチから選び、
色・角度・間隔（mm）・線幅（pt）を調整できます。輪郭の色や線幅とは別に設定します。
選択を外して設定すると、新しく描く図形に使われます。

長方形・円・楕円・折れ線・円弧・ベジェ曲線に対応します。
開いた経路の塗りは、始点と終点を直線で結んだ領域になります。
設定は保存・TikZ 書き出し・ソース読込で保持され、Undo/Redo も使えます。
作図例は [hatches.tikzdraw](examples/hatches.tikzdraw) と [PDF](examples/hatches.pdf) です。

## 追加パレット

通常作図がデフォルトです。「追加パレット…」または「表示」メニューから、
**Feynman 図**と**回路図**を個別に有効にします。初期状態では両方とも非表示です。
表示設定はこのマシンに保存され、パレットを非表示にしても作成済みの図は残ります。

- **Feynman 図**：フェルミオン・反フェルミオン・スカラー・光子・グルーオン・ゴースト、
  直線・曲線・ループ、4 種の頂点、粒子名と運動量・矢印。
- **回路図**：抵抗・コンデンサ・コイル・電圧源・電流源・電池・ダイオード・LED・スイッチ・配線、
  接地と接続点、米式／欧式、部品名・電圧・電流・端子。

それぞれの「作図例を開く」で試せます。同じ用紙に通常図形と専門図形を混在できます。

![FeynHand の編集画面](assets/feynman.png)

![CircuiTikZ の編集画面](assets/circuit.png)

## ソースから編集

1. 「開く」で `.tikz` または `.tex` を選ぶと、対応する構文を図形として読み込みます。
2. 下部の「ソースを編集」で座標やラベルを変更し、「図に反映」でキャンバスを更新します。
3. 反映した変更は Undo で戻せます。未対応構文のエラー時は元の図と編集中のソースを保持します。
4. 「保存」は再編集用 `.tikzdraw` に保存します。読み込んだ TeX ファイルへ JSON を上書きしません。

アプリが出力する構文に加え、数値座標の単純な手書き TikZ / CircuiTikZ を読み込めます。
任意の TeX マクロ・独自スタイル・繰り返し・外部 `\input`・自動配置の逆解析は未対応です。
ソース反映後はアプリの書式へ整形し、元のコメントや字下げは保持しません。
詳しい対応範囲は [パッケージとソース読込](docs/package-support.md) を参照してください。

## 保存形式

| 形式        | 用途                                                           |
| ----------- | -------------------------------------------------------------- |
| `.tikzdraw` | 図形を再編集するためのファイル                                 |
| `.tikz`     | `tikzpicture` 環境。原稿から `\input{drawing.tikz}` で読み込む |
| `.tex`      | プリアンブルを含む単体文書                                     |

`.tikz` の読み込み先では `\usepackage{tikz,amsmath,amssymb}` と
`\usetikzlibrary{arrows.meta}` を指定します。
ハッチを使う場合は `patterns.meta` も加えます。
専門図形を使う場合は `tikz-feynhand` / `circuitikz` も必要です。
必要なパッケージは出力冒頭のコメントに表示し、単体 `.tex` では自動指定します。
日本語のラベルがあるときは原稿側にも日本語環境が必要です。
用紙の幅は、読み込み先の原稿の本文幅に合わせて調整してください。
単体 `.tex` は英数字のみなら pdfLaTeX、日本語を含む場合は LuaLaTeX を使います。

## 表示と対応範囲

数式の編集時表示は KaTeX を使用します。実際の TeX と字形・対応コマンドは完全には一致しません。
専門図形の編集画面も概略表示です。TeX のコンパイル結果そのものを表示しているわけではなく、
波線の位相、矢印、記号の寸法、ラベルの配置には差があります。
最終的な見た目は TeX の出力 PDF で確認してください。WinTpic 形式の変換は未対応です。

## ソースから起動・ビルド

Node.js 22.12 以上と npm を用意します。

```sh
git clone https://github.com/tetsuosnd/TikZDraw.git
cd TikZDraw
npm ci
npm start
```

macOS 上では次のコマンドで `dist/TikZ Draw.app` を生成できます。

```sh
npm run build:mac
```

`dist/` と `node_modules/` は Git 管理の対象外です。
配布用アプリは [GitHub Releases](https://github.com/tetsuosnd/TikZDraw/releases) に添付しています。

### 開発時の検証

| コマンド               | 内容                                           |
| ---------------------- | ---------------------------------------------- |
| `npm test`             | 保存形式・TikZ出力・ソース読込の単体検査       |
| `npm run test:desktop` | 実 Electron での作図・編集・ファイル操作の検査 |
| `npm run test:tex`     | TeX の実コンパイルと PNG へのレンダー          |
| `npm run format:check` | コードの整形チェック                           |
| `npm run examples`     | 作図例の生成                                   |

TeX の検査には pdfLaTeX・LuaLaTeX・luatexja・TikZ・tikz-feynhand・circuitikz を含む
TeX 環境と、Poppler の `pdftoppm` が必要です。
検査用のファイルは `test-output/` に生成します。

## ドキュメント

- [作図例と出力PDF](examples/)
- [パッケージとソース読込の対応範囲](docs/package-support.md)
- [設計判断](DESIGN.md)
- [開発案内](CLAUDE.md)
- [現在の開発状態・検証記録](SESSION.md)

参照: [TikZ パス仕様](https://tikz.dev/tikz-paths)、[Electron のセキュリティ指針](https://www.electronjs.org/docs/latest/tutorial/security)。
