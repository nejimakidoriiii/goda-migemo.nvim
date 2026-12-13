# Migemo 再検索表示の追跡と検証

## 出所と承認

- 入力種別は `text`、`spec_id` は `hide-migemo-repeat-pattern`。Issue はない。
- 承認済みの出所は「自由入力によるe7e9c25後の再検索表示問題とQ9承認済みの追加決定。根拠は以下の共有理解。」である。
- 親から渡された共有理解の全文が Q9 で承認済み。入力由来の目的は `n` と `N` で展開式が表示され、追加入力待ちになる問題の防止である。
- 方向と変換前入力の表示、長短を問わない抑制、設定に従う通知、3モード・回数指定、通常検索への切り替え、既存設定の優先は、承認済みの追加決定である。仕様生成時に追加した利用者要求ではない。
- Q10 で、単一 State レコードと有限入力、表示分岐・通知条件を Quint に置き、標準検索との同値性を Gherkin に置いて実装後の Neovim で確認する分担を明示承認済み。Q9 の要求・受入条件は変更していない。
- 作業開始 HEAD は `e7e9c25594ba6c36d15b1a1094aa39f9e518a2ba`。新規作成のみを承認されている。
- 入力原文・会話ログは保存しない。実装、ステージ、コミット、登録、TAKT 操作は対象外。

## 入口

- [確定要求と共通語彙](requirements.md)
- [形式の分類と各 false の理由](classification.yaml)

## 生成前に要求から決めた違反例と期待値

以下はモデルの出力から期待値を採ったものではない。各行の G は Gherkin、Q は Quint の対象である。分類表の true セルをすべて列挙する。

| REQ-ID | 形式 | 違反となる具体例 | 期待値 |
|---|---|---|---|
| REQ-001 | G,Q | 画面に収まる展開式だけを表示する | 短い式も長い式も非表示 |
| REQ-002 | G,Q | `/` 後の `N` で前方を表示する | 後方を表示。`?` 後の `N` は前方 |
| REQ-003 | G,Q | 再検索で変換前入力を表示しない | 直近の `Original` を表示 |
| REQ-004 | G,Q | 長い元入力の表示で Enter 待ちになる | 表示のための追加入力なし |
| REQ-005 | G,Q | 設定が許す件数通知まで抑える | 設定が許す場合のみ件数通知を残す |
| REQ-006 | G,Q | 折り返したのに設定が許す警告を消す | 設定と標準検索結果に従う警告を残す |
| REQ-007 | G,Q | 該当なしで設定が許す通知を消す | 設定と標準検索結果に従う通知を残す |
| REQ-008 | G,Q | 該当なし通知に展開式を付ける | 3種類の通知すべてから展開式を除く |
| REQ-009 | G | `3n` が標準検索の2件目へ移動する | 同一初期状態の標準検索の移動先と一致 |
| REQ-010 | G | ビジュアルで標準検索と別の範囲を選択する | 選択範囲が一致 |
| REQ-011 | G | オペレータの適用範囲が1文字ずれる | 操作の適用範囲が一致 |
| REQ-012 | G | `N` 後の検索方向の状態を書き換える | 標準検索の検索方向の状態と一致 |
| REQ-013 | G | 検索レジスタを元入力に置き換える | 展開式を使う標準検索と一致 |
| REQ-014 | G | 元入力を余計に検索履歴へ追加する | 展開式を使う標準検索と一致 |
| REQ-015 | G,Q | 別の式へ変更しても専用表示経路を使う | 通常経路。G では通常検索全体との比較も行う |
| REQ-016 | G,Q | 別の式へ変更後も古い元入力を表示する | 古い `Original` を表示しない |
| REQ-017 | G | 既存 `N` マッピングを上書きする | 対象の各モードとキーの定義・実行結果を保持 |
| REQ-018 | G | 表示抑制のため利用者の検索設定を変更する | 設定値を保持 |
| REQ-019 | G | 同じ入力から別の展開式を生成する | 変更前と変換結果が一致 |
| REQ-020 | G | 検索の大文字小文字やマジックの条件を変える | 変更前と同じ条件で同じ結果 |
| REQ-021 | G | 確定時の表示・待ち状態・検索結果を変更する | `/` と `?` の確定動作が変更前と一致 |
| REQ-022 | G | ジャンプの候補や移動結果を変更する | ジャンプの動作が変更前と一致 |

## 仕様と対応表

Gherkin は SkillPort の `gherkin-scenario-writing`、Quint は `quint-modeling` を読み込んだ。生成先はこのディレクトリだけに限定する。Alloy と Lean は true のセルがないため、スキル読み込み・生成・検証を行わない。

| REQ-ID | Gherkin の定義 | Quint の定義 | Alloy | Lean | 判定 |
|---|---|---|---|---|---|
| REQ-001 | [再検索は展開式を隠して実際の方向と元入力を表示する](gherkin/repeat_display.feature) | [migemoRepeat、req001](quint/repeat_display.qnt) | — | — | 検査範囲内で一致 |
| REQ-002 | [再検索は展開式を隠して実際の方向と元入力を表示する](gherkin/repeat_display.feature) | [migemoRepeat、req002](quint/repeat_display.qnt) | — | — | 検査範囲内で一致 |
| REQ-003 | [再検索は展開式を隠して実際の方向と元入力を表示する](gherkin/repeat_display.feature) | [migemoRepeat、confirmMigemo、req003](quint/repeat_display.qnt) | — | — | 検査範囲内で一致 |
| REQ-004 | [元入力と展開式の長さが異なっても表示のために待たない](gherkin/repeat_display.feature) | [migemoRepeat、req004](quint/repeat_display.qnt) | — | — | 検査範囲内で一致 |
| REQ-005 | [検索件数の通知を設定に従って展開式なしで残す](gherkin/repeat_display.feature) | [migemoRepeat、req005](quint/repeat_display.qnt) | — | — | 検査範囲内で一致 |
| REQ-006 | [折り返し警告を設定に従って展開式なしで残す](gherkin/repeat_display.feature) | [migemoRepeat、req006](quint/repeat_display.qnt) | — | — | 検査範囲内で一致 |
| REQ-007 | [該当なしの通知を設定に従って展開式なしで残す](gherkin/repeat_display.feature) | [migemoRepeat、req007](quint/repeat_display.qnt) | — | — | 検査範囲内で一致 |
| REQ-008 | [検索件数の通知を設定に従って展開式なしで残す、折り返し警告を設定に従って展開式なしで残す、該当なしの通知を設定に従って展開式なしで残す](gherkin/repeat_display.feature) | [migemoRepeat、req008](quint/repeat_display.qnt) | — | — | 検査範囲内で一致 |
| REQ-009 | [ノーマルモードの再検索結果は標準検索と一致する、ビジュアルモードの再検索結果と選択範囲は標準検索と一致する、オペレータ待機の再検索結果と操作の適用範囲は標準検索と一致する](gherkin/compatibility.feature) | — | — | — | G 一致 |
| REQ-010 | [ビジュアルモードの再検索結果と選択範囲は標準検索と一致する](gherkin/compatibility.feature) | — | — | — | G 一致 |
| REQ-011 | [オペレータ待機の再検索結果と操作の適用範囲は標準検索と一致する](gherkin/compatibility.feature) | — | — | — | G 一致 |
| REQ-012 | [ノーマルモードの再検索結果は標準検索と一致する、ビジュアルモードの再検索結果と選択範囲は標準検索と一致する、オペレータ待機の再検索結果と操作の適用範囲は標準検索と一致する](gherkin/compatibility.feature) | — | — | — | G 一致 |
| REQ-013 | [ノーマルモードの再検索結果は標準検索と一致する、ビジュアルモードの再検索結果と選択範囲は標準検索と一致する、オペレータ待機の再検索結果と操作の適用範囲は標準検索と一致する](gherkin/compatibility.feature) | — | — | — | G 一致 |
| REQ-014 | [ノーマルモードの再検索結果は標準検索と一致する、ビジュアルモードの再検索結果と選択範囲は標準検索と一致する、オペレータ待機の再検索結果と操作の適用範囲は標準検索と一致する](gherkin/compatibility.feature) | — | — | — | G 一致 |
| REQ-015 | [別の式へ切り替えた後は古い元入力を使わず通常検索する](gherkin/compatibility.feature) | [nativeRepeat、req015](quint/repeat_display.qnt) | — | — | 検査範囲内で一致 |
| REQ-016 | [別の式へ切り替えた後は古い元入力を使わず通常検索する](gherkin/compatibility.feature) | [nativeRepeat、req016](quint/repeat_display.qnt) | — | — | 検査範囲内で一致 |
| REQ-017 | [既存の再検索マッピングが優先される](gherkin/compatibility.feature) | — | — | — | G 一致 |
| REQ-018 | [再検索の前後で既存の検索条件と通知設定を保持する](gherkin/compatibility.feature) | — | — | — | G 一致 |
| REQ-019 | [検索確定の既存動作は変更しない](gherkin/compatibility.feature) | — | — | — | G 一致 |
| REQ-020 | [再検索の前後で既存の検索条件と通知設定を保持する、検索確定の既存動作は変更しない](gherkin/compatibility.feature) | — | — | — | G 一致 |
| REQ-021 | [検索確定の既存動作は変更しない](gherkin/compatibility.feature) | — | — | — | G 一致 |
| REQ-022 | [ジャンプの既存動作は変更しない](gherkin/compatibility.feature) | — | — | — | G 一致 |

「G 一致」は生成された前提・操作・期待結果が確定要求に一致したという判定であり、実装が受入条件を満たすという意味ではない。

## 検証コマンドと実測結果

作業場所は Git ルート。次の変数でコマンドを再構成できる。

```sh
skill_dir=${SPEC_TOOL_DIR}
output_dir=specs/manual-hide-migemo-repeat-pattern
```

| 検査 | 実行コマンド | 期待値 | 実測結果 | 終了コード |
|---|---|---|---|---|
| G1 | `bash "$skill_dir/scripts/verify.sh" gherkin parse "$output_dir/gherkin/repeat_display.feature"` | 構文解析成功、Examples を44例へ展開 | 44例、6定義、タグ・展開後ステップあり | 0 |
| G2 | `bash "$skill_dir/scripts/verify.sh" gherkin parse "$output_dir/gherkin/compatibility.feature"` | 構文解析成功、Examples を49例へ展開 | 49例、9定義、タグ・展開後ステップあり | 0 |
| G3 | G1・G2 の JSON 出力に対するインメモリ照合 | 各例は1 Action。未展開変数なし。方向・通知・通常検索への切り替えの期待値が一致 | 93例で一致 | 各0 |
| Q1 | `bash "$skill_dir/scripts/verify.sh" quint typecheck "$output_dir/quint/repeat_display.qnt"` | 型検査成功 | 成功 | 0 |
| Q2 | 下記の `quint run` コマンド | 1000標本で違反なし、主要 witness が各1件以上 | 違反なし、全10 witness 到達、全標本6遷移 | 0 |
| Q3 | `bash "$skill_dir/scripts/verify.sh" quint verify "$output_dir/quint/repeat_display.qnt" --invariant=displayContract --max-steps=4 --verbosity=1` | 10不変条件で反例なし | 反例なし | 0 |
| Q4 | 下記の独立式による `quint verify` | 操作前条件から決めた表示・通知・通常経路に違反なし | 反例なし | 0 |
| Q5 | 下記の長い入力・回数付き `N` の到達可能性の否定 | 1遷移以内の反例あり | 反例あり | 1、期待どおり |
| Q6 | 下記の別式への切り替え後の通常経路の到達可能性の否定 | 2遷移以内の反例あり | 反例あり | 1、期待どおり |

Q2 は次のコマンドで実行した。標本の状態数はすべて7、すなわち初期状態を除いて6遷移だった。途中で停止した標本はなかった。

```sh
bash "$skill_dir/scripts/verify.sh" quint run "$output_dir/quint/repeat_display.qnt" \
  --invariant=displayContract \
  --witnesses matchedRepeatSeen nativeRepeatSeen changedPatternSeen newOriginalSeen \
    replacementRepeatSeen longOriginalSeen longExpandedSeen \
    countNoticeSeen wrapNoticeSeen notFoundNoticeSeen \
  --max-steps=6 --max-samples=1000 --seed=0x43 --verbosity=2
```

| witness | 到達した標本数 / 1000 |
|---|---|
| matchedRepeatSeen | 693 |
| nativeRepeatSeen | 473 |
| changedPatternSeen | 909 |
| newOriginalSeen | 687 |
| replacementRepeatSeen | 276 |
| longOriginalSeen | 395 |
| longExpandedSeen | 392 |
| countNoticeSeen | 471 |
| wrapNoticeSeen | 444 |
| notFoundNoticeSeen | 457 |

Q4 はガード関数 `matches`、期待方向の計算関数 `direction`、不変条件 `req001`～`req016` を使わず、操作前スナップショットから期待値を組み立てた。観測した操作前の値が、再検索中は変更されない文脈の値と一致することも調べる。検査用モデルや補助ファイルは作成していない。次の式をコマンドラインで渡して再実行できる。

```sh
independent='not(state.Last.Valid) or all {
  state.Last.BeforeOriginal == state.Original,
  state.Last.BeforeExpanded == state.Expanded,
  state.Last.BeforeCurrentPattern == state.CurrentPattern,
  state.Last.BeforeSeedDirection == state.SeedDirection,
  (state.Last.BeforeCurrentPattern == state.Last.BeforeExpanded) implies all {
    state.Last.Path == "Migemo",
    not(state.Last.ExpandedShown),
    state.Last.DisplayOriginal == state.Last.BeforeOriginal,
    not(state.Last.ExtraInput),
    state.Last.ActualDirection == (if (
      (state.Last.BeforeSeedDirection == "/" and state.Last.RepeatKey == "n") or
      (state.Last.BeforeSeedDirection == "?" and state.Last.RepeatKey == "N")
    ) "/" else "?"),
    state.Last.CountNotice == state.Last.Settings.Count,
    state.Last.WrapNotice == state.Last.Settings.Wrap,
    state.Last.NotFoundNotice == state.Last.Settings.NotFound,
    not(state.Last.NoticeExpanded)
  },
  (state.Last.BeforeCurrentPattern != state.Last.BeforeExpanded) implies all {
    state.Last.Path == "Native",
    state.Last.DisplayOriginal == ""
  }
}'
bash "$skill_dir/scripts/verify.sh" quint verify "$output_dir/quint/repeat_display.qnt" \
  --invariant="$independent" --max-steps=4 --verbosity=1
```

初期状態は先行検索が確定した直後である。最初の再検索は1遷移、別の式への変更と再検索は2遷移、新しい Migemo 検索の確定と再検索は2遷移で到達する。深さ4は、再検索→別式へ変更→再検索、別式へ変更→通常再検索→新しい確定→再検索を含む。4を超える任意長の操作列の証明ではない。

Q5 と Q6 は禁止すべき表示を意図的に起こす検査ではない。必要な前提・経路が到達不能になって検証が空虚になることを防ぐため、存在するはずの状態を否定し、反例を成功の期待値にした。

```sh
bash "$skill_dir/scripts/verify.sh" quint verify "$output_dir/quint/repeat_display.qnt" \
  --invariant='not(state.Last.Valid and state.Last.BeforeCurrentPattern == state.Last.BeforeExpanded and state.OriginalLong and state.ExpandedLong and state.Last.Mode == "オペレータ待機" and state.Last.Count == 3 and state.Last.RepeatKey == "N")' \
  --max-steps=1 --verbosity=1
# 期待終了コード: 1、到達例がある。
bash "$skill_dir/scripts/verify.sh" quint verify "$output_dir/quint/repeat_display.qnt" \
  --invariant='not(state.Last.Valid and state.Last.BeforeCurrentPattern != state.Last.BeforeExpanded and state.Last.Path == "Native" and state.Last.DisplayOriginal == "")' \
  --max-steps=2 --verbosity=1
# 期待終了コード: 1、別式への変更後に通常経路へ進む例がある。
```

G3 は、一時ファイルを作らず Python 標準ライブラリで JSON を読み、以下を照合した。各定義の意味は前掲の生成前期待値とも照合した。

- 各例に Context と Outcome があり、Action がちょうど1つある。
- タグは REQ-001～REQ-022 に属し、`<変数>` が残らない。
- 方向の期待値は、先行検索が `/` でキーが `n`、または先行検索が `?` でキーが `N` なら前方、それ以外なら後方である。
- 件数・折り返し・該当なしは、Given が定める標準検索の表示可否と Then の表示可否が一致し、Then が通知からの展開式の除去を含む。
- 別の式への切り替えでは、古い `Original` の不使用が Then にある。
- 既存マッピングでは、その定義と実行結果の保持が Then にある。
- 最初の表示定義は、2方向×3モード×回数なし・3×2キーの全24組を含む。

### REQ-ID・形式ごとの期待値との照合

| REQ-ID | 形式 | 実測と生成前期待値の照合 | コマンド・終了状態 | 検査範囲と限界 |
|---|---|---|---|---|
| REQ-001 | G | 短長を含む32例で非表示の期待結果を確認 | G1,G3 各0 | 画面更新は実行していない |
| REQ-002 | G | 28例で実際の方向を前提とキーから照合 | G1,G3 各0 | 方向の実表示は未実行 |
| REQ-003 | G | 32例で現在の元入力の表示を確認 | G1,G3 各0 | 表示 API と文言を固定しない |
| REQ-004 | G | 32例で表示のための待ちなしを確認 | G1,G3 各0 | 実画面の待ち状態は未実行 |
| REQ-005 | G | 4例で件数通知の表示・非表示を確認 | G1,G3 各0 | 具体的な設定値・件数の計算は実エディタで比較する |
| REQ-006 | G | 4例で折り返し警告の表示・非表示を確認 | G1,G3 各0 | 折り返し位置計算は未実行 |
| REQ-007 | G | 4例で該当なし通知の表示・非表示を確認 | G1,G3 各0 | 該当なしの実通知は未実行 |
| REQ-008 | G | 通知12例すべてが展開式を除外 | G1,G3 各0 | 通知本文の実描画は未実行 |
| REQ-009 | G | 標準検索比較30例で移動先一致を確認 | G2,G3 各0 | 実際の移動先は未実行 |
| REQ-010 | G | 適用可能なビジュアルの例で選択範囲一致を確認 | G2,G3 各0 | ビジュアルの各選択種別は列挙しない |
| REQ-011 | G | 適用可能なオペレータ待機の例で適用範囲一致を確認 | G2,G3 各0 | 個々のオペレータ・回数の積は未列挙 |
| REQ-012 | G | 標準検索比較30例で方向状態一致を確認 | G2,G3 各0 | 実際の方向状態は未実行 |
| REQ-013 | G | 標準検索比較30例で検索レジスタ一致を確認 | G2,G3 各0 | 実レジスタは未実行 |
| REQ-014 | G | 標準検索比較30例で検索履歴一致を確認 | G2,G3 各0 | 実履歴は未実行 |
| REQ-015 | G | 別式への切り替え4例で通常検索との一致を確認 | G2,G3 各0 | 通常検索の実動作は未実行 |
| REQ-016 | G | 別式への切り替え4例で古い元入力の不使用を確認 | G2,G3 各0 | 同じ式へ戻す履歴追跡は扱わない |
| REQ-017 | G | 3モード×2キーの6例で既存マッピングの保持を確認 | G2,G3 各0 | グローバル・バッファローカルの個別定義は未列挙 |
| REQ-018 | G | 4例で設定値の保持を確認 | G2,G3 各0 | 実設定の前後比較は未実行 |
| REQ-019 | G | 2方向の確定例で変換結果の保持を確認 | G2,G3 各0 | 変換規則の全入力は未列挙 |
| REQ-020 | G | 設定4例と確定2例で検索条件に従う結果の保持を確認 | G2,G3 各0 | 設定の全組合せは未列挙 |
| REQ-021 | G | 2方向の確定例で表示・待ち・検索結果の保持を確認 | G2,G3 各0 | 確定処理の全経路は未列挙 |
| REQ-022 | G | 選択・再実行・取消の3例で既存動作の保持を確認 | G2,G3 各0 | ジャンプの全条件は未列挙 |
| REQ-001 | Q | 長短の全区分で展開式の露出なし。操作前一致からも独立照合 | Q1～Q4 各0、Q5は期待1 | 表示の抽象観測であり実描画ではない |
| REQ-002 | Q | 2方向×2キーの期待方向と一致 | Q1～Q4 各0 | 実際のカーソル移動や方向状態の同値性は G に残す |
| REQ-003 | Q | 後続検索の元入力を含め、操作前の元入力と表示が一致 | Q1～Q4 各0 | 入力は識別用の2値、変換アルゴリズムは扱わない |
| REQ-004 | Q | 長短の両区分で表示のための待ちなし | Q1～Q4 各0、Q5は期待1 | 任意文字列の描画幅や待ち検出を実行したわけではない |
| REQ-005 | Q | 標準検索の件数通知の実効的な有無を保持 | Q1～Q4 各0 | 件数の計算と実際の設定値への対応は G に残す |
| REQ-006 | Q | 標準検索の折り返し警告の実効的な有無を保持 | Q1～Q4 各0 | 折り返し判定と実際の設定値への対応は G に残す |
| REQ-007 | Q | 標準検索の該当なし通知の実効的な有無を保持 | Q1～Q4 各0 | 一致判定と実際の設定値への対応は G に残す |
| REQ-008 | Q | 通知内容の抽象観測に展開式なし | Q1～Q4 各0 | 実際の通知本文は G に残す |
| REQ-015 | Q | 操作前の不一致なら通常経路へ委譲 | Q1～Q4 各0、Q6は期待1 | 通常経路内部の標準動作の同値性は G に残す |
| REQ-016 | Q | 操作前の不一致なら専用表示に古い元入力なし | Q1～Q4 各0、Q6は期待1 | 別式から元と同じ式へ戻す履歴は列挙しない |

Gherkin のステップ定義による受入テストは全件未実行。形式仕様作成だけの委譲であり、実装・回帰テスト・実端末検査を行ったとは報告しない。

## 整合性と限界

- 要求一覧、分類表、Gherkin の22セル、Quint の10セルを照合した。すべて対応する定義自体に REQ-ID があり、true セルの未生成・未確認はない。
- 語彙は requirements.md の語幹を使用する。Quint の `ActualDirection` の `/` は前方、`?` は後方である。`Count=0` は指定なし、`3` は指定ありの検査例である。実際の移動方向と保持される検索方向の状態を混同しない。
- Gherkin の各前提・操作・結果に、要求から決められない追加の許可・拒否はない。既存マッピングによる表示抑制の保証除外もそのまま残す。
- 終端性は一致する。検索確定、再検索、式の変更の後も後続操作を禁止しない。Quint の `repeat` は一致・不一致のどちらかで有効であり、停止を隠すための無操作遷移は追加していない。
- ガードは一致する。Gherkin の `CurrentPattern` 一致と Quint の `migemoRepeat` の一致条件、別式への変更と `nativeRepeat` の不一致条件を照合した。Q4 は同じガードの呼び出しを期待値に使わず、操作前条件を調べた。
- 多重度は新たに指定しない。単一文脈という Q10 承認済みの抽象化を使用し、Gherkin の個々の検索に対応させる。
- 対称性は一致する。方向・元入力・待ちなし・通知の各期待結果に到達可能な Quint の遷移がある。通常経路の内部動作までモデル化したとは扱わない。
- 適合性は上記の有限範囲に限定する。長短を独立に選び、2方向・2キー・3モード・回数2区分・結果3区分・通知条件8組を扱う。文字列の一致関係は同一文脈内の識別値として保ち、単なる件数では代用しない。
- 調査資料は [プロジェクト規則](../../AGENTS.md)、[現行の検索処理](../../plugin/goda_migemo.lua)、[関連テスト](../../tests/search.lua)、[README](../../README.md)、[既存の検索確定仕様](../manual-prevent-migemo-pattern-display/requirements.md)、[既存の入力表示仕様](../manual-preserve-migemo-search-display/requirements.md)。これらを新しい要求の出所にはしない。既存仕様は更新しない。
- Gherkin の例は受入条件を制限しない。文字数、回数3、表示可能・不可能の区分は検査例であり、製品の上限や設定の追加ではない。

## モデル化の判断と対象外の組合せ

Q10 で承認済みの型構成・分担を使用した。分類そのものと、次の具体的な検査表現は形式化の判断であり、新しい利用者要求ではない。

- `OriginalA/B` と `ExpandedA/B` は2つの入力・展開式の識別値である。`NativePattern` と別の展開式の識別値を使って、現在の式と直近の展開式の不一致を区別する。実際の受理語彙や変換結果を限定しない。
- 長短は独立した2つの bool、回数は指定なしと3、再検索は1つの抽象遷移とした。通知の3つの bool は、同じ設定・結果の標準検索が各通知を表示するかという実効入力である。生のオプションの意味を推測したり、新たな設定を導入したりしない。
- 通知条件は独立に選んで過大近似する。実際の設定では起こらない組合せを許しても、与えられた通知の有無を保持する性質を弱めない。実在する設定から実効入力への対応は実装後の標準検索比較で調べる。
- Quint の `Native` は通常処理への委譲を表す。専用表示フィールドの空値・false は通常検索の表示まで消す指定ではない。

形式モデル化から外した組合せと理由は次のとおり。

- 正規表現・バッファ・各モードの範囲計算と表示抑制の組合せは、Neovim の計算を複製せず、Gherkin の標準検索比較で記述する。受入テストは実装後に行う。
- 各画面更新、文字幅、長文の配置、ページ送りと通知の組合せは、実描画をモデルに置かず、Gherkin の非表示・追加入力不要の条件に残す。
- 利用者の全設定・マッピング定義・モードの下位種別・任意回数・任意長の操作列は有限モデルで列挙しない。有限範囲の成功を一般証明とは扱わない。
- 別式から元と同じ式へ戻す操作、多数の検索文脈間の切り替えは列挙していない。今回の単一文脈・不一致時の経路選択という検査範囲を超えるためである。

## 完了状態

確定22要求に必要な仕様があり、構文解析・Examples 展開、要求との照合、Quint の型検査・シミュレーション・有界検証、形式間の整合性確認を完了した。矛盾・未解決事項・環境上の阻害要因はない。未実施なのは、今回の仕様作成の完了条件に含まれない実装後の受入テストである。

出力検査は Python 標準ライブラリによる読み取り専用の照合で成功し、終了コードは0だった。22要求、分類表の4列、false の理由、Gherkin の22セル・Quint の10セルと定義自体の REQ-ID、相対リンクの到達、ファイル名とモジュール名の一致を確認した。対象6ファイルと全祖先に symlink はない。実際の追加はこのディレクトリの許可された6仕様ファイルだけであり、追跡済み・ステージ済みの差分はない。HEAD は開始時と一致し、無関係な未追跡 `none` には触れていない。`git diff --check` も終了0。ただし未追跡ファイルの検査はこの Git コマンドだけで代用せず、上記の出力照合で行った。
