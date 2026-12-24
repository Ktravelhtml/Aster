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

## TestFlight内部配布の自動化

[**TestFlight Internal**](https://github.com/Ktravelhtml/Aster/actions/workflows/testflight.yml) は、Asterを署名して **TestFlight Internal Only** としてアップロードします。初期設定後は、`main` の **iOS Build and Test** が成功した時点でそのコミットが最新なら、自動でそのビルドを配布します。初回や再アップロード時には **TestFlight Internal** を `main` から手動実行できます。アプリの処理が終わると、App Store Connectの自動配布を有効にした内部グループに届きます。

1. Apple Developer ProgramのチームでBundle ID `com.ktravelhtml.asterlauncher` を登録し、App Store Connectに **Aster** のiOSアプリを作成します。TestFlightで内部グループ（例 **Aster Internal**）を作り、**Enable automatic distribution** を有効にして対象のApp Store Connectユーザーを追加します。[アプリの登録](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app) · [内部テスターの設定](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers)
2. チームの **Apple Distribution** 証明書を秘密鍵とともにパスワード付きの `.p12` として用意します。その証明書とAsterのBundle IDを指定した **App Store Connect配布用プロビジョニングプロファイル**（`.mobileprovision`）を作ります。**Users and Access → Integrations → App Store Connect API** で、ビルドをアップロードできる **Developer** ロールのチームキーを用意し、`.p8`、Key ID、Issuer IDを控えます。[配布プロファイル](https://developer.apple.com/help/account/provisioning-profiles/create-an-app-store-provisioning-profile) · [APIキー](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api)
3. GitHubの [Settings → Environments → testflight](https://github.com/Ktravelhtml/Aster/settings/environments) に以下を登録します。Deployment branches and tagsには `main` のみを指定します。

   | 種類 | 名前 | 値 |
   |---|---|---|
   | Environment variable | `APPLE_TEAM_ID` | Apple DeveloperのTeam ID |
   | Environment variable | `ASC_KEY_ID` | App Store Connect API Key ID |
   | Environment variable | `ASC_ISSUER_ID` | App Store Connect API Issuer ID |
   | Environment secret | `ASC_KEY_P8_BASE64` | `.p8`のBase64 |
   | Environment secret | `APPLE_DISTRIBUTION_P12_BASE64` | `.p12`のBase64 |
   | Environment secret | `APPLE_DISTRIBUTION_P12_PASSWORD` | `.p12`を開くパスワード |
   | Environment secret | `APPLE_APPSTORE_PROFILE_BASE64` | Aster用`.mobileprovision`のBase64 |

   Windowsでは、対象ファイルごとに次のPowerShellコマンドでBase64をクリップボードにコピーし、該当するEnvironment secretへ貼り付けます。秘密情報の貼り付け先はGitHubのSecrets画面です。入力後はクリップボードを消去します。

   ```powershell
   [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path 'C:/path/to/file').Path)) | Set-Clipboard
   # Environment secretに登録したら実行
   Set-Clipboard -Value ''
   ```

4. [Actions → Variables](https://github.com/Ktravelhtml/Aster/settings/variables/actions) に、Repository variable `ASTER_TESTFLIGHT_ENABLED` を値 `true` で登録します。初回は **TestFlight Internal** の **Run workflow** を実行し、App Store Connectの **Aster → TestFlight** で処理状況を確認します。

GitHub ActionsではワークフローのRun番号とAttempt番号からビルド番号を設定します。**Verify the signed archive without uploading to Apple** を選ぶと、アップロード用APIキーや配布フラグの設定前でも署名だけ検証できます。Appleが受理したあとに新しい番号で再配布する場合は、新規に **Run workflow** を実行します。署名素材と署名済みアーカイブは一時的なmacOSランナー内で扱い、GitやGitHub Actionsの成果物には含めません。この設定は現在OS内蔵機能のみを使うAster向けです。暗号化機能を追加した際は `ITSAppUsesNonExemptEncryption` を見直します。[Appleの輸出コンプライアンス](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance)

## 設計

- アスタリスクは、同じ寸法の6本が60°間隔でつながる単一のカスタムShapeです。本体の色はiOSのライト／ダークに連動し、方向を選んだときだけアームの先端にカテゴリー色の丸が現れます。中央の円と腕のガラスは、同じ [GlassEffectContainer](https://developer.apple.com/documentation/swiftui/glasseffectcontainer) に置きます。中心のガラスの輪郭と位置を連続的に変えてパネルを形成し、腕のガラスをそこへ移動させます。設定画面だけをシートで表示します。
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
