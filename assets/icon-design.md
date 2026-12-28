# ネイティブ版のアイコン

ユーザーが3案からA案（ベジェ曲線と制御点）を採用した。
原画は `native-icon.png`。組込みのimage_genで生成したPNGを、デザインを変更せず保存している。
他の候補は採用していない。

## 生成プロンプト

Use case: logo-brand. Asset type: a proposed macOS desktop app icon for TikZ Draw, a native scientific vector drawing editor that exports TikZ source. Generate ONE square high-resolution icon, centered and front-facing, with transparent space outside its rounded-square tile. Concept A: precise Bézier craft. Deep forest teal tile (#226b61 to #164f4b), warm ivory rising S-shaped cubic Bézier curve, two confidently drawn ivory circular endpoints, and two small muted-gold square control handles connected by very subtle fine guide segments. Strong simple silhouette, generous padding, curve as the unmistakable dominant motif; keep it legible at Dock sizes. Premium native Mac icon finish: gently beveled tile edge, restrained soft highlights, crisp vector-like geometry, slight tactile depth, calm scholarly character. A faint sparse construction grid may appear only behind the main motif. No text, no letters, no app-name wordmark, no pencils, no Apple logo, no device mockup, no surrounding interface, no watermark. This is a complete new concept asset, not an edit. Use a transparent background outside the icon.

## アプリ用への変換

`native/scripts/update-icon.sh` が16～1024pxの標準iconsetを生成し、
`native/Resources/AppIcon.icns` に変換する。ネイティブ版のコマンドラインビルド時にも実行する。
原画のアルファチャンネルを保ち、縮小と形式変換だけを行う。
