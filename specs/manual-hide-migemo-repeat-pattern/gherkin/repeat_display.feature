Feature: Migemo 再検索で変換前の入力を表示する
  Original、Expanded、CurrentPattern、SeedDirection、ActualDirection、RepeatKey、
  Mode、Count、Notice、Settings は requirements.md の共通語彙を使う。
  短い値は画面に収まり、長い値は表示領域を超える。
  対象のキーに優先される ExistingMapping はない。

  @REQ-001 @REQ-002 @REQ-003 @REQ-004
  Scenario Outline: 再検索は展開式を隠して実際の方向と元入力を表示する
    Given SeedDirection が "<seed>" の Migemo 検索が Original から Expanded へ変換されて確定済みである
    And CurrentPattern は Expanded と一致し Mode は "<mode>" である
    And Original と Expanded はともに "<length>" 値で検索対象に一致箇所が残っている
    When Count が "<count>" の RepeatKey "<key>" で再検索する
    Then 検索処理中から直後まで Expanded は検索式として画面に露出しない
    And ActualDirection "<actual>" と Original が表示される
    And 表示のための追加入力待ちは発生しない

    Examples:
      | seed | mode             | length | count | key | actual |
      | /    | ノーマル         | 短い   | なし  | n   | 前方   |
      | /    | ノーマル         | 長い   | 3     | n   | 前方   |
      | /    | ノーマル         | 長い   | なし  | N   | 後方   |
      | /    | ノーマル         | 短い   | 3     | N   | 後方   |
      | ?    | ノーマル         | 長い   | なし  | n   | 後方   |
      | ?    | ノーマル         | 短い   | 3     | n   | 後方   |
      | ?    | ノーマル         | 短い   | なし  | N   | 前方   |
      | ?    | ノーマル         | 長い   | 3     | N   | 前方   |
      | /    | ビジュアル       | 短い   | なし  | n   | 前方   |
      | /    | ビジュアル       | 長い   | 3     | n   | 前方   |
      | /    | ビジュアル       | 長い   | なし  | N   | 後方   |
      | /    | ビジュアル       | 短い   | 3     | N   | 後方   |
      | ?    | ビジュアル       | 長い   | なし  | n   | 後方   |
      | ?    | ビジュアル       | 短い   | 3     | n   | 後方   |
      | ?    | ビジュアル       | 短い   | なし  | N   | 前方   |
      | ?    | ビジュアル       | 長い   | 3     | N   | 前方   |
      | /    | オペレータ待機   | 短い   | なし  | n   | 前方   |
      | /    | オペレータ待機   | 長い   | 3     | n   | 前方   |
      | /    | オペレータ待機   | 長い   | なし  | N   | 後方   |
      | /    | オペレータ待機   | 短い   | 3     | N   | 後方   |
      | ?    | オペレータ待機   | 長い   | なし  | n   | 後方   |
      | ?    | オペレータ待機   | 短い   | 3     | n   | 後方   |
      | ?    | オペレータ待機   | 短い   | なし  | N   | 前方   |
      | ?    | オペレータ待機   | 長い   | 3     | N   | 前方   |

  @REQ-001 @REQ-003 @REQ-004
  Scenario Outline: 元入力と展開式の長さが異なっても表示のために待たない
    Given SeedDirection が "<seed>" の Migemo 検索が確定済みである
    And Original は "<originalLength>" 値で Expanded は "<expandedLength>" 値である
    And CurrentPattern は Expanded と一致し Mode はノーマルである
    When Count がなしの RepeatKey "<key>" で再検索する
    Then Original が表示され Expanded は画面に表示されない
    And 表示のための追加入力待ちは発生しない

    Examples:
      | seed | key | originalLength | expandedLength |
      | /    | n   | 短い           | 長い           |
      | /    | N   | 長い           | 短い           |
      | ?    | n   | 長い           | 短い           |
      | ?    | N   | 短い           | 長い           |

  @REQ-005 @REQ-008
  Scenario Outline: 検索件数の通知を設定に従って展開式なしで残す
    Given CurrentPattern が Expanded と一致する Migemo 検索が確定済みである
    And Settings が同じ標準検索では検索件数の通知が "<visibility>" になる
    When RepeatKey "<key>" で再検索する
    Then 検索件数の通知は標準検索と同じ件数で "<visibility>" になる
    And 通知には Expanded を含めない

    Examples:
      | key | visibility |
      | n   | 表示       |
      | n   | 非表示     |
      | N   | 表示       |
      | N   | 非表示     |

  @REQ-006 @REQ-008
  Scenario Outline: 折り返し警告を設定に従って展開式なしで残す
    Given CurrentPattern が Expanded と一致する Migemo 検索が確定済みである
    And Settings が同じ標準検索では次の再検索が折り返し警告を "<visibility>" にする
    When RepeatKey "<key>" で再検索する
    Then 折り返し警告は "<visibility>" になる
    And 通知には Expanded を含めない

    Examples:
      | key | visibility |
      | n   | 表示       |
      | n   | 非表示     |
      | N   | 表示       |
      | N   | 非表示     |

  @REQ-007 @REQ-008
  Scenario Outline: 該当なしの通知を設定に従って展開式なしで残す
    Given CurrentPattern が Expanded と一致する Migemo 検索が確定済みである
    And 現在の検索対象には Expanded の一致箇所がない
    And Settings が同じ標準検索では該当なしの通知が "<visibility>" になる
    When RepeatKey "<key>" で再検索する
    Then 該当なしの通知は "<visibility>" になる
    And 通知には Expanded を含めない

    Examples:
      | key | visibility |
      | n   | 表示       |
      | n   | 非表示     |
      | N   | 表示       |
      | N   | 非表示     |

  @REQ-001 @REQ-002 @REQ-003 @REQ-004
  Scenario Outline: 後続の Migemo 検索ではその検索の元入力を表示する
    Given Original が toukyou の Migemo 検索の後に Original が oosaka の Migemo 検索が確定済みである
    And 後続検索の SeedDirection は "<seed>" で CurrentPattern は後続検索の Expanded と一致する
    When RepeatKey "<key>" で再検索する
    Then 後続検索の Original と ActualDirection "<actual>" が表示される
    And 先行検索の Original と各 Expanded は表示されない
    And 表示のための追加入力待ちは発生しない

    Examples:
      | seed | key | actual |
      | /    | n   | 前方   |
      | /    | N   | 後方   |
      | ?    | n   | 後方   |
      | ?    | N   | 前方   |
