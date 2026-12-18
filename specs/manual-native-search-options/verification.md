# 実装後の必須検証

## 対象と判定

製品の対応範囲は [requirements.md](requirements.md) に従う。[設定シナリオ](gherkin/options.feature)、[互換性シナリオ](gherkin/compatibility.feature)、[状態モデル](quint/native_options.qnt)、[前後状態の観測仕様](quint/native_options_observer.qnt) の検査成功は、製品試験の合格ではない。この仕様作成では製品を試験していない。

共通の観測時点は、ロード前後、検索開始直前、入力処理と画面更新の完了後、候補移動の直前直後、終了直前直後、次回検索の入力完了後とする。固定時間の待機だけを処理完了の証拠にしない。カーソル、表示範囲、入力欄、検索履歴、検索レジスタ、実画面の強調属性、一時強調の登録状態、設定3値とその変更イベント、通知を、対象ケースに応じて記録する。

変換結果の期待値は、新実装のプレビュー状態から採らない。同じ辞書・入力規則による従来の Enter 変換結果を独立に取得する。日本語の表示セルと一致範囲を対応付け、選択強調と他一致強調を別に判定する。確定後の標準強調と、終了すべきプレビュー用の一時強調を混同しない。

## 技法と省略理由

| 判定項目 | 採用・省略の理由 |
|---|---|
| 全省略 | しない。設定分岐と入力・移動・終了の状態遷移がある。 |
| 単体 | 選択する設定と反映時点の分岐を対象にする。既存の単体試験のプレビュー前提も更新する。 |
| 統合 | 実 Neovim、変換器、コマンドライン、画面強調の協調を対象にする。カーソルの試験用代用品だけでは表示を判定できない。 |
| コンポーネント・E2E | 入力から画面までを既存のエディタ統合試験で観測する。同じ観測を繰り返す別の E2E 基盤は追加しない。 |
| 契約 | 独立して配備する複数クライアント向け API の変更ではないため省く。 |
| スモーク | 配備後サービスの試験ではないため省く。 |
| 性質ベース | 主要な設定は有限であり全列挙できる。新しい乱数試験基盤は追加しない。要求が区別する入力規則と履歴は個別ケースで扱う。 |

| グループ | 技法・同値性 | 省略と例外 |
|---|---|---|
| 標準設定 | デシジョンテーブルと全4因子網羅。両方向・3項目全8通りを個別に区別する。 | ペア網羅への縮小はしない。 |
| 旧設定 | 標準値に対する全反転値と未設定の比較、静的な参照検査。 | 任意の旧値の総当たりはしない。参照処理がないことを別に確認する。 |
| 反映時点 | オプションごとの双方向変更と、開始・入力・終了・次回開始の状態遷移。 | 現在と次回を同一観測にまとめない。 |
| 位置とキー | 開始点、両端、未選択、候補0・1・複数の境界。 | 同一行、別行、画面外、重複一致は同値にまとめない。 |
| 入力語 | `toukyou` を設定分岐の代表とする。前提は変換成功と最寄り位置が同じことである。 | `n`、接頭辞、大小文字、重複接頭辞、正規表現、オフセット、変換失敗は別経路なので省かない。 |
| 文書・試験 | 要求と差分の静的照合。 | 過去の仕様書を新しい要求の正本として再使用しない。 |

## V-OPT: 標準設定の生成ケース

対象: REQ-004、REQ-006、REQ-007、REQ-008、REQ-009、REQ-010、REQ-011、REQ-012、REQ-013、REQ-014、REQ-015。

[PICT モデル](pict/options.pict) の `forward` は `/`、`backward` は `?`、`off/on` は false/true に対応する。制約はない。`incsearch=off` と他項目オンの組も実現可能なので除外しない。4因子の副モデルで全組合せを指定した。生成16行は全直積16行と一致し、独立に列挙した全24ペアにも欠落がない。生成順と件数だけを合否基準にしない。

次の表は生成した値の組に安定したケース識別子を付けたものである。I/H/W はそれぞれ開始時の incsearch/hlsearch/wrapscan。選択行は以下の共通前提に対応する。

| ケース | direction | I | H | W | 初回の行 | 選択強調 | 他一致強調 |
|---|---|---|---|---|---|---|---|
| V-OPT-F000 | forward | off | off | off | 4 | off | off |
| V-OPT-F001 | forward | off | off | on | 4 | off | off |
| V-OPT-F010 | forward | off | on | off | 4 | off | off |
| V-OPT-F011 | forward | off | on | on | 4 | off | off |
| V-OPT-F100 | forward | on | off | off | 5 | on | off |
| V-OPT-F101 | forward | on | off | on | 5 | on | off |
| V-OPT-F110 | forward | on | on | off | 5 | on | on |
| V-OPT-F111 | forward | on | on | on | 5 | on | on |
| V-OPT-B000 | backward | off | off | off | 4 | off | off |
| V-OPT-B001 | backward | off | off | on | 4 | off | off |
| V-OPT-B010 | backward | off | on | off | 4 | off | off |
| V-OPT-B011 | backward | off | on | on | 4 | off | off |
| V-OPT-B100 | backward | on | off | off | 3 | on | off |
| V-OPT-B101 | backward | on | off | on | 3 | on | off |
| V-OPT-B110 | backward | on | on | off | 3 | on | on |
| V-OPT-B111 | backward | on | on | on | 3 | on | on |

各行で次を実施する。

1. 旧設定は未設定とする。バッファを順に `toukyou`、`東京`、`東京`、`開始`、`東京`、`東京`、`toukyou` とし、origin を4行目の先頭に置く。検索レジスタを空にし、他の強調の影響がない状態を記録する。
2. 表の設定で検索を開始する。入力を `toukyou` に更新し、入力欄は変換前のまま、位置と強調は表の期待値であることを観測する。I=off では入力で動かず、一時強調を登録しない。
3. I=on では Ctrl-G と Ctrl-T の絶対方向を確認する。`/` の初回5行目から Ctrl-G は6、Ctrl-T は5行目。`?` の初回3行目から Ctrl-G は5、Ctrl-T は3行目となる。入力を `\ctoukyou` に編集し、開始位置から初回の行に戻ることを確認する。
4. I=on では検索方向の端の一致まで移動し、さらに同じ方向へ移動する。W=on だけ反対端の一致に移動する。W=off では端の選択を保持する。各移動後に選択と他一致の強調を分けて観測する。
5. Enter 直前の位置を記録して確定する。I=on ではその位置を保持する。I=off では従来の変換後の初回一致に移動する。両者で履歴と検索レジスタは独立に求めた変換式となり、プレビュー用の一時強調は終了する。各時点で設定値を保持する。

代替候補は `incsearch_pairwise_settings_keep_preview_and_repeat_independent`、`incsearch_highlights_selection_and_other_matches_independently`、`incsearch_candidate_keys_have_absolute_direction`。旧専用設定を前提とする期待値はそのまま使えない。更新後に、同じ設定・操作・観測を含む部分だけを代替とする。

## 個別の必須検証

### V-INIT: 初期状態とロード

- 対象: REQ-001、REQ-003、REQ-004、REQ-007、REQ-008、REQ-011、REQ-012。
- ユーザー設定と旧設定がない新しいエディタで、ロード前後の標準3値を記録する。承認時に確認された Neovim 0.12.7 の標準初期状態は3値オンである。その初期状態では、旧設定を追加しなくても選択・他一致強調・折り返しが有効になることを両方向で確認する。
- 旧3変数は未設定のままとし、廃止警告がないことをロード直後と検索中に確認する。初期値が異なる実行条件なら実際の標準値に従うことを検査し、差を記録する。プラグインが標準値をオンに初期化する仕様にはしない。
- 既存の試験用初期化が標準値を上書きする場合、その初期化より前に観測する。明示的にオンにするだけの試験は標準初期状態の代替にならない。既存の同等試験による代替はない。

### V-LEGACY: 廃止設定の無視

- 対象: REQ-001、REQ-002、REQ-003。
- V-OPT の各16行を対照とし、旧3値をそれぞれ標準3値の反転値にして再実行する。ロード後、入力後、移動後、確定後と取消後の結果を、旧値が未設定の対照と比較する。旧値が標準値と競合しても結果は一致し、廃止警告はない。
- ソースの設定処理も確認し、旧変数の初期化、参照、廃止警告が存在しないことを検査する。文書の歴史的な記載と、無視を検査する試験入力は実装上の参照と区別する。
- `incsearch_disabled_preserves_native_preview_and_migemo_confirmation` と `incsearch_unset_highlight_and_wrap_do_not_inherit_standard_options` の旧期待値は代替にならない。前提を更新する対象である。

### V-SNAPSHOT: 現在と次回の反映時点

- 対象: REQ-004、REQ-005、REQ-006、REQ-007、REQ-008、REQ-009、REQ-011、REQ-012。
- 両方向で、I、H、W の各1項目だけを検索中に off→on と on→off に変更する。I の変更では他2値をオン、H の変更では I をオン、W の変更では I をオンにする。加えて3値同時の全オン→全オフと逆方向を検査する。
- 検索開始、入力、利用者による変更、再入力、候補移動、取消、次回開始、再入力の順に観測する。現在のプレビューの有効性、他一致強調、折り返しは旧 snapshot に従う。I=off からの変更でも現在の検索に Migemo プレビューを新設しない。次回は変更後の3値に従う。
- 入力後に設定が変わるケースに加え、検索を開いてから最初の文字入力までの間に変更するケースを含める。入力時ではなく検索開始時に取得することを区別する。
- 利用者の設定変更は残す。終了時に古い設定へ書き戻す実装は不合格とする。標準検索そのものの表示と Migemo の一時強調を分離して記録する。完全な既存代替はない。

### V-NOHL: hlsearch と一時的な非表示の区別

- 対象: REQ-006、REQ-008、REQ-011。
- I=on、H=on、旧値未設定で標準の検索強調を一度表示した後、`:nohlsearch` を実行する。標準 hlsearch の値がオンのままであることを確認する。直後の両方向の Migemo 入力で、選択した東京と他の東京の強調をそれぞれ観測する。
- H=off の対照でも選択強調は有効、他一致強調は無効とする。W の両値を含める。単なる match の登録だけでなく実画面を証拠にする。既存の同等試験による代替はない。

### V-EDGE: 折り返しの境界

- 対象: REQ-007、REQ-008、REQ-011、REQ-012、REQ-013、REQ-014。
- I=on、W の両値と両方向を使う。候補なし、開始点上だけの単一候補、開始点の反対側だけの候補、先頭・中央・末尾の複数候補を分ける。H=on では、初回方向に候補がなくても他の一致があれば他一致強調の状態を観測する。
- 初回入力と両移動キーの直前直後を比較する。W=off の初回行き先なしは開始位置、選択なしとする。逆向きの移動では開始位置から利用可能な一致を選べる。移動先なしは選択を保つ。W=on だけ両端を越えて折り返す。
- 候補N個の一巡は N−1、N、N+1 回の移動を区別する。ゼロ個には負の回数を適用しない。
- 代替候補: `incsearch_wraps_only_with_dedicated_wrapscan`、`incsearch_can_move_from_an_unselected_origin`、`incsearch_zero_matches_clear_old_selection_and_highlights`。設定源を標準値へ更新した上で同じ境界だけを代替とする。

### V-MOVE: 移動後の入力更新

- 対象: REQ-007、REQ-013、REQ-014。
- I=on、W=off、複数一致で両方向を使う。2回の候補移動後に末尾追加、削除、途中挿入、接頭辞編集を別々に行う。更新後は移動先からではなく開始位置から元の方向で選び直す。
- 同一行、別行、画面外は個別に観測する。代替候補: `incsearch_edits_reselect_from_the_same_origin`、`incsearch_modifier_edit_reselects_after_candidate_movement`、`incsearch_tail_append_and_middle_insert_select_from_origin_after_moving`、`incsearch_selects_nearest_match_in_byte_order_across_the_buffer`。

### V-CONFIRM: 選択位置の確定と変換

- 対象: REQ-010、REQ-015、REQ-021。
- I=on で最初と異なる一致を選び、その先にも候補を残す。Enter 前後の位置が一致することを両方向で観測する。選択なしと一致ゼロの確定も別々に扱い、勝手な追加移動をしない。
- I=off の V-OPT 全行では、入力中のプレビューがなくても Enter で変換が成功することを確認する。履歴、検索レジスタ、表示する元入力を記録する。確定後の標準強調と n・N の方向・折り返しは標準設定に従う。
- 代替候補: `incsearch_confirmation_keeps_selection_or_fails_without_standard_wrap`、`incsearch_confirmation_hands_repeat_direction_and_options_to_neovim`、`incsearch_visits_the_matches_of_the_legacy_converted_expression`。旧専用設定との不一致を期待する部分は更新する。

### V-CANCEL: 位置と表示範囲の復元

- 対象: REQ-006、REQ-016、REQ-017、REQ-021。
- Esc と Ctrl-C、両方向、H の両値を別実行する。120行の中央を origin とし、上下の画面外に複数一致を置く。開始表示範囲を記録し、入力と候補移動で実際にスクロールしたことを確認してから取り消す。
- 取消直後の位置と表示範囲は開始時と一致する。一時強調は終了する。元の検索レジスタと他者の強調は維持する。次の検索では新しい開始位置と標準設定を使う。
- 代替候補: `incsearch_cancel_restores_offscreen_origin_and_starts_fresh`、`incsearch_cancel_removes_only_its_own_highlights`、`incsearch_each_exit_leaves_subsequent_searches_independent`。単なるカーソルの復元だけでは表示範囲の代替にならない。

### V-COUNT: 回数付き経路

- 対象: REQ-018。
- 回数なし、明示回数1、明示回数2を区別する。両方向と標準 I の両値を使い、文字列 toukyou と東京を異なる位置に複数置く。入力中と Enter 後をそれぞれ観測する。
- 回数なし・I=on は Migemo プレビューになる。明示回数1も従来の回数付き経路であり、入力中は標準プレビュー、Enter 後は変換後の回数目の一致となる。回数2のオペレータ付き検索も、対象範囲とレジスタを従来と比較する。
- 代替候補: `incsearch_counted_searches_keep_the_legacy_preview_and_motion`。旧専用設定を切り替えて比較する部分は、標準設定と従来経路の比較へ更新する。

### V-OTHER: 他の設定

- 対象: REQ-019。
- `cpoptions` の c あり・なしで `banana ana` と `ana ana` の重複・非重複を両方向で比較する。W の両値、入力更新と移動後の一致順を同設定の標準検索の対照と一致させる。
- `magic`、`ignorecase`、`smartcase` の既存分岐、実行ファイルと辞書の設定、ジャンプ設定は従来どおりであることを既存の対応試験と差分確認で検査する。標準3項目に合わせてこれらを固定値にする変更は不合格とする。
- 代替候補: `incsearch_overlap_follows_native_cpoptions_in_both_directions` と変換・セットアップ・ジャンプの既存試験。同じ設定と期待値の部分だけを認める。

### V-CONVERSION: 変換規則

- 対象: REQ-020。
- `toukyou`、`Toukyou`、`n`、`-`、許可された4種のマジック接頭辞、2種の大小文字接頭辞と両順序を比較する。空入力、正規表現、検索オフセット、重複接頭辞は対象外入力として区別する。
- 入力中と Enter 後の変換・非変換の区別と変換式を従来と比較する。実行ファイルなし、辞書なし、RPC エラーの各経路は、入力中の通知抑止と Enter 時の通知・元入力へのフォールバックを個別に検査する。
- 代替候補: `incsearch_visits_the_matches_of_the_legacy_converted_expression`、`incsearch_regex_suffix_keeps_modified_input_native`、`incsearch_duplicate_prefix_does_not_enable_preview`、`incsearch_conversion_failure_notifies_only_at_enter`。I=on/off の前提は標準値へ更新する。

### V-OPERATIONS: 設定連動以外の操作

- 対象: REQ-021。
- 利用者による Ctrl-G、Ctrl-T、Enter のグローバル・バッファローカル割り当てを上書きしないことを確認する。未割り当ての Ctrl-J、ビジュアル・オペレータ・公開変換経路、対象外入力からの復帰も従来と比較する。
- 代替候補: `incsearch_preserves_user_command_line_mappings`、`incsearch_ctrl_j_uses_original_from_origin`、`incsearch_routes_visual_operator_and_public_conversion_through_the_selected_match`、`incsearch_edit_returns_to_native_preview_before_reactivating`、`incsearch_unmapped_keys_follow_native_behavior_outside_active`。
- 同じバッファと異なるバッファの2ウィンドウを区別し、プレビュー強調の所属、開始ウィンドウと他ウィンドウの閉鎖、他者の強調の保持も従来と比較する。代替候補は `incsearch_highlights_japanese_ranges_only_in_the_start_window` と `incsearch_closing_a_window_respects_preview_ownership`。入れ子のコマンドライン終了と取消は `nested_cmdline_leave_cancellation_does_not_display_original` の一致する回帰観測を維持する。いずれも標準設定で意図した前提が成立することを確認する。

### V-PRESERVE: 設定の書き込み禁止

- 対象: REQ-006、REQ-019。
- V-OPT、V-SNAPSHOT、V-NOHL、V-CONFIRM、V-CANCEL、V-COUNT の各観測時点で3値と変更イベントを比較する。設定を同値で書き戻す場合も禁止を検出するため、値の比較だけで済ませない。
- V-SNAPSHOT の利用者による変更イベントだけを明示的に区別する。プラグイン由来の標準3項目への代入がないことを静的にも確認する。
- `search_input_step` と `finish_search_input` の設定変更イベント検査は、一致する観測部分で代替できる。

### V-DOC-README: 現行説明

- 対象: REQ-022、REQ-023。
- README.md の差分と全検索説明を確認する。標準3項目、検索開始時の取得、次回からの反映、I=off の Enter 変換、他一致強調と折り返しを実装後の契約と照合する。旧設定の既定値や利用方法を現行仕様として残さない。移行手順は追加しない。既存試験による代替はない。

### V-DOC-HISTORY: 変更履歴

- 対象: REQ-024、REQ-025。
- CHANGELOG.md のリリース済み節は基準 HEAD と同じであることを差分で確認する。Unreleased に旧3変数の廃止と標準3項目への連動があることを確認する。過去の専用設定説明を機械的に消す変更は不合格。既存試験による代替はない。

### V-TESTS: 試験の前提更新

- 対象: REQ-026。
- 試験全体の設定準備・期待値・名前を確認する。`tests/search.lua` の旧既定値・独立性の期待値と専用設定依存の組合せを更新する。旧値が残っていても無視することを検査する入力は残してよい。
- `tests/unit.lua` のプレビュー前提と `tests/benchmark_incsearch.lua` の設定準備も、標準設定で意図した機能が有効になる内容に更新する。性能測定の追加は要求しない。標準設定をオフにしたまま旧値だけで有効化する前提を残さない。
- 更新した試験が V-OPT と個別ケースのどの部分を代替するかを記録する。試験名の一致だけで合格としない。静的照合と、実装後の対応試験の実行証拠を別に残す。

## 追加検証の条件と完了条件

代表値で同じとした前提・遷移・観測結果に差が見つかった場合、別の状態遷移が判明した場合、または具体的な要求違反・重大な回帰が判明した場合は、根拠、対象 REQ-ID、追加する最小の再現手順を記録する。既知の不具合の再現手順は代表値や生成ケースで置き換えない。未選択の組合せがあるだけでは追加しない。

実装検証は、[trace.md](trace.md) の全26要求に対応する必須検証と、追加条件に該当した検証について合格の証拠があり、既知の要求違反が残っていない場合に完了する。未実施・未確認を合格に含めない。製品の対応範囲を狭める判断や残存リスクの受容は別途承認を要する。
