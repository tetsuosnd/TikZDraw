<img src="assets/native-icon.png" width="96" height="96" alt="TikZ Drawのアイコン">

# TikZ Draw

**マウスで図を描き、LaTeX原稿で使えるTikZソースへ。**

WinTpicのような操作感で作図する、macOSネイティブのドローアプリです。
通常の図形、ハッチ、Feynman図、回路図、LaTeX数式を扱い、
対応するTikZ / TeXソースを読み込んで図形として編集できます。
v0.4.0からSwift・SwiftUI・AppKit・Core Graphicsによる実装になりました。

[ダウンロード](https://github.com/tetsuosnd/TikZDraw/releases/tag/v0.4.1) ·
[インストール](#インストール) · [作図例](examples/) · [Xcodeで開発](native/README.md)

![TikZ Draw Native：ハッチ・プロパティ・TikZソースの編集画面](assets/native-hatches.png)

## インストール

### アプリをダウンロードする

**[v0.4.1 Native / macOS arm64 をダウンロード](https://github.com/tetsuosnd/TikZDraw/releases/download/v0.4.1/TikZ-Draw-0.4.1-macOS-arm64.zip)**

対応環境は **Apple Silicon（M1以降）、macOS 13以降** です。
ZIPを展開し、`TikZ Draw Native.app` を「アプリケーション」フォルダへ移して開いてください。
XcodeやNode.jsは不要です。チェックサムは同じReleaseの
[SHA256SUMS.txt](https://github.com/tetsuosnd/TikZDraw/releases/download/v0.4.1/SHA256SUMS.txt) にあります。

配布版はad-hoc署名で、Developer ID署名・Appleの公証は未実施です。
ダウンロードしたアプリの初回起動時に、macOSが起動を制限する場合があります。
Intel Mac・Windows用のバイナリは配布していません。

### ソースから `make install` する

XcodeをインストールしたMacでは、次のコマンドでビルドとインストールができます。
開発時はXcode 27.3で検証しています。

```sh
git clone https://github.com/tetsuosnd/TikZDraw.git
cd TikZDraw
make install
```

インストール先は `/Applications/TikZ Draw Native.app` です。
既存のアプリを更新する場合は、アプリを終了してから実行してください。
同じbundle IDの旧版は退避して保持します。

自分のユーザーだけにインストールする場合は、保存先を指定できます。

```sh
make install APPLICATIONS_DIR="$HOME/Applications"
```

## TeX環境が必要な機能

| 操作                                           | TeX環境                                                        |
| ---------------------------------------------- | -------------------------------------------------------------- |
| 基本作図・文字入力・保存・TikZ / TeXソース出力 | 不要                                                           |
| LaTeX数式のプレビュー                          | pdfLaTeX。日本語を含む場合はLuaLaTeXとluatexjaも必要           |
| 出力ソースをPDFへコンパイル                    | 図に使うTikZ・tikz-feynhand・circuitikzなどを含むTeX環境が必要 |

数式プレビューはローカルTeXで生成したPDFを表示します。
「TikZ Draw」→「設定…」からTeXのbinディレクトリを指定できます（初期値は `/Library/TeX/texbin`）。
TeXが未導入の場合や数式の構文エラー時は、数式ソースを表示します。

## 主な機能

| 機能         | 内容                                                                     |
| ------------ | ------------------------------------------------------------------------ |
| 通常作図     | 直線・矢印・折れ線・長方形・円・楕円・円弧・ベジェ曲線                   |
| 図形編集     | 制御点、数値による位置・寸法の変更、複数選択、グリッド吸着、Undo/Redo    |
| 線と塗り     | 色・線幅・線種、単色塗り、6種類のハッチと色・角度・間隔・線幅の調整      |
| 文字・数式   | 文字ラベル、LaTeX数式、数式PDFのプレビュー                               |
| 専門パレット | tikz-feynhandのFeynman図、circuitikzの回路図を個別に追加                 |
| ソース編集   | 対応するTikZ / TeXの読込、ソース編集、図への反映                         |
| 文書管理     | NSDocumentによる保存・自動保存・複数文書、未反映ソースの下書き保存・復元 |

## 最初の図を描く

1. 左側で描画ツールを選び、用紙をクリックまたはドラッグして図形を配置します。
2. 図形を選択し、右のプロパティで位置・寸法・線・塗りを調整します。
3. 「保存」で再編集用の `.tikzdraw` を保存します。
4. 「TikZ 書き出し」で原稿に取り込む `.tikz` を保存します。
   単体文書の `.tex` は「ファイル」→「単体 TeX を書き出す…」で保存できます。

左下の「作図例を開く」で、通常作図・ハッチ・Feynman図・回路図・混在図を試せます。
詳しい操作はアプリの「ヘルプ」→「TikZ Draw の使い方」にあります。

### ハッチで領域を塗る

図形を選択し、「塗り方式」→「ハッチパターン」で、
右上がり斜線・右下がり斜線・縦線・横線・格子・交差ハッチを選びます。
輪郭とは独立して、色・角度・間隔（mm）・線幅（pt）を調整できます。
選択を外して設定すると、新しく描く図形に使われます。

長方形・円・楕円・折れ線・円弧・ベジェ曲線に対応します。
開いた経路の塗りは始点と終点を直線で結んだ領域になり、輪郭は開いたままです。
作図例：[hatches.tikzdraw](examples/hatches.tikzdraw) / [PDF](examples/hatches.pdf)。

### Feynman図・回路図を描く

通常作図が初期表示です。「追加パレット…」または「表示」メニューから、
**Feynman図**と**回路図**を個別に有効にします。初期状態では両方とも非表示です。
表示設定はこのMacに保存され、パレットを非表示にしても作成済みの図は残ります。

- **Feynman図**：フェルミオン・反フェルミオン・スカラー・光子・グルーオン・ゴースト、直線・曲線・ループ、4種類の頂点、粒子名・運動量。
- **回路図**：抵抗・コンデンサ・コイル・電圧源・電流源・電池・ダイオード・LED・スイッチ・配線、接地・接続点、米式／欧式、部品名・電圧・電流・端子。

同じ用紙に通常図形と専門図形を混在できます。

<details>
<summary>Feynman図の編集画面</summary>

![FeynHandの編集画面](assets/native-feynman.png)

</details>

<details>
<summary>回路図の編集画面</summary>

![CircuiTikZの編集画面](assets/native-circuit.png)

</details>

## ソースから図を編集する

1. 「開く」で `.tikz` または `.tex` を選び、対応する構文を図形として読み込みます。
2. 下部の「ソースを編集」で座標やラベルを変更します。
3. 「図に反映」でキャンバスを更新します。変更は1回のUndoで戻せます。
4. 「保存」で再編集用の `.tikzdraw` を保存します。元のTeXファイルへJSONを上書きしません。

未対応構文のエラー時は、元の図と編集中のソースを保持します。
未反映の下書きも `.tikzdraw` に保存し、次回起動時に編集を再開できます。
保存や自動保存が下書きを図へ反映することはありません。

アプリが出力する構文に加え、数値座標の単純な手書きTikZ / CircuiTikZを読み込めます。
任意マクロ・独自スタイル・繰り返し・外部 `\input`・自動配置の逆解析は未対応です。
ソース反映後はアプリの書式へ整形し、元のコメントや字下げは保持しません。
詳しくは[ソース読込の対応範囲](docs/package-support.md)を参照してください。

## 保存形式とLaTeX原稿への取り込み

| 形式        | 用途                                                          |
| ----------- | ------------------------------------------------------------- |
| `.tikzdraw` | 図形と未反映ソースの下書きを再編集するためのファイル          |
| `.tikz`     | `tikzpicture`環境。原稿から `\input{drawing.tikz}` で読み込む |
| `.tex`      | プリアンブルを含む単体文書                                    |

`.tikz` の読み込み先では `\usepackage{tikz,amsmath,amssymb}` と
`\usetikzlibrary{arrows.meta}` を指定します。
ハッチには `patterns.meta`、専門図形には `tikz-feynhand` / `circuitikz` も必要です。
必要なパッケージは出力冒頭のコメントに示し、単体 `.tex` では自動指定します。
英数字のみの単体 `.tex` はpdfLaTeX、日本語を含む場合はLuaLaTeXを使います。

旧版の `.tikzdraw` を読み込めます。未反映ソースの下書き復元にはネイティブ版が必要です。
旧Electron版のアプリとソースは [v0.3.0](https://github.com/tetsuosnd/TikZDraw/releases/tag/v0.3.0) に残しています。

## 表示と対応範囲

専門記号の寸法・波線の位相・矢印・ラベル配置は編集用の概略です。
「編集画面をPDFへ…」もこの表示を書き出します。最終的な見た目はTeXをコンパイルしたPDFで確認してください。
日本語ラベルを含むTikZを原稿へ取り込む場合は、原稿側にも日本語環境が必要です。
WinTpic形式の読込・変換は未対応です。

## 開発

`native/TikZDraw.xcodeproj` をXcodeで開き、Scheme「TikZDrawNative」、実行先「My Mac」を選びます。
外部Swiftパッケージの取得やNode.jsは不要です。

リポジトリのルートでは、次のコマンドを使えます。

| コマンド       | 内容・出力先                                           |
| -------------- | ------------------------------------------------------ |
| `make build`   | Release版を `dist/TikZ Draw Native.app` に生成         |
| `make install` | ビルド後、`/Applications/TikZ Draw Native.app` に配置  |
| `make test`    | Swiftの互換性検査・Releaseビルド・実アプリの操作検査   |
| `make package` | `dist/native-release/` に配布用ZIPとチェックサムを生成 |

実アプリの操作検査には、`/Library/TeX/texbin` のpdfLaTeX・LuaLaTeXとluatexjaが必要です。
検査結果と画面画像は `test-output/native-integration/` に生成します。
`dist/`・ビルド生成物・検査ログはGit管理の対象外です。
移植元の `core/`・`ui/`・`desktop/` は互換性の参照用に保持し、ネイティブアプリには同梱しません。

## ドキュメント

- [作図例と出力PDF](examples/)
- [パッケージ・ソース読込の対応範囲](docs/package-support.md)
- [Xcodeプロジェクト・開発と検証の詳細](native/README.md)
- [設計判断](DESIGN.md)
- [開発案内](CLAUDE.md)
- [現在状態・検証記録](SESSION.md)
