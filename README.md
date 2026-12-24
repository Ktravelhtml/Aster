# Aster

**Slide. Select. Launch.**

Asterは、6方向のアスタリスクからアプリやWebサービスを起動するiOS 26以降向けのネイティブランチャーです。SwiftUIとUIKitの公開APIで動作し、起動時のネットワーク通信、アカウント、外部ライブラリはありません。

## 操作

- **通常** ─ 中央からカテゴリーへスライドし、指を離して一覧を開きます。アームを直接タップしても開けます。中央付近へ戻してから離すとキャンセルできます。
- **高速** ─ 設定で **Quick launch** をオンにします。中央から約90 ptスライドするとカテゴリーが確定します。同じ指でアイコンまで移動し、アイコン上で離すと起動します。空白で離した場合は一覧が残ります。
- **アクションボタン** ─ 「ショートカット」で「Appを開く」→ Aster を作り、「設定」→「アクションボタン」→「ショートカット」で割り当てます。Asterがすでに画面にあるときも中央に戻したい場合は、「URL」→ `aster-launcher://home` →「URLを開く」を使います。対応機種と割り当て手順は[Appleのガイド](https://support.apple.com/guide/shortcuts/apdfea15680b/ios)を参照してください。

外部アプリへの起動時とアプリがバックグラウンドに入ったときに一時的な選択を解除します。再び開くとアスタリスクから操作できます。設定と登録内容は残ります。

6カテゴリーの名前、色、SF Symbols、並び順は設定から変更できます。アプリはプリセットまたは手入力で追加できます。アプリの移動、並べ替え、削除、SF Symbolsまたは写真のアイコンに対応します。初期のインターフェース言語は英語です。

## XcodeとGitHub Actions

- macOSでXcode 26以降を使い、`Aster.xcodeproj` → **Aster** スキームを開きます。シミュレーターで Run、Test は **Product → Test** です。
- Windowsからは [Actions → iOS Build and Test](https://github.com/Ktravelhtml/Aster/actions/workflows/ios.yml) → **Run workflow** を使用します。[標準macOSランナー](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-arm64-Readme.md)で署名なしのRelease実機向けビルドを作り、iOSシミュレーターでテストを実行します。Artifactsには署名なしのzipとテスト結果が入ります。macOS 26の待ち時間が長い場合は入力でmacOS 15（Xcode 26.3）のApple SiliconまたはIntelランナーも選べます。公開リポジトリの標準ホストランナーは無料です。[GitHubの利用条件](https://docs.github.com/en/actions/concepts/billing-and-usage)
- 実機では **Signing & Capabilities** の **Automatically manage signing** を有効にし、自分のDevelopment Teamを指定します。Bundle Identifierが利用できない場合はチーム内で一意の値に変更してください。
- TestFlightではApple Developer Programのチーム、App Store Connectのアプリ登録、署名済みのアーカイブが必要です。実機向けに **Product → Archive** を実行し、Organizerの **Distribute App → App Store Connect** からアップロードします。Actionsの署名なしzipは直接インストールできません。証明書や秘密鍵はリポジトリの外で管理します。

## 設計

- アスタリスクは、同じ寸法の6本が60°間隔でつながる単一のカスタムShapeです。中央の円と腕のガラスは、同じ [GlassEffectContainer](https://developer.apple.com/documentation/swiftui/glasseffectcontainer) に置きます。中心のガラスの輪郭と位置を連続的に変えてパネルを形成し、腕のガラスをそこへ移動させます。設定画面だけをシートで表示します。
- 方向には30 ptの選択開始距離、21 ptの解除距離と8°の角度ヒステリシスを設定しています。ドラッグのヒット領域を同じ位置に保ちながら、方向判定からパネル内のアイコン判定に切り替えます。高速起動時は、共通座標空間に投影したアイコン領域と可視ビューポートの両方でリリース位置を検証します。
- VoiceOverでは6つのアームをボタンとして操作できます。設定とアプリ名はDynamic Typeに追従します。「視差効果を減らす」では変形をフェードに置き換え、「透明度を下げる」では不透明なシステム色の面に切り替えます。
- 設定はバージョン付きCodableスナップショットとしてUserDefaultsに保存します。写真は選択時に最大192 pxのJPEGに縮小してアプリ専用ディレクトリに保存し、操作前にメモリへ読み込みます。ドラッグ中は追加の画像ファイル読み込みを始めません。
- プリセットは公式のHTTPSリンクを採用しています。最初にUniversal Linkとして開けるか試し、失敗した場合はiOSの通常のURL起動へ渡します。ChatGPT、Claude、Geminiは公開のアプリ関連付けに記載されているパスを試し、ブラウザでは公式のWebページにフォールバックします。ブラウザが選ばれる場合があり、Safariの強制指定、インストール済みアプリの一覧取得、Bundle IDによる任意アプリの起動は提供できません。LINEの初期URLは[公開されているLINEのリンク](https://developers.line.biz/en/docs/line-login/using-line-url-scheme/)です。個別のURL Schemeは公開されているものを手動で登録できます。

## 検証

自動テストは6方向、全境界のヒステリシス、キャンセル、通常と高速の状態遷移、領域外でのリリース、再操作の制御、URL起動のフォールバックとエラー、空／多数のグリッド、設定の永続化を対象にしています。シミュレーターのUIテストは通常と高速の実際のドラッグ、未対応URL時のアラート、空状態、多数のアプリのスクロール、バックグラウンドからの復帰を対象にしています。

実機では次の項目を確認します。

- 通常／高速操作、1本の指での方向確定からアプリアイコンへの移動、空白でのリリース、触覚の強さ。
- 明暗両モードでのガラスの連続性、VoiceOverのフォーカス移動、最大サイズのDynamic Type、「透明度を下げる」「視差効果を減らす」。
- アクションボタンからの復帰、プリセットのネイティブアプリへの引き渡し、未対応スキームの表示。
- Instrumentsによる初回操作までの時間、アニメーションのフレーム落ちとProMotion動作。500 ms、60 fps以上、Release容量10 MB未満は性能目標です。
