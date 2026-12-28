# 設計判断

- v0.4はSwift / SwiftUI / AppKitで全面的に実装する。Xcodeの通常のmacOSアプリとしてビルドする。
  NSViewRepresentableでSwiftUIへAppKitの作図キャンバスを組み込み、Core Graphicsで描画する。
- 図形モデルは値型のSwift構造体。Codableでformat version 1の `.tikzdraw` を読み書きする。
  座標は左上原点のmm、線幅・文字サイズはTeX pt（25.4 / 72.27 mm）。
  TikZ出力時には用紙高さからyを引いて数学の座標へ変換する。
- Swift版のTikZ出力と旧版の出力を、6作図例と全種類41図形の基準例でバイト単位で照合する。
  旧JavaScriptは参照用に残すが、アプリ・通常ビルド・Swift検査の実行には不要。
- ファイルの管理はNSDocument、Undo/RedoはUndoManagerを使う。編集単位の前後の文書を保持する。
  ドラッグ中はプレビューとし、確定時だけUndoへ登録する。Escapeは途中の変更を戻す。
- TeXの読込はSwiftの字句解析・均衡した括弧の解析で行う。エンジンでは実行しない。
  対応する数値座標と明示経路を直接読み取り、未知の構文は元の図とソースを保ったまま拒否する。
  TikZコメントにJSONを隠す方式は採らない。
- 未反映ソースは `.tikzdraw` の任意フィールド `nativeSourceDraft` にkindとtextを保存する。
  保存・自動保存は下書きを図に反映しない。次回読込時に編集状態へ復元する。
  旧アプリは図形部分を読めるが、この下書きは復元できない。
  クラッシュ時用にもApplication Supportへ図と下書きの復旧データを保存する。
- `.tex` / `.tikz` を開いた場合は新しい未保存文書を作り、元のソースをJSONで上書きしない。
- 数式表示はローカルのpdfLaTeX、非ASCII文字があればLuaLaTeXとluatexjaを使い、PDFをネイティブ描画する。
  非同期キューとメモリキャッシュを使用する。TeX未導入・構文エラー時は編集可能なソースを表示する。
  通常作図・保存・TeX出力にはTeX環境は必須にしない。
- 数式のエンジン起動はFoundation.Processから行い、shell escapeを無効にする。
  各処理の作業フォルダを分離し、openin_any/openout_anyをpに制限し、20秒で打ち切る。
- 通常作図が初期表示。専門パレットの表示は個別のローカル設定で、非表示でも既存の図形を保持する。
- ハッチは種類・色・角度・間隔（mm）・線幅（pt）を保持し、Core Graphicsとpatterns.metaへ同じ値を渡す。
  y軸の違いを角度へ反映する。patterns.metaは使う場合のみ指定する。
- FeynHandはcolorとfeynhandlinesizeで設定する。粒子スタイルのdraw=noneをdrawで上書きしない。
  回路の電圧方向はRP規約、部品の反転はinvertとして保持する。
- 専門記号と波線の画面表示は概略。編集画面からのPDFも同じ概略表示。
  最終的なTeXの描画は書き出したソースをコンパイルして確認する。
- ローカル配布はad-hoc署名。Developer ID署名・公証とIntel/Windows配布は別途の作業とする。

参照：[SwiftUIとAppKitの連携](https://developer.apple.com/documentation/swiftui/nsviewrepresentable)、
[NSDocument](https://developer.apple.com/documentation/appkit/nsdocument)、
[Core Graphics](https://developer.apple.com/documentation/coregraphics)。
