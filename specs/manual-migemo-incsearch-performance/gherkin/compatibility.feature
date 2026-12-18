Feature: 専用プレビューの契約を維持する

  @REQ-001 @REQ-002 @REQ-003
  Scenario Outline: 専用設定の既定値は標準設定を引き継がない
    Given I と H と W は未指定で標準設定はすべて <standard>
    When 対象の検索を入力する
    Then I と H と W の実効値はすべて false である
    Examples:
      | standard |
      | true     |
      | false    |

  @REQ-004 @REQ-005 @REQ-006 @REQ-007
  Scenario Outline: 専用設定の判断は標準設定から独立する
    Given I は <i> で H と W は標準設定と相反する
    When 回数指定なしの変換成功入力を検索する
    Then 入力中の検索経路は <route> である
    And 標準設定の値は変わらない
    Examples:
      | i     | route  |
      | true  | Active |
      | false | 従来   |

  @REQ-008 @REQ-016
  Scenario: プレビューは確定時の式を使い入力欄は原文を保つ
    Given Original が toukyou で確定時の Converted は東京にも一致する
    When 対象検索の入力を完了する
    Then 東京が専用プレビューの対象になる
    And 入力欄は Original のままである

  @REQ-009 @REQ-010 @REQ-011 @REQ-012
  Scenario Outline: バッファ全体から方向側の最寄りを選ぶ
    Given origin は位置2で一致先頭は位置0と1と3と4にある
    And 位置0と4は表示範囲外で W は false である
    When <direction> の対象検索を入力する
    Then selected と実カーソルは位置 <target> である
    Examples:
      | direction | target |
      | /         | 3      |
      | ?         | 1      |

  @REQ-009 @REQ-012
  Scenario Outline: 表示範囲外だけにある一致も選べる
    Given origin の <side> の表示範囲外だけに一致がある
    When <direction> の対象検索を入力する
    Then その一致の先頭へ実カーソルが移動する
    Examples:
      | side | direction |
      | 後ろ | /         |
      | 前   | ?         |

  @REQ-013 @REQ-014 @REQ-015 @REQ-056
  Scenario Outline: 選択一致と通常一致を開始窓だけに強調する
    Given startWindow と otherWindow は同じバッファを表示し H は <h>
    When 一致が複数ある対象検索を入力する
    Then startWindow の selected は一時強調される
    And startWindow の通常一致の専用強調は <ordinary> である
    And otherWindow に専用一時強調はない
    Examples:
      | h     | ordinary               |
      | true  | selected と異なる色    |
      | false | なし                   |

  @REQ-017 @REQ-018 @REQ-020
  Scenario Outline: 候補移動の方向は元の検索方向から独立する
    Given 一致先頭は位置1と2と3で selected は位置2で検索方向は <direction>
    When <key> で候補を移動する
    Then selected と実カーソルは位置 <target> である
    Examples:
      | direction | key    | target |
      | /         | Ctrl-G | 3      |
      | ?         | Ctrl-G | 3      |
      | /         | Ctrl-T | 1      |
      | ?         | Ctrl-T | 1      |

  @REQ-019 @REQ-016
  Scenario: 移動後の編集は origin から選び直す
    Given origin は位置2で前方検索の selected は候補移動によって位置4にある
    When 一致先頭が位置1と3になるよう Original を編集する
    Then selected は位置3である
    And 入力欄は編集後の Original である

  @REQ-020 @REQ-021
  Scenario Outline: 折り返しは専用設定だけに従う
    Given selected は最後の一致で W は <w> で標準 wrapscan は <standard>
    When Ctrl-G で候補を移動する
    Then selected は <target> である
    Examples:
      | w     | standard | target       |
      | true  | false    | 最初の一致   |
      | false | true     | 最後の一致   |

  @REQ-020 @REQ-021
  Scenario Outline: origin 上だけの一致は一巡後だけ選べる
    Given 一致は origin 上だけで W は <w>
    When 対象の前方検索を入力する
    Then selected は <selection> である
    Examples:
      | w     | selection |
      | true  | origin    |
      | false | 未選択    |

  @REQ-022 @REQ-024
  Scenario: 未選択から逆方向の候補へ移動できる
    Given W は false で前方検索の origin より前だけに一致があり初回入力後は未選択である
    When Ctrl-T で候補を移動する
    Then origin より前の最寄りの一致を選択する

  @REQ-023
  Scenario: キー移動の行き先がなければ現在選択を保つ
    Given W は false で selected は最初の一致である
    When Ctrl-T で候補を移動する
    Then selected と実カーソルは操作前の位置を保つ

  @REQ-025 @REQ-026 @REQ-027
  Scenario: 一致ゼロへの編集は位置と専用強調を戻す
    Given Active で origin とは異なる selected が強調されている
    When バッファ全体に一致がない Original へ編集する
    Then 実カーソルは origin に戻る
    And selected は未選択で専用一時強調はない

  @REQ-028 @REQ-030 @REQ-031 @REQ-032 @REQ-036
  Scenario: Enter は現在の選択を確定する
    Given Active に selected とその次の一致がある
    When Enter で確定する
    Then 実カーソルは Enter 直前の selected にある
    And 検索履歴と検索レジスタは Converted で結果表示は Original である
    And 専用一時状態は残らない

  @REQ-022 @REQ-029 @REQ-030 @REQ-031
  Scenario: 未選択の確定では標準設定による折り返しをしない
    Given W は false で標準 wrapscan は true であり変換成功の前方検索は未選択である
    When Enter で確定する
    Then 実カーソルは origin のままで検索失敗となる
    And 検索履歴と検索レジスタは Converted である

  @REQ-033 @REQ-034 @REQ-035 @REQ-036 @REQ-061
  Scenario Outline: 取消は開始位置と表示範囲を復元して他者強調を残す
    Given Active の selected は画面外に移動しており他者の強調も存在する
    When <key> で取り消す
    Then 検索は確定せず実カーソルと表示範囲は origin と originView に戻る
    And 専用一時状態はなく他者の強調は保存される
    Examples:
      | key    |
      | Esc    |
      | Ctrl-C |

  @REQ-037 @REQ-038 @REQ-004
  Scenario Outline: 確定後の繰り返し検索は Neovim に引き渡す
    Given <direction> の専用プレビューで逆方向の候補移動を経て確定している
    And H と W は標準設定と相反する
    When <key> で繰り返し検索する
    Then Converted と元の検索方向と標準設定による従来の移動結果になる
    And 確定後の強調は標準設定に従い標準設定の値は変わらない
    Examples:
      | direction | key |
      | /         | n   |
      | /         | N   |
      | ?         | n   |
      | ?         | N   |

  @REQ-039 @REQ-040
  Scenario Outline: 既存のキー割り当てを保持する
    Given コマンドラインの <key> に既存の割り当てがある
    When Active で <key> を入力する
    Then 既存の割り当ての定義と効果が保たれる
    Examples:
      | key    |
      | Enter  |
      | Ctrl-G |
      | Ctrl-T |
      | Ctrl-J |

  @REQ-040
  Scenario: Active 以外では未割り当てキーを専用移動にしない
    Given 専用プレビューは Native に戻っており Ctrl-G は未割り当てである
    When Ctrl-G を入力する
    Then 同じ前提の標準キー動作になる

  @REQ-041 @REQ-036
  Scenario: 未変換確定は開始位置から原文を探す
    Given 未割り当ての Ctrl-J が使え Active の selected と Original の一致は origin と異なる位置にある
    When Ctrl-J で未変換検索を確定する
    Then origin から Original を検索した従来の結果になる
    And 専用一時状態は残らない

  @REQ-007 @REQ-042 @REQ-043 @REQ-044 @REQ-061
  Scenario Outline: 対象から外れた入力の専用状態だけを解除する
    Given Active で専用一時強調と他者の強調がある
    When Original を <input> に変更する
    Then Native に戻り専用一時状態は解除される
    And 他者の強調は保たれる
    Examples:
      | input          |
      | 空入力         |
      | 変換対象外     |
      | 変換失敗入力   |

  @REQ-045 @REQ-046 @REQ-047
  Scenario Outline: 変換失敗の通知は確定時だけに行う
    Given <failure> により変換できず Original に一致する文字列がある
    When 対象検索を <operation>
    Then 通知と検索の結果は <result> である
    Examples:
      | failure      | operation | result                         |
      | 起動失敗     | 入力する  | 失敗通知なし                   |
      | 辞書失敗     | 入力する  | 失敗通知なし                   |
      | RPC失敗      | 入力する  | 失敗通知なし                   |
      | 起動失敗     | 確定する  | 従来の失敗通知と原文検索       |
      | 辞書失敗     | 確定する  | 従来の失敗通知と原文検索       |
      | RPC失敗      | 確定する  | 従来の失敗通知と原文検索       |

  @REQ-048
  Scenario Outline: 回数指定検索は従来経路を維持する
    Given I と H と W は true で検索回数は明示的に <count> である
    When 対象検索を実行する
    Then 入力中と確定後は同じ条件の従来経路と一致する
    Examples:
      | count |
      | 1     |
      | 2     |

  @REQ-057
  Scenario Outline: 重複一致は cpoptions の c に従う
    Given バッファは banana で Converted は ana に一致し cpoptions の c は <c>
    When 専用検索の入力と候補移動を順に観測する
    Then 候補の順序は同条件の標準検索が許す重複一致と一致する
    Examples:
      | c    |
      | あり |
      | なし |

  @REQ-059
  Scenario: 日本語の一致を文字範囲どおり強調する
    Given バッファに 甲東京乙 があり Converted は東京に一致する
    When 専用プレビューを入力する
    Then selected の強調は東京の両文字全体に一致する
    And 甲と乙には selected の強調がない

  @REQ-060 @REQ-061 @REQ-056
  Scenario: 開始窓を破棄しても他窓と他者の強調を壊さない
    Given 同一バッファの2窓で startWindow に Active があり両窓に他者の強調がある
    When startWindow を破棄する
    Then 専用一時状態は後始末される
    And otherWindow の表示と他者の強調は保持される
