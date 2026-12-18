# 要求と検証の対応

## 出所

- 入力種別: `text`。`spec_id`: `native-search-options`。Issue なし。
- 承認済みの根拠: 自由入力の標準検索設定への統一要望と Q1〜Q8 の決定。Q9 で共有理解全体と形式仕様・検証仕様の作成開始を明示承認。
- この成果物は入力に由来する要求と決定を正規化したものである。Issue の作成に由来する情報ではない。
- 入力原文と会話ログは保存しない。
- 調査対象の基準 HEAD: `d1e037ec65fbcffdbbe6349820385a99ecf4d2b5`。

入口: [要求一覧](requirements.md)、[分類表](classification.yaml)、[必須検証](verification.md)。

## 生成前に要求から定めた反例と期待値

以下の期待値はモデルから採らず、承認済みの要求から決めた。G は Gherkin、Q は Quint を示す。検査の実測結果は後節で区別する。

| REQ-ID | 形式 | 違反となる例 | 期待値 |
|---|---|---|---|
| REQ-001 | G | 未設定の旧変数がロードで false になる | 3変数は未設定のまま |
| REQ-002 | G | 標準 incsearch がオンなのに旧変数 false でプレビューしない | 旧変数の有無と値によらず標準設定の結果 |
| REQ-003 | G | 旧変数の残存だけで廃止警告を出す | 廃止警告なし |
| REQ-004 | G,Q | 次の検索でも前回の開始時設定を使う | 各 beginSearch 直前の標準3値を取得 |
| REQ-005 | G,Q | 検索途中でオンをオフにすると選択が停止する | 現在の開始時設定を保持し、次回から新しい値 |
| REQ-006 | G,Q | プレビュー開始・移動・終了で標準設定を書き戻す | 利用者による変更以外の書き込みなし |
| REQ-007 | G,Q | 東京より遠い文字列 toukyou を選ぶ、または編集後も移動先から選ぶ | 開始位置から変換後の最寄り一致を選ぶ |
| REQ-008 | G,Q | hlsearch オフで選択強調も消える | 選択があれば選択強調あり |
| REQ-009 | G,Q | incsearch オフでも入力で東京へ移動する | Migemo 選択と一時強調なし |
| REQ-010 | G | incsearch オフで Enter の変換も無効になる | Enter は従来どおり変換して検索 |
| REQ-011 | G,Q | hlsearch オンでも nohlsearch 後に他一致を強調しない | 開始時 hlsearch に従い他一致を強調 |
| REQ-012 | G,Q | wrapscan オフなのに端から反対端へ移動する | オフで折り返さず、オンで折り返す |
| REQ-013 | G,Q | ? の Ctrl-G が後方へ動く | Ctrl-G は前方の次一致 |
| REQ-014 | G,Q | / の Ctrl-T が前方へ動く | Ctrl-T は後方の前一致 |
| REQ-015 | G,Q | Enter が選択位置からさらに次一致へ動く | 選択位置をそのまま確定 |
| REQ-016 | G,Q | Esc 後にスクロールが残る | 開始位置と開始表示範囲を復元 |
| REQ-017 | G,Q | Ctrl-C 後にカーソル移動が残る | 開始位置と開始表示範囲を復元 |
| REQ-018 | G | 明示回数1が回数なしとして Migemo プレビューになる | 回数1・2を含む従来の回数付き経路を維持 |
| REQ-019 | G | cpoptions の重複一致選択が変わる | 他設定を同じにした従来動作と一致 |
| REQ-020 | G | 接頭辞付きの変換結果や対象外入力が変わる | 従来の変換規則と同じ |
| REQ-021 | G | 既存キー割り当てや Ctrl-J の意味が変わる | 設定連動以外の操作を維持 |
| REQ-022 | G | README に旧設定が現行設定として残る | 標準3項目と開始時固定を説明 |
| REQ-023 | G | README に旧設定の移行手順を追加する | 移行手順なし |
| REQ-024 | G | CHANGELOG の過去の専用設定説明を削除する | 過去の記載を保持 |
| REQ-025 | G | Unreleased に廃止内容がない | 旧3変数廃止と標準設定連動を記載 |
| REQ-026 | G | 既存試験が旧変数 false 初期化を期待し続ける | 旧前提を更新し新契約を確認 |

## 調査で確認した現行実装

観察事実は変更前の状態を示すもので、新しい要求の根拠として追加しない。

現行実装は未設定の旧3変数を false にする。

```lua
plugin/goda_migemo.lua#L6-L10
     6 for _, option in ipairs({ "goda_migemo_incsearch", "goda_migemo_hlsearch", "goda_migemo_wrapscan" }) do
     7   if vim.g[option] == nil then
     8     vim.g[option] = false
     9   end
    10 end
```

解釈: REQ-001 の実装では、この初期化を残せない。

現行実装の開始条件は旧 incsearch と回数を参照する。

```lua
lua/goda_migemo/incsearch.lua#L64-L68
    64 function M.start(direction, cmdlevel)
    65   level = cmdlevel
    66   if (direction ~= "/" and direction ~= "?") or not vim.g.goda_migemo_incsearch or vim.v.count ~= 0 then
    67     return
    68   end
```

解釈: 設定源の変更と、明示回数の区別を別々に検証する必要がある。

現行試験には旧3変数の false 初期化を期待する箇所がある。

```lua
tests/search.lua#L3433-L3436
  3433       if #dedicated == 0 then
  3434         eq({ false, false, false }, exec([[
  3435           return { vim.g.goda_migemo_incsearch, vim.g.goda_migemo_hlsearch, vim.g.goda_migemo_wrapscan }
  3436         ]]), "all dedicated options default to false")
```

解釈: この期待値は新しい要求の受入試験として使用できない。V-TESTS で前提を更新する。他の旧仕様書の専用設定独立性も、この作業の正本にはしない。

## trace matrix

G 列は [G1・G2](#形式検査コマンド) による構文解析・全例の展開成功と、上の期待値に対する意味の照合を示す。Q 列は Q1〜Q6 による型検査・実行例・深さ8までの前後状態の検査を示す。全行の判定は「仕様として検査範囲内で一致」であり、製品試験の合格ではない。`—` は分類が false の形式だけに用いる。

| REQ-ID | Gherkin の対応定義 | Quint の対応定義 | Alloy | Lean | 必須検証 | 判定 |
|---|---|---|---|---|---|---|
| REQ-001 | [未設定の旧変数は初期化せず廃止警告も出さない、実装は旧設定への依存を持たない](gherkin/compatibility.feature) | — | — | — | [V-INIT、V-LEGACY](verification.md) | G2 一致 |
| REQ-002 | [実装は旧設定への依存を持たない、競合する旧設定は検索の結果に影響しない](gherkin/compatibility.feature) | — | — | — | [V-LEGACY](verification.md) | G2 一致 |
| REQ-003 | [未設定の旧変数は初期化せず廃止警告も出さない、競合する旧設定は検索の結果に影響しない](gherkin/compatibility.feature) | — | — | — | [V-INIT、V-LEGACY](verification.md) | G2 一致 |
| REQ-004 | [標準3項目がプレビューを決める、次の検索は変更後の標準設定を取得する](gherkin/options.feature) | [beginSearch](quint/native_options.qnt)、[snapshotContract](quint/native_options_observer.qnt) | — | — | [V-OPT 全行、V-INIT、V-SNAPSHOT](verification.md) | G1・Q 一致 |
| REQ-005 | [検索途中の設定変更は現在のプレビューに反映しない、次の検索は変更後の標準設定を取得する](gherkin/options.feature) | [changeOptions](quint/native_options.qnt)、[snapshotContract](quint/native_options_observer.qnt) | — | — | [V-SNAPSHOT](verification.md) | G1・Q 一致 |
| REQ-006 | [検索途中の設定変更は現在のプレビューに反映しない、取消は画面外へ移動したプレビューを復元する](gherkin/options.feature) | [changeOptions](quint/native_options.qnt)、[optionsUnchanged](quint/native_options_observer.qnt) | — | — | [V-PRESERVE、V-OPT 全行、V-SNAPSHOT、V-CANCEL](verification.md) | G1・Q 一致 |
| REQ-007 | [標準3項目がプレビューを決める](gherkin/options.feature) | [input](quint/native_options.qnt)、[inputContract](quint/native_options_observer.qnt) | — | — | [V-OPT 全行、V-INIT、V-SNAPSHOT、V-EDGE、V-MOVE](verification.md) | G1・Q 一致 |
| REQ-008 | [標準3項目がプレビューを決める、nohlsearch 直後も hlsearch がオンなら他一致を強調する](gherkin/options.feature) | [input、previewPolicy](quint/native_options.qnt)、[displayContract](quint/native_options_observer.qnt) | — | — | [V-OPT 全行、V-INIT、V-NOHL、V-EDGE](verification.md) | G1・Q 一致 |
| REQ-009 | [標準3項目がプレビューを決める](gherkin/options.feature) | [input、previewPolicy](quint/native_options.qnt)、[inputContract、displayContract](quint/native_options_observer.qnt) | — | — | [V-OPT 全行、V-SNAPSHOT](verification.md) | G1・Q 一致 |
| REQ-010 | [incsearch がオフでも Enter 時の変換を維持する](gherkin/compatibility.feature) | — | — | — | [V-OPT の I=off 全行、V-CONFIRM](verification.md) | G2 一致 |
| REQ-011 | [標準3項目がプレビューを決める、nohlsearch 直後も hlsearch がオンなら他一致を強調する](gherkin/options.feature) | [input、noHighlight、previewPolicy](quint/native_options.qnt)、[displayContract](quint/native_options_observer.qnt) | — | — | [V-OPT 全行、V-INIT、V-SNAPSHOT、V-NOHL、V-EDGE](verification.md) | G1・Q 一致 |
| REQ-012 | [両端の移動は開始時の wrapscan に従う](gherkin/options.feature) | [input、forward、backward](quint/native_options.qnt)、[inputContract、movementContract](quint/native_options_observer.qnt) | — | — | [V-OPT 全行、V-INIT、V-SNAPSHOT、V-EDGE](verification.md) | G1・Q 一致 |
| REQ-013 | [候補移動は元の検索方向に依存しない](gherkin/options.feature) | [forward](quint/native_options.qnt)、[movementContract](quint/native_options_observer.qnt) | — | — | [V-OPT の I=on 全行、V-EDGE、V-MOVE](verification.md) | G1・Q 一致 |
| REQ-014 | [候補移動は元の検索方向に依存しない](gherkin/options.feature) | [backward](quint/native_options.qnt)、[movementContract](quint/native_options_observer.qnt) | — | — | [V-OPT の I=on 全行、V-EDGE、V-MOVE](verification.md) | G1・Q 一致 |
| REQ-015 | [Enter は移動した選択位置を確定する](gherkin/options.feature) | [confirm](quint/native_options.qnt)、[confirmContract](quint/native_options_observer.qnt) | — | — | [V-OPT の I=on 全行、V-CONFIRM](verification.md) | G1・Q 一致 |
| REQ-016 | [取消は画面外へ移動したプレビューを復元する](gherkin/options.feature) | [escape](quint/native_options.qnt)、[cancelContract](quint/native_options_observer.qnt) | — | — | [V-CANCEL](verification.md) | G1・Q 一致 |
| REQ-017 | [取消は画面外へ移動したプレビューを復元する](gherkin/options.feature) | [interrupt](quint/native_options.qnt)、[cancelContract](quint/native_options_observer.qnt) | — | — | [V-CANCEL](verification.md) | G1・Q 一致 |
| REQ-018 | [明示的な回数付き検索は従来の経路を維持する](gherkin/compatibility.feature) | — | — | — | [V-COUNT](verification.md) | G2 一致 |
| REQ-019 | [他の検索設定の意味を維持する](gherkin/compatibility.feature) | — | — | — | [V-OTHER、V-PRESERVE](verification.md) | G2 一致 |
| REQ-020 | [変換規則と対象外入力の区別を維持する](gherkin/compatibility.feature) | — | — | — | [V-CONVERSION](verification.md) | G2 一致 |
| REQ-021 | [設定連動以外の操作は従来の契約を保つ](gherkin/compatibility.feature) | — | — | — | [V-CONFIRM、V-CANCEL、V-OPERATIONS](verification.md) | G2 一致 |
| REQ-022 | [README は標準3項目と開始時固定を説明する](gherkin/compatibility.feature) | — | — | — | [V-DOC-README](verification.md) | G2 一致 |
| REQ-023 | [README は移行手順を含まない](gherkin/compatibility.feature) | — | — | — | [V-DOC-README](verification.md) | G2 一致 |
| REQ-024 | [過去の変更履歴は残す](gherkin/compatibility.feature) | — | — | — | [V-DOC-HISTORY](verification.md) | G2 一致 |
| REQ-025 | [Unreleased に廃止と連動を記載する](gherkin/compatibility.feature) | — | — | — | [V-DOC-HISTORY](verification.md) | G2 一致 |
| REQ-026 | [試験は新しい設定契約を検証する](gherkin/compatibility.feature) | — | — | — | [V-TESTS](verification.md) | G2 一致 |

## 形式検査コマンド

`VERIFIER_DIR` は `scripts/verify.sh` を含むディレクトリである。全コマンドはリポジトリルートから実行する。

```sh
# G1
bash "$VERIFIER_DIR/scripts/verify.sh" gherkin parse specs/manual-native-search-options/gherkin/options.feature
# G2
bash "$VERIFIER_DIR/scripts/verify.sh" gherkin parse specs/manual-native-search-options/gherkin/compatibility.feature
# Q1
bash "$VERIFIER_DIR/scripts/verify.sh" quint typecheck specs/manual-native-search-options/quint/native_options.qnt
# Q2
bash "$VERIFIER_DIR/scripts/verify.sh" quint run specs/manual-native-search-options/quint/native_options.qnt --invariant=previewPolicy --witnesses began inputSeen optionsSeen noHighlightSeen forwardSeen backwardSeen confirmSeen escapeSeen interruptSeen offInputSeen noHighlightInputSeen changedDuringSearchSeen --max-steps=8 --max-samples=10000 --seed=20261218 --verbosity=1
# Q3
bash "$VERIFIER_DIR/scripts/verify.sh" quint verify specs/manual-native-search-options/quint/native_options.qnt --invariant=previewPolicy --max-steps=8 --verbosity=1
# Q4
bash "$VERIFIER_DIR/scripts/verify.sh" quint typecheck specs/manual-native-search-options/quint/native_options_observer.qnt
# Q5
bash "$VERIFIER_DIR/scripts/verify.sh" quint run specs/manual-native-search-options/quint/native_options_observer.qnt --init=observeInit --step=observeStep --invariant=allContracts --witnesses began inputSeen optionsSeen noHighlightSeen forwardSeen backwardSeen confirmSeen escapeSeen interruptSeen offInputSeen noHighlightInputSeen changedDuringSearchSeen fixedAfterChangeSeen nextSettingsSeen editedAfterMovementSeen edgeForwardSeen edgeBackwardSeen cancelMovedSeen --max-steps=8 --max-samples=10000 --seed=20261218 --verbosity=1
# Q6
bash "$VERIFIER_DIR/scripts/verify.sh" quint verify specs/manual-native-search-options/quint/native_options_observer.qnt --init=observeInit --step=observeStep --invariant=allContracts --max-steps=8 --verbosity=1
# P1
bash "$VERIFIER_DIR/scripts/verify.sh" pict generate specs/manual-native-search-options/pict/options.pict
```

| 検査 | 期待値 | 実測結果 | 終了コード |
|---|---|---|---|
| G1 | 構文が成立し、全例を展開できる | 43件。設定16、初期連動1、途中変更4、次回反映4、nohlsearch 1、端8、絶対方向4、確定1、取消4 | 0 |
| G2 | 構文が成立し、全例を展開できる | 31件。旧設定・変換・回数・他設定・操作・文書・試験前提を展開 | 0 |
| Q1、Q4 | 型が整合する | 両モジュールの型検査成功 | 各0 |
| Q2 | 表示条件に反例がなく、主要操作が到達する | 10000列で違反なし。主要9操作をすべて観測 | 0 |
| Q3 | 深さ8まで表示条件を破らない | 反例・デッドロックなし | 0 |
| Q5 | 前後状態から独立に求めた期待値と一致する | 10000列で7契約の違反なし。全18 witness が非ゼロ | 0 |
| Q6 | 深さ8まで7契約を破る遷移を許さない | 反例・デッドロックなし | 0 |
| P1 | 両方向・3設定の全割当てを生成する | 16行、診断なし | 0 |

Q5 の到達件数は、beginSearch 9929、input 5170、changeOptions 9579、noHighlight 9216、forward 533、backward 511、confirm 616、escape 5736、interrupt 5781。追加の前提状態は、I=off 入力2657、nohlsearch 後の I/H=on 入力901、検索途中の設定不一致4551、変更後の再入力1280、変更を引き継ぐ次回開始4388、移動後編集93、前方端移動158、後方端移動163、表示範囲を動かした取消1025だった。到達件数は実装の網羅率ではない。

深さ8は、開始→入力→設定変更→再入力→取消→次回開始→入力の7遷移に、nohlsearch の1遷移を含めるために選んだ。移動→編集→確定と、両端からの移動を試す経路も含む。無限長の操作列について証明した結果ではない。

作成途中の run で、複数 witness をカンマで連結した指定は引数エラー、終了コード1だった。CLI のヘルプで空白区切りを確認して再実行し、Q2・Q5 の最終コマンドで終了コード0を確認した。初期の1遷移と、入力・設定変更・移動を追加した各段階の型検査・シミュレーションも成功した。引数エラーを反例なしの結果として扱っていない。

## 要求との意味の照合

- G1・G2 の全74件で、タグは確定要求26件の集合内にあり、全要求に対応がある。展開後に前提・操作・観測結果を比較した。When は各1件で、未展開の変数はない。
- REQ-004、REQ-006、REQ-007、REQ-008、REQ-009、REQ-011 の設定16例は、要求から独立に計算した位置・選択強調・他一致強調の全期待値と一致した。REQ-012、REQ-013、REQ-014 の端8例も、折り返しのオン・オフから求めた期待位置と一致した。
- その他の G セルは、生成前の反例・期待値と対応定義を読み合わせ、許可と禁止の反転、要求にない警告・移行手順・既定値の追加がないことを確認した。Gherkin の構文解析では、この意味の一致を自動的に保証しない。
- REQ-004、REQ-005 は、直前の標準値と次状態の snapshot を `snapshotContract` で比較した。旧 snapshot を再利用する遷移と途中で snapshot を変更する遷移は同じ契約に違反する。
- REQ-006 は、利用者の Options 操作以外で標準値が変化する遷移を `optionsUnchanged` で禁止した。同値代入の有無は状態モデルでは判定できないため V-PRESERVE で別に確認する。
- REQ-007、REQ-009、REQ-012 は、入力直前の開始位置・検索方向・snapshot から、主モデルの選択関数を使用せず期待位置を列挙する `inputContract` で照合した。編集後に直前のカーソルから選ぶ反例を区別する。
- REQ-008、REQ-009、REQ-011 は `displayContract` で照合した。選択強調と他一致強調を別に表現し、nohlsearch の有無を他一致強調の条件に入れていない。
- REQ-012、REQ-013、REQ-014 は `movementContract` で、移動前の有効性、開始時の折り返し、絶対方向と次位置を比較した。incsearch オフで候補移動を許す反例も禁止する。
- REQ-015 は `confirmContract` で、確定直前と直後の位置を比較した。REQ-016、REQ-017 は `cancelContract` で、取消前の開始位置・開始表示範囲と取消後を比較した。いずれも一時強調の終了を含む。

## 組合せと必須検証の整合

PICT の列と水準を確認した。全直積は `forward/backward × off/on × off/on × off/on` の16割当てで、実現不能条件はない。この直積から因子番号と水準値の全ペアを独立に列挙した24組が、生成行から列挙した24組と一致した。未知水準・重複行・欠落・禁止行は0。検証仕様の V-OPT 全16行の値の組と期待位置・強調も同じ直積と照合し、終了コード0だった。

要求一覧・分類表・Gherkin タグ・trace matrix・必須検証に出現する REQ-ID を双方向に比較した。全26件に必須検証があり、未知の ID はない。全 true セルの対応定義に該当 ID が付くことを確認した。分類の false 全65セルには理由がある。前提、観測時点、期待値、既存試験の代替範囲、追加条件と完了条件を読み合わせた。全成果物はこのファイルから相対リンクで到達できる。定義名と直前の REQ-ID、シナリオ名とタグ、検証ケースの見出し、相対リンク、許可した9ファイルと symlink 不在の独立照合は終了コード0だった。

## 形式化の判断と限界

4形式の選定理由は [classification.yaml](classification.yaml) に記した。全26件は外部観測または文書・試験の照合を Gherkin で記述する。開始時設定、選択、移動、終了に関する13件を Quint でも扱う。エンティティ間の構造制約はないため Alloy は不要。重要性と一般的証明の必要性を要求する根拠がないため Lean は不要。

追加した判断は仕様を検査するための次の選定に限る。製品の新しい振る舞いを追加していない。

- 位置は0〜4、一致は0・2・4、開始位置は0・1・3・4、方向は±1とした。複数一致、開始点一致、方向側の不在、両端、再選択を区別するための有限モデルである。入力語の文字列、単一・ゼロ一致、重複・多バイト、実画面は検証仕様で個別に扱う。
- 単一の検索を1レコードで表し、設定変更を利用者の外部操作として別にした。`event` と前状態は検査用の観測であり、実装方式を指定しない。`view` は復元すべき状態の代表値であり実際の表示行数を計算しない。
- `suppressed` は nohlsearch が実行された履歴を表す。標準内部の表示フラグの全遷移を再現する変数ではない。
- 4因子は16通りなので、PICT はペア網羅に縮小せず全4因子を網羅した。履歴の検証は生成行に置き換えず、V-SNAPSHOT と終了ケースで別に定めた。

形式モデルから外した相互作用は、標準検索のフォールバックと I=off の Enter、確定後の n・N、複数ウィンドウと入れ子、実際の変換器・画面・辞書エラーである。設定源の変更を検査する最小の状態モデルに、既存の全機能を複製しないためである。これらを製品の対象外にはせず、Gherkin と既存試験の更新・回帰確認で扱う。モデルは実装の正しさを証明していない。

## 未実施と未解決

- 製品試験、受入テストのステップ実行、性能測定は未実施。製品試験に終了コード0を付けない。
- Alloy・Lean は分類が全件 false のため非適用。
- 未生成の必要形式、未生成の必要ケース、要求間の矛盾、未解決の判断はない。
- 形式検査・生成・整合性確認の結果は上記のとおりである。環境固有情報の最終検査結果は、このファイルに追記せず呼び出し元に報告する。
