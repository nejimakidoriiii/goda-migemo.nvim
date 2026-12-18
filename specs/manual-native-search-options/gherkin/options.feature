Feature: 標準検索設定に従う Migemo プレビュー

  @REQ-004 @REQ-006 @REQ-007 @REQ-008 @REQ-009 @REQ-011
  Scenario Outline: 標準3項目がプレビューを決める
    Given バッファの1行目から順に東京、東京、開始、東京、東京があり origin は3行目である
    And options の incsearch は <incsearch>、hlsearch は <hlsearch>、wrapscan は <wrapscan> で旧設定は未設定である
    When 回数なしの <direction> で検索入力 toukyou を更新する
    Then position は <position> 行目である
    And selectedHighlight は <selectedHighlight> で others は <others> である
    And 標準3項目は検索前から変更されない

    Examples:
      | direction | incsearch | hlsearch | wrapscan | position | selectedHighlight | others |
      | / | off | off | off | 3 | off | off |
      | / | off | off | on  | 3 | off | off |
      | / | off | on  | off | 3 | off | off |
      | / | off | on  | on  | 3 | off | off |
      | / | on  | off | off | 4 | on  | off |
      | / | on  | off | on  | 4 | on  | off |
      | / | on  | on  | off | 4 | on  | on  |
      | / | on  | on  | on  | 4 | on  | on  |
      | ? | off | off | off | 3 | off | off |
      | ? | off | off | on  | 3 | off | off |
      | ? | off | on  | off | 3 | off | off |
      | ? | off | on  | on  | 3 | off | off |
      | ? | on  | off | off | 2 | on  | off |
      | ? | on  | off | on  | 2 | on  | off |
      | ? | on  | on  | off | 2 | on  | on  |
      | ? | on  | on  | on  | 2 | on  | on  |

  @REQ-004 @REQ-007 @REQ-008 @REQ-011 @REQ-012
  Scenario: 標準3項目がオンなら旧設定なしで折り返して表示する
    Given options の標準3項目はすべて on で旧設定は未設定である
    And origin はバッファ末尾で東京の一致は先頭に2か所ある
    When 回数なしの / で検索入力 toukyou を更新する
    Then 先頭の最寄りの東京を selected とする
    And selectedHighlight と others は on である

  @REQ-004 @REQ-005 @REQ-006
  Scenario Outline: 検索途中の設定変更は現在のプレビューに反映しない
    Given snapshot は <before> である
    And 回数なしの検索中に利用者が options を <after> に変更している
    When 変換可能な検索入力を更新する
    Then Migemo プレビューは snapshot の <before> に従う
    And options は利用者が変更した <after> のままである

    Examples:
      | before | after |
      | on,on,on | off,off,off |
      | off,off,off | on,on,on |
      | on,off,on | on,on,off |
      | on,on,off | on,off,on |

  @REQ-004 @REQ-005
  Scenario Outline: 次の検索は変更後の標準設定を取得する
    Given 前の検索中に options が <before> から <after> に変更され、その検索は取消済みである
    When 次の回数なしの検索を開始して変換可能な入力を更新する
    Then 新しい snapshot の <after> に従って Migemo プレビューを行う

    Examples:
      | before | after |
      | on,on,on | off,off,off |
      | off,off,off | on,on,on |
      | on,off,on | on,on,off |
      | on,on,off | on,off,on |

  @REQ-008 @REQ-011
  Scenario: nohlsearch 直後も hlsearch がオンなら他一致を強調する
    Given options の incsearch と hlsearch は on である
    And nohlsearch により標準の検索強調だけが一時的に非表示である
    And origin の先に東京が2か所ある
    When 回数なしの / で検索入力 toukyou を更新する
    Then 最寄りの東京の selectedHighlight は on である
    And もう一方の東京の others は on である

  @REQ-012 @REQ-013 @REQ-014
  Scenario Outline: 両端の移動は開始時の wrapscan に従う
    Given incsearch は on で東京の一致は1行目と5行目にある
    And <direction> のプレビューの selected は <edge> 行目で snapshot の wrapscan は <wrapscan> である
    And <key> は未割り当てである
    When <key> で一致を移動する
    Then selected は <target> 行目である

    Examples:
      | direction | edge | key | wrapscan | target |
      | / | 5 | Ctrl-G | off | 5 |
      | / | 5 | Ctrl-G | on  | 1 |
      | ? | 5 | Ctrl-G | off | 5 |
      | ? | 5 | Ctrl-G | on  | 1 |
      | / | 1 | Ctrl-T | off | 1 |
      | / | 1 | Ctrl-T | on  | 5 |
      | ? | 1 | Ctrl-T | off | 1 |
      | ? | 1 | Ctrl-T | on  | 5 |

  @REQ-013 @REQ-014
  Scenario Outline: 候補移動は元の検索方向に依存しない
    Given 東京の一致は1行目と3行目と5行目で <direction> の selected は3行目である
    And <key> は未割り当てである
    When <key> で一致を移動する
    Then selected は <target> 行目である

    Examples:
      | direction | key | target |
      | / | Ctrl-G | 5 |
      | ? | Ctrl-G | 5 |
      | / | Ctrl-T | 1 |
      | ? | Ctrl-T | 1 |

  @REQ-006 @REQ-015
  Scenario: Enter は移動した選択位置を確定する
    Given プレビューで最初の一致から別の一致に移動し、その先にも一致がある
    When Enter で confirm する
    Then position は Enter 直前の selected と同じである
    And プレビュー用の一時強調は終了する
    And 標準3項目は変更されない

  @REQ-006 @REQ-016 @REQ-017
  Scenario Outline: 取消は画面外へ移動したプレビューを復元する
    Given <direction> のプレビューで origin と originView から画面外の一致まで移動している
    When <key> で検索を取り消す
    Then position と表示範囲は origin と originView に戻る
    And プレビュー用の一時強調は終了する
    And 標準3項目は変更されない

    Examples:
      | direction | key |
      | / | Esc |
      | ? | Esc |
      | / | Ctrl-C |
      | ? | Ctrl-C |
