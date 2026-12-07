# 雨つづり。 v1.1.0 PWAアイコン制作・技術検証

採用デザインはB-2「窓辺の手紙 — シンプル」。テーマは「いつもの暮らしに、雨の部屋を。」。

| ブランドカラー | 値 |
| --- | --- |
| メイン | `#405B60` |
| サブ | `#364D3D` |
| アクセント | `#98653C` |
| 紙・明るい背景 | `#E8DCC1` |

Webのテーマ色にはメインカラー、Manifestの起動背景色には `#000000` を使う。

## 原本と処理

- 原本は [app-icon-master.png](app-icon-master.png)。1254×1254、1:1、8-bit RGBのPNG。2,857,289バイト、透過なし。ICCプロファイル・sRGBチャンク・ガンマ指定・色度指定なし。SHA-256は `1b0d99d8e833f0902d1b6be1200d2e12133c2b97ba103592dd71b033ea23c324`。
- 無指定の入力色空間はsRGBとして扱い、画素値の色変換や補正は行わなかった。PNG派生版に標準sRGBチャンク（rendering intent 0）を記録。8-bit RGB、透過なし、圧縮レベル9。原本の付加チャンクは引き継がない。
- 通常版・Apple Touch Icon・faviconは全体をPillowのLANCZOSで縮小。16pxの検証画像は、制作した32px faviconをLANCZOSで追加縮小した。
- Maskable作業画像は1254×1254。縮小率100%、配置座標 (0, -184) px。元画像の上184pxを画面外に移し、森林・雨・封筒・手紙をまとめて上に移動。元画像のY=1176〜1253の木目78行を高さ262pxにLANCZOSで伸長し、残りの下端を埋めた。左右方向の拡張なし。この作業画像から192pxと512pxをLANCZOSで個別に生成した。
- 620pxの原本プレビューから封筒と手紙を外側から囲む輪郭点を採取し、変形後の座標を中央直径80%の円と比較した。円の境界までの最小余裕は512px版10.69px、192px版4.01px。円形・角丸正方形（角半径24%）・Squircle相当（指数4の超楕円）の実マスクを両サイズで計算し、輪郭全域が不透明な範囲に収まることを確認した。
- 512、192、180、128、64、32、16pxの比較と明暗2種の壁紙上で確認。32pxでは手紙と封筒の形が残り、16px相当でも明るいモチーフを背景から識別できる。16px相当では紙の細線は判読できない。実際のOSランチャーでの表示と更新は後続工程で確認する。

| 派生Asset | 寸法 | 用途 |
| --- | --- | --- |
| `web/icons/Icon-192.png` | 192×192 | 通常 |
| `web/icons/Icon-512.png` | 512×512 | 通常 |
| `web/icons/Icon-maskable-192.png` | 192×192 | Maskable |
| `web/icons/Icon-maskable-512.png` | 512×512 | Maskable |
| `web/icons/apple-touch-icon-180.png` | 180×180 | Apple Touch Icon |
| `web/favicon.png` | 32×32 | favicon |

Native向けの前景・背景レイヤー分離と組み込みは将来対応。

## 再現コマンド

制作時はMac、Python 3.9.6、Pillow 11.3.0、Pillow同梱zlib 1.3.1.zlib-ngを使用した。異なるPNG圧縮実装では、同じ画素でもファイルのハッシュが変わる場合がある。

リポジトリのルートで実行する。`qa` は、リポジトリ外に新規作成した出力先に置き換える。

```sh
qa=../ametsuzuri-icon-reproduction
python3 -m venv "$qa/venv"
"$qa/venv/bin/python" -m pip install Pillow==11.3.0
"$qa/venv/bin/python" design/brand/make_icons.py design/brand/app-icon-master.png "$qa/output"
```

`output/web/` に派生6点、`output/` に1254pxのMaskable作業画像、16pxの実画像、検証結果JSONを出力する。比較画像も作る場合は、日本語対応フォントと等幅フォントを指定して実行する。制作時はHiragino Sans GBとMenloを使った。

```sh
"$qa/venv/bin/python" design/brand/make_icons.py design/brand/app-icon-master.png "$qa/output" \
  --preview-fonts "$LABEL_FONT" "$MONO_FONT"
```
