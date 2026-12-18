Feature: 編集中の Migemo の強調を現在の検索語に一致させる
  更新直後は次のキーや手動再描画を必要としない観測時点を表す。
  Selected と Other は同じ一致範囲でも異なる色として区別する。

  @REQ-001 @REQ-002
  Scenario Outline: 一致先が変わる編集の直後に新しい一致だけを強調する
    Given Direction が "<Direction>" で MatchA のプレビューが表示されている
    And H が "<H>" で Selected と Other を区別できる配色である
    When Original を "<Edit>" で MatchB に編集する
    Then 更新直後の Selected は MatchB と既存設定が選ぶ一致を示す
    And 更新直後の Other は MatchB と H に従う
    And MatchA だけに一致した位置には古い Migemo の色が残らない

    Examples:
      | Direction | H   | Edit    |
      | /         | On  | Add     |
      | ?         | Off | Add     |
      | /         | Off | Delete  |
      | ?         | On  | Delete  |
      | /         | On  | Replace |
      | ?         | Off | Replace |

  @REQ-003
  Scenario Outline: 一致がなくなる編集の直後に以前の強調を消す
    Given Direction が "<Direction>" で MatchA の Selected と Other が表示されている
    When Original を NoMatch に編集する
    Then 更新直後に MatchA の Selected と Other の色が残らない

    Examples:
      | Direction |
      | /         |
      | ?         |

  @REQ-004 @REQ-005
  Scenario Outline: 変換対象外への編集で標準検索の表示を維持する
    Given Direction が "<Direction>" で MatchA のプレビューが表示されている
    And 編集後の Excluded には標準検索の表示を観察できる一致がある
    When Original を Excluded に編集する
    Then 更新直後に MatchA の Migemo の色が残らない
    And 同じ Original と設定の標準検索と同じ表示結果になる

    Examples:
      | Direction |
      | /         |
      | ?         |

  @REQ-006 @REQ-007
  Scenario Outline: 表示修正で変換対象と辞書展開を変えない
    Given 同じ固定辞書と設定の修正前後の検索環境がある
    When "<Original>" の検索結果を比較する
    Then 変換対象の判定と辞書展開の一致集合は修正前と同じである

    Examples:
      | Original   |
      | toukyou    |
      | \Vtoukyou  |
      | toukyou.*  |
      | toukyou/e  |

  @REQ-008
  Scenario: 表示を更新しても既存の検索設定に従う
    Given 検索開始時の incsearch と hlsearch と wrapscan が記録されている
    When Original を編集する
    Then 設定を変更せず従来と同じ設定の適用結果になる

  @REQ-009
  Scenario Outline: 編集前の候補移動を変更しない
    Given Direction が "<Direction>" で複数の一致があるプレビューが表示されている
    When 既存の候補移動を行う
    Then 選択位置と移動後の Selected と Other の表示は従来と同じになる

    Examples:
      | Direction |
      | /         |
      | ?         |

  @REQ-010
  Scenario Outline: 表示更新後の確定を変更しない
    Given 編集後の "<状態>" のプレビューが表示されている
    When 検索を確定する
    Then 確定位置と成功または失敗と保存された検索状態は従来と同じになる

    Examples:
      | 状態     |
      | MatchB   |
      | NoMatch  |
      | Excluded |

  @REQ-011
  Scenario Outline: 表示更新後の取消を変更しない
    Given 編集後のプレビューと検索開始位置と表示範囲がある
    When "<取消>" で検索を取り消す
    Then 開始位置と表示範囲の復元と専用強調の解除は従来と同じになる

    Examples:
      | 取消   |
      | Esc    |
      | Ctrl-C |
