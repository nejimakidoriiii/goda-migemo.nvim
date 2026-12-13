Feature: 再検索の意味と利用者の設定を維持する
  標準検索との比較は、同じ初期状態・設定で Expanded を使って行う。
  表示以外の比較は移動先、該当するモードの範囲、検索方向の状態、検索レジスタ、検索履歴を含む。
  変更前との比較の基準は HEAD e7e9c25594ba6c36d15b1a1094aa39f9e518a2ba とする。

  @REQ-009 @REQ-012 @REQ-013 @REQ-014
  Scenario Outline: ノーマルモードの再検索結果は標準検索と一致する
    Given SeedDirection "<seed>" で Migemo 検索が確定し CurrentPattern は Expanded と一致する
    And Mode はノーマルで一致箇所が回数指定に足りるだけあり優先される ExistingMapping はない
    When Count "<count>" の RepeatKey "<key>" で再検索する
    Then 移動先は標準検索と一致する
    And 検索方向の状態、検索レジスタ、検索履歴は標準検索と一致する

    Examples:
      | seed | count | key |
      | /    | なし  | n   |
      | /    | 3     | n   |
      | /    | なし  | N   |
      | /    | 3     | N   |
      | ?    | なし  | n   |
      | ?    | 3     | n   |
      | ?    | なし  | N   |
      | ?    | 3     | N   |

  @REQ-009 @REQ-010 @REQ-012 @REQ-013 @REQ-014
  Scenario Outline: ビジュアルモードの再検索結果と選択範囲は標準検索と一致する
    Given SeedDirection "<seed>" で Migemo 検索が確定し CurrentPattern は Expanded と一致する
    And Mode はビジュアルで一致箇所が回数指定に足りるだけあり優先される ExistingMapping はない
    When Count "<count>" の RepeatKey "<key>" で再検索する
    Then 移動先と選択範囲は標準検索と一致する
    And 検索方向の状態、検索レジスタ、検索履歴は標準検索と一致する

    Examples:
      | seed | count | key |
      | /    | なし  | n   |
      | /    | 3     | n   |
      | /    | なし  | N   |
      | /    | 3     | N   |
      | ?    | なし  | n   |
      | ?    | 3     | n   |
      | ?    | なし  | N   |
      | ?    | 3     | N   |

  @REQ-009 @REQ-011 @REQ-012 @REQ-013 @REQ-014
  Scenario Outline: オペレータ待機の再検索結果と操作の適用範囲は標準検索と一致する
    Given SeedDirection "<seed>" で Migemo 検索が確定し CurrentPattern は Expanded と一致する
    And Mode はオペレータ待機で一致箇所が回数指定に足りるだけあり優先される ExistingMapping はない
    When Count "<count>" の RepeatKey "<key>" をオペレータの移動として使う
    Then 移動先と操作の適用範囲は標準検索と一致する
    And 検索方向の状態、検索レジスタ、検索履歴は標準検索と一致する

    Examples:
      | seed | count | key |
      | /    | なし  | n   |
      | /    | 3     | n   |
      | /    | なし  | N   |
      | /    | 3     | N   |
      | ?    | なし  | n   |
      | ?    | 3     | n   |
      | ?    | なし  | N   |
      | ?    | 3     | N   |

  @REQ-009 @REQ-010 @REQ-011 @REQ-012 @REQ-013 @REQ-014
  Scenario Outline: 折り返しと該当なしでも表示以外の標準動作を維持する
    Given CurrentPattern が Expanded と一致する Migemo 検索が確定済みである
    And Mode は "<mode>" で標準検索の結果は "<outcome>" になる
    And 同じ Settings と回数指定を使い優先される ExistingMapping はない
    When RepeatKey "<key>" で再検索する
    Then 移動先と該当するモードの選択範囲または操作の適用範囲は標準検索と一致する
    And 検索方向の状態、検索レジスタ、検索履歴は標準検索と一致する

    Examples:
      | mode             | outcome  | key |
      | ノーマル         | 折り返し | n   |
      | ノーマル         | 該当なし | N   |
      | ビジュアル       | 折り返し | N   |
      | ビジュアル       | 該当なし | n   |
      | オペレータ待機   | 折り返し | n   |
      | オペレータ待機   | 該当なし | N   |

  @REQ-015 @REQ-016
  Scenario Outline: 別の式へ切り替えた後は古い元入力を使わず通常検索する
    Given Original が toukyou の Migemo 検索が確定済みである
    And "<change>" によって CurrentPattern が直近の Expanded と別の式になっている
    When RepeatKey "<key>" で再検索する
    Then 別の式による通常検索と同じ動作になる
    And 古い Original の toukyou は再検索の表示に使われない

    Examples:
      | change               | key |
      | 通常検索の確定       | n   |
      | 通常検索の確定       | N   |
      | 検索レジスタの変更   | n   |
      | 検索レジスタの変更   | N   |

  @REQ-017
  Scenario Outline: 既存の再検索マッピングが優先される
    Given Mode "<mode>" の RepeatKey "<key>" に利用者の ExistingMapping がある
    And プラグインの読み込み前後でその定義を比較できる
    When そのキーを使用する
    Then ExistingMapping の定義と実行結果は変わらない
    And そのキーではプラグインによる展開式の表示抑制を要求しない

    Examples:
      | mode             | key |
      | ノーマル         | n   |
      | ノーマル         | N   |
      | ビジュアル       | n   |
      | ビジュアル       | N   |
      | オペレータ待機   | n   |
      | オペレータ待機   | N   |

  @REQ-018 @REQ-020
  Scenario Outline: 再検索の前後で既存の検索条件と通知設定を保持する
    Given 利用者の Settings が "<settings>" で Migemo 検索が確定済みである
    When RepeatKey "<key>" で再検索する
    Then 利用者の Settings の値は変更されない
    And 検索条件に従う検索結果は変更前と同じである

    Examples:
      | settings                             | key |
      | マジック有効で大文字小文字を区別する   | n   |
      | マジック無効で大文字小文字を区別しない | N   |
      | 折り返し有効で通知を表示する           | N   |
      | 折り返し無効で通知を抑制する           | n   |

  @REQ-019 @REQ-020 @REQ-021
  Scenario Outline: 検索確定の既存動作は変更しない
    Given 変更前と同じ辞書、Settings、入力、モード、回数指定の検索開始状態がある
    When "<seed>" の入力を確定する
    Then 変換結果と検索条件に従う検索結果は変更前と一致する
    And 確定時の表示、表示のための待ち状態、検索方向、検索レジスタ、検索履歴は変更前と一致する

    Examples:
      | seed |
      | /    |
      | ?    |

  @REQ-022
  Scenario Outline: ジャンプの既存動作は変更しない
    Given 変更前と同じ入力、Settings、画面内容、モードのジャンプ開始状態がある
    When "<operation>" のジャンプ操作を行う
    Then 候補、表示、移動結果、検索レジスタ、検索履歴は変更前と一致する

    Examples:
      | operation          |
      | 入力からの候補選択 |
      | 前回入力での再実行 |
      | キャンセル         |
