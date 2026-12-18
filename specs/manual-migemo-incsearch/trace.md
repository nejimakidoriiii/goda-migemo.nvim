# 要求・形式仕様・実装検証の対応

## 出所と承認

- 入力種別: `text`。識別子: `migemo-incsearch`。
- 承認済みの根拠: 自由入力で候補の強調・移動・再選択が要求された。Q3〜Q17 で設定と操作が決まり、Q18 で標準検索との完全互換を対象外とした。Q19 で共有理解に基づく形式仕様と検証仕様の作成が明示承認された。
- Issue は存在せず、作成していない。要求・判断の出所は上記の承認済み共有理解であり、入力原文や会話ログは保存しない。
- 仕様作成開始時の HEAD: `30e05841129101ccf8bf19f8a8f7d7321b1815f9`、ブランチ: `devel`。開始時のステージ済み差分・追跡済み変更・未追跡ファイルはなかった。
- 本成果物は新規仕様である。既存成果物の更新、実装、製品試験、コミット、登録は行っていない。

## 入口と適用関係

- [確定要求 48 件と共通語彙](requirements.md)
- [4 形式の分類と選定理由](classification.yaml)
- [実装後の必須検証 V-001〜V-018](verification.md)
- [観察可能な振る舞い](gherkin/incsearch.feature)
- [選択・移動・終了の状態遷移](quint/incsearch.qnt)
- [操作直前の状態を保存する独立の照合](quint/incsearch_observer.qnt)
- [設定組み合わせのモデル](pict/settings.pict)

既存の [検索要求](../manual-neovim-migemo-search/requirements.md) の REQ-005 と REQ-006 は、変換を Enter に限定し入力中の標準プレビューを維持する。本仕様では I=false の経路でその契約を維持し、I=true の回数指定なし・変換対象・成功経路だけを変更する。これを適用範囲の差として明記し、既存仕様を無条件に同時適用する矛盾を避けた。既存ファイルは変更しない。

調査対象は `plugin/goda_migemo.lua`、`lua/goda_migemo/init.lua`、`lua/goda_migemo/input.lua`、`tests/search.lua`、`tests/profile.lua`、`tests/fixtures/migemo.tsv`、`tests/run.sh`、README と関連検索仕様。調査内容は現行実装と既存試験の観察であり、新しい要求の出所ではない。既存試験による代替範囲は検証仕様に限定して記した。

## 形式の選定と抽象化

Gherkin は全 48 件を扱う。Quint は候補順序、一時強調の対象集合、入力・編集・候補移動・確定・取消・標準動作への復帰を扱う。エンティティ間の独立した構造制約はなく Alloy は非適用。任意領域の一般証明を必要とする承認要求はなく Lean は非適用。各 REQ-ID の理由は分類表のコメントを参照する。

Quint の前提は、I=true、回数指定なし、既存変換判定が成功する入力の 1 セッションである。変換器が返す式自体ではなく、式を適用した一致先頭の集合を入力とする。未割り当ての Ctrl-G/Ctrl-T の効果だけをモデル化する。設定の既定値、適用判定、既存割り当て、実際の標準検索への復帰は Gherkin と実装検証が補う。

検査用に位置を `{0,1,2}`、候補集合をその全 8 部分集合とした。位置は行・列の辞書式順序を保つ抽象値であり、バッファの行数や候補数の製品上限ではない。検索開始位置、元の検索方向、H、W は初期化時に非決定的に選ぶ。`view=0/1` は開始時の範囲と異なる範囲を区別するだけで、具体的な描画方法を決めない。`event` と `before` は検査の観測用であり製品状態の実装指定ではない。

探索深さ 8 は、初回入力 1、最大 3 候補を一巡する移動 3、編集 1、表示範囲の変化 1、確定または取消 1、次検索開始 1 の列を含むよう選んだ。終了後は新しい検索開始を表す `restart` があり、偽の停止回避遷移は加えていない。Native 内部の標準操作は検査しない。

### 形式モデル化から外した相互作用

- 変換式・大小文字・マジック指定と実バッファ座標の関係。候補集合を入力として抽象化し、V-003/V-004 で実際の式と一致先頭を検証する。
- H と標準 hlsearch の重なり、および実際の色・画面外の描画。対象集合だけをモデル化し、V-005/V-013 で実描画を確認する。
- I/H/W と標準設定、既存マッピング、回数指定の組み合わせ。PICT と V-001/V-002/V-014/V-018 で扱う。モデル内で標準エディタの内部状態を再現しない。
- Native に復帰した同じ入力欄で再度 Eligible になる列、Ctrl-J の未変換検索、確定後の履歴・`@/`・表示・n/N。V-010/V-012/V-013/V-015/V-016/V-017 で扱う。

これらは製品の適用範囲からの除外ではない。完全互換・内部状態同期・完全な描画一致だけが承認済みの非保証である。

## 形式仕様の対応表

表の Gherkin セルは実際の Scenario 名、Quint セルは定義名を示す。各定義直前のタグまたはコメントに該当 REQ-ID がある。Alloy と Lean の `—` は分類が false であることを表す。

| REQ-ID | Gherkin の Scenario | Quint の定義 | Alloy | Lean |
|---|---|---|---|---|
| REQ-001 | [専用設定は未指定ならすべて無効](gherkin/incsearch.feature) | — | — | — |
| REQ-002 | [専用設定は未指定ならすべて無効](gherkin/incsearch.feature) | — | — | — |
| REQ-003 | [専用設定は未指定ならすべて無効](gherkin/incsearch.feature) | — | — | — |
| REQ-004 | [専用プレビューは標準 incsearch に依存しない](gherkin/incsearch.feature) | — | — | — |
| REQ-005 | [候補移動の折り返しは専用 wrapscan だけに従う](gherkin/incsearch.feature) | — | — | — |
| REQ-006 | [専用 incsearch が無効なら従来の検索を維持する](gherkin/incsearch.feature) | — | — | — |
| REQ-007 | [専用プレビューは標準 incsearch に依存しない](gherkin/incsearch.feature) | [input、fallback](quint/incsearch.qnt)、[inputEditExpected、fallbackExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-008 | [プレビューと確定は同じ変換式を使い入力欄は原文を保つ](gherkin/incsearch.feature) | — | — | — |
| REQ-009 | [画面外だけに一致しても初回選択できる](gherkin/incsearch.feature) | — | — | — |
| REQ-010 | [初回はバッファ全体から検索方向の最寄りを選ぶ](gherkin/incsearch.feature) | [input](quint/incsearch.qnt)、[inputEditExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-011 | [初回はバッファ全体から検索方向の最寄りを選ぶ](gherkin/incsearch.feature) | [input](quint/incsearch.qnt)、[inputEditExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-012 | [初回はバッファ全体から検索方向の最寄りを選ぶ](gherkin/incsearch.feature) | [applySelection、selectionInvariant](quint/incsearch.qnt)、[inputEditExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-013 | [選択中と他の一致の一時強調を専用設定で分ける](gherkin/incsearch.feature) | [applySelection、selectionInvariant](quint/incsearch.qnt) | — | — |
| REQ-014 | [選択中と他の一致の一時強調を専用設定で分ける](gherkin/incsearch.feature) | [applySelection、selectionInvariant](quint/incsearch.qnt) | — | — |
| REQ-015 | [選択中と他の一致の一時強調を専用設定で分ける](gherkin/incsearch.feature) | [applySelection、selectionInvariant](quint/incsearch.qnt) | — | — |
| REQ-016 | [プレビューと確定は同じ変換式を使い入力欄は原文を保つ](gherkin/incsearch.feature) | — | — | — |
| REQ-017 | [候補移動の方向は元の検索方向から独立している](gherkin/incsearch.feature) | [moveG、applyMove](quint/incsearch.qnt)、[moveExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-018 | [候補移動の方向は元の検索方向から独立している](gherkin/incsearch.feature) | [moveT、applyMove](quint/incsearch.qnt)、[moveExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-019 | [編集は途中の移動先ではなく開始位置から再選択する](gherkin/incsearch.feature) | [edit](quint/incsearch.qnt)、[inputEditExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-020 | [基準位置だけの一致を折り返しなしでは選ばない](gherkin/incsearch.feature) | [input、edit、applyMove](quint/incsearch.qnt)、[nearestExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-021 | [候補移動の折り返しは専用 wrapscan だけに従う](gherkin/incsearch.feature) | [input、edit、applyMove](quint/incsearch.qnt)、[nearestExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-022 | [基準位置だけの一致を折り返しなしでは選ばない](gherkin/incsearch.feature) | [input](quint/incsearch.qnt)、[inputEditExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-023 | [候補移動の折り返しは専用 wrapscan だけに従う](gherkin/incsearch.feature) | [applyMove](quint/incsearch.qnt)、[moveExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-024 | [未選択でも逆側の候補をキーで選べる](gherkin/incsearch.feature) | [applyMove](quint/incsearch.qnt)、[moveExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-025 | [一致ゼロへの編集は開始位置へ戻して一時表示を消す](gherkin/incsearch.feature) | [edit、selectionInvariant](quint/incsearch.qnt)、[inputEditExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-026 | [一致ゼロへの編集は開始位置へ戻して一時表示を消す](gherkin/incsearch.feature) | [selectionInvariant、cleanupInvariant](quint/incsearch.qnt) | — | — |
| REQ-027 | [一致ゼロへの編集は開始位置へ戻して一時表示を消す](gherkin/incsearch.feature) | [selectionInvariant、cleanupInvariant](quint/incsearch.qnt) | — | — |
| REQ-028 | [Enter は選択中の一致をそのまま確定する](gherkin/incsearch.feature) | [confirm](quint/incsearch.qnt)、[confirmExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-029 | [未選択の Enter は標準設定で折り返さない](gherkin/incsearch.feature) | [confirm](quint/incsearch.qnt)、[confirmExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-030 | [Enter は選択中の一致をそのまま確定する](gherkin/incsearch.feature)、[未選択の Enter は標準設定で折り返さない](gherkin/incsearch.feature) | — | — | — |
| REQ-031 | [Enter は選択中の一致をそのまま確定する](gherkin/incsearch.feature)、[未選択の Enter は標準設定で折り返さない](gherkin/incsearch.feature) | — | — | — |
| REQ-032 | [Enter は選択中の一致をそのまま確定する](gherkin/incsearch.feature)、[未選択の Enter は標準設定で折り返さない](gherkin/incsearch.feature) | — | — | — |
| REQ-033 | [取消は位置と表示範囲を復元して確定しない](gherkin/incsearch.feature) | [cancel](quint/incsearch.qnt)、[cancelExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-034 | [取消は位置と表示範囲を復元して確定しない](gherkin/incsearch.feature) | [cancel](quint/incsearch.qnt)、[cancelExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-035 | [取消は位置と表示範囲を復元して確定しない](gherkin/incsearch.feature) | [cancel](quint/incsearch.qnt)、[cancelExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-036 | [取消は位置と表示範囲を復元して確定しない](gherkin/incsearch.feature)、[Enter は選択中の一致をそのまま確定する](gherkin/incsearch.feature) | [confirm、cancel、cleanupInvariant](quint/incsearch.qnt) | — | — |
| REQ-037 | [確定後は元の検索方向と標準設定に戻る](gherkin/incsearch.feature) | — | — | — |
| REQ-038 | [確定後は元の検索方向と標準設定に戻る](gherkin/incsearch.feature) | — | — | — |
| REQ-039 | [既存マッピングの定義と効果を保持する](gherkin/incsearch.feature) | — | — | — |
| REQ-040 | [未割り当てキーの専用動作は Active に限る](gherkin/incsearch.feature) | [moveG、moveT](quint/incsearch.qnt)、[moveExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-041 | [Ctrl-J はプレビュー位置ではなく開始位置から原文検索する](gherkin/incsearch.feature) | — | — | — |
| REQ-042 | [対象を外れた入力は一時状態を解除して標準動作に戻る](gherkin/incsearch.feature) | [fallback、cleanupInvariant](quint/incsearch.qnt)、[fallbackExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-043 | [対象を外れた入力は一時状態を解除して標準動作に戻る](gherkin/incsearch.feature) | [fallback、cleanupInvariant](quint/incsearch.qnt)、[fallbackExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-044 | [対象を外れた入力は一時状態を解除して標準動作に戻る](gherkin/incsearch.feature) | [fallback、cleanupInvariant](quint/incsearch.qnt)、[fallbackExpected](quint/incsearch_observer.qnt) | — | — |
| REQ-045 | [入力中の変換失敗では通知しない](gherkin/incsearch.feature) | — | — | — |
| REQ-046 | [確定時の変換失敗では通知して原文検索する](gherkin/incsearch.feature) | — | — | — |
| REQ-047 | [確定時の変換失敗では通知して原文検索する](gherkin/incsearch.feature) | — | — | — |
| REQ-048 | [回数指定検索は専用プレビューに切り替わらない](gherkin/incsearch.feature) | — | — | — |

## 要求から決めた期待例と必須検証

次の期待例は形式モデルから採用した値ではなく、承認済み要求から生成前に決めた判定条件である。G 列の実測 F1 は構文解析・展開と静的意味照合を意味し、受入テスト成功を意味しない。Q 列の Q2/Q4 は下記のシミュレーションと有界検証を指す。Quint の位置は上記の抽象順序で読む。

| REQ-ID | Gherkin の具体例と期待結果 | Quint の違反を区別する例と期待結果 | 実測参照 | 必須検証 |
|---|---|---|---|---|
| REQ-001 | 未指定 I は false。標準 incsearch=true から true を引き継がない | — | F1 | [V-001](verification.md#v-001-既定設定) |
| REQ-002 | 未指定 H は false | — | F1 | [V-001](verification.md#v-001-既定設定) |
| REQ-003 | 未指定 W は false | — | F1 | [V-001](verification.md#v-001-既定設定) |
| REQ-004 | 専用設定を有効化しても標準設定は前後・入力中とも不変 | — | F1 | [V-002](verification.md#v-002-設定独立性と-i-無効時の回帰)、V-005、V-013 |
| REQ-005 | H=true/標準 hlsearch=false は他候補を一時強調。W=false/標準 wrapscan=true は折り返さない | — | F1 | [V-002](verification.md#v-002-設定独立性と-i-無効時の回帰)、V-005、V-008 |
| REQ-006 | I=false/H=true/W=true でも従来経路 | — | F1 | [V-002](verification.md#v-002-設定独立性と-i-無効時の回帰) |
| REQ-007 | 対象成功入力だけ Active。回数 2 は従来経路 | Input の input で Active、fallback で Native。Native 内の標準動作は非モデル化 | F1、Q2/Q4 | [V-002](verification.md#v-002-設定独立性と-i-無効時の回帰)、V-003、V-014、V-016、V-018 |
| REQ-008 | 同じ Converted が日本語候補に一致。原文だけの集合に置換しない | — | F1 | [V-003](verification.md#v-003-既存変換対象全体と-converted) |
| REQ-009 | 同一行候補を除いた場合も 80 行目の画面外候補を探索する | — | F1 | [V-004](verification.md#v-004-初回選択と実カーソル) |
| REQ-010 | origin=(10,5)、候補 (10,9)/(80,1) なら (10,9) | origin=0、matches={1,2}、dir=1 は 1。2 は最寄り違反 | F1、Q2/Q4 | [V-004](verification.md#v-004-初回選択と実カーソル) |
| REQ-011 | origin=(10,5)、候補 (1,1)/(10,2) なら (10,2) | origin=2、matches={0,1}、dir=-1 は 1。0 は最寄り違反 | F1、Q2/Q4 | [V-004](verification.md#v-004-初回選択と実カーソル) |
| REQ-012 | selected の一致末尾ではなく先頭へ実カーソルを移す | selected=1 で cursor=2 は不許可 | F1、Q2/Q4 | [V-004](verification.md#v-004-初回選択と実カーソル) |
| REQ-013 | selected=(2,1) は H=false でも一時強調 | selected=1 なら selectedHL={1} | F1、Q2/Q4 | [V-005](verification.md#v-005-一時強調) |
| REQ-014 | H=true の他候補は選択中と別色 | matches={0,1,2}、selected=1、H=true は othersHL={0,2}。色は非モデル化 | F1、Q2/Q4 | [V-005](verification.md#v-005-一時強調) |
| REQ-015 | H=false は他候補への専用強調なし | H=false の othersHL は空 | F1、Q2/Q4 | [V-005](verification.md#v-005-一時強調) |
| REQ-016 | 入力欄は toukyou。変換式を表示しない | — | F1 | [V-003](verification.md#v-003-既存変換対象全体と-converted)、V-007 |
| REQ-017 | `?` で開始しても Ctrl-G は増加方向 | selected=1、matches={0,1,2} で moveG は 2。0 は逆転違反 | F1、Q2/Q4 | [V-006](verification.md#v-006-ctrl-g-と-ctrl-t-の絶対方向)、V-009 |
| REQ-018 | `/` で開始しても Ctrl-T は減少方向 | 同じ集合で moveT は 0。2 は逆転違反 | F1、Q2/Q4 | [V-006](verification.md#v-006-ctrl-g-と-ctrl-t-の絶対方向)、V-009 |
| REQ-019 | origin=(3,1)、移動後 (5,1)、編集後も前方最寄り (4,1) | origin=0、移動後 selected=2、編集後 {1,2} は 1。途中位置からの選択は違反 | F1、Q2/Q4 | [V-007](verification.md#v-007-移動後の編集) |
| REQ-020 | origin だけの一致は W=false なら未選択、W=true なら一巡後に選択 | origin=1、matches={1}、W=false は -1、W=true は 1 | F1、Q2/Q4 | [V-006](verification.md#v-006-ctrl-g-と-ctrl-t-の絶対方向)、V-008 |
| REQ-021 | 末尾から Ctrl-G は W=true だけ先頭へ移る | selected=2、matches={0,2}、moveG は W=true なら 0、false なら 2 維持 | F1、Q2/Q4 | [V-008](verification.md#v-008-ゼロ単一端一巡) |
| REQ-022 | 初回で方向側候補なしは origin | origin=2、dir=1、W=false、matches={0} は cursor=2、selected=-1 | F1、Q2/Q4 | [V-004](verification.md#v-004-初回選択と実カーソル)、V-008 |
| REQ-023 | 端で折り返しなしのキー移動は現在位置を保つ | selected=2、matches={0,2}、W=false の moveG は selected/cursor=2 | F1、Q2/Q4 | [V-006](verification.md#v-006-ctrl-g-と-ctrl-t-の絶対方向)、V-008 |
| REQ-024 | `/` で後側のみ一致なら未選択から Ctrl-T で選べる | origin=1、matches={0}、未選択の moveT は 0 | F1、Q2/Q4 | [V-009](verification.md#v-009-未選択からのキー移動) |
| REQ-025 | 選択済みから一致ゼロへ編集すると origin | origin=0、selected=2 から edit({}) は cursor=0 | F1、Q2/Q4 | [V-008](verification.md#v-008-ゼロ単一端一巡) |
| REQ-026 | 一致ゼロなら未選択 | edit({}) 後 selected=-1。以前の selected=2 残留は違反 | F1、Q2/Q4 | [V-008](verification.md#v-008-ゼロ単一端一巡) |
| REQ-027 | 一致ゼロなら選択中・他候補の一時強調なし | edit({}) 後 selectedHL と othersHL が空 | F1、Q2/Q4 | [V-008](verification.md#v-008-ゼロ単一端一巡) |
| REQ-028 | 次候補があっても Enter は確定直前の位置 | confirm 前 cursor=1、後も 1。2 へ進む遷移は違反 | F1、Q2/Q4 | [V-010](verification.md#v-010-enter-の確定位置保存表示) |
| REQ-029 | W=false/標準 wrapscan=true、未選択は失敗と位置維持 | selected=-1、cursor=2 の confirm は cursor=2、result=notFound | F1、Q2/Q4 | [V-010](verification.md#v-010-enter-の確定位置保存表示) |
| REQ-030 | 選択あり・なしの両 Enter で履歴は Converted | — | F1 | [V-010](verification.md#v-010-enter-の確定位置保存表示) |
| REQ-031 | 選択あり・なしの両 Enter で @/ は Converted | — | F1 | [V-010](verification.md#v-010-enter-の確定位置保存表示) |
| REQ-032 | 選択あり・なしとも確定結果は Original | — | F1 | [V-010](verification.md#v-010-enter-の確定位置保存表示) |
| REQ-033 | 取消では Enter 確定を実行しない | cancel は Cancelled。Confirmed への遷移は違反 | F1、Q2/Q4 | [V-011](verification.md#v-011-取消の復元) |
| REQ-034 | 画面外の選択から取消すると origin | origin=0、cursor=2 から cancel は cursor=0 | F1、Q2/Q4 | [V-011](verification.md#v-011-取消の復元) |
| REQ-035 | 取消では開始時の表示範囲 | view=1、originView=0 から cancel は view=0 | F1、Q2/Q4 | [V-011](verification.md#v-011-取消の復元) |
| REQ-036 | 確定・取消・未変換終了後に一時状態を残さない | Confirmed/Cancelled の selected=-1、matches/両 HL は空 | F1、Q2/Q4 | [V-010](verification.md#v-010-enter-の確定位置保存表示)、V-011、V-012、V-015 |
| REQ-037 | H=true/標準 hlsearch=false でも確定後は標準強調なし | — | F1 | [V-013](verification.md#v-013-確定後の強調と-nn) |
| REQ-038 | `?` 開始後 Ctrl-G を使っても n は元の逆方向で標準設定に従う | — | F1 | [V-013](verification.md#v-013-確定後の強調と-nn) |
| REQ-039 | 既存の Enter/Ctrl-G/Ctrl-T/Ctrl-J の定義と効果を保持 | — | F1 | [V-014](verification.md#v-014-既存マッピングと切り替え範囲) |
| REQ-040 | 未割り当てキーだけ Active で候補移動 | moveG/moveT の直前は Active。Input/Native からの専用移動は違反。割り当て実体は非モデル化 | F1、Q2/Q4 | [V-012](verification.md#v-012-終了と再入力の状態分離)、V-014 |
| REQ-041 | Ctrl-J は途中位置ではなく origin から原文の一致へ | — | F1 | [V-015](verification.md#v-015-ctrl-j-の未変換検索) |
| REQ-042 | 空入力は一時強調を消して標準検索へ | fallback(empty) は Native、選択と強調なし | F1、Q2/Q4 | [V-016](verification.md#v-016-空入力対象外変換失敗への復帰) |
| REQ-043 | 正規表現混在は一時強調を消して標準検索へ | fallback(excluded) は Native、選択と強調なし | F1、Q2/Q4 | [V-016](verification.md#v-016-空入力対象外変換失敗への復帰) |
| REQ-044 | 変換失敗は一時強調を消して標準検索へ | fallback(failure) は Native、選択と強調なし | F1、Q2/Q4 | [V-016](verification.md#v-016-空入力対象外変換失敗への復帰)、V-017 |
| REQ-045 | 起動・辞書・RPC の入力中の失敗通知なし | — | F1 | [V-017](verification.md#v-017-失敗通知の時点と原文検索) |
| REQ-046 | Enter 時には従来の変換失敗通知あり | — | F1 | [V-017](verification.md#v-017-失敗通知の時点と原文検索) |
| REQ-047 | 失敗した Enter は Original の一致へ標準検索 | — | F1 | [V-017](verification.md#v-017-失敗通知の時点と原文検索) |
| REQ-048 | I/H/W=true、回数 2 も従来経路 | — | F1 | [V-018](verification.md#v-018-回数指定の回帰) |

## 実行コマンドと結果

`VERIFIER_DIR` は `scripts/verify.sh` を含むディレクトリを実行時に指定する。コマンドはリポジトリのルートから実行する。実際の配置先を成果物へ固定しない。

### F1 Gherkin

```sh
bash "$VERIFIER_DIR/scripts/verify.sh" gherkin parse specs/manual-migemo-incsearch/gherkin/incsearch.feature
```

終了コード 0。51 件へ展開され、全 48 REQ-ID のタグが含まれた。展開後はすべて Action が 1 件で、異なる Examples の値が本文に反映されていた。各シナリオの前提・操作・期待結果を上表の要求由来の期待値と静的に照合し、逆転・対象の取り違え・要求追加はなかった。ステップ定義による受入テストは未実行。

### Q1 型検査

```sh
bash "$VERIFIER_DIR/scripts/verify.sh" quint typecheck specs/manual-migemo-incsearch/quint/incsearch.qnt
bash "$VERIFIER_DIR/scripts/verify.sh" quint typecheck specs/manual-migemo-incsearch/quint/incsearch_observer.qnt
```

各終了コード 0。初期の生成では組込み名との衝突により型検査前の解析が終了コード 1 となった。補助関数を `applySelection` に改名して解消し、現在の最終モデルの検査は成功した。要求と期待値は変更していない。

### Q2 シミュレーション

```sh
bash "$VERIFIER_DIR/scripts/verify.sh" quint run specs/manual-migemo-incsearch/quint/incsearch.qnt --invariant=safety --witnesses inputReached editReached moveGReached moveTReached confirmSelectedReached confirmNoneReached emptyReached excludedReached failureReached changedViewReached --max-steps=8 --max-samples=10000 --seed=11
bash "$VERIFIER_DIR/scripts/verify.sh" quint run specs/manual-migemo-incsearch/quint/incsearch_observer.qnt --init=observeInit --step=observeStep --invariant=observedSafety --witnesses inputReached editReached moveGReached moveTReached confirmSelectedReached confirmNoneReached cancelAfterChangedView emptyReached excludedReached failureReached changedViewReached editAfterMove moveFromNone restartReached --max-steps=8 --max-samples=10000 --seed=11
```

各終了コード 0。各 10,000 トレース、各 8 遷移で違反なし。トレース長は初期状態込みで全件 9 状態であり、途中終了による見かけ上の合格ではなかった。

| 観測条件 | 到達トレース数 |
|---|---:|
| inputReached | 7995 |
| editReached | 2248 |
| moveGReached | 2275 |
| moveTReached | 2245 |
| confirmSelectedReached | 1847 |
| confirmNoneReached | 920 |
| cancelAfterChangedView | 551 |
| emptyReached | 3877 |
| excludedReached | 3796 |
| failureReached | 3857 |
| changedViewReached | 2201 |
| editAfterMove | 691 |
| moveFromNone | 1358 |
| restartReached | 9901 |

`cancelAfterChangedView`、`editAfterMove`、`moveFromNone`、`restartReached` は観測仕様で追加して確認した。入力、候補移動、移動後編集、未選択移動、選択有無の確定、表示範囲を変更した取消の前提状態に到達できたことを確認した。

### Q3 本体の有界検証

```sh
bash "$VERIFIER_DIR/scripts/verify.sh" quint verify specs/manual-migemo-incsearch/quint/incsearch.qnt --invariant=safety --max-steps=8
```

終了コード 0。深さ 8 まで `NoError`、反例と deadlock なし。位置の有限領域と深さの範囲内の結果であり、任意長の操作列に対する証明ではない。

### Q4 操作前後を区別する独立の有界検証

```sh
bash "$VERIFIER_DIR/scripts/verify.sh" quint verify specs/manual-migemo-incsearch/quint/incsearch_observer.qnt --init=observeInit --step=observeStep --invariant=observedSafety --max-steps=8
```

`before' = state` で実際の生成モデルの各 step の直前を記録する。`nearestExpected` は生成側の `closest` と `applySelection` を使わず、厳密な方向側の候補と全称比較から最寄りを判定する。これにより「位置が候補に含まれる」だけでは見落とす、飛び越し、方向逆転、編集の基準変更、Enter の余分な移動を区別する。

最初の実行はホストの 120 秒の実行上限で中断し終了コード 137。成功と扱わず、探索深さとモデルを変えずに 600 秒の実行上限で再実行した。再実行は終了コード 0、深さ 8 まで `NoError`、7 個の検証条件について反例と deadlock なし。生成側の不変条件だけでなく、実際の操作直前の状態を条件とする禁止遷移も検査した。

### P1 設定組み合わせの生成

```sh
bash "$VERIFIER_DIR/scripts/verify.sh" pict generate specs/manual-migemo-incsearch/pict/settings.pict
```

終了コード 0。7 行を生成した。列名・全水準・全行の長さを確認した。7 因子の全 128 割当てから、因子位置 `i<j` ごとの `(i,j,値i,値j)` を作る独立の直積列挙と、生成行からの同じペア集合を比較した。必要 84 ペアに対して実測 84、欠落・余分・不正行は 0。生成値とケース ID は検証仕様へ記載した。これは製品試験の合格ではない。

## 整合性と限界

共通語彙の origin、selected、Active、input/edit、moveG/moveT、confirm/cancel/fallback を照合した。Quint の Confirmed/Cancelled は当該セッションの終了であり、次検索の開始だけを許す。Gherkin の入力継続は Active または標準動作であり、取消済みセッションの再開を要求していない。選択は最大 1、一致集合は複数を許し、両形式で件数の制約は一致する。

全確定 REQ-ID は上表を通じて必須検証に到達する。既存試験の代替範囲、代表値の理由、追加条件と実装検証の完了条件は検証仕様に記載した。実装試験は全件未実施であり、形式検査を実装の合格と読み替えない。

要求一覧・分類表・形式対応表・検証仕様の ID 集合を双方向に機械照合し、全 48 REQ-ID の必須検証対応、76 個の true セルの定義とタグ、18 個の V-ID、相対リンクと見出し参照に欠落や未知の ID はなかった。モデル化範囲内で語彙・終端性・ガード・件数・前提状態と期待結果は一致した。

未解決の製品判断、承認要求の矛盾、未完了の必須形式検査はない。製品の実装試験は未実施である。
