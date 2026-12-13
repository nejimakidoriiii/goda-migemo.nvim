Feature: Migemo 検索確定時に展開式を表示せず追加入力を求めない
  Original と Converted は異なる値であり、用語は requirements.md に従う。
  PublicPlugEnter は公開マッピングに続く Enter を一つの確定操作として扱う。
  最終表示だけで中間 Frame の非露出を代用しない。

  @REQ-001 @REQ-002 @REQ-003
  Scenario Outline: <Direction> の <Entry> は <Outcome> でも展開式を露出せず追加操作なしで完了する
    Given Direction "<Direction>" に Original を入力した Input である
    And Original の変換は Oversized の Converted を返して成功する
    And Converted の検索結果は <Outcome> である
    When 利用者が <Entry> で確定する
    Then 確定操作開始から Confirmed までの全 Frame で Converted は露出しない
    And Converted に起因する MoreWait と EnterWait は発生しない
    And 追加操作なしで Confirmed に到達する

    Examples:
      | Direction | Entry           | Outcome |
      | /         | StandardEnter   | Match   |
      | /         | StandardEnter   | NoMatch |
      | /         | PublicPlugEnter | Match   |
      | /         | PublicPlugEnter | NoMatch |
      | ?         | StandardEnter   | Match   |
      | ?         | StandardEnter   | NoMatch |
      | ?         | PublicPlugEnter | Match   |
      | ?         | PublicPlugEnter | NoMatch |

  @REQ-004 @REQ-005 @REQ-009 @REQ-010
  Scenario Outline: <Direction> の <Entry> は日本語候補へ移動して元入力を表示する
    Given Direction "<Direction>" に Original "ka" を入力した Input である
    And Original の変換は次のバッファでは「傘」だけに一致する Converted を返して成功する
    And バッファには Original のローマ字に一致する箇所がない
    And カーソルは次のバッファの 3 行目にある
      | row | text |
      | 1   | 傘   |
      | 2   | 中間 |
      | 3   | 開始 |
      | 4   | 中間 |
      | 5   | 傘   |
    When 利用者が <Entry> で確定する
    Then カーソルは Direction に対応する <row> 行目の日本語候補に移動する
    And 確定直後は Direction と Original を確認できる OriginalDisplay となる
    And 検索履歴の直近値は Converted である
    And 検索レジスタ "@/" の値は Converted である

    Examples:
      | Direction | Entry           | row |
      | /         | StandardEnter   | 5   |
      | /         | PublicPlugEnter | 5   |
      | ?         | StandardEnter   | 1   |
      | ?         | PublicPlugEnter | 1   |

  @REQ-006 @REQ-009 @REQ-010
  Scenario Outline: <Direction> の <Entry> が不一致なら方向と元入力と不一致を確認できる
    Given Direction "<Direction>" に Original "ka" を入力した Input である
    And Original の変換は Converted を返して成功する
    And Converted による検索結果は NoMatch である
    When 利用者が <Entry> で確定する
    Then 確定直後は Direction と Original と不一致の事実を確認できる NoMatchDisplay となる
    And 検索履歴の直近値は Converted である
    And 検索レジスタ "@/" の値は Converted である

    Examples:
      | Direction | Entry           |
      | /         | StandardEnter   |
      | /         | PublicPlugEnter |
      | ?         | StandardEnter   |
      | ?         | PublicPlugEnter |

  @REQ-007
  Scenario Outline: 入力 "<Original>" の変換可否を表示対策で変更しない
    Given Direction "<Direction>" に Original "<Original>" を入力した Input である
    And 同じ入力とオプションに対する基準動作の変換可否が分かっている
    When 利用者が <Entry> で確定する
    Then 変換可否は基準動作と同じである
    And 短さや仮名の文字数による変換対象の追加除外はない

    Examples:
      | Direction | Entry           | Original   |
      | /         | StandardEnter   | n          |
      | ?         | PublicPlugEnter | n          |
      | /         | PublicPlugEnter | a          |
      | ?         | StandardEnter   | a          |
      | /         | StandardEnter   | ka         |
      | ?         | PublicPlugEnter | ka         |
      | /         | PublicPlugEnter | toukyou    |
      | ?         | StandardEnter   | \c\Vka     |
      | /         | StandardEnter   | abc        |
      | ?         | PublicPlugEnter | toukyou.*  |
      | /         | PublicPlugEnter | toukyou\c  |
      | ?         | StandardEnter   | 東京       |

  @REQ-008
  Scenario Outline: 入力 "<Original>" の正規表現生成を表示対策で変更しない
    Given Original "<Original>" と同じ辞書と同じオプションによる基準動作の Converted が分かっている
    And Original の変換は成功する
    When 利用者が Original の Migemo 検索を確定する
    Then 検索に使用する Converted は基準動作と同じ正規表現である

    Examples:
      | Original |
      | n        |
      | a        |
      | ka       |
      | \ctoukyou |
      | \Vka     |

  @REQ-011
  Scenario Outline: <Direction> の確定後の n は基準動作を維持する
    Given <Entry> により Direction "<Direction>" の Migemo 検索が Confirmed である
    And 同じ Converted と検索状態による基準動作が分かっている
    When 利用者が n で再検索する
    Then 検索結果は基準動作と同じである

    Examples:
      | Direction | Entry           |
      | /         | StandardEnter   |
      | /         | PublicPlugEnter |
      | ?         | StandardEnter   |
      | ?         | PublicPlugEnter |

  @REQ-012
  Scenario Outline: <Direction> の確定後の N は基準動作を維持する
    Given <Entry> により Direction "<Direction>" の Migemo 検索が Confirmed である
    And 同じ Converted と検索状態による基準動作が分かっている
    When 利用者が N で再検索する
    Then 検索結果は基準動作と同じである

    Examples:
      | Direction | Entry           |
      | /         | StandardEnter   |
      | /         | PublicPlugEnter |
      | ?         | StandardEnter   |
      | ?         | PublicPlugEnter |

  @REQ-013
  Scenario Outline: 確定後の空入力の <RepeatDirection> は基準動作を維持する
    Given Direction "<Direction>" の Migemo 検索が Confirmed である
    And 同じ Converted と検索状態による基準動作が分かっている
    When 利用者が空入力の "<RepeatDirection>" を Enter で確定する
    Then 検索結果は基準動作と同じである

    Examples:
      | Direction | RepeatDirection |
      | /         | /               |
      | /         | ?               |
      | ?         | /               |
      | ?         | ?               |

  @REQ-014 @REQ-015
  Scenario Outline: <Direction> の Input は incsearch <incsearch> の基準表示とプレビューを維持する
    Given Direction "<Direction>" の Input で incsearch は <incsearch> である
    And 同じバッファと入力編集に対する基準動作が分かっている
    When 利用者が確定操作前に Original を編集する
    Then Input の表示は基準動作と同じである
    And Input のプレビューは基準動作と同じである

    Examples:
      | Direction | incsearch |
      | /         | 有効      |
      | /         | 無効      |
      | ?         | 有効      |
      | ?         | 無効      |

  @REQ-016
  Scenario: 検索確定の表示対策はジャンプ機能を変更しない
    Given 同じ入力とバッファに対する公開ジャンプ機能の基準動作が分かっている
    When 利用者が既存の公開ジャンプ操作を行う
    Then 候補表示と移動結果と検索状態は基準動作と同じである

  @REQ-017 @REQ-018 @REQ-019 @REQ-020 @REQ-021 @REQ-022
  Scenario Outline: 自動回帰検査は <Direction> と <Entry> と <Outcome> の途中表示と待ちと結果を観測する
    Given 実辞書なしで Original の変換成功を制御できる自動回帰検査である
    And Converted は検査画面を超える Oversized である
    And Direction "<Direction>" と <Entry> と <Outcome> の検査条件である
    When 自動回帰検査が一度の確定操作を観測する
    Then 確定操作開始から Confirmed までの全 Frame の非露出を検査する
    And 追加キーを送らず MoreWait と EnterWait の不在と完了を検査する
    And 確定直後の Display が <ExpectedDisplay> であることを検査する
    And 検索結果が <Outcome> であり Match なら Direction の日本語候補へ移動したことを検査する

    Examples:
      | Direction | Entry           | Outcome | ExpectedDisplay |
      | /         | StandardEnter   | Match   | OriginalDisplay |
      | /         | StandardEnter   | NoMatch | NoMatchDisplay  |
      | /         | PublicPlugEnter | Match   | OriginalDisplay |
      | /         | PublicPlugEnter | NoMatch | NoMatchDisplay  |
      | ?         | StandardEnter   | Match   | OriginalDisplay |
      | ?         | StandardEnter   | NoMatch | NoMatchDisplay  |
      | ?         | PublicPlugEnter | Match   | OriginalDisplay |
      | ?         | PublicPlugEnter | NoMatch | NoMatchDisplay  |

  @REQ-023
  Scenario Outline: 実端末の <Direction><Original> は実辞書で追加入力なしに検索できる
    Given 80 列×24 行を含む実端末の確認環境である
    And 実辞書が読み込まれ Direction "<Direction>" に Original "<Original>" を入力した Input である
    And Direction に対応する日本語候補が存在する
    When 利用者が StandardEnter で確定する
    Then 全 Frame に Converted は露出しない
    And MoreWait と EnterWait はなく追加操作なしで Confirmed になる
    And Direction の日本語候補に移動して直後に OriginalDisplay を確認できる

    Examples:
      | Direction | Original |
      | /         | n        |
      | ?         | n        |
      | /         | a        |
      | ?         | a        |
      | /         | ka       |
      | ?         | ka       |
