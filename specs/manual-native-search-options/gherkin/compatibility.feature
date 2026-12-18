Feature: 旧設定廃止と従来契約の維持

  @REQ-001 @REQ-003
  Scenario: 未設定の旧変数は初期化せず廃止警告も出さない
    Given 旧設定の3変数は存在しない
    When プラグインをロードする
    Then 旧設定の3変数は存在しないままである
    And 旧設定の廃止に関する警告は出ない

  @REQ-001 @REQ-002
  Scenario: 実装は旧設定への依存を持たない
    Given 廃止対象は旧設定の3変数だけである
    When プラグインの設定処理を確認する
    Then 旧設定を初期化する処理と参照する処理は存在しない

  @REQ-002 @REQ-003
  Scenario Outline: 競合する旧設定は検索の結果に影響しない
    Given options の標準3項目は <standard> で旧設定の3変数は <legacy> である
    And 東京の一致が開始位置の両側にある
    When 回数なしの <direction> で検索入力 toukyou を更新する
    Then 旧設定が未設定で options が同じ場合と位置と表示が一致する
    And 旧設定の廃止に関する警告は出ない

    Examples:
      | standard | legacy | direction |
      | on,on,on | off,off,off | / |
      | off,off,off | on,on,on | ? |
      | on,off,on | off,on,off | ? |
      | on,on,off | off,off,on | / |

  @REQ-009 @REQ-010
  Scenario Outline: incsearch がオフでも Enter 時の変換を維持する
    Given options の incsearch は off で東京と文字列 toukyou は異なる位置にある
    And 回数なしの <direction> の検索入力は toukyou で Migemo プレビューはない
    When Enter で検索を確定する
    Then 従来と同じ Migemo 変換後の正規表現で東京を検索する
    And 検索履歴と検索レジスタには変換後の正規表現が保存される

    Examples:
      | direction |
      | / |
      | ? |

  @REQ-018
  Scenario Outline: 明示的な回数付き検索は従来の経路を維持する
    Given options の incsearch は <incsearch> で東京と文字列 toukyou が異なる位置に複数ある
    When <count> 回指定の <direction> で toukyou を入力して Enter で確定する
    Then 入力中は従来の回数付き検索と同じ標準プレビューである
    And 確定後は従来と同じ回数目の Migemo 一致に移動する

    Examples:
      | count | direction | incsearch |
      | 1 | / | off |
      | 1 | ? | on  |
      | 2 | / | on  |
      | 2 | ? | off |

  @REQ-019
  Scenario Outline: 他の検索設定の意味を維持する
    Given 重複する一致 ana を含む banana ana と cpoptions の c が <overlap> である
    When incsearch が on の回数なし検索で一致を移動する
    Then 同じ cpoptions の標準検索と一致順が同じである

    Examples:
      | overlap |
      | 有効 |
      | 無効 |

  @REQ-020
  Scenario Outline: 変換規則と対象外入力の区別を維持する
    Given 既存の変換規則における <input> の扱いは <rule> である
    When <input> を検索して確定する
    Then <rule> に従う従来と同じ検索結果を得る

    Examples:
      | input | rule |
      | \c\vtoukyou | 接頭辞付き Migemo 変換 |
      | Toukyou | ignorecase と smartcase に従う Migemo 変換 |
      | n | 短い読みの Migemo 変換 |
      | toukyou.* | 標準の正規表現検索 |
      | toukyou/e | オフセット付きの標準検索 |
      | \v\mtoukyou | 重複接頭辞による変換対象外 |

  @REQ-021
  Scenario Outline: 設定連動以外の操作は従来の契約を保つ
    Given <operation> を使う検索の前提が成立している
    When <operation> を行う
    Then <result> となる

    Examples:
      | operation | result |
      | 利用者が割り当てた Ctrl-G | 利用者の処理が優先される |
      | 利用者が割り当てた Ctrl-T | 利用者の処理が優先される |
      | 未割り当ての Ctrl-J | 開始位置から元の入力を変換せずに検索する |
      | 確定後の n と N | 標準設定と元の検索方向に従って再検索する |
      | 入力編集で変換対象外へ移行 | プレビューの一時強調を解除し標準入力の扱いに戻る |
      | 変換に失敗した検索を Enter で確定 | 従来どおり通知して元の入力で検索する |

  @REQ-022
  Scenario: README は標準3項目と開始時固定を説明する
    Given README.md は現行利用者向けの説明である
    When 検索とプレビューの説明を確認する
    Then incsearch と hlsearch と wrapscan の連動と次回検索からの設定反映を説明している
    And 旧設定を利用可能な現行設定として案内していない

  @REQ-023
  Scenario: README は移行手順を含まない
    Given 旧設定からの移行手順は記載しない方針である
    When README.md を確認する
    Then 旧設定の移行手順は存在しない

  @REQ-024
  Scenario: 過去の変更履歴は残す
    Given CHANGELOG.md にリリース済みの変更履歴がある
    When 本変更の文書差分を確認する
    Then リリース済みの記載は変更されていない

  @REQ-025
  Scenario: Unreleased に廃止と連動を記載する
    Given CHANGELOG.md に Unreleased がある
    When Unreleased の内容を確認する
    Then 旧設定の3変数の廃止と標準3項目への連動が記載されている

  @REQ-026
  Scenario: 試験は新しい設定契約を検証する
    Given 旧変数の false 初期化と標準設定からの独立性を期待する既存試験がある
    When 更新後の試験の前提と期待値を確認する
    Then 旧前提は標準設定への連動と旧変数の無視を検証する内容に置き換わっている
