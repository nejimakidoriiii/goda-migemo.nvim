# 出所・要求対応・検証

## 出所

- source.kind は `manual`、input_kind は `session`、spec_id は `prevent-migemo-pattern-display`。
- 承認済みの根拠は、本セッションの検索確定時の表示不具合の報告、実辞書での再現確認、既存表示仕様とテストの調査、Q1〜Q10 の判断を要約し Q11 で全文承認済み、という呼び出し元の記録である。
- Q11 で「この共有理解で形式仕様の作成に進む（推奨）」が選択された。要求の正本は、この承認済み共有理解である。会話原文と会話ログは保存しない。
- Issue はない。Issue の取得・新規作成は行っていない。
- project_dir は `.`。基準 HEAD は `c51ddb6913e9202c6e272bff7cd2c3dff8e04342`、ブランチは `devel`。
- output_dir は `specs/manual-prevent-migemo-pattern-display`。新規出力であり、既存仕様の更新は承認範囲に含まない。

承認済みの後続実行条件は、仕様を devel にコミットし、workflow は `maintenance`、worktree は `true`、設定から `base_branch=devel`、`auto_pr=false`、`draft_pr=false` を継承することである。TAKT 登録には別途承認が必要である。今回の仕様作成担当はコミット・登録・worktree 操作・実装を行わない。

## 調査資料と要求の区別

既存の[表示要求](../manual-preserve-migemo-search-display/requirements.md)は確定直後の表示を規定する。今回の REQ-001 は確定操作開始から完了までの露出を禁止する。今回の REQ-006 は不一致の事実も確認できるようにする。既存仕様は変更しない。

呼び出し元の観察記録では、Neovim 0.12.7 と実辞書で `n`、`a`、`ka` の両方向に `-- More --` 待ちが再現され、端末条件により `kana`、`toukyou` でも Enter 待ちが確認されている。これは承認時に共有された事実であり、今回の仕様作成で再実行した結果ではない。

現行コード・既存テストは実装の調査資料であり、新しい要求の正本にしない。

観察事実は、変換処理が検索入力を展開式で置き換えていることである。

```lua
lua/goda_migemo/init.lua#L15-L18
    15	local ok, err = pcall(function()
    16	  local expression = rpc.pattern(word, case)
    17	  assert(vim.fn.setcmdline(expression) == 0, "could not replace search line")
    18	end)
```

別の観察事実は、元入力の表示が予約したコールバックから行われることである。

```lua
plugin/goda_migemo.lua#L67-L71
    67	vim.schedule(function()
    68	  if display.generation == cmdline_generation and vim.fn.getcmdtype() == "" then
    69	    vim.api.nvim_echo({ { display.direction .. display.original } }, false, {})
    70	  end
    71	end)
```

解釈として、最終表示の復元だけでは、その前の全 Frame の非露出を保証できない。上記の断片だけで特定の端末における実行結果を断定しない。

既存テストについて確認した事実は、検索の終了を待った後、元入力の最終表示を待つ処理があることである。

```lua
tests/search.lua#L166-L174
   166	vim.rpcrequest(channel, "nvim_input", "<CR>")
   167	assert(vim.wait(3000, function()
   168	  return exec([[return vim.fn.getcmdtype() == "" and vim.fn.line(".") == ...]], row)
   169	end), "Migemo search did not reach the expected match")
   170	local display
   171	vim.wait(500, function()
   172	  display = command_line_display(exec)
   173	  return display == direction .. original
   174	end)
```

解釈として、この最終表示の確認を、REQ-019 の全 Frame の検査の代用にはしない。引用の先頭インデントは読みやすさのために除去した。

## 成果物

- [REQ-ID 付き要求一覧](requirements.md)
- [4 形式の分類表と選定理由](classification.yaml)
- [Gherkin](gherkin/search_confirmation.feature)
- [Quint](quint/search_confirmation.qnt)

Alloy は関係構造の制約がないため選ばない。Lean 4 は一般証明を必要とする承認済みの重要性・証明範囲の指定がないため選ばない。各 REQ-ID の判定理由は分類表に記す。

## 生成前に要求から定めた検査例と期待値

次の期待値を仕様生成前に固定する。Gherkin は全 23 行、Quint は分類で true の 8 行を対象とする。

| REQ-ID | Gherkin の例と期待値 | Quint の例と期待値 |
|---|---|---|
| REQ-001 | 両方向・両経路・両結果で、最終画面が正しくても中間 Frame に Converted があれば違反。全 Frame で露出なしを期待。 | Confirming、Searching、Confirmed の Exposed を禁止。途中だけ露出する例も違反。 |
| REQ-002 | Oversized による MoreWait または EnterWait が一度でもあれば違反。両方なしを期待。 | 確定中の待ち状態は None を期待。 |
| REQ-003 | 確定後の追加入力が必要なら違反。追加キーなしで完了を期待。 | 確定開始後に追加操作数 0 のまま Confirmed へ進む。未完了の停滞を違反とする。 |
| REQ-004 | 中央の位置から `/` は前方、`?` は後方の日本語候補へ移動。元のローマ字がないバッファでも成功を期待。 | 両方向の Match で、それぞれ前方・後方の候補位置を期待。 |
| REQ-005 | Match で Direction または Original が欠けたら違反。OriginalDisplay を期待。 | Match の Confirmed に Direction と Original があり、Converted がないことを期待。 |
| REQ-006 | NoMatch の事実、Direction、Original のどれかを確認できなければ違反。NoMatchDisplay を期待。 | NoMatch の Confirmed で 3 情報すべてを期待。 |
| REQ-007 | 同一入力の変換可否を基準と比較。`n`、`a`、`ka` を除外したら違反。 | — |
| REQ-008 | 同じ辞書・入力・オプションから得た Converted を基準と比較。表示対策で式を短縮・変更したら違反。 | — |
| REQ-009 | 両結果で履歴の直近値は Converted。Original なら違反。 | Confirmed の履歴値は Converted を期待。 |
| REQ-010 | 両結果で `@/` は Converted。Original なら違反。 | Confirmed のレジスタ値は Converted を期待。 |
| REQ-011 | `n` の結果を同じ検索状態の基準と比較し一致を期待。 | — |
| REQ-012 | `N` の結果を同じ検索状態の基準と比較し一致を期待。 | — |
| REQ-013 | 空入力の両方向の再検索結果を基準と比較し一致を期待。 | — |
| REQ-014 | Input の編集途中の表示を基準と比較し一致を期待。 | — |
| REQ-015 | `incsearch` の有効・無効ごとに Input のプレビューを基準と比較し一致を期待。 | — |
| REQ-016 | 公開ジャンプの動作を基準と比較し一致を期待。 | — |
| REQ-017 | 実辞書のない条件で制御可能な Converted による検査を期待。実辞書必須なら違反。 | — |
| REQ-018 | Oversized で 2×2×2 の全 8 組を期待。どれか欠落すれば違反。 | — |
| REQ-019 | 全 Frame の観測を期待。最終画面だけの検査なら違反。 | — |
| REQ-020 | 追加キーを送らない待ち検査を期待。自動で Enter を補う検査なら違反。 | — |
| REQ-021 | 結果別の最終 Display の照合を期待。 | — |
| REQ-022 | Match の候補移動と NoMatch の不一致結果の照合を期待。 | — |
| REQ-023 | 80×24 を含む実端末・実辞書で `n`、`a`、`ka` × 両方向の 6 例を期待。 | — |

## 生成に使用したスキル

仕様生成スキル（名称非公開） に output_dir を明示し、分類後に次のスキルを個別に読み込んだ。分類の true セルだけを生成対象とした。

| スキル | 対象 REQ-ID | 保存先 |
|---|---|---|
| `spec/gherkin-scenario-writing` | REQ-001〜REQ-023 | [search_confirmation.feature](gherkin/search_confirmation.feature) |
| `spec/quint-modeling` | REQ-001〜REQ-006、REQ-009、REQ-010 | [search_confirmation.qnt](quint/search_confirmation.qnt) |

Alloy と Lean 4 のスキルは読み込まず、ファイルも作成していない。

## 要求対応表

次の Gherkin 定義名を対応表で用いる。S1〜S12 は表を短くするための参照名であり、ファイル内のシナリオ ID ではない。

| 参照名 | Scenario または Scenario Outline の実際の名前 |
|---|---|
| S1 | `<Direction> の <Entry> は <Outcome> でも展開式を露出せず追加操作なしで完了する` |
| S2 | `<Direction> の <Entry> は日本語候補へ移動して元入力を表示する` |
| S3 | `<Direction> の <Entry> が不一致なら方向と元入力と不一致を確認できる` |
| S4 | `入力 "<Original>" の変換可否を表示対策で変更しない` |
| S5 | `入力 "<Original>" の正規表現生成を表示対策で変更しない` |
| S6 | `<Direction> の確定後の n は基準動作を維持する` |
| S7 | `<Direction> の確定後の N は基準動作を維持する` |
| S8 | `確定後の空入力の <RepeatDirection> は基準動作を維持する` |
| S9 | `<Direction> の Input は incsearch <incsearch> の基準表示とプレビューを維持する` |
| S10 | `検索確定の表示対策はジャンプ機能を変更しない` |
| S11 | `自動回帰検査は <Direction> と <Entry> と <Outcome> の途中表示と待ちと結果を観測する` |
| S12 | `実端末の <Direction><Original> は実辞書で追加入力なしに検索できる` |

各リンク先の該当 Scenario と Quint 定義の直前に、その行の REQ-ID があることを確認した。「一致」は仕様の意味と下記の検査範囲についての判定であり、製品実装の適合を意味しない。

| REQ-ID | Gherkin 定義 | Quint 定義 | Alloy | Lean 4 | 判定 |
|---|---|---|---|---|---|
| REQ-001 | [S1](gherkin/search_confirmation.feature) | [beginConfirmation、search、noExposure](quint/search_confirmation.qnt) | — | — | 検査範囲内で一致 |
| REQ-002 | [S1](gherkin/search_confirmation.feature) | [beginConfirmation、search、noInputWait](quint/search_confirmation.qnt) | — | — | 検査範囲内で一致 |
| REQ-003 | [S1](gherkin/search_confirmation.feature) | [beginConfirmation、search、finish、noExtraInput、progressStages、eventualCompletion](quint/search_confirmation.qnt) | — | — | 公平性の前提の下で一致 |
| REQ-004 | [S2](gherkin/search_confirmation.feature) | [finish、correctCandidate](quint/search_confirmation.qnt) | — | — | 検査範囲内で一致 |
| REQ-005 | [S2](gherkin/search_confirmation.feature) | [finish、matchDisplay](quint/search_confirmation.qnt) | — | — | 検査範囲内で一致 |
| REQ-006 | [S3](gherkin/search_confirmation.feature) | [finish、noMatchDisplay](quint/search_confirmation.qnt) | — | — | 検査範囲内で一致 |
| REQ-007 | [S4](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-008 | [S5](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-009 | [S2、S3](gherkin/search_confirmation.feature) | [finish、historySaved](quint/search_confirmation.qnt) | — | — | 検査範囲内で一致 |
| REQ-010 | [S2、S3](gherkin/search_confirmation.feature) | [finish、registerSaved](quint/search_confirmation.qnt) | — | — | 検査範囲内で一致 |
| REQ-011 | [S6](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-012 | [S7](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-013 | [S8](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-014 | [S9](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-015 | [S9](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-016 | [S10](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-017 | [S11](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-018 | [S11](gherkin/search_confirmation.feature) | — | — | — | 8 組を展開・照合済み |
| REQ-019 | [S11](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-020 | [S11](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-021 | [S11](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-022 | [S11](gherkin/search_confirmation.feature) | — | — | — | 意味を照合済み |
| REQ-023 | [S12](gherkin/search_confirmation.feature) | — | — | — | 6 例を展開・照合済み |

## 検証コマンドと結果

作業場所はリポジトリルートである。以下の変数を各コマンドで用いる。

```sh
skill_dir=${SPEC_TOOL_DIR}
output_dir=specs/manual-prevent-migemo-pattern-display
feature="$output_dir/gherkin/search_confirmation.feature"
model="$output_dir/quint/search_confirmation.qnt"
```

検証用 Docker イメージは既存の 検証用イメージ（名称非公開） を使用した。検査時の ID は `sha256:a42129882679fc840760f39e78f83e256f5923ea2f9c1f9ad1be80a5bea18f77`。ホストの仕様を読み取り専用で渡し、コンテナ内の一時出力は終了時に破棄した。検査用ファイルをリポジトリ外や output_dir 外に追加していない。

### K1 Gherkin の構文解析と展開

```sh
bash "$skill_dir/scripts/verify.sh" gherkin parse "$feature"
```

終了コードは `0`。64 シナリオに展開された。展開結果 JSON をメモリ内で検査し、全 23 REQ-ID、各シナリオの Action が 1 個、未展開のプレースホルダーがないことを確認した。S1 と S11 はそれぞれ Direction × Entry × Outcome の全 8 組を含む。S12 は必須入力 3 語 × 両方向の 6 例を含む。この追加検査の終了コードも `0`。

Given・When・Then の意味を、生成前に定めた各行の前提・操作・期待結果と照合した。入力例の違いは展開後のステップ本文に現れ、両方向の候補行は `/` が 5、`?` が 1 になっている。S3 は文言を固定せず必要な 3 情報を要求する。S11 は実装後の検査要件であり、検査済みという結果を記述していない。

ステップ定義による受入テストは未実行であり、終了コードはない。

### K2 Quint の型検査

```sh
bash "$skill_dir/scripts/verify.sh" quint typecheck "$model"
```

終了コードは `0`。生成途中の局所変数 `size` は組み込み名との衝突で型検査前に失敗したため、ドメインの意味を変えず `extent` に修正した。修正前の終了コードは `1`、上記は修正後の結果である。

### K3 シミュレーションと到達性

```sh
bash "$skill_dir/scripts/verify.sh" quint run "$model" \
  --invariant=confirmationContract \
  --witnesses reachedConfirming reachedSearching reachedConfirmed reachedMatch reachedNoMatch \
  --max-steps=5 --max-samples=1000 --verbosity=2
```

終了コードは `0`。1,000 実行すべてが Confirming、Searching、Confirmed に到達した。Match は 495 実行、NoMatch は 505 実行。全トレースは初期状態を含め 6 状態であり、途中で停止していない。

実際の検査では、同じ `--witnesses` に次の式も 8 個追加した。`d` は `/` と `?`、`e` は StandardEnter と PublicPlugEnter、`o` は Match と NoMatch の全組で置き換える。

```text
reachedConfirmed and state.Size == "Oversized" and state.Direction == "d" and state.Entry == "e" and state.Outcome == "o"
```

`/` の StandardEnter の Match、NoMatch、PublicPlugEnter の Match、NoMatch は順に 69、69、61、49 実行で到達した。`?` の同順は 58、60、50、71 実行。全 8 組で到達数は 0 より大きい。回数は再実行で変わりうる。これは標本実行であり全探索ではない。

生成途中も `beginConfirmation` 追加後に深さ 1、`search` 追加後に深さ 2 で型検査・実行を行い、各操作の到達を確認した。witness を誤ってコンマ区切りにしたコマンドは終了コード `1` だったため、上記の空白区切りに修正して再実行した。

### K4 有界安全性検査

```sh
bash "$skill_dir/scripts/verify.sh" quint verify "$model" \
  --invariant=confirmationContract --max-steps=5
```

終了コードは `0`。Apalache の結果は `NoError`、反例なし。Input から確定開始、処理中、確定完了まで 3 遷移を要するため、深さ 5 は中間 Frame と完了後の観測 2 遷移まで含む。

`confirmationContract` は非露出、待ちの不在、追加操作数 0、抽象段階、方向別候補、両結果の表示、履歴、検索レジスタを検査する。各 invariant は状態変数を参照している。深さ外や任意長の実装処理を証明した結果ではない。

### K5 公平性を明示した完了性検査

```sh
bash "$skill_dir/scripts/verify.sh" quint verify "$model" \
  --backend=tlc --invariant=confirmationContract \
  --temporal=eventualCompletion --max-steps=5
```

終了コードは `0`。TLC は有限モデルの初期 64 状態、到達可能な 384 状態を全探索し、640 状態を生成した。未探索の待ち行列は 0、反例なし。TLC の完全状態空間検査と、K4 の深さ 5 の有界検査を区別する。

REQ-003 のモデル上の前提は、確定開始後に実行可能な内部処理 `search` と `finish` が実行され続けるという弱い公平性である。利用者の追加操作には公平性を仮定しない。OS やプロセスが永久停止する実行は証明対象外とする。

公平性なしの `eventually(Confirmed)` は、Searching で永遠に停留する TLA+ の暗黙の実行により反例となり、終了コード `1` だった。確定前の利用者操作を要求する定理にはせず、確定開始後の完了性へ限定して上記の前提を明示した。露出や入力待ちを許すよう要求を変更していない。

Apalache による時相検査は実験的機能の確認待ちで検査されなかったため、合格に数えず TLC へ切り替えた。Apalache 起動時にはコンテナ内依存物の protobuf に関する警告が出る。今回の仕様変更では検証環境を変更していない。

### K6 要求違反を区別できることの検査

モデルファイルを変更せず、`quint run` の `--step` に違反候補を加えた。次のコマンドで、表の `guard`、`base`、`update`、`invariant` を置き換えれば再構成できる。

```sh
bash "$skill_dir/scripts/verify.sh" quint run "$model" \
  --step="any { step, all { $guard, state' = { ...$base, $update } } }" \
  --invariant="$invariant" --max-steps=5 --max-samples=1000 --verbosity=1
```

各検査の期待値は違反検出による終了コード `1`。実測は全行で `Invariant violated`、終了コード `1` だった。これらは意図した陰性対照であり、完成したモデルの検査失敗ではない。

| REQ-ID | guard | base | update | invariant |
|---|---|---|---|---|
| REQ-001 | `state.Phase == "Confirming"` | `state` | `Exposed: true, DisplayKind: "Converted"` | `noExposure` |
| REQ-002 | `state.Phase == "Confirming"` | `state` | `Wait: "MoreWait"` | `noInputWait` |
| REQ-002 | `state.Phase == "Confirming"` | `state` | `Wait: "EnterWait"` | `noInputWait` |
| REQ-003 | `state.Phase == "Confirming"` | `state` | `ExtraInputs: 1` | `noExtraInput` |
| REQ-004 | `state.Phase == "Searching" and state.Outcome == "Match"` | `completed(state)` | `Position: 3` | `correctCandidate` |
| REQ-005 | `state.Phase == "Searching" and state.Outcome == "Match"` | `completed(state)` | `DisplayOriginal: ""` | `matchDisplay` |
| REQ-006 | `state.Phase == "Searching" and state.Outcome == "NoMatch"` | `completed(state)` | `NoMatchShown: false` | `noMatchDisplay` |
| REQ-009 | `state.Phase == "Searching"` | `completed(state)` | `SearchHistory: state.Original` | `historySaved` |
| REQ-010 | `state.Phase == "Searching"` | `completed(state)` | `SearchRegister: state.Original` | `registerSaved` |

## REQ-ID・形式別の実測結果

期待値は「生成前に要求から定めた検査例と期待値」の表の各セルで固定した。以下で、Gherkin は K1 の構文解析・展開と意味の照合、Quint は K2〜K6 の機械検査を対応付ける。Gherkin の各行について実装の受入実行は未実施である。

| REQ-ID | Gherkin の実測と検査 | Quint の実測と検査 |
|---|---|---|
| REQ-001 | S1 の 8 例に全 Frame の非露出。K1、終了 0、意味一致。 | K3〜K5 で非露出。K6 の中間露出は終了 1 で検出。 |
| REQ-002 | S1 の 8 例に両待ちの禁止。K1、終了 0、意味一致。 | K3〜K5 で待ちなし。K6 で 2 種の待ちを別々に検出、各終了 1。 |
| REQ-003 | S1 の 8 例に追加操作なしの完了。K1、終了 0、意味一致。 | K3 の全 1,000 実行が完了。K4、K5 終了 0。K6 は追加操作を終了 1 で検出。 |
| REQ-004 | S2 の 4 例が方向別候補行を区別。K1、終了 0、意味一致。 | K3〜K5 終了 0。K6 は候補以外の位置を終了 1 で検出。 |
| REQ-005 | S2 の 4 例に OriginalDisplay。K1、終了 0、意味一致。 | K3〜K5 終了 0。K6 は Original の欠落を終了 1 で検出。 |
| REQ-006 | S3 の 4 例に NoMatchDisplay。K1、終了 0、意味一致。 | K3〜K5 終了 0。K6 は不一致情報の欠落を終了 1 で検出。 |
| REQ-007 | S4 の 12 例に基準の変換可否との比較。K1、終了 0、意味一致。 | — |
| REQ-008 | S5 の 5 例に基準の Converted との比較。K1、終了 0、意味一致。 | — |
| REQ-009 | S2、S3 の計 8 例に Converted の履歴保存。K1、終了 0、意味一致。 | K3〜K5 終了 0。K6 は Original の誤保存を終了 1 で検出。 |
| REQ-010 | S2、S3 の計 8 例に Converted のレジスタ保存。K1、終了 0、意味一致。 | K3〜K5 終了 0。K6 は Original の誤保存を終了 1 で検出。 |
| REQ-011 | S6 の 4 例に n の基準比較。K1、終了 0、意味一致。 | — |
| REQ-012 | S7 の 4 例に N の基準比較。K1、終了 0、意味一致。 | — |
| REQ-013 | S8 の 4 例に空入力の両方向の基準比較。K1、終了 0、意味一致。 | — |
| REQ-014 | S9 の 4 例に Input の表示比較。K1、終了 0、意味一致。 | — |
| REQ-015 | S9 の 4 例に incsearch 別のプレビュー比較。K1、終了 0、意味一致。 | — |
| REQ-016 | S10 の 1 例に公開ジャンプの基準比較。K1、終了 0、意味一致。 | — |
| REQ-017 | S11 の 8 例に実辞書なしの前提。K1、終了 0、意味一致。 | — |
| REQ-018 | S11 の全 8 組を JSON から照合。K1 と追加検査、終了 0。 | — |
| REQ-019 | S11 の 8 例に全 Frame の検査。K1、終了 0、意味一致。 | — |
| REQ-020 | S11 の 8 例に追加キーなしの待ち検査。K1、終了 0、意味一致。 | — |
| REQ-021 | S11 の 8 例で結果別の最終表示を展開。K1、終了 0、意味一致。 | — |
| REQ-022 | S11 の 8 例で結果と方向別移動の検査を展開。K1、終了 0、意味一致。 | — |
| REQ-023 | S12 の 6 例に 80×24 を含む実端末と実辞書の前提。K1、終了 0、意味一致。 | — |

## 整合性確認

| 確認項目 | 判定と根拠 |
|---|---|
| 語彙 | Original、Converted、Direction、Entry の値、各 Phase、表示種別、待ち種別は requirements.md と両形式で同じ概念を表す。 |
| 終端性 | Confirmed は検査区間の終わりであり、エディタの終端ではない。Quint の observeConfirmed は完了後の観測を表す。Gherkin の再検索と矛盾しない。 |
| ガード | Input から beginConfirmation、Confirming から search、Searching から finish が有効。両経路・両結果とも操作が到達可能で、K3 の全 8 組の到達数は 0 ではない。 |
| 多重度 | 単一の検索確定を扱い、候補の方向以外の関係構造制約はない。 |
| 対称性 | 両形式で非露出と待ちの不在を前提ではなく結果・不変条件にした。Match の位置と表示、NoMatch の表示、両結果の保存値を双方に含めた。 |
| 適合性 | 両方向・両経路・両結果を集約せず別の値で保持する。中間 Frame と最終画面を分ける。深さ 5 はすべての抽象操作と完了後の観測を含む。有限の検査例を全入力の証明と扱わない。 |

矛盾・未解決の要求はない。分類の全 31 true セルは、実在する REQ-ID 付き定義と検査結果へ対応している。

## 導入したモデル化判断

以下は業務上の要求を追加した判断ではなく、有限モデルと検査のための判断である。

- Gherkin は全要求、Quint は確定区間の 8 要求を選定した。残りは基準比較または実装後の検査環境の制約である。Alloy と Lean 4 を選ばない理由は分類表に記す。
- 一つの検索を Input、Confirming、Searching、Confirmed の 4 段階で表した。確定中の Frame を観測できるよう段階を分割した。実装に 3 回の処理や一定の応答時間を要求しない。
- Original の有限例を `n`、`a`、`ka`、`toukyou` とし、Converted は元入力とは異なる記号値とした。描画長は Oversized と WithinScreen に抽象化した。正規表現生成の一般証明ではない。
- 中間表示は空または元入力表示という代表例を非決定的に選ぶ。これ以外の Converted を露出させない表示を、製品要件として禁止しない。
- 候補位置 1 と 5、開始位置 3 は方向を区別する検査例である。NoMatch の位置はそのままにしたが、不一致時のカーソル位置を新たな要求にしていない。
- 完了性に内部処理の弱い公平性を明示した。TLA+ の無限停留を除外するためであり、追加入力を与える前提ではない。
- 実端末の `n`、`a`、`ka` を必須 6 例として列挙した。`kana`、`toukyou` の報告を除外条件にせず、対象入力は要求一覧の一般条件に従う。

## 形式モデルの対象外と未実施の検査

- 任意長の文字列の実描画、任意回数の画面更新、端末エミュレータや Neovim のイベント配送は Quint ではモデル化していない。全 Frame の実装観測は REQ-019 に残している。
- 変換対象判定と正規表現生成の内部、標準検索の折り返し・オフセット・オプションの全組は確定処理モデルに含めない。REQ-007、REQ-008 の基準比較と既存仕様を用いる。
- 確定後の n、N、空入力、複数検索の連続実行、Input の編集・プレビュー、ジャンプ機能との操作列の組み合わせは Quint に含めない。変更禁止の要求は Gherkin に残している。
- 変換失敗、取消、確定後に別の利用者操作が表示を上書きする場合は、今回承認された変換成功後の確定区間の形式モデルの対象外である。新しい動作を指定していない。
- 実装の自動回帰テスト、全画面更新の実観測、80×24 の実端末・実辞書での確認は未実施である。仕様の機械検査で実装の不具合が解消したとは判断しない。

## 変更範囲

新規成果物は requirements.md、classification.yaml、trace.md、gherkin/search_confirmation.feature、quint/search_confirmation.qnt の 5 ファイルだけである。各書き込み前に許可形式と、対象および祖先が symlink ではないことを確認した。既存成果物、実装、テスト、設定を変更していない。ステージ、コミット、push、TAKT 操作、Issue・PR の変更、他エージェントの起動は行っていない。

### K7 対応・リンク・変更範囲の検査

読み取り専用のメモリ内検査で、要求一覧の 23 ID、分類の全 4 列、false の根拠コメント、31 true セルと定義直前の REQ-ID、64 シナリオのタグを照合した。trace.md の相対リンクが実在することも確認した。終了コードは `0`。

最終成果物について、次の検査も実施した。各終了コードは `0`。変更は許可した未追跡の新規 5 ファイルだけであり、HEAD、ブランチ、インデックス、追跡済みファイルは不変である。

```sh
git diff --check
git diff --cached --quiet
git diff --quiet
python3 - <<'PY'
import re, subprocess
from pathlib import Path
root = Path.cwd()
out = Path('specs/manual-prevent-migemo-pattern-display')
names = ['requirements.md', 'classification.yaml', 'trace.md',
         'gherkin/search_confirmation.feature', 'quint/search_confirmation.qnt']
expected = {str(out / name) for name in names}
assert {str(p) for p in out.rglob('*') if p.is_file()} == expected
status = subprocess.check_output(
    ['git', 'status', '--porcelain=v1', '--untracked-files=all'], text=True).splitlines()
assert {line[3:] for line in status} == expected
assert all(line.startswith('?? ') for line in status)
for name in expected:
    path = root / name
    assert all(not p.is_symlink() for p in [path, *path.parents])
    data = path.read_bytes()
    assert data.endswith(b'\n')
    assert all(not line.endswith((b' ', b'\t')) for line in data.splitlines())
for link in re.findall(r'\]\(([^)]+)\)', (out / 'trace.md').read_text()):
    assert (out / link.split('#')[0]).is_file()
assert subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip() == \
    'c51ddb6913e9202c6e272bff7cd2c3dff8e04342'
assert subprocess.check_output(['git', 'branch', '--show-current'], text=True).strip() == 'devel'
print('5 new allowed files; links, paths, whitespace, HEAD and branch: PASS')
PY
```
