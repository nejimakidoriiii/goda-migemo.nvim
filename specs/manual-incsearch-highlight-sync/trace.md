# ハイライト同期の要求と検証の対応

## 出所と承認

- 入力種別: manual / session。
- spec_id: `incsearch-highlight-sync`。
- 承認済みの根拠: 会話での画面遅延報告、Neovim 実機での再現と強制再描画の比較、Q1〜Q7 の判断、および共有理解の全体承認。
- 承認記録: 利用者が「形式仕様と検証仕様の作成に進む」を選び、要求・制約・受入条件の全文を承認した。
- Issue はない。Issue を新規作成しておらず、要求や判断を Issue に由来するものとして扱わない。入力原文と会話ログは保存しない。
- [requirements.md](requirements.md) が承認済み要求の正規化、[classification.yaml](classification.yaml) が形式の選定根拠、[verification.md](verification.md) が実装後の必須検証である。

要求の正本は承認済みの共有理解である。既存コード・テスト・設計文書は現行動作と利用可能な試験の調査資料であり、新しい要求の承認とは区別した。ローマ字判定、辞書展開、検索設定、候補移動、終了処理は変更しない。API と呼び出し位置は決めていない。

承認済みの引き渡し条件は、仕様のコミット先 `devel`、workflow=`default`、worktree=`true`、base_branch=`devel`、auto_pr=`false`、draft_pr=`false`。ここでは仕様作成と形式検査だけを行い、コミット、実装、TAKT 登録を行っていない。TAKT 登録には別途承認が必要である。

## 入力クラスと既知の再現

浅草の `\Vasaku` から `\Vasakus` への編集は MatchA → Excluded であり、REQ-004・REQ-005 と V-001・V-003 の操作列Bに対応する。NoMatch への遷移ではない。REQ-003 は、変換に成功する `toukyou` → `toukyoun` の一致なしを V-002・V-003 の操作列Aで別に検証する。要求と形式の分類は変更していない。

観察事実として、入力判定は先頭のモード指定を除去した本文全体に次のパターンを適用する。

```lua
lua/goda_migemo/input.lua#L1
1 local word_pattern = vim.regex([[\m\c^\(\(\(\([bdfghjklmnpstrzwx]\)\4\=\)\=y\=\([ei]\|[aou]h\=\)\)\|\%(ss\=\|dd\=\)\=h[aiuo]\|cc\=h[aio]\|tt\=su\|n\|-\)\+$]])
```

```lua
lua/goda_migemo/input.lua#L14-L18
14     line = line:sub(3)
15   end
16   if word_pattern:match_str(line) ~= nil then
17     return line, case
18   end
```

解釈: `asaku` の末尾に加えた単独の `s` は本文全体のローマ字判定を満たさない。`asakus` は変換対象外であり、変換に成功したが一致しない NoMatch とは分ける。`toukyoun` は末尾の `n` まで判定を満たす。ほかの代表入力と、Gherkin・Quint・PICT の NoMatch / Excluded の使い分けも照合した。

報告された旧版の表示は、`\Vasaku` では未着色、次の `s` の追加後に旧色が現れるという2段階である。V-001 と浅草の操作列では前段階の色不一致で打ち切らず、後段階の残留色まで記録する。修正版には両段階の正しい表示を要求し、試験側の強制再描画は禁止したままとする。この観測事実の訂正で製品の要求や実装方式を追加していない。本仕様作成では製品試験を実行していない。

## 形式仕様の対応

表の Gherkin は [highlight_sync.feature](gherkin/highlight_sync.feature)、Quint は [highlight_sync.qnt](quint/highlight_sync.qnt) 内の定義である。定義ごとに対応する REQ-ID を確認した。`—` は分類が false のセルを示す。

| REQ-ID | Gherkin の Scenario | Quint の定義 | Alloy | Lean | 照合 |
|---|---|---|---|---|---|
| REQ-001 | [一致先が変わる編集の直後に新しい一致だけを強調する](gherkin/highlight_sync.feature) | [edit / selectedCurrent](quint/highlight_sync.qnt) | — | — | 一致 |
| REQ-002 | [一致先が変わる編集の直後に新しい一致だけを強調する](gherkin/highlight_sync.feature) | [edit / otherCurrent](quint/highlight_sync.qnt) | — | — | 一致 |
| REQ-003 | [一致がなくなる編集の直後に以前の強調を消す](gherkin/highlight_sync.feature) | [edit / noStaleNoMatch](quint/highlight_sync.qnt) | — | — | 一致 |
| REQ-004 | [変換対象外への編集で標準検索の表示を維持する](gherkin/highlight_sync.feature) | [edit / noStaleExcluded](quint/highlight_sync.qnt) | — | — | 一致 |
| REQ-005 | [変換対象外への編集で標準検索の表示を維持する](gherkin/highlight_sync.feature) | [edit / nativeUnobstructed](quint/highlight_sync.qnt) | — | — | 一致 |
| REQ-006 | [表示修正で変換対象と辞書展開を変えない](gherkin/highlight_sync.feature) | — | — | — | 一致 |
| REQ-007 | [表示修正で変換対象と辞書展開を変えない](gherkin/highlight_sync.feature) | — | — | — | 一致 |
| REQ-008 | [表示を更新しても既存の検索設定に従う](gherkin/highlight_sync.feature) | — | — | — | 一致 |
| REQ-009 | [編集前の候補移動を変更しない](gherkin/highlight_sync.feature) | — | — | — | 一致 |
| REQ-010 | [表示更新後の確定を変更しない](gherkin/highlight_sync.feature) | — | — | — | 一致 |
| REQ-011 | [表示更新後の取消を変更しない](gherkin/highlight_sync.feature) | — | — | — | 一致 |
| REQ-012 | — | [edit / localRedraw](quint/highlight_sync.qnt) | — | — | 一致 |
| REQ-013 | — | [edit / noForcedWhole](quint/highlight_sync.qnt) | — | — | 一致 |
| REQ-014 | — | [edit / noExtraConversion](quint/highlight_sync.qnt) | — | — | 一致 |
| REQ-015 | — | [edit / noExtraSearch](quint/highlight_sync.qnt) | — | — | 一致 |
| REQ-016 | — | [edit / noNewTimer](quint/highlight_sync.qnt) | — | — | 一致 |
| REQ-017 | — | [edit / noNewDelay](quint/highlight_sync.qnt) | — | — | 一致 |
| REQ-018 | — | — | — | — | 検証義務 |
| REQ-019 | — | — | — | — | 検証義務 |
| REQ-020 | — | — | — | — | 検証義務 |
| REQ-021 | — | — | — | — | 検証義務 |
| REQ-022 | — | — | — | — | 検証義務 |
| REQ-023 | — | — | — | — | 検証義務 |
| REQ-024 | — | — | — | — | 検証義務 |

REQ-018〜REQ-024 は製品動作でなく試験方法・証拠・選定の義務であることを確認した。形式の生成漏れではなく、[必須検証](verification.md)に直接規定した。構造の新設や一般定理の証明義務はなく、Alloy と Lean は非適用である。

## 要求から先に決めた違反例と結果

期待値は承認済み要求から決め、生成したモデルの実測値に合わせて変更していない。Gherkin の実測は構文解析と Examples 展開を指す。Then の意味は独立に下表と照合し、すべて一致した。受入テストは未実行である。

| REQ-ID / 形式 | 違反となる具体例と期待値 | 実測・照合 |
|---|---|---|
| REQ-001 / Gherkin | 編集後も旧一致の Selected が表示される例は不合格。新しい入力が選ぶ一致だけを選択色にする。 | 6展開で方向・編集・H が本文へ反映され、現在の入力の Selected を Then が要求する。 |
| REQ-001 / Quint | `/` の MatchA の選択セル1を MatchB 後にも残すのは違反。MatchB はセル2を選ぶ。`?` では2から3へ変わる。 | selectedCurrent が各方向の期待集合を要求し、有界検証で反例なし。 |
| REQ-002 / Gherkin | H=Off の Other の専用色、H=On の旧一致だけの専用色は違反。 | 6展開に H の両値があり、Other と旧位置を Then で判定する。 |
| REQ-002 / Quint | MatchB、H=On、`/` は Other={3}、`?` は Other={2}。H=Off は空。Selected と重なる Other は違反。 | otherCurrent と2色の排他条件に反例なし。 |
| REQ-003 / Gherkin | 一致がないのに旧 Selected または Other が残れば違反。 | 両方向の展開が古い両色の消失を要求する。 |
| REQ-003 / Quint | MatchA → NoMatch でセル1・2の専用色が残れば違反。期待は両集合が空。 | noStaleNoMatch に反例なし。clearedNoMatch 到達3126件。 |
| REQ-004 / Gherkin | 対象外に編集しても旧 Migemo の色が残れば違反。 | 両方向の展開が専用色の消失を要求する。 |
| REQ-004 / Quint | MatchA → Excluded でも専用色が残れば違反。期待は両集合が空。 | noStaleExcluded に反例なし。clearedExcluded 到達3167件。 |
| REQ-005 / Gherkin | 専用色を消すために標準検索の表示まで隠せば違反。 | 両方向の標準対照との一致を Then が要求する。 |
| REQ-005 / Quint | Excluded で nativeVisible=false は違反。 | nativeUnobstructed に反例なし。標準画面の具体的な形はモデルの対象外。 |
| REQ-006 / Gherkin | 同じ入力が表示修正のために変換対象から外れれば違反。 | 4展開の判定の不変性を照合した。 |
| REQ-007 / Gherkin | 同じ辞書・入力の展開の一致集合が変われば違反。 | 4展開の一致集合の不変性を照合した。 |
| REQ-008 / Gherkin | 表示更新のために設定を書き換える、または設定の適用が変われば違反。 | 設定不変と実効結果の維持を照合した。 |
| REQ-009 / Gherkin | 同じ候補移動の選択先や2色の切り替わりが変われば違反。 | 両方向の展開を照合した。 |
| REQ-010 / Gherkin | 確定位置、成功・失敗、保存状態が変われば違反。 | MatchB・NoMatch・Excluded の3展開を照合した。 |
| REQ-011 / Gherkin | 取消後に位置・表示範囲が復元されない、専用色が残れば違反。 | Esc・Ctrl-C の2展開を照合した。 |
| REQ-012 / Quint | SearchWindow=w1 の編集が w2 に再描画を要求すれば違反。逆の窓も同じ。 | localRedraw は窓を個別に区別し反例なし。要求なしと検索窓だけへの要求を許容する。 |
| REQ-013 / Quint | forcedWhole=true は違反。 | noForcedWhole に反例なし。 |
| REQ-014 / Quint | 本修正により extraConversions=1 となるのは違反。 | noExtraConversion はゼロを要求し反例なし。 |
| REQ-015 / Quint | 本修正により extraSearches=1 となるのは違反。 | noExtraSearch はゼロを要求し反例なし。 |
| REQ-016 / Quint | newTimers=1 は違反。 | noNewTimer はゼロを要求し反例なし。 |
| REQ-017 / Quint | newDelays=1 は違反。 | noNewDelay はゼロを要求し反例なし。 |

## 検査コマンドと範囲

`VERIFIER_DIR` は `scripts/verify.sh` を含むディレクトリを実行時に指す。実際の配置先は成果物に含めない。各コマンドはワークスペースのルートで実行した。

```sh
bash "$VERIFIER_DIR/scripts/verify.sh" gherkin parse specs/manual-incsearch-highlight-sync/gherkin/highlight_sync.feature
bash "$VERIFIER_DIR/scripts/verify.sh" quint typecheck specs/manual-incsearch-highlight-sync/quint/highlight_sync.qnt
bash "$VERIFIER_DIR/scripts/verify.sh" quint run specs/manual-incsearch-highlight-sync/quint/highlight_sync.qnt --invariant=allRequirements --witnesses added deleted replaced changedMatches clearedNoMatch clearedExcluded reactivated --max-steps=2 --max-samples=10000 --seed=20261218
bash "$VERIFIER_DIR/scripts/verify.sh" quint verify specs/manual-incsearch-highlight-sync/quint/highlight_sync.qnt --invariant=allRequirements --max-steps=2
bash "$VERIFIER_DIR/scripts/verify.sh" pict generate specs/manual-incsearch-highlight-sync/pict/display.pict
```

| 検査 | 期待値 | 結果 | 終了コード |
|---|---|---|---|
| Gherkin 構文・展開 | 有効な Scenario と要求タグ、データ差が本文に現れる | 8定義、22展開、REQ-001〜REQ-011 に対応 | 0 |
| Gherkin の意味 | 各展開の前提・操作・期待結果が確定要求と一致 | 上表の全 Gherkin セルで一致 | 非実行の文面照合 |
| Quint 型検査 | 型エラーなし | 合格 | 0 |
| Quint シミュレーション | 不変条件違反なし、主要遷移の witness がすべて正 | 10000試行、各試行は初期状態と2遷移、反例なし | 0 |
| Quint 有界検証 | 深さ2まで不変条件違反と意図しない停止なし | NoError、反例なし | 0 |
| PICT 生成 | 有効な水準のみ、全成立可能ペアを網羅 | 10行、81/81ペア、欠落・不正・未知0 | 0 |
| 製品の受入・回帰試験 | 実装後に verification.md の必須証拠を得る | 未実施 | — |
| 性能測定 | 実装後に既存手順で前後を比較する | 未実施 | — |

浅草の入力クラスと2段階の観測手順を訂正した後も、上記の Gherkin 構文解析、Quint の型検査・シミュレーション・有界検証、PICT 生成と独立ペア照合を再実行し、すべて終了コード0で同じ結果を得た。後述の独立した期待値による有界検証も再実行して終了コード0だった。全24要求の必須検証への対応と参照先を再照合し、REQ-003 は浅草の V-001 ではなく別の NoMatch の検証へ、REQ-004・REQ-005 は浅草の V-001 へ対応することを確認した。

シミュレーションの witness は added=5548、deleted=5541、replaced=5617、changedMatches=3096、clearedNoMatch=3126、clearedExcluded=3167、reactivated=608。最大・最小・平均の状態数はいずれも3で、予定の2遷移まで進んだ。初期表示あり → 解除 → 再有効化に2遷移必要なため深さ2を選んだ。MatchA={1,2}、MatchB={2,3} は旧位置の消失と共有位置の色の変更を区別する有限代表値である。

モデルは1つの検索の観測境界を1遷移にまとめ、2窓を個別に区別する。Direction と H は検索開始時の値として固定する。セル集合は登録一覧ではなく、利用者が見る2種類の色の範囲である。描画イベントの時刻、実際の辞書展開、候補移動、確定・取消の内部処理はモデル化していない。追加処理の変数は「今回の修正により増えた処理」の契約であり、実装の呼び出し回数を検査済みとは意味しない。

Quint の初回シミュレーションは witness をカンマ区切りで渡したため、引数エラーで終了コード1となった。CLI の空白区切りに訂正し、上記のコマンドで再実行した。要求や期待値は変更していない。有界検証器は依存部品の生成コードに関する警告を出したが、検査の終了コードは0である。

PICT の独立照合は6因子の直積144行を列挙し、各行から異なる2因子の水準ペアを集めた集合を、生成行の同じ集合と比較した。列順、水準、行の完全性も確認した。生ログと中間ファイルは成果物へ保存していない。

### 要求から直接書いた表示期待値の独立検査

REQ-001〜REQ-005、REQ-012〜REQ-017 について、モデルの `frame`、`selected`、各不変条件を使わず、上表の具体的な期待集合と禁止値を直接検査した。生成モデルの `init` と `step` はそのまま使った。期待は深さ2まで反例なしであり、実測は NoError、終了コード0だった。

```sh
EXPECTED='all {
 (s.query == MatchA and s.direction == "/") implies s.frames.get(s.searchWindow).selected == Set(1),
 (s.query == MatchA and s.direction == "?") implies s.frames.get(s.searchWindow).selected == Set(2),
 (s.query == MatchB and s.direction == "/") implies s.frames.get(s.searchWindow).selected == Set(2),
 (s.query == MatchB and s.direction == "?") implies s.frames.get(s.searchWindow).selected == Set(3),
 (s.query == MatchA and s.direction == "/" and s.highlight) implies s.frames.get(s.searchWindow).other == Set(2),
 (s.query == MatchA and s.direction == "?" and s.highlight) implies s.frames.get(s.searchWindow).other == Set(1),
 (s.query == MatchB and s.direction == "/" and s.highlight) implies s.frames.get(s.searchWindow).other == Set(3),
 (s.query == MatchB and s.direction == "?" and s.highlight) implies s.frames.get(s.searchWindow).other == Set(2),
 not(s.highlight) implies s.frames.get(s.searchWindow).other == Set(),
 (s.query == NoMatch or s.query == Excluded) implies s.frames.get(s.searchWindow) == {selected: Set(), other: Set()},
 s.query == Excluded implies s.nativeVisible,
 s.redrawWindows.subseteq(Set(s.searchWindow)),
 Set("w1", "w2").filter(w => w != s.searchWindow).forall(w => s.frames.get(w) == {selected: Set(), other: Set()}),
 not(s.forcedWhole),
 s.extraConversions == 0,
 s.extraSearches == 0,
 s.newTimers == 0,
 s.newDelays == 0
}'
bash "$VERIFIER_DIR/scripts/verify.sh" quint verify specs/manual-incsearch-highlight-sync/quint/highlight_sync.qnt --invariant="$EXPECTED" --max-steps=2
```

これは要求とモデルの意味の照合であり、実装の描画や負荷の証明ではない。

## 全要求の必須検証への対応

以下の識別子はすべて [verification.md](verification.md) 内に存在する。REQ-ID の集合を要求一覧と検証仕様で双方向照合し、未知の要求、対応漏れ、参照切れがないことを確認した。

| REQ-ID | 必須検証 |
|---|---|
| REQ-001 | [V-001、V-002、V-003、V-004](verification.md) |
| REQ-002 | [V-001、V-002、V-003、V-004](verification.md) |
| REQ-003 | [V-002、V-003](verification.md) |
| REQ-004 | [V-001、V-002、V-003](verification.md) |
| REQ-005 | [V-001、V-002、V-003](verification.md) |
| REQ-006 | [V-005](verification.md) |
| REQ-007 | [V-005](verification.md) |
| REQ-008 | [V-004](verification.md) |
| REQ-009 | [V-005](verification.md) |
| REQ-010 | [V-005](verification.md) |
| REQ-011 | [V-005](verification.md) |
| REQ-012 | [V-002、V-006、V-007](verification.md) |
| REQ-013 | [V-006、V-007](verification.md) |
| REQ-014 | [V-006、V-007](verification.md) |
| REQ-015 | [V-006、V-007](verification.md) |
| REQ-016 | [V-006、V-007](verification.md) |
| REQ-017 | [V-006、V-007](verification.md) |
| REQ-018 | [V-001、V-002、V-003、V-008](verification.md) |
| REQ-019 | [V-001、V-002、V-003、V-008](verification.md) |
| REQ-020 | [V-001、V-008](verification.md) |
| REQ-021 | [V-001、V-003、V-008](verification.md) |
| REQ-022 | [V-002、V-003、V-008](verification.md) |
| REQ-023 | [V-005、V-007、V-008](verification.md) |
| REQ-024 | [V-002、V-004、V-005、V-007、V-008](verification.md) |

代表値と既存試験による代替の限界、追加検証の条件、実装検証の完了条件も検証仕様に記載した。PICT モデルへ検証仕様から到達できる。要求24件、分類24件、検証仕様内の要求24件の集合は一致し、全参照ケースの対象 REQ-ID も確認した。Gherkin の true 11セルと実際のタグ集合が一致し、Quint の true 11セルは各定義直前の REQ-ID と一致した。相対リンクの参照切れは0だった。

## 整合性と限界

- 語彙: Direction、編集3種、入力4クラス、Selected、Other、H、SearchWindow を要求と両形式で対応付けた。
- ガードと順序: 本モデルでは各編集を受け付け、待機キーを条件にしない。Gherkin の更新直後は、同じ入力の処理後の観測境界を表す。
- 終端: モデルは編集を継続でき、対象外後の再有効化も到達した。Gherkin の確定・取消は回帰用であり、モデルの終端性を主張しない。
- 適合性: 色は2種類のセル集合で区別し、窓は個別のキーで区別した。内部登録が正しいだけの製品を合格とする解釈は採らない。
- 未モデル化: 実際の UI 更新時点、標準表示の具体的な色・文字、辞書と文字幅、候補移動・終了処理との内部の順序。V-001〜V-007 の実装検証で判定する。
- 導入した仕様化上の判断: 表示モデルの有限セル集合と2窓、観測境界を編集1遷移とする抽象化、6因子の PICT と代表値、試験の義務を製品モデルから分ける分類。いずれも検証の範囲を表し、製品の要求や API を追加しない。
- 未解決の要求、形式間の矛盾、未生成の必須形式はない。形式検査の成功は、未実施の製品試験、修正前失敗・修正後成功、性能比較の完了を意味しない。
