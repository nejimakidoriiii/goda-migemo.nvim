# 実装後の必須検証

## 対象と証拠

製品の適用範囲は [requirements.md](requirements.md) に従う。[互換動作](gherkin/compatibility.feature)、[測定動作](gherkin/performance.feature)、[状態モデル](quint/preview.qnt)、[前後状態の観測モデル](quint/preview_observer.qnt)、[処理契約](quint/work.qnt) は製品試験を代替しない。本仕様作成では製品試験と性能測定を実行していない。

各ケースで開始前、入力処理と対応する画面更新の後、キー操作の直前と直後、終了直後を区別する。対象に応じて Original、独立に求めた Converted、一致の先頭と範囲、実カーソル、ビュー、画面の強調属性、窓別の match、履歴、`@/`、設定、マッピング、通知を記録する。期待値を新実装の候補取得関数や候補表から求めない。固定時間だけの待機を完了の証拠にしない。

位置は行番号とバイト列番号の辞書式順序で比較する。画面では文字と表示セルへ対応付ける。日本語の途中バイトと隣接文字を含む強調は不合格とする。

既存試験による代替は、下記の名前について前提・操作・観測時点・期待結果が一致する部分だけ認める。試験の名前だけで代替を決めない。旧 extmark 一覧の観測は新方式の強調の証拠にはならない。

## 技法と省略

| 判断 | 適用と理由 |
|---|---|
| 全省略 | 適用しない。分岐、状態、副作用、画面動作、性能比較がある。 |
| 単体 | 選択境界、文字範囲、統計と機械判定を同値分割・境界値・デシジョンテーブルで検査する。 |
| 統合 | 実 Neovim、変換器、窓、標準検索の協調を検査する。代用品だけでは窓別強調や画面更新を判定できない。 |
| コンポーネント・E2E | 利用者の検索操作を実エディタと画面観測で検査する。同じ結果を検査する別の大規模 E2E は追加しない。 |
| 契約 | 独立に配備する複数の利用側を対象とする変更ではないため省く。 |
| スモーク | 配備後のサービス検証ではないため省く。 |
| 性質ベース | 入力と操作列は無制限だが、まず明示された境界と遷移を必須にする。新しい生成試験基盤の導入は要求しない。異なる遷移が見つかれば最小再現列を追加する。 |

| グループ | 技法と同値性の根拠 | 省略の理由と例外 |
|---|---|---|
| 設定 | 独立する専用・標準設定をデシジョンテーブルと PICT で選ぶ。 | 全直積の反復を省く。相反設定、I=false と H/W の全4組は別途必須。 |
| 選択 | 順序、ゼロ・単一・複数、端・基準位置・一巡を境界値と操作列で区別する。 | 検索語の無制限列挙はしない。同一行、別行、画面外、多バイト、重複は同値にまとめない。 |
| 強調・後始末 | 実画面と窓別状態の前後比較。 | 全画素比較と標準内部状態の再現は範囲外。他窓と他者強調の保持は省かない。 |
| 処理方式 | 差分確認と操作ごとの処理観測。 | 経過時間だけから全件列挙の廃止を推定しない。ネイティブの全範囲探索は違反としない。 |
| 性能 | 代表因子のペア網羅と、他因子を固定した規模・距離・描画量の比較。 | 全直積は求めない。近傍・密一致・強調有効・候補移動の多因子条件は個別に必須。 |

## 設定の生成ケース

[設定モデル](pict/settings.pict) の Off/On は false/true、Forward/Backward は `/`/`?`。128割当てに制約はない。生成7行の84ペアは、直積から独立に計算した84ペアと一致し、欠落・未知水準・不正行は0だった。生成成功は製品試験の合格ではない。

| ケース | I | H | W | NativeI | NativeH | NativeW | Direction |
|---|---|---|---|---|---|---|---|
| SC-01 | On | On | On | Off | Off | On | Backward |
| SC-02 | Off | Off | Off | On | On | On | Forward |
| SC-03 | On | On | Off | Off | On | Off | Forward |
| SC-04 | On | Off | On | On | Off | Off | Backward |
| SC-05 | Off | Off | On | Off | Off | Off | Forward |
| SC-06 | Off | On | Off | On | Off | On | Backward |
| SC-07 | On | On | On | Off | On | On | Backward |

## 必須機能ケース

### V-001 既定値

- 対象は REQ-001、REQ-002、REQ-003。
- 前提は I/H/W 未指定。標準設定をすべて true とすべて false の2行に分ける。
- 読み込み後と対象入力中を観測する。専用実効値はすべて false で、従来経路になる。
- 代替候補は `incsearch_unset_highlight_and_wrap_do_not_inherit_standard_options` と `incsearch_disabled_preserves_native_preview_and_migemo_confirmation` の一致する部分。I 未指定も確認する。

### V-002 設定と対象経路

- 対象は REQ-004、REQ-005、REQ-006、REQ-007。
- SC 全行に加え、I=false と H/W 全4組を両方向で使う。専用と標準の各設定が相反する両組を外さない。
- 入力、候補移動、編集、確定と取消の各直後を観測する。I=true の回数なし成功入力だけ Active となる。I=false は同条件の従来経路。標準設定は途中も終了後も不変。
- 代替候補は `incsearch_pairwise_settings_keep_preview_and_repeat_independent` と `incsearch_disabled_preserves_native_preview_and_migemo_confirmation`。旧試験が監視する標準設定の変更イベントも維持する。

### V-003 対象入力と変換と入力欄

- 対象は REQ-008、REQ-016。
- 両方向、回数なし、本文 `toukyou`・`Toukyou`・`n`・`-`、4種の許容マジック指定、2種の大小文字指定、両者の両順序を使う。標準 magic・ignorecase・smartcase の従来分岐を保つ。
- 入力後と確定直前に、既存変換器から独立に得た同じ入力の Converted とプレビューの一致範囲を比較する。入力欄は Original。通常・ビジュアル・オペレータ待機・公開変換経路も対象とする。
- 代替候補は `incsearch_eligible_prefix_uses_converted_match_and_preserves_original`、`incsearch_visits_the_matches_of_the_legacy_converted_expression`、`incsearch_routes_visual_operator_and_public_conversion_through_the_selected_match`。期待候補の独立算出は維持し、重複一致は cpoptions を反映する。

### V-004 初回選択

- 対象は REQ-009、REQ-010、REQ-011、REQ-012、REQ-022。
- W=false。origin 前後の同一行、別行、画面外を個別に置く。画面外だけに候補がある場合と方向側に候補がない場合も分ける。
- `/` と `?` の input 後に、増加・減少方向の最寄り先頭へ実カーソルが移ることを確認する。移動先なしなら origin。
- 代替候補は `incsearch_selects_nearest_match_in_byte_order_across_the_buffer`。画面外候補を除外する誤りを区別する。

### V-005 強調と日本語

- 対象は REQ-013、REQ-014、REQ-015、REQ-056、REQ-059。
- H の両値と標準 hlsearch の相反する両組。2窓は同じバッファ、別バッファを個別に用意する。`甲東京乙` と同一行の複数一致を使う。
- input と候補移動の後に、実画面と窓別の専用 match の位置・範囲を照合する。selected は強調され、H=true の通常一致は別色、H=false は専用通常強調なし。専用強調は startWindow だけ。`東京` 全体が対象で前後文字を含まない。
- 代替候補は `incsearch_highlights_selection_and_other_matches_independently` と `incsearch_selected_and_other_match_render_different_colors` の画面観測部分。分割窓、多バイトの全範囲、match 所属窓は追加する。extmark 個数の主張では代替不可。

### V-006 候補移動

- 対象は REQ-017、REQ-018、REQ-020、REQ-023、REQ-024。
- 両検索方向、W=false、候補数0・1・3、先頭・中央・末尾、未選択を区別する。
- 各キーの直前と直後に同じ候補を比較する。moveG は増加、moveT は減少。基準位置は一巡前に選ばない。行き先なしは選択位置を保ち、未選択なら origin を基準にする。
- 代替候補は `incsearch_candidate_keys_have_absolute_direction` と `incsearch_can_move_from_an_unselected_origin`。実カーソルと画面の観測を維持する。

### V-007 移動後の編集と一致ゼロ

- 対象は REQ-019、REQ-025、REQ-026、REQ-027。
- 両方向で2回以上の候補移動を経て、末尾追加・削除・途中挿入を別実行する。候補ゼロへの編集も行う。
- edit の直後は移動履歴ではなく origin から元方向で再選択する。ゼロなら origin、未選択、専用強調なし。移動履歴を変えた同じ新原文の結果も比較する。
- 代替候補は `incsearch_edits_reselect_from_the_same_origin`、`incsearch_tail_append_and_middle_insert_select_from_origin_after_moving`、`incsearch_zero_matches_clear_old_selection_and_highlights`。新しい描画状態を観測する。

### V-008 折り返しと基準位置

- 対象は REQ-020、REQ-021、REQ-022、REQ-029。
- W と標準 wrapscan が相反する両組。候補数0・1・3、origin 上だけの単一候補、先頭と末尾を両方向・両移動キーで使う。
- N個の候補に対し N−1・N・N+1 回移動する。W=true だけ一巡し、基準位置の一致は方向側の候補より先に選ばれない。W=false の初回行き先なしは未選択で origin を保つ。未選択 Enter は標準折り返しによる移動をしない。
- 代替候補は `incsearch_wraps_only_with_dedicated_wrapscan` と `incsearch_confirmation_keeps_selection_or_fails_without_standard_wrap`。

### V-009 重複一致

- 対象は REQ-057。
- `banana` の `ana` に相当する重複式、同一行の非重複対照、c あり・なしを使う。両方向、W の両値、H の両値を含める。
- input、moveG、moveT、一巡、編集後の順序を、同一の cpoptions と検索式を使う標準検索の対照と照合する。c を書き換えて固定する実装は不合格。前方の例では c なしの開始列2・4に対し c ありは開始列2となる。
- 代替なし。既存の `hyphen_is_literal_with_or_without_cpo_l` は c ではなく l の検査である。

### V-010 確定

- 対象は REQ-028、REQ-029、REQ-030、REQ-031、REQ-032、REQ-036。
- selected の次にも一致がある場合、反対側だけに一致がある未選択、一致ゼロの3群を両方向で使う。未選択は標準 wrapscan=true を必須とする。
- Enter 直前と直後を比較する。selected は位置維持、未選択は位置維持の検索失敗。履歴と `@/` は Converted、表示は Original。専用状態は解除する。長い原文・長い展開式でも同じ契約を確認する。
- 代替候補は `incsearch_confirmation_keeps_selection_or_fails_without_standard_wrap` と `incsearch_oversized_confirmation_displays_original_instead_of_expansion`。描画方式に依存する観測は更新する。

### V-011 取消とビュー復元

- 対象は REQ-033、REQ-034、REQ-035、REQ-036、REQ-061。
- 開始ビューを記録し、画面外まで候補移動する。両方向、H の両値、他者の match と他者の extmark を用意する。
- Esc と Ctrl-C を別実行する。取消直後と次の入力時に、未確定、origin と originView への復元、専用状態の解除、他者強調の保持を確認する。取消時の履歴一般に新しい契約を加えない。
- 代替候補は `incsearch_cancel_restores_offscreen_origin_and_starts_fresh` と `incsearch_each_exit_leaves_subsequent_searches_independent`。他者強調の保持は追加する。

### V-012 確定後の標準検索

- 対象は REQ-037、REQ-038。
- SC 行に加えて H と標準 hlsearch、W と標準 wrapscan が相反する両組。元方向と逆向きの候補移動を経て確定する。
- 確定直後の強調と、別実行で n と N の結果を観測する。Converted、元の検索方向、標準設定での従来結果と一致する。端と一致ゼロも分ける。
- 代替候補は `incsearch_confirmation_hands_repeat_direction_and_options_to_neovim` と `incsearch_repeat_after_zero_match_confirmation_stays_at_origin`。最後の候補移動方向を検索方向にしない。

### V-013 キー割り当てと未変換・回数指定

- 対象は REQ-039、REQ-040、REQ-041、REQ-048。
- Enter/Ctrl-G/Ctrl-T/Ctrl-J の既存グローバル・バッファ固有割り当てを個別に試す。未割り当て両キーは Active と Native を区別する。明示回数1・2は I=true/false と両方向を使う。
- 読み込み前後、入力中、復帰後、終了後を観測する。既存定義と効果は不変。専用キーは未割り当てかつ Active だけ。Ctrl-J は origin から Original。回数指定は従来経路を保つ。
- 代替候補は `incsearch_preserves_user_command_line_mappings`、`incsearch_unmapped_keys_follow_native_behavior_outside_active`、`incsearch_ctrl_j_uses_original_from_origin`、`incsearch_counted_searches_keep_the_legacy_preview_and_motion`。

### V-014 空・対象外・失敗と再有効化

- 対象は REQ-007、REQ-042、REQ-043、REQ-044、REQ-045、REQ-046、REQ-047、REQ-061。
- 専用と他者の強調がある Active から、空、`toukyou.*`、検索オフセット、先頭指定重複、変換失敗へ別実行で編集する。失敗は起動・辞書・RPC を分ける。
- 復帰直後は Native で専用状態だけ解除する。同じ入力欄で成功入力へ戻しても origin は変わらない。入力中の失敗通知なし、確定時は従来通知と Original の検索。標準 incsearch の両値で確認する。
- 代替候補は `incsearch_edit_clears_preview_and_can_reactivate_in_the_same_prompt`、`incsearch_edit_returns_to_native_preview_before_reactivating`、`incsearch_conversion_failure_notifies_only_at_enter`。他者強調と窓別 match の保持は追加する。

### V-015 窓破棄と所有範囲

- 対象は REQ-056、REQ-060、REQ-061。
- 同一バッファの2窓、別バッファの2窓、他者の match と extmark を用意する。H の両値で、開始窓と他窓を別々に破棄する。
- 開始窓破棄の直後に専用状態を後始末する。他窓に専用強調を作らず、他窓の表示と他者強調を維持する。他窓破棄で開始窓の所有強調を誤削除しない。新規窓と次セッションに古い強調が現れない。
- 代替なし。ジャンプ機能の複数窓試験は専用検索の前提と操作が異なる。

### V-016 全件処理の廃止と実装境界

- 対象は REQ-009、REQ-049、REQ-050、REQ-051、REQ-052、REQ-053、REQ-054、REQ-055、REQ-058、REQ-081、REQ-082、REQ-083。
- input/edit/moveG/moveT を、一致ゼロ・疎・密と H の両値、近傍・遠方・不一致で観測する。行数は性能条件の3水準を使う。
- 実装差分と呼び出し経路を確認する。input/edit で全行を Lua に取得せず、input/edit/move で全候補表を作らない。候補ごとの Lua 強調反復を行わない。ループ回数や分割取得へ隠した全件処理も対象。
- 探索は searchpos、通常強調は matchadd、選択強調は matchaddpos。独自の検索タイムアウトは追加しない。画面内だけへ探索を制限しない。標準検索の全範囲走査は許容する。
- 変換器を変更せず、標準検索を再実装せず、入力遅延・非同期化を導入しない。既存の画面更新との調停があること自体は、新しい入力遅延・非同期化の導入と混同しない。
- 証拠は対象経路の差分、処理取得範囲、候補表の有無、候補ごとの反復の有無、使用する検索・強調手段、タイムアウト指定の確認結果。時間が短いだけでは合格にしない。
- 代替なし。旧テストの候補表を新方式の一部として残して合格させない。

### V-017 機能試験の更新

- 対象は REQ-062。
- 旧 `tests/search.lua` の各代替候補を新方式へ更新する。前提と期待結果は本書どおりに保つ。
- 試験差分を確認し、実 Neovim に対して V-001 から V-015 を実行する。実カーソル、画面、窓別 match、終了後の状態を区別する。旧 extmark がゼロであることだけを正常描画の証拠にしない。
- 新方式で選択色と通常色の逆転、他窓の専用強調、強調残留を試験が検出できることを、対象観測と期待値の対応で確認する。
- 代替なし。試験の更新自体が今回の要求である。

## 性能の代表ケース

[性能モデル](pict/performance.pict) は7因子を扱う。Distance=Absent の Density=NA は密度非適用を意味する。一致が存在しないのに Sparse/Dense と扱う組だけを除外する。未選択や不一致の操作自体は除外しない。実現可能な240割当てから独立に求めた119ペアと、生成11行の119ペアは一致した。欠落・未知水準・不正行は0。

| ケース | Lines | Distance | Density | Direction | H | Operation | Expression |
|---|---|---|---|---|---|---|---|
| PC-01 | 1000000 | Far | Dense | Backward | On | Move | Migemo |
| PC-02 | 10000 | Absent | NA | Forward | Off | Edit | Simple |
| PC-03 | 100000 | Near | Sparse | Forward | On | Move | Simple |
| PC-04 | 1000000 | Absent | NA | Backward | Off | Edit | Migemo |
| PC-05 | 10000 | Far | Sparse | Forward | On | Edit | Migemo |
| PC-06 | 100000 | Absent | NA | Backward | Off | Move | Migemo |
| PC-07 | 10000 | Near | Dense | Backward | Off | Edit | Migemo |
| PC-08 | 1000000 | Far | Sparse | Backward | Off | Edit | Simple |
| PC-09 | 100000 | Far | Dense | Forward | On | Edit | Simple |
| PC-10 | 10000 | Absent | NA | Forward | On | Move | Simple |
| PC-11 | 1000000 | Near | Dense | Forward | On | Move | Migemo |

代表値は次のように具体化する。設定・辞書・ウィンドウ寸法・文字列と行長は前後で同じにする。行数の代表値を製品上限にしない。測定の基準設定は I=true、W=false、標準 incsearch/hlsearch/wrapscan=false、c なし、80列24行とする。H だけを表の条件で変える。機能試験の設定範囲はこの測定基準に限定しない。

| 因子 | 実行時の意味と理由 |
|---|---|
| Lines | 10000、100000、1000000。規模による変化を調べるため、相互に同値とみなさずすべて測定する。 |
| Distance | 基準行は N/2。Near は方向側の次行、Far は方向側に N/4 行離れた行、Absent は全体に一致なし。目的候補までの経路には他の一致を置かず、距離を独立に確認する。N は Lines の値とする。 |
| Density | Sparse は目的候補に1箇所の一致。Move の準備では基準位置にも1箇所を置ける。Dense は目的候補から検索方向側の端まで各行に1箇所を置く。前後で配置を反転し、目的候補までの距離は保つ。 |
| Direction | Forward は `/` と moveG、Backward は `?` と moveT。 |
| H | 専用通常強調の有効・無効。標準 hlsearch は固定する。 |
| Operation | Edit は同じセッションの異なる Original への変更、Move は対象プレビュー成立後の候補移動。変更前後が同一原文の無処理を測定しない。 |
| Expression | Simple は測定用の固定された単純な式、Migemo は実変換器と固定辞書による実変換。単純式用に変換応答を測定器側で固定する場合は明示し、製品の変換器は変更しない。 |

Move の基準位置は操作直前の selected、未選択なら origin。Edit の基準位置は origin。前処理で選択を準備する費用を、入力操作自体の計測区間と区別する。Edit では編集前後の対象原文と変換式を固定し、変更後の一致分布を上表の条件にする。変換の大文字・小文字指定を変更する方法も使えるが、入力と変換式を記録し、未実行の更新を有効測定にしない。

ペア網羅だけでは規模・距離・描画量の影響を分離できない。次の固定因子の比較群も必須とする。各組は接尾辞の値で一意に識別する。PC 行と同じ条件は対応付けて重複実行を省いてよい。

| ケース族 | 変える因子 | 固定する条件 | 比較する理由 |
|---|---|---|---|
| B-S-{Lines}-{Distance} | 3行数×Near/Far/Absent の9組 | Forward、H=Off、Edit、Simple、存在時Sparse | 規模と探索距離の影響を分ける。 |
| B-D-{Lines}-{Density}-{H} | 3行数×Sparse/Dense×Off/On の12組 | Near、Forward、Edit、Simple | 距離を保って一致量と描画量の影響を分ける。 |
| B-X-{Direction}-{H}-{Operation}-{Expression} | 両方向×H両値×Edit/Move×Simple/Migemo の16組 | 1000000行、Near、Dense | 密な近傍候補と通常強調と移動・実変換の高次の相互作用を省かない。 |

## 必須性能ケース

### V-018 自動実行と比較条件

- 対象は REQ-063、REQ-072、REQ-073。
- PC と B-S/B-D/B-X の各条件を、自動ベンチマークで再実行可能にする。リポジトリに実行方法、比較するリビジョン、入力・辞書・設定・画面寸法・測定区間・集計規則の再現条件を置く。ファイル名や実装言語は本仕様では決めない。
- 前後で Neovim、変換器、辞書、機械条件、バッファ内容、開始位置、操作列、画面寸法、準備状態をそろえる。初回起動・辞書読込を準備に含めるかは区別して記録し、片側だけ計測に混ぜない。
- 同条件を前後それぞれ5回以上交互に実行する。有効測定数が不足したら不足とし、5回未満の集計を完了結果にしない。無効試行と再試行の順序も分かるようにする。
- 有効反復数4・5・6を境界例として、4回では完了せず、5回と6回は回数条件を満たすことを測定器で確認する。
- 証拠は再実行手順、比較対象、実行順、条件、各反復の成否と測定値。既存試験による代替なし。

### V-019 条件網羅と選定根拠

- 対象は REQ-064、REQ-065、REQ-066、REQ-067、REQ-068、REQ-069、REQ-070、REQ-071。
- PC と固定因子の各比較群を実行する。操作直前に、行数、実際の次候補までの距離、一致分布、方向、強調設定、編集前後の原文、実際の式を照合する。
- 各水準と指定した高次条件が測定結果から追跡できることを確認する。代表条件の同値性は前提・操作・観測結果が同じ範囲にだけ適用する。近傍と遠方、疎と密、描画有無、単純式と実変換を同値にまとめない。
- 証拠は各ケースIDと因子の実測条件・結果の対応。不一致の Density=NA は除外ではなく適用不能の記録。既存試験による代替なし。

### V-020 時間区間と測定の有効性

- 対象は REQ-074、REQ-075、REQ-084。
- 開始点は Edit または Move の入力を送る時点、終点はその操作の処理と対応する Neovim の画面更新の完了を観測した時点とする。前処理、古いフレーム、入力受付だけ、変換呼び出しの戻りだけを終点にしない。
- 実カーソル、入力欄、対象式、強調と終了状態の正しさを別に照合する。表示内容が変わらない不一致・行き先なしでも、操作が実行され、その処理後の画面更新である証拠が必要。
- 画面更新の観測に測定器側の同期や描画要求を使う場合は、その費用も含む測定であると記録し、前後を同条件にする。物理画面表示や全画素の表示時間を測ったとはしない。
- 誤動作、操作未実行、対応画面更新未確認をそれぞれ意図的に測定器へ与え、すべて無効になることを確認する。無効値を中央値や範囲へ含めない。
- 証拠は操作と画面更新の対応、計測点、正否確認、有効・無効の理由。既存の画面観測は方法の参照に限り、自動ベンチマークの代替にはならない。

### V-021 統計と機械判定

- 対象は REQ-076、REQ-077、REQ-078、REQ-080。
- 集計器へ有効値1,2,3,4,5を与え、中央値3と最小1・最大5を確認する。5回以上の各条件の中央値と範囲を前後別々に報告する。
- 前[10,14]・後[1,5]は改善、逆は悪化。前[1,5]・後[5,9]、前[1,9]・後[3,7]、同じ区間は差を確認できず。離れる側、端点共有、包含、完全一致を別の境界群とする。
- 判定式は `max(after) < min(before)` なら改善、`min(after) > max(before)` なら悪化、それ以外は差を確認できず。中央値だけで改善判定しない。
- 固定秒数と固定倍率を設けず、時間だけの CI 合否を導入しない。全件列挙の廃止と機能の正しさは時間判定と独立して必須。
- 証拠は入力測定値、中央値、範囲、機械判定と規則の対応。代替なし。

### V-022 近傍の改善未確認

- 対象は REQ-079。
- 近傍条件に「悪化」と「差を確認できず」の結果を用意する。
- 性能報告で原因調査と結果の記録を確認する。実測時は、全件処理の残存、探索距離、描画量、変換、測定のばらつきを区別して調べる。調査結果が不明なら不明と記録し、改善したと書かない。
- 固定時間や倍率を追加して判定を変更しない。既存試験による代替なし。

## 追加条件と完了条件

同じと扱った入力で対象判定・候補順序・文字範囲・窓所有・取消復元が異なる場合は、対象 REQ-ID と最小再現手順を示して追加する。ゼロ幅一致や行をまたぐ一致が従来の変換式から実際に生成される場合も、その根拠と最小例で追加する。変換器の対象範囲を推測で拡張しない。

同じ代表因子内でも探索距離・描画量・変換量が異なる事実、新たな操作順、具体的な要求違反、重大な回帰リスクが見つかった場合は、その条件だけ追加する。PICT で選ばれなかった組があるだけでは追加しない。形式モデルの有限領域は実装の入力制限にしない。

全84要求について [trace.md](trace.md) の必須ケースと該当する追加ケースに合格の証拠があり、既知の要求違反が残らない場合に実装検証を完了とする。未確認と無効測定は合格ではない。代表値への範囲縮小と残存リスクの受容には別途承認が必要である。
