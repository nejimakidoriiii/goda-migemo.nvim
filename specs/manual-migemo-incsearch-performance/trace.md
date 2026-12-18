# 要求と検証の対応

## 出所と承認

- 入力種別は `session`。`spec_id` は `migemo-incsearch-performance`。Issue はない。
- 承認済み根拠は、現在のセッションで専用プレビュー方式を選択し、1A・2A・3A・4C と性能の機械判定を決定し、Q5 で共有理解全体と仕様作成への移行を承認したことである。
- 旧専用検索の契約は旧仕様、実装、親が確認した実 Neovim の観測を根拠とする。窓単位の強調と重複一致の変更以外は維持する。要求を観測事実から追加しない。
- 基準 HEAD は `a41c02450b02a40ce35c4bc050e06ab27892f12c`、作業ブランチは `devel`。新規作成前の追跡済み変更とステージ済み変更はない。
- 親が報告した Neovim 0.12.7 での窓別 match 管理と `cpoptions` の `c` の観測は入力事実であり、本担当による再試験ではない。性能改善は未測定。

[要求一覧](requirements.md) と [分類表](classification.yaml) を正本の形式へ正規化した。既存仕様は [旧要求](../manual-migemo-incsearch/requirements.md) と [旧検証仕様](../manual-migemo-incsearch/verification.md) を参照するだけで変更しない。

## 観察事実と解釈

主張は、旧実装が Lua に全行を取得して候補を配列へ追加していることである。

```lua
lua/goda_migemo/incsearch.lua#L15-L24
15 local function find_matches(buf, expression)
16   local matches = {}
17   for row, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
18     local offset = 0
19     while offset < #line do
20       local match = vim.fn.matchstrpos(line, expression, offset)
21       if match[2] < 0 then
22         break
23       end
24       matches[#matches + 1] = { row = row, col = match[2], last = match[3] }
```

解釈は、入力ごとの Lua 側の全行取得と候補表作成が変更対象になることである。実行時間の改善はこの断片だけでは証明できない。

主張は、旧描画が候補を反復し、該当候補ごとに extmark を設定していることである。

```lua
lua/goda_migemo/incsearch.lua#L59-L69
59 local function draw(session, preview)
60   vim.api.nvim_buf_clear_namespace(session.buf, namespace, 0, -1)
61   if preview then
62     for _, hit in ipairs(preview.matches) do
63       local selected = hit == preview.selected
64       if selected or session.highlight then
65         vim.api.nvim_buf_set_extmark(session.buf, namespace, hit.row - 1, hit.col, {
66           end_col = hit.last,
67           hl_group = selected and selected_group or other_group,
68           priority = 200,
69         })
```

解釈は、旧 extmark 配列だけを検査する試験では新しい窓別 match の描画を判定できないことである。

## 生成前に決めた期待値

次の期待値はモデルの実行結果ではなく、確定要求から先に決めた。各形式の実測と必須検証は後段で別々に記録する。

| 対象 | 例と期待結果 |
|---|---|
| REQ-001・002・003 / Gherkin | 専用設定未指定なら標準設定の両値で I/H/W=false。 |
| REQ-004・005・006 / Gherkin | 専用と標準の相反設定でも専用判断は不変。I=false は従来経路。標準設定の書き換えは違反。 |
| REQ-007 / Gherkin・Quint | 対象の成功入力だけ Active。空・対象外・変換失敗後に専用強調が残れば違反。 |
| REQ-008・016 / Gherkin | プレビューは確定時と同じ変換式。入力欄の原文が変換式に置換されれば違反。 |
| REQ-009・010・011・012 / Gherkin・Quint | origin=2、一致={0,1,3,4} なら前方3、後方1。画面外の候補も対象。 |
| REQ-013・014・015 / Gherkin・Quint | selected は強調。H=true だけ通常一致も別色。H=false で専用通常強調があれば違反。 |
| REQ-017・018・020 / Gherkin・Quint | 一致={1,2,3}、selected=2 なら moveG=3、moveT=1。基準位置を方向側候補より先に選べば違反。 |
| REQ-019 / Gherkin・Quint | 移動で selected=4 になっても、origin=2、編集後一致={1,3} の前方再選択は3。 |
| REQ-021・022・023・024 / Gherkin・Quint | W=false の初回行き先なしは origin、移動行き先なしは現在選択を保持。未選択からは origin 基準。W=true だけ反対端へ折り返す。 |
| REQ-025・026・027 / Gherkin・Quint | 一致ゼロへの編集は origin、未選択、専用強調なし。 |
| REQ-028・029 / Gherkin・Quint | Enter は選択位置維持。未選択は標準 wrapscan=true でも移動せず検索失敗。 |
| REQ-030・031 / Gherkin・Quint | 選択の有無にかかわらず変換成功の確定後は履歴とレジスタが Converted。 |
| REQ-032 / Gherkin | 確定表示は Original。長い変換式の露出は違反。 |
| REQ-033・034・035・036 / Gherkin・Quint | 取消は未確定で origin/originView に復元。確定・取消の後に専用状態が残れば違反。 |
| REQ-037・038 / Gherkin | 確定後の強調と n/N は元の方向と標準設定による。最後の候補移動方向への変更は違反。 |
| REQ-039 / Gherkin | 既存マッピングの定義と効果を保持。 |
| REQ-040 / Gherkin・Quint | 専用キー移動は未割り当てで Active の場合だけ。Native で選択が変われば違反。 |
| REQ-041 / Gherkin | Ctrl-J は origin から Original で検索。プレビュー位置からの検索は違反。 |
| REQ-042・043・044 / Gherkin・Quint | 空・対象外・失敗で Native に戻り専用状態を解除。 |
| REQ-045・046・047 / Gherkin | 入力中の変換失敗通知なし。確定時は従来通知と原文検索。 |
| REQ-048 / Gherkin | 明示回数1・2は従来経路の入力中と確定後の動作。 |
| REQ-049・050 / Quint | input/edit の全行取得・全候補列挙は0回。 |
| REQ-051 / Quint | moveG/moveT の全候補列挙は0回。 |
| REQ-052 / Quint | 一致数を増やしても候補単位の Lua 強調反復は0回。 |
| REQ-053 / Quint | 各候補操作の探索手段は searchpos。全候補表からの選択は違反。 |
| REQ-054・055 / Quint | 通常強調の手段は matchadd、選択強調の手段は matchaddpos。 |
| REQ-056 / Gherkin・Quint | 同じバッファの2窓でも専用強調は startWindow だけ。 |
| REQ-057 / Gherkin・Quint | `banana` の `ana` は c なしで開始2・4、c ありではネイティブ検索が許す順序。両設定の同条件の標準検索を対照にする。 |
| REQ-058 / Quint | 遠方・不一致でも独自の検索タイムアウトは指定しない。 |
| REQ-059 / Gherkin | `東京` の両文字だけが強調され、隣接文字や途中バイトを含まない。 |
| REQ-060・061 / Gherkin・Quint | 開始窓の破棄・復帰・終了・取消で専用状態を解除し、窓別の他者強調は保持。 |
| REQ-062・063 / Gherkin | 新描画の誤りを区別できる機能試験と、同じ条件を再実行できる自動ベンチマークがある。 |
| REQ-064・065・066・067・068・069・070 / Gherkin | 指定した全因子水準を代表条件に含め、不一致に架空の一致密度を要求しない。 |
| REQ-071 / Gherkin | 選定の同値性と具体的な追加条件を説明。全直積は要求しない。 |
| REQ-072・073 / Gherkin | 同一条件で前後それぞれ5回以上の交互測定。 |
| REQ-074・084 / Gherkin | 入力から対応する Neovim 画面更新まで。物理表示時間は含めない。 |
| REQ-075 / Gherkin | 未実行と誤動作の測定値を統計へ入れない。 |
| REQ-076 / Gherkin | 1,2,3,4,5 の中央値3、範囲[1,5]。 |
| REQ-077 / Gherkin | 前[10,14]・後[1,5]は改善、逆は悪化。 |
| REQ-078 / Gherkin | 前[1,5]・後[5,9]は端点共有のため差を確認できず。 |
| REQ-079 / Gherkin | 近傍で改善未確認なら調査と記録が必要。 |
| REQ-080 / Gherkin | 時間だけで CI を合否判定しない。 |
| REQ-081・082・083 / Quint | 変換器変更、標準検索の再実装、入力遅延・非同期化の導入はいずれもなし。 |

## モデル化の判断と限界

分類・語彙・有限領域は仕様作成上の判断であり、製品要求の追加ではない。位置の有限順序は候補順序だけを表す。窓は2個を別々のキーで保持し、他者強調を専用強調から分離する。原子操作は処理完了時点を表し、処理途中の描画、変換器の内部、ネイティブ検索の走査時間をモデル化しない。

状態モデルの専用操作は I=true、回数未指定、既存のキー割り当てなしの経路を対象とする。変換成功と失敗は input/fallback の選択で抽象化する。設定の独立性、変換判定、既存割り当て、標準検索の具体動作は Gherkin と実装後の必須検証で扱う。

内部方式のモデルは操作ごとの処理契約であり、実装が全件列挙を廃止したことや漸近的な処理量を証明しない。実装後の差分確認・処理観測・実測を必須にする。Lean の一般証明は承認要求にない。窓別強調は時系列の更新範囲として Quint で扱い、独立した静的構造制約がないため Alloy は選ばない。

## 追跡表

Gherkin はシナリオ名、Quint は定義名を記す。同じ番号はこの出力先の要求を指す。Alloy と Lean の `—` は分類で false のセルだけに使う。必須検証は [verification.md](verification.md) の同じ V-ID に対応する。

| REQ-ID | Gherkin | Quint | Alloy | Lean | 必須検証 |
|---|---|---|---|---|---|
| REQ-001 | [専用設定の既定値は標準設定を引き継がない](gherkin/compatibility.feature) | — | — | — | V-001 |
| REQ-002 | [専用設定の既定値は標準設定を引き継がない](gherkin/compatibility.feature) | — | — | — | V-001 |
| REQ-003 | [専用設定の既定値は標準設定を引き継がない](gherkin/compatibility.feature) | — | — | — | V-001 |
| REQ-004 | [専用設定の判断は標準設定から独立する](gherkin/compatibility.feature) | — | — | — | V-002 |
| REQ-005 | [専用設定の判断は標準設定から独立する](gherkin/compatibility.feature) | — | — | — | V-002 |
| REQ-006 | [専用設定の判断は標準設定から独立する](gherkin/compatibility.feature) | — | — | — | V-002 |
| REQ-007 | [対象から外れた入力の専用状態だけを解除する](gherkin/compatibility.feature) | [input・fallback](quint/preview.qnt) | — | — | V-002・V-014 |
| REQ-008 | [プレビューは確定時の式を使い入力欄は原文を保つ](gherkin/compatibility.feature) | — | — | — | V-003 |
| REQ-009 | [表示範囲外だけにある一致も選べる](gherkin/compatibility.feature) | [nativeMatches](quint/preview.qnt)・[nearestExpected](quint/preview_observer.qnt) | — | — | V-004・V-016 |
| REQ-010 | [バッファ全体から方向側の最寄りを選ぶ](gherkin/compatibility.feature) | [input](quint/preview.qnt)・[inputEditExpected](quint/preview_observer.qnt) | — | — | V-004 |
| REQ-011 | [バッファ全体から方向側の最寄りを選ぶ](gherkin/compatibility.feature) | [input](quint/preview.qnt)・[inputEditExpected](quint/preview_observer.qnt) | — | — | V-004 |
| REQ-012 | [バッファ全体から方向側の最寄りを選ぶ](gherkin/compatibility.feature) | [applySelection・selectionInvariant](quint/preview.qnt) | — | — | V-004 |
| REQ-013 | [選択一致と通常一致を開始窓だけに強調する](gherkin/compatibility.feature) | [applySelection・selectionInvariant](quint/preview.qnt) | — | — | V-005 |
| REQ-014 | [選択一致と通常一致を開始窓だけに強調する](gherkin/compatibility.feature) | [applySelection・selectionInvariant](quint/preview.qnt) | — | — | V-005 |
| REQ-015 | [選択一致と通常一致を開始窓だけに強調する](gherkin/compatibility.feature) | [applySelection・selectionInvariant](quint/preview.qnt) | — | — | V-005 |
| REQ-016 | [プレビューは確定時の式を使い入力欄は原文を保つ](gherkin/compatibility.feature) | — | — | — | V-003 |
| REQ-017 | [候補移動の方向は元の検索方向から独立する](gherkin/compatibility.feature) | [moveG](quint/preview.qnt)・[moveExpected](quint/preview_observer.qnt) | — | — | V-006 |
| REQ-018 | [候補移動の方向は元の検索方向から独立する](gherkin/compatibility.feature) | [moveT](quint/preview.qnt)・[moveExpected](quint/preview_observer.qnt) | — | — | V-006 |
| REQ-019 | [移動後の編集は origin から選び直す](gherkin/compatibility.feature) | [edit](quint/preview.qnt)・[inputEditExpected](quint/preview_observer.qnt) | — | — | V-007 |
| REQ-020 | [origin 上だけの一致は一巡後だけ選べる](gherkin/compatibility.feature) | [input・applyMove](quint/preview.qnt)・[nearestExpected](quint/preview_observer.qnt) | — | — | V-006・V-008 |
| REQ-021 | [折り返しは専用設定だけに従う](gherkin/compatibility.feature) | [input・applyMove](quint/preview.qnt)・[nearestExpected](quint/preview_observer.qnt) | — | — | V-008 |
| REQ-022 | [未選択の確定では標準設定による折り返しをしない](gherkin/compatibility.feature) | [input](quint/preview.qnt)・[inputEditExpected](quint/preview_observer.qnt) | — | — | V-004・V-008 |
| REQ-023 | [キー移動の行き先がなければ現在選択を保つ](gherkin/compatibility.feature) | [applyMove](quint/preview.qnt)・[moveExpected](quint/preview_observer.qnt) | — | — | V-006 |
| REQ-024 | [未選択から逆方向の候補へ移動できる](gherkin/compatibility.feature) | [applyMove](quint/preview.qnt)・[moveExpected](quint/preview_observer.qnt) | — | — | V-006 |
| REQ-025 | [一致ゼロへの編集は位置と専用強調を戻す](gherkin/compatibility.feature) | [edit・selectionInvariant](quint/preview.qnt) | — | — | V-007 |
| REQ-026 | [一致ゼロへの編集は位置と専用強調を戻す](gherkin/compatibility.feature) | [edit・selectionInvariant・cleanupInvariant](quint/preview.qnt) | — | — | V-007 |
| REQ-027 | [一致ゼロへの編集は位置と専用強調を戻す](gherkin/compatibility.feature) | [edit・selectionInvariant・cleanupInvariant](quint/preview.qnt) | — | — | V-007 |
| REQ-028 | [Enter は現在の選択を確定する](gherkin/compatibility.feature) | [confirm](quint/preview.qnt)・[confirmExpected](quint/preview_observer.qnt) | — | — | V-010 |
| REQ-029 | [未選択の確定では標準設定による折り返しをしない](gherkin/compatibility.feature) | [confirm](quint/preview.qnt)・[confirmExpected](quint/preview_observer.qnt) | — | — | V-008・V-010 |
| REQ-030 | [Enter は現在の選択を確定する](gherkin/compatibility.feature) | [confirm](quint/preview.qnt)・[confirmExpected](quint/preview_observer.qnt) | — | — | V-010 |
| REQ-031 | [Enter は現在の選択を確定する](gherkin/compatibility.feature) | [confirm](quint/preview.qnt)・[confirmExpected](quint/preview_observer.qnt) | — | — | V-010 |
| REQ-032 | [Enter は現在の選択を確定する](gherkin/compatibility.feature) | — | — | — | V-010 |
| REQ-033 | [取消は開始位置と表示範囲を復元して他者強調を残す](gherkin/compatibility.feature) | [cancel](quint/preview.qnt)・[cancelExpected](quint/preview_observer.qnt) | — | — | V-011 |
| REQ-034 | [取消は開始位置と表示範囲を復元して他者強調を残す](gherkin/compatibility.feature) | [cancel](quint/preview.qnt)・[cancelExpected](quint/preview_observer.qnt) | — | — | V-011 |
| REQ-035 | [取消は開始位置と表示範囲を復元して他者強調を残す](gherkin/compatibility.feature) | [cancel](quint/preview.qnt)・[cancelExpected](quint/preview_observer.qnt) | — | — | V-011 |
| REQ-036 | [Enter は現在の選択を確定する](gherkin/compatibility.feature) | [clear・confirm・cancel・cleanupInvariant](quint/preview.qnt) | — | — | V-010・V-011 |
| REQ-037 | [確定後の繰り返し検索は Neovim に引き渡す](gherkin/compatibility.feature) | — | — | — | V-012 |
| REQ-038 | [確定後の繰り返し検索は Neovim に引き渡す](gherkin/compatibility.feature) | — | — | — | V-012 |
| REQ-039 | [既存のキー割り当てを保持する](gherkin/compatibility.feature) | — | — | — | V-013 |
| REQ-040 | [既存のキー割り当てを保持する](gherkin/compatibility.feature)・[Active 以外では未割り当てキーを専用移動にしない](gherkin/compatibility.feature) | [moveG・moveT](quint/preview.qnt)・[moveExpected](quint/preview_observer.qnt) | — | — | V-013 |
| REQ-041 | [未変換確定は開始位置から原文を探す](gherkin/compatibility.feature) | — | — | — | V-013 |
| REQ-042 | [対象から外れた入力の専用状態だけを解除する](gherkin/compatibility.feature) | [fallback・cleanupInvariant](quint/preview.qnt) | — | — | V-014 |
| REQ-043 | [対象から外れた入力の専用状態だけを解除する](gherkin/compatibility.feature) | [fallback・cleanupInvariant](quint/preview.qnt) | — | — | V-014 |
| REQ-044 | [対象から外れた入力の専用状態だけを解除する](gherkin/compatibility.feature) | [fallback・cleanupInvariant](quint/preview.qnt) | — | — | V-014 |
| REQ-045 | [変換失敗の通知は確定時だけに行う](gherkin/compatibility.feature) | — | — | — | V-014 |
| REQ-046 | [変換失敗の通知は確定時だけに行う](gherkin/compatibility.feature) | — | — | — | V-014 |
| REQ-047 | [変換失敗の通知は確定時だけに行う](gherkin/compatibility.feature) | — | — | — | V-014 |
| REQ-048 | [回数指定検索は従来経路を維持する](gherkin/compatibility.feature) | — | — | — | V-013 |
| REQ-049 | — | [previewOperation・noEnumeration](quint/work.qnt) | — | — | V-016 |
| REQ-050 | — | [previewOperation・noEnumeration](quint/work.qnt) | — | — | V-016 |
| REQ-051 | — | [previewOperation・noEnumeration](quint/work.qnt) | — | — | V-016 |
| REQ-052 | — | [previewOperation・noEnumeration](quint/work.qnt) | — | — | V-016 |
| REQ-053 | — | [previewOperation・mechanisms](quint/work.qnt) | — | — | V-016 |
| REQ-054 | — | [previewOperation・mechanisms](quint/work.qnt) | — | — | V-016 |
| REQ-055 | — | [previewOperation・mechanisms](quint/work.qnt) | — | — | V-016 |
| REQ-056 | [選択一致と通常一致を開始窓だけに強調する](gherkin/compatibility.feature) | [applySelection・clear・isolationInvariant](quint/preview.qnt) | — | — | V-005・V-015 |
| REQ-057 | [重複一致は cpoptions の c に従う](gherkin/compatibility.feature) | [nativeMatches](quint/preview.qnt)・[overlapWithoutC・overlapWithC](quint/preview_observer.qnt) | — | — | V-009 |
| REQ-058 | — | [previewOperation・mechanisms](quint/work.qnt) | — | — | V-016 |
| REQ-059 | [日本語の一致を文字範囲どおり強調する](gherkin/compatibility.feature) | — | — | — | V-005 |
| REQ-060 | [開始窓を破棄しても他窓と他者の強調を壊さない](gherkin/compatibility.feature) | [close・clear・cleanupInvariant](quint/preview.qnt) | — | — | V-015 |
| REQ-061 | [開始窓を破棄しても他窓と他者の強調を壊さない](gherkin/compatibility.feature) | [clear・isolationInvariant](quint/preview.qnt)・[lifecycleExpected](quint/preview_observer.qnt) | — | — | V-011・V-014・V-015 |
| REQ-062 | [機能試験は新方式の描画を判別する](gherkin/performance.feature) | — | — | — | V-017 |
| REQ-063 | [自動ベンチマークは再実行条件を提供する](gherkin/performance.feature) | — | — | — | V-018 |
| REQ-064 | [測定条件は規模と探索距離と描画量を区別する](gherkin/performance.feature) | — | — | — | V-019 |
| REQ-065 | [測定条件は規模と探索距離と描画量を区別する](gherkin/performance.feature) | — | — | — | V-019 |
| REQ-066 | [測定条件は規模と探索距離と描画量を区別する](gherkin/performance.feature) | — | — | — | V-019 |
| REQ-067 | [測定条件は規模と探索距離と描画量を区別する](gherkin/performance.feature) | — | — | — | V-019 |
| REQ-068 | [測定条件は規模と探索距離と描画量を区別する](gherkin/performance.feature) | — | — | — | V-019 |
| REQ-069 | [測定条件は規模と探索距離と描画量を区別する](gherkin/performance.feature) | — | — | — | V-019 |
| REQ-070 | [測定条件は規模と探索距離と描画量を区別する](gherkin/performance.feature) | — | — | — | V-019 |
| REQ-071 | [自動ベンチマークは再実行条件を提供する](gherkin/performance.feature) | — | — | — | V-019 |
| REQ-072 | [変更前後を同じ条件で交互に比較する](gherkin/performance.feature) | — | — | — | V-018 |
| REQ-073 | [変更前後を同じ条件で交互に比較する](gherkin/performance.feature) | — | — | — | V-018 |
| REQ-074 | [測定は操作に対応する Neovim の画面更新を含む](gherkin/performance.feature) | — | — | — | V-020 |
| REQ-075 | [誤動作と未実行の測定は統計から除外する](gherkin/performance.feature) | — | — | — | V-020 |
| REQ-076 | [有効測定の中央値と範囲を報告する](gherkin/performance.feature) | — | — | — | V-021 |
| REQ-077 | [範囲の重なりから性能差を機械判定する](gherkin/performance.feature) | — | — | — | V-021 |
| REQ-078 | [範囲の重なりから性能差を機械判定する](gherkin/performance.feature) | — | — | — | V-021 |
| REQ-079 | [近傍で改善未確認なら原因を記録する](gherkin/performance.feature) | — | — | — | V-022 |
| REQ-080 | [CI の合否を時間だけで決めない](gherkin/performance.feature) | — | — | — | V-021 |
| REQ-081 | — | [previewOperation・scope](quint/work.qnt) | — | — | V-016 |
| REQ-082 | — | [previewOperation・scope](quint/work.qnt) | — | — | V-016 |
| REQ-083 | — | [previewOperation・scope](quint/work.qnt) | — | — | V-016 |
| REQ-084 | [測定は操作に対応する Neovim の画面更新を含む](gherkin/performance.feature) | — | — | — | V-020 |

## 意味の照合

生成前の期待値の各行は、追跡表の同じ REQ-ID・形式に対応する。Gherkin は確定要求から決めた前提・操作・結果と69件の展開後の本文を照合し、入力と期待値の逆転、未知の ID、原文表示の変換式への置換、許可のない標準折り返しがないことを確認する。構文解析の成功だけを動作確認としない。

Quint の input/edit は Gherkin の対象入力・編集、moveG/moveT は両キー、confirm/cancel/fallback/close は各終了・復帰に対応する。Input、Active、Native、Confirmed、Cancelled、Closed、origin、selected、startWindow の意味は共通語彙どおり。Confirmed・Cancelled・Closed からの restart は別の検索開始であり、前セッションの再開ではない。Native からの input は同じ入力欄での再有効化を表し origin を維持する。

窓は件数で集約せずキー1・2を区別する。selectedHL と othersHL の更新対象は startWindow、foreignHL は各窓別で保存する。ネイティブが認める一致位置を与えることと、Lua で全候補列挙しない処理契約は別の抽象化であり、`preview.qnt` の数学的集合を実装の候補表として要求しない。

重複のモデルは `banana/ana` の代表例だけであり、一般正規表現を実装しない。単純式の固定変換応答は測定の比較条件であり、製品の変換器を変更する判断ではない。画面更新の同期費用を含む場合は前後同条件として記録する。

形式モデルに含めない相互作用は、文字の実バイト長・表示幅と強調、標準 incsearch の描画調停、失敗通知と標準検索、実変換時間とネイティブ走査時間と描画時間である。実エディタの結果または実測が必要なため、V-003、V-005、V-009、V-012、V-014、V-016、V-018からV-022で検査する。

## 形式検査の実測結果

`VERIFIER_DIR` は `scripts/verify.sh` を含むディレクトリを指す。実際の配置は実行時だけ指定する。以下のコマンドはリポジトリルートで実行した。各コマンドの終了コードは0だった。製品試験にはこの終了コードを付けない。

```sh
bash "$VERIFIER_DIR/scripts/verify.sh" gherkin parse specs/manual-migemo-incsearch-performance/gherkin/compatibility.feature
bash "$VERIFIER_DIR/scripts/verify.sh" gherkin parse specs/manual-migemo-incsearch-performance/gherkin/performance.feature
bash "$VERIFIER_DIR/scripts/verify.sh" quint typecheck specs/manual-migemo-incsearch-performance/quint/preview.qnt
bash "$VERIFIER_DIR/scripts/verify.sh" quint typecheck specs/manual-migemo-incsearch-performance/quint/preview_observer.qnt
bash "$VERIFIER_DIR/scripts/verify.sh" quint typecheck specs/manual-migemo-incsearch-performance/quint/work.qnt
bash "$VERIFIER_DIR/scripts/verify.sh" quint run specs/manual-migemo-incsearch-performance/quint/preview_observer.qnt --init=observeInit --step=observeStep --invariant=observedSafety --witnesses inputReached editReached moveGReached moveTReached confirmSelectedReached confirmNoneReached cancelReached emptyReached excludedReached failureReached closeReached changedViewReached cancelAfterChangedView editAfterMove moveFromNone reactivate restartReached overlapWithoutC overlapWithC --max-steps=8 --max-samples=1000 --seed=1 --verbosity=1
bash "$VERIFIER_DIR/scripts/verify.sh" quint run specs/manual-migemo-incsearch-performance/quint/preview.qnt --invariant='safety and nativeMatches(Set(), true, true) == Set(1) and nativeMatches(Set(), true, false) == Set(1, 3)' --max-steps=4 --max-samples=100 --seed=1 --verbosity=1
bash "$VERIFIER_DIR/scripts/verify.sh" quint run specs/manual-migemo-incsearch-performance/quint/work.qnt --invariant=safety --witnesses inputReached editReached moveGReached moveTReached manyReached emptyReached unselectedWithMatches --max-steps=4 --max-samples=100 --seed=1 --verbosity=1
bash "$VERIFIER_DIR/scripts/verify.sh" quint verify specs/manual-migemo-incsearch-performance/quint/preview_observer.qnt --init=observeInit --step=observeStep --invariant=observedSafety --max-steps=5
bash "$VERIFIER_DIR/scripts/verify.sh" quint verify specs/manual-migemo-incsearch-performance/quint/work.qnt --invariant=safety --max-steps=2 --verbosity=1
bash "$VERIFIER_DIR/scripts/verify.sh" pict generate specs/manual-migemo-incsearch-performance/pict/settings.pict
bash "$VERIFIER_DIR/scripts/verify.sh" pict generate specs/manual-migemo-incsearch-performance/pict/performance.pict
```

| 検査 | 要求からの期待値 | 実測結果と範囲 |
|---|---|---|
| Gherkin の全73 true セル | 追跡表の各シナリオが生成前の期待値を表す。 | 互換動作26シナリオを52件、性能10シナリオを17件へ展開。各展開の Action は1件、未展開値と重複 Examples は0。タグと本文の意味照合は全73セルで一致。受入テストは未実行。 |
| preview と observer の全35 true セル | 生成前の各 REQ-ID の選択・解除・窓分離・前後状態の期待値。 | 型検査成功。1000試行・深さ8で observedSafety の違反なし。深さ5までの有界検証は反例なし、deadlock なし。 |
| REQ-057 / nativeMatches | c ありは{1}、c なしは{1,3}。 | 独立に記述した上記の具体集合との比較を100試行で実行し違反なし。一般の正規表現は対象外。 |
| work の全11 true セル | 全行取得・全列挙・候補単位の描画反復なし。指定手段、タイムアウトなし、範囲外方式を導入しない。 | 型検査成功。100試行・深さ4で safety 違反なし。深さ2の有界検証で反例なし、deadlock なし。一致数0・1・1000、H両値、選択の有無を区別する。一致が存在しても未選択の処理を含む。 |
| 設定 PICT | 実現可能な128割当てから得た84ペアをすべて含む。 | 7行・84ペア、欠落0、不正行0、未知水準0。 |
| 性能 PICT | 密度非適用の制約を満たす240割当てから得た119ペアをすべて含む。 | 11行・119ペア、欠落0、不正行0、未知水準0。 |
| 要求と必須検証 | 全確定 REQ-ID から対象ケースを特定できる。 | 全84件を22ケースへ対応。漏れ0、未知ID0、参照切れ0。全119 true セルでリンク先の当該定義に REQ-ID が付くことを照合。 |

preview の深さ5は input、move、edit、move、confirm の5遷移を含む。ビュー変更後の取消は3遷移、復帰後の再有効化と終了後の新検索もこの深さに含む。シミュレーションの深さ8はより長い操作列と到達例の確認に使う。有界検証を任意長の操作列の証明とはしない。work の深さ2は異なる処理契約を連続して実行した場合を含む。

observer の有界検証後の形式ファイル更新は、overlapWithC 直前の REQ-ID コメント追加だけであり、遷移と検査式は変更していない。その後に型検査と同じ1000試行を再実行した。work は選択の有無を一致数から分離した最終モデルで、型検査、シミュレーション、有界検証を再実行した。

到達例は次のとおり。値は該当状態へ到達した試行数であり、製品の成功率ではない。

| observer の到達述語 | 試行数 / 1000 |
|---|---|
| inputReached | 784 |
| editReached | 173 |
| moveGReached | 179 |
| moveTReached | 172 |
| confirmSelectedReached | 168 |
| confirmNoneReached | 50 |
| cancelReached | 784 |
| emptyReached | 312 |
| excludedReached | 288 |
| failureReached | 298 |
| closeReached | 772 |
| changedViewReached | 175 |
| cancelAfterChangedView | 50 |
| editAfterMove | 39 |
| moveFromNone | 79 |
| reactivate | 278 |
| restartReached | 990 |
| overlapWithoutC | 289 |
| overlapWithC | 270 |

| work の到達述語 | 試行数 / 100 |
|---|---|
| inputReached | 72 |
| editReached | 65 |
| moveGReached | 64 |
| moveTReached | 71 |
| manyReached | 77 |
| emptyReached | 76 |
| unselectedWithMatches | 77 |

PICT の独立照合は、各モデルの全直積を列挙し、性能モデルでは `(Distance == Absent) == (Density == NA)` だけを許す割当てに絞り、各割当ての全因子ペアの集合を作った。生成行について列名・水準・制約を検査して同じペア集合を作り、双方向の差が空であることを確認した。選定した全行と追加の固定因子比較群は [検証仕様](verification.md) に残した。2因子網羅は操作順と高次の相互作用を保証しない。

## 結論と未実施事項

全確定要求と各形式の定義・必須検証の意味は上記の検査範囲で一致する。未解決の要求、確定要求同士の矛盾、未生成の必須仕様はない。形式モデルは実装の適合や速度改善を証明しない。

実 Neovim の機能試験、全件列挙廃止の実装差分確認、ベンチマークの追加と前後測定、性能の機械判定、近傍条件の原因調査は実装後に行う。本作業では製品試験を実行せず、実装、ステージ、コミット、登録、Issue・PR の変更を行っていない。
