# Web版の公開・切り戻し記録

## v1.2.0の公開結果

- 2026-12-11 09:05:32 JSTにv1.2.0（`1.2.0+1`）をFirebase Hostingに公開した。プロジェクト・サイトはともに `ametsuzuri-prototype`。Hostingバージョンは `4340bf29232c7c8c`、`live` のリリース識別子は `1796947532426000`。[公開Web版](https://ametsuzuri-prototype.web.app/)
- 公開元はPR #42のマージコミット `295caffe7d2f4b955e4635561497d7ce97f1cbdb`。承認済みHEAD `d193467eb8f03c26c5766bed74319311a7060a14` とファイル内容が一致し、PR #41のマージを保持した。注釈付きタグ `v1.2.0` は公開後確認を終えてから公開元に付け、リモートでも参照先を照合した。[PR #42](https://github.com/LvnOs/AmeTsuzuri/pull/42)
- 固定Flutter 3.47.0で関連60件・全812件、ルートの `flutter analyze --no-pub`、`git diff --check` が成功した。Webビルドは `flutter build web --no-pub --no-web-resources-cdn`（release JS／CanvasKit・描画資源同梱）。実機評価済み候補との差分は文書4点とバージョン行。v1.1.1から保存処理・保存キー・依存ロック・Asset・PWA・Firebase設定の差分はなし。
- 本番 `version.json` は `1.2.0`／build `1`。配信164ファイルがビルドとバイト単位で一致した。キャッシュ設定とPreview 4チャンネルの配信情報が公開前後で一致した。
- 切り戻し先はv1.1.1。公開元 `9e4c364bc551539ad34046d5dc82c1e8133ffb88`、Hostingバージョン `db5ba63258b604d4`、直前の `live` リリース `1796704495391000`。
- 公開直後のMac Chrome（ヘッドレス、900×700、DPR 1）で、起動とRoom、雨量3段階、窓ガラスの雨粒、雨脚の終了、残留水滴、降雨再開、テストメニュー中の描画、手紙・本棚・家具目録への遷移と復帰を確認。アプリ由来のコンソールエラーは検出されなかった。v1.1.1で用意した分離プロファイルの手紙保存状態を更新後に照合した。
- Task 8.4の本番実機確認では、iPhone 16eのホーム画面PWAで14/14項目OK。iPhone Safariは14項目すべて未確認のまま継続確認に残し、v1.2.0の開発を終了する。詳細は下記の実機確認記録を参照。[リリース準備・実機評価記録](v120-rain-preview.md)

| 本番配信の主要ファイル | SHA-256 |
| --- | --- |
| `index.html` | `2e4633b5cea9ac6d41e9049ae2514c20086512f12f96bfa0c5877273d473de2b` |
| `flutter_bootstrap.js` | `29eba7ec912b9a7faee56fac8ed86b84547bb2ad14eed8f4ffe8e9f3d50ca898` |
| `main.dart.js` | `a5c126ecbd1161448b68c7098d639f78976552ca4192c690aeede15c04d1cc0b` |
| `flutter_service_worker.js` | `a131df5ca46154cc4eb79044f7f5a14029c2f8bfccf8cef34e3ec3b5a9f5a88c` |
| `manifest.json` | `43f4f9e73bdd721c3d801e31fd7662e672e84c6683235ccd5140eb7ec6516057` |
| `version.json` | `1817eeefd74c86c024576adf3ec49af03966924c8dcddb84c1879e2239f6654f` |


### Task 8.4：本番実機確認・開発終了

確認日：2026-12-14 JST。端末：iPhone 16e / iOS 27.2.1。確認入口：既存ホーム画面PWA。**P0 8/8、P1 6/6、合計14/14項目OK。**

**P0（8/8 OK）**

- 正常起動・新しい雨演出の反映
- 既読の手紙の保持
- 雫の残量の保持
- 購入済み・配置済み家具の保持
- 現在天気利用・雨音などの設定保持
- チュートリアル完了状態の保持
- 報酬の重複付与なし
- 終了・再起動後の保存保持

**P1（6/6 OK）**

- 小雨・通常・大雨の表示
- 雨上がり・残留水滴・降雨再開
- テストメニュー中の描画継続
- 手紙・本棚・家具の通常操作
- 雨音の再生・停止・復帰
- バックグラウンドからの復帰

**未確認と終了判定。** iPhone Safariでの本番確認は全14項目未確認。ホーム画面PWAの結果や公開前のSafari候補評価を本番Safariの結果として扱わない。今回のリリース対象はMUST 0・SHOULD 0。Safariの未確認は継続確認に残し、v1.2.0の開発終了を妨げない。Android実機、動きを軽減する設定の実機確認、長期再訪への効果はLATER。

**次期仕様の優先改善候補（v1.2.1候補、未確定・未実装）。** 家具を購入・配置しない場合、チュートリアルが完了できない。企画側のコード確認では、`room_page.dart` と `prototype_controls.dart` の条件により、実天気連動の設定表示もチュートリアル完了に依存し、通常の手紙配達を受けられない状態が生じる。本棚へのアクセス可否とチュートリアル完了は別として扱う。今回の雨演出変更の回帰とは切り分ける。改善案は、家具購入・配置を任意にし、購入なしでも本棚への誘導・完了を可能にし、実天気連動の設定をチュートリアル完了から独立させること。

**次の推奨作業。** チュートリアル改善の仕様整理とRead-only Audit。身内向け再訪・UX評価は継続する。詳細仕様の確定・実装は今回行わない。

Firebase Hostingの公開記録と公開後の検証結果をバージョン別に掲載する。公開と配信照合の手順は[公開手順](../../.agents/skills/release-deploy/SKILL.md)を参照。

## v1.1.1の公開結果

- 2026-12-08 13:34:55 JSTにv1.1.1（`1.1.1+1`）をFirebase Hosting（プロジェクト・サイトともに `ametsuzuri-prototype`）へ公開した。Hostingバージョンは `db5ba63258b604d4`、`live` のリリース識別子は `1796704495391000`。[公開Web版](https://ametsuzuri-prototype.web.app/)
- 公開元はPR #35のマージコミット `9e4c364bc551539ad34046d5dc82c1e8133ffb88`。承認済みHEAD `137a9ca407d426417fe93c136a5afc18904e7918` とファイル内容が一致した。注釈付きタグ `v1.1.1` は公開後確認のあとに作成・pushし、リモートでも公開元を指すことを確認した。公開結果を反映した `master` は文書変更分だけ公開元から進む。[PR #35](https://github.com/LvnOs/AmeTsuzuri/pull/35)
- 公開元でFlutter 3.47.0の関連502件・全798件、ルートの `fvm flutter analyze`、`git diff --check`、v1.1.0公開版との差分検査、`fvm flutter build web --no-pub` が成功した。保存方式・保存キー・PWA設定に差分はない。
- 本番の `version.json` はバージョン `1.1.1`、ビルド番号 `1`。正式アイコン6点を含むビルド由来の配信ファイル163点が公開元とバイト単位で一致した。Hosting設定とキャッシュ設定、および既存Preview Channelの配信情報は公開前後で一致した。切り戻し先のv1.1.0はHostingバージョン `b42aaccef2ceebdb`、`live` のリリース識別子 `1796630207373000`。
- 公開直後のChromium（390×844）で、Room右下の開始・終了位置、ラグ・椅子・机左の家具選択、設定、本棚と手紙の再読を確認した。アプリ由来のコンソールエラーは観測しなかった。公開前に分離したブラウザで用意した検証用の家具配置は更新後も表示された。既存ユーザーの実機での本番保存保持は継続確認。
- 今回の公開に残るMUST・SHOULDなし。実天気連動のON/OFFに伴う出典表示と配置変化はLATER。Safari固有の挙動、他端末のSafeArea・OS側の文字拡大、Android実機、iPhoneでの雨音再生と中断後の復帰、重複配達・重複報酬防止も身内向け再訪テストとあわせて確認を続ける。

| 本番配信の主要ファイル | SHA-256 |
| --- | --- |
| `index.html` | `2e4633b5cea9ac6d41e9049ae2514c20086512f12f96bfa0c5877273d473de2b` |
| `flutter_bootstrap.js` | `5f876206377484ac3c3a143df4c29e4f6d2d81de611d16f2133d5b41d296cdc1` |
| `main.dart.js` | `0e7624a80114fea6c0fe250ddae6f2400d966254d6a668f6a96d9d0954eaf4a8` |
| `flutter_service_worker.js` | `a131df5ca46154cc4eb79044f7f5a14029c2f8bfccf8cef34e3ec3b5a9f5a88c` |
| `manifest.json` | `43f4f9e73bdd721c3d801e31fd7662e672e84c6683235ccd5140eb7ec6516057` |
| `version.json` | `bd1158864cb83ef3ec687da2a3564c97ab450908a4d23a0876e8280f66bb2bfc` |

### 公開後の本番実機確認

企画側の報告では、v1.1.1の本番実機で全19項目中17項目を確認し、機能確認は完了。MUST・SHOULDはなし。結果は報告された端末・利用条件に限る。端末名・OS・ブラウザの詳細や、Safari単独での結果は報告に記載されていない。

| 優先度 | 確認済み | 確認内容 | 未確認（LATER） |
| --- | --- | --- | --- |
| P0 | 6/6 | 既読手紙、雫残高、購入済み・配置済み家具、雨音・実天気連動設定の更新後の保持。既存ホーム画面アイコンからの正常起動。実天気連動のON/OFF時の模様替え配置の安定性。 | なし |
| P1 | 6/7 | 実際の天気とRoomの天気表現、新しい手紙の配達、雫の獲得、同日再起動時の重複配達・重複報酬の防止、雨音の正常再生、別アプリへの移動・復帰後の雨音操作。 | 雨が止んだ際の演出・雨音 |
| P2 | 5/6 | 起動時の待ち時間、家具購入・模様替え、手紙の再読、SafeArea・画面端の表示、OS側の文字拡大。 | Android実機 |

実天気ON/OFF時の出典表示、WMOコード97の再現、Safari固有の通信障害、端末・回線別の起動計測などは今回の報告の確認範囲外。現在の継続確認は[雨つづり。｜開発状況](https://app.notion.com/p/431e5c5e417381a2a13ec2a8a898623b)を参照。

### スマートフォン実機確認用Preview

- 企画側レビューでMUSTなし。承認済みの候補コミット `ca2ea8dcf45457288d7ed5c27c8f28ad466c20cb` を、2026-12-08 11:37:00 JSTにFirebase Hosting（`ametsuzuri-prototype`）の `room-ux-v111` へ配信した。Hostingバージョンは `d0b1d24928594e2e`、リリース識別子は `1796697420015000`。有効期限は2026-12-15 11:36:42 JST（7日間）。[実機確認用Preview](https://ametsuzuri-prototype--room-ux-v111-9vzz24pa.web.app/)
- 配信元コミットで関連502件・全798件、ルート静的解析、`git diff --check`、Flutter 3.47.0のWebビルドが成功した。配信163ファイルが候補ビルドとバイト単位で一致し、`main.dart.js` のSHA-256は `0e7624a80114fea6c0fe250ddae6f2400d966254d6a668f6a96d9d0954eaf4a8`。ビルドのバージョン表示は `1.1.0+1`。
- 配信版をChromiumの390×844表示で起動し、模様替えの開始・終了で右下位置が揃うことと、机の左から配置済み家具を選べることを確認した。アプリ由来のコンソールエラーは観測しなかった。本番と既存Preview `pwa-v110-update` は、リリース情報・主要配信ファイルが作業前後で一致した。
- 企画側によるスマートフォン実機の必須確認は全5項目に合格。右下配置が以前より自然で、「模様替え」「おわる」を押しやすく、家具との視覚的な重なりは許容範囲だった。ラグ・椅子を選択でき、他の操作UIとSafeAreaにも問題はなかった。身内からも改善されたとの評価を得た。
- ADR-003に基づく右下配置を正式採用し、企画側は公開工程へ進行可能と判断した。MUST・SHOULDなし。実天気連動のON/OFFに伴う出典表示と配置の変化は未確認で、公開後の継続確認（LATER）とする。候補版のSafariでの個別結果は未記録。確認端末以外でのSafeAreaやOS側の文字拡大も継続確認する。

## v1.1.0の公開結果

- 2026-12-07 16:56:47 JSTに、v1.1.0「いつもの暮らしに、雨の部屋を。」をFirebase Hosting（プロジェクト・サイトともに `ametsuzuri-prototype`）へ公開した。Hostingバージョンは `b42aaccef2ceebdb`、`live` のリリース識別子は `1796630207373000`。[公開Web版](https://ametsuzuri-prototype.web.app/)
- 公開元はPR #33のマージコミット `2cd258302c7e9f8ebb5f4baa448ec13452a9244f`。マージ後のファイル内容は承認済みHEAD `507d4a5fc8844866af0e4074cec8bb53279d03b8` と一致。注釈付きタグ `v1.1.0` は公開後確認のあとに作成・pushし、リモートでも公開元を指すことを確認した。公開結果反映後の `master` は文書変更分だけ公開元から進む。[PR #33](https://github.com/LvnOs/AmeTsuzuri/pull/33)
- 公開元のクリーンな `master` で、Flutter 3.47.0による関連テスト447件・全件798件、`fvm flutter analyze`、`git diff --check`（公開版v1.0.0との差分を含む）、`fvm flutter build web --no-pub` が成功。保存処理・保存キーと依存関係に差分なし。Manifest・HTML・正式アイコン6点を検証した。
- 本番の `version.json` は `1.1.0`（ビルド番号 `1`）。正式アイコン6点を含むビルド由来の配信ファイル163点すべてが、公開元のファイルとバイト単位で一致した。Hosting設定・キャッシュ設定・配信オリジンは従来どおり。Preview Channelの配信状態も公開前後で一致した。切り戻し先のv1.0.0はHostingバージョン `4177ef2caabbd1bc`、`live` のリリース識別子 `1796514235485000`。
- MacのChromeで「雨つづり。」のインストールボタンを確認した。既存ユーザーの保存領域から分離したChromiumセッションで、正式名称・説明文・テーマ色、Room、設定、初回の手紙、家具購入・配置、模様替え、本棚からの再読を確認した。どちらのセッションでもアプリ由来のコンソールエラーは観測しなかった。
- iPhoneの実機確認は同一Preview URLで実施済み。Safariと既存ホーム画面の各入口での保存状態・設定の保持、既存アイコンの更新、新規追加時の正式アイコン、アプリ名、単独起動、SafeArea、位置情報と実天気連動、起動時の表示を確認した。本番更新時の保存データ保持は実機確認待ち。Android実機、iPhoneの雨音再生・中断後の復帰、重複配達・重複報酬防止も継続確認する。公開時点でMUSTなし。

| 本番配信の主要ファイル | SHA-256 |
| --- | --- |
| `index.html` | `2e4633b5cea9ac6d41e9049ae2514c20086512f12f96bfa0c5877273d473de2b` |
| `flutter_bootstrap.js` | `cdf3757e3cc96508dbef628c16b3d74de63d52e87ffc1caf0545c375b4b3f466` |
| `main.dart.js` | `9d169811350b4fa479a917ebc5a7117932eca48594273102f8ebf4fdc0ba3a14` |
| `flutter_service_worker.js` | `a131df5ca46154cc4eb79044f7f5a14029c2f8bfccf8cef34e3ec3b5a9f5a88c` |
| `manifest.json` | `43f4f9e73bdd721c3d801e31fd7662e672e84c6683235ccd5140eb7ec6516057` |
| `version.json` | `24d660117fcdb7ca307cb7faaf1938de25e49ecf60b85c131fb6812ac3be69cc` |

### Preview Channelでの実機確認

- 更新前の実機記録が準備済みとの指示を受け、`ametsuzuri-prototype` の `pwa-v110-update` をv1.0.0（Hostingバージョン `4177ef2caabbd1bc`）からv1.1.0候補へ同じURLで更新した。配信元コミットは `b207d7af86177815b3706c5dbcfbb3528e78a061`、新しいHostingバージョンは `f94e86ce0b155085`、有効期限は2026-12-14 14:59:39 JST。[Firebase HostingのPreview更新手順](https://firebase.google.com/docs/hosting/test-preview-deploy)
- 配信元コミットで、Flutter 3.47.0の関連テスト447件、全件798件、ルート静的解析、`git diff --check`、Webビルドが成功。正式アイコン6点を含む配信13ファイルが候補ビルドとバイト単位で一致した。本番はリリース識別子 `1796514235485000` と配信12ファイルが作業前後で一致し、v1.0.0を維持した。
- ChromeでRoomの起動、正式名称・説明・テーマ色、起動後の文書言語、インストールボタンを確認した。Manifestの解析と起動先・既定ID・scopeの継続を確認し、コンソールエラーは観測しなかった。

| 配信した主要ファイル | SHA-256 |
| --- | --- |
| `index.html` | `2e4633b5cea9ac6d41e9049ae2514c20086512f12f96bfa0c5877273d473de2b` |
| `flutter_bootstrap.js` | `e260e60d327c475b37dffcb93383c243200e45bc2c02da65205aff2d48754e05` |
| `main.dart.js` | `9d169811350b4fa479a917ebc5a7117932eca48594273102f8ebf4fdc0ba3a14` |
| `manifest.json` | `43f4f9e73bdd721c3d801e31fd7662e672e84c6683235ccd5140eb7ec6516057` |

- iPhone実機（人間確認）のP0保存保持は4項目すべて確認済み。Safariと既存ホーム画面のそれぞれで更新前の状態を保持し、既読手紙・雫・購入家具・配置、雨音・実天気連動設定に問題なし。
- iPhone実機のP1 PWA表示は6項目すべて確認済み。既存アイコンから正常起動し、正式アイコンと「雨つづり。」の表示名に更新された。アドレスバーは表示されず、SafeArea・画面レイアウトと新規追加時の正式アイコンに問題なし。
- iPhone実機のP1既存機能は、Room・設定、家具購入・模様替え、本棚・手紙の再読、位置情報・実天気連動を確認済み。雨音の再生・中断後の復帰、重複配達・重複報酬防止は未確認。
- iPhone実機のP2起動体験は2項目とも確認済み。起動時間に大きな問題はなく、起動時の白画面・黒画面は気にならないとの報告。
- 企画側判断は「公開工程へ進行可能」。iPhoneの主要受入条件を満たし、MUST・SHOULDなし。Androidは端末の都合で全項目未検証。身内向けWebプロトタイプの公開段階では、Android、天候等による未確認項目を公開後に継続確認する。本番のバージョン更新時の保存保持は未検証。

## v1.0.0の公開結果

- 企画側の公開承認後、2026-12-06 08:43:57 JSTにv1.0.0「もっと自然に、雨のある部屋へ。」のFirebase Hosting（`ametsuzuri-prototype`）への公開完了を確認し、Web版プロトタイプの完成度を一区切りとした。公開元コミットは `7cd5767d16884a54a0193f184a64d3d3e4dc86b6`。リモートの注釈付きタグ `v1.0.0` が同じコミットを指すことを確認した。[公開Web版](https://ametsuzuri-prototype.web.app/)
- Macで公開元のクリーンな `master` を検証した。直接関連テスト331件、`fvm flutter test --no-pub` 全798件、`fvm flutter analyze`、`git diff --check`、v0.9.0公開コミットからの差分検査、`fvm flutter build web --no-pub` が成功した。Firebase CLIの認証、プロジェクトとHosting公開元 `build/web` を照合した。
- 公開前にSafariの新規プライベートウインドウでローカル配信の同一ビルドを確認した。初回表示、設定、テストメニュー、春から夏への背景切替、模様替えの開始・終了、机の左の家具選択が正常だった。
- 公開直後にHTML、`flutter_bootstrap.js`、`main.dart.js`、`version.json` が公開元ビルドとバイト単位で一致した。アプリ本体のSHA-256は `9d169811350b4fa479a917ebc5a7117932eca48594273102f8ebf4fdc0ba3a14`。Chromeで起動、Roomの新しい操作UI、設定、模様替えと机の左の家具選択、テストメニューで春から夏への切替、通常プレイへの復帰を確認した。コンソールで観測したエラー1件はChrome拡張機能由来。アプリ由来のエラーは観測しなかった。画像遅延時の黒フレームの計測は公開前のCloud統合確認による。
- 公開結果を記録した `master` は、タグが指す公開元コミットから文書変更分だけ進んでいる。

## v0.9.0の公開結果

- Step 5-C「公開」：2026-12-01 11:43:10 JSTにFirebase Hostingの公開完了を確認。公開元コミット `d3d98590a789c173aa354ba139cffe65d1993830` に注釈付きタグ `v0.9.0` を作成し、リモートで同じコミットを指すことを確認。[公開版](https://ametsuzuri-prototype.web.app/)
- 最終HEADで個別51件・全783件、ルート静的解析、差分確認、Webビルドが成功。公開直後にHTML・bootstrap・アプリ本体がビルドとバイト一致。独立Chromeで起動とRoom、本棚の短文、模擬天気応答での取得成功時刻を確認。確認中に予期しないコンソールエラーなし。キャッシュを無効にした初回のRoom画像取得まで約2.9秒（1回の参考値）。

- Step 5-B「公開判断」：企画側がStep 1〜5-Aを承認。人間によるSafari重点確認は問題なし（個別項目の結果は未記録）。

- Step 5-A「公開前統合確認」完了：master `474bc42f9a7061189b9a592f5d73106e4c6ec2f3`。個別51件・全783件、ルート静的解析、差分確認、Webビルド成功。v0.8.0のタグがないため、本番公開済みと記録されたPR #21の `7efc318` を差分基準に使用。Step 1〜3と開発文書の変更を確認。Firebase CLIの対象は `ametsuzuri-prototype`、Hostingは `build/web`、ローカル・リモートともにv0.9.0タグなし。開発上の呼称はv0.9.0、アプリのバージョンは `1.0.0+1`。クリーンなmasterから生成した `main.dart.js` のSHA-256は `be71db249a7b1b637d5df20633701d96c80149588785c4535acd383a690aa345`。
- 独立Chrome環境で初回配達・初読・雫30滴、家具購入・配置、本棚遷移・季節フィルターと短文、再読時の報酬重複防止、保存状態のリロード復元を確認。テスト応答で位置情報の許可・拒否、天気利用OFF、成功時刻、キャッシュあり・なしの更新失敗、復旧、通常Letterの配達・抑止・同日重複防止を確認。雨音ON・OFF・待機・リロード後の再開は表示で確認。タブ復帰は自動テストで確認。Room・設定・模様替えは320px・390px・1280px、本棚は320px・390pxを確認。設定シートは320px・文字1.5倍でも確認。観測したコンソールエラーは意図的に返したHTTP 503のみ。

## 関連する検証資料

- 背景の切替・遅延・再試行とSafariの検証は[PR #28](https://github.com/LvnOs/AmeTsuzuri/pull/28)・[PR #29](https://github.com/LvnOs/AmeTsuzuri/pull/29)、Roomの操作・Semantics・画面サイズ変更は[PR #30](https://github.com/LvnOs/AmeTsuzuri/pull/30)・[PR #35](https://github.com/LvnOs/AmeTsuzuri/pull/35)を参照。
- 背景切替の独立Chromium 156検証では、夏画像を約1.5秒遅延したときの黒い観測フレームが修正前23/30、修正後0/31。HTTP 503や壊れたPNGのあとも旧背景を保持し、同じ季節の再選択で復旧した。旧環境での初回表示計測の中央値は1.30秒、修正後は1.25秒（ローカル配信、外部フォント除外、各3回）。Safariでは季節切替を人間が確認し、Safari固有の通信障害は未検証。
- Room操作UI統一では、Chromium 156で5画面×文字倍率2条件の家具操作を確認した。約1.6秒の画像取得遅延時の黒い観測フレームは0/35。背景取得待ちに390×844と320×360を往復すると旧背景が失われる回帰を修正し、旧背景を保持して応答後に切り替わることを自動テストとChromiumで確認した。
- v1.0.0のCloud統合確認は `3f6970759ab7fc20c846f98e0c8bab70172bb9f3`。公開承認時の報告では直接関連331件・全798件、ルート静的解析、Webビルド、差分検査、Chromium統合確認に合格。画像応答を約1.7秒遅延した条件で黒い観測フレームは0/16。Cloud側の未コミット差分はMac側で未確認。
- [公開記録PR v0.9.0](https://github.com/LvnOs/AmeTsuzuri/pull/27)・[v1.0.0](https://github.com/LvnOs/AmeTsuzuri/pull/32)・[v1.1.0](https://github.com/LvnOs/AmeTsuzuri/pull/34)・[v1.1.1](https://github.com/LvnOs/AmeTsuzuri/pull/36)。
- 個別の検証条件や旧版の記録は[Notion切り替え前のスナップショット](https://github.com/LvnOs/AmeTsuzuri/blob/0e5732a8910ff974cf0a1f8ffb66afb29301449b/%E9%96%8B%E7%99%BA%E7%8A%B6%E6%B3%81.md)を参照。
