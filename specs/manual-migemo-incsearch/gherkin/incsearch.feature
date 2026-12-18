Feature: Migemo の一致を確定前に選択する

  @REQ-001 @REQ-002 @REQ-003
  Scenario: 専用設定は未指定ならすべて無効
    Given I と H と W が未指定である
    When プラグインを読み込む
    Then I と H と W の実効値はそれぞれ false である

  @REQ-004 @REQ-005 @REQ-007
  Scenario Outline: 専用プレビューは標準 incsearch に依存しない
    Given I が true で標準 incsearch が <StdI> である
    And 回数指定がなく Eligible な Original の Converted がバッファ内の「東京」に一致する
    When Original を入力する
    Then Active になり「東京」の一致先頭に実カーソルが移る
    And 標準設定の値は開始前と同じである
    Examples:
      | StdI  |
      | true  |
      | false |

  @REQ-006
  Scenario Outline: 専用 incsearch が無効なら従来の検索を維持する
    Given I が false で H が <H> で W が <W> である
    When Eligible な Original を入力して検索を確定する
    Then 入力中のプレビューと確定結果は同じ標準設定での従来動作と同じである
    Examples:
      | H     | W     |
      | false | false |
      | false | true  |
      | true  | false |
      | true  | true  |

  @REQ-008 @REQ-016
  Scenario: プレビューと確定は同じ変換式を使い入力欄は原文を保つ
    Given I が true で同じ Original の確定に使う Converted が既知である
    When Eligible な Original を入力する
    Then プレビューの一致集合はその Converted を現在のバッファへ適用した一致集合と同じである
    And 検索欄は Original のままである

  @REQ-009 @REQ-010 @REQ-011 @REQ-012
  Scenario Outline: 初回はバッファ全体から検索方向の最寄りを選ぶ
    Given I が true で W が false である
    And origin は (10,5) で matches は (1,1) と (10,2) と (10,9) と (80,1) である
    And 1 行目と 80 行目は画面外である
    When <direction> で Original を入力する
    Then selected と実カーソルは <target> の一致先頭である
    Examples:
      | direction | target |
      | /         | (10,9) |
      | ?         | (10,2) |

  @REQ-009 @REQ-010 @REQ-011 @REQ-012
  Scenario Outline: 画面外だけに一致しても初回選択できる
    Given I が true で W が false で origin は (10,5) である
    And matches は画面外の (1,1) と (80,1) だけである
    When <direction> で Original を入力する
    Then selected と実カーソルは <target> の一致先頭である
    Examples:
      | direction | target |
      | /         | (80,1) |
      | ?         | (1,1)  |

  @REQ-004 @REQ-005 @REQ-013 @REQ-014 @REQ-015
  Scenario Outline: 選択中と他の一致の一時強調を専用設定で分ける
    Given Active で selected は (2,1) で他の一致は (4,1) である
    And H が <H> で標準 hlsearch が <StdH> である
    When プレビューが描画される
    Then selected は一時強調される
    And 他の一致への一時強調は <others> である
    And 一時強調する他の一致の色は selected と異なる
    And 標準 hlsearch の値は開始前と同じである
    Examples:
      | H     | StdH  | others |
      | true  | false | ある   |
      | false | true  | ない   |

  @REQ-017 @REQ-018 @REQ-020 @REQ-023
  Scenario Outline: 候補移動の方向は元の検索方向から独立している
    Given <direction> の Active で W が false である
    And matches は (2,1) と (2,5) と (4,1) で selected は (2,5) である
    When <key> で候補を移動する
    Then selected と実カーソルは <target> である
    Examples:
      | direction | key    | target |
      | /         | Ctrl-G | (4,1)  |
      | ?         | Ctrl-G | (4,1)  |
      | /         | Ctrl-T | (2,1)  |
      | ?         | Ctrl-T | (2,1)  |

  @REQ-019
  Scenario Outline: 編集は途中の移動先ではなく開始位置から再選択する
    Given <direction> の Active で origin は (3,1) である
    And キー移動後の selected は <moved> である
    And 変更後の Original の matches は (1,1) と (2,1) と (4,1) と (5,1) である
    When Original を変更する
    Then selected と実カーソルは <reset> である
    Examples:
      | direction | moved | reset |
      | /         | (5,1) | (4,1) |
      | ?         | (1,1) | (2,1) |

  @REQ-020 @REQ-021 @REQ-022
  Scenario Outline: 基準位置だけの一致を折り返しなしでは選ばない
    Given I が true で W が <W> で origin にだけ一致がある
    When Original を入力する
    Then selected は <selected> で実カーソルは origin のままである
    Examples:
      | W     | selected |
      | false | 未選択   |
      | true  | origin   |

  @REQ-005 @REQ-021 @REQ-023
  Scenario Outline: 候補移動の折り返しは専用 wrapscan だけに従う
    Given Active で matches は (1,1) と (5,1) で selected は <edge> である
    And W が <W> で標準 wrapscan が <StdW> である
    When <key> で候補を移動する
    Then selected と実カーソルは <target> である
    Examples:
      | edge  | W     | StdW  | key    | target |
      | (5,1) | false | true  | Ctrl-G | (5,1)  |
      | (5,1) | true  | false | Ctrl-G | (1,1)  |
      | (1,1) | false | true  | Ctrl-T | (1,1)  |
      | (1,1) | true  | false | Ctrl-T | (5,1)  |

  @REQ-024
  Scenario Outline: 未選択でも逆側の候補をキーで選べる
    Given <direction> の Active で W が false で origin は (3,1) である
    And matches は <only> だけで selected は未選択である
    When <key> で候補を移動する
    Then selected と実カーソルは <only> である
    Examples:
      | direction | only  | key    |
      | /         | (1,1) | Ctrl-T |
      | ?         | (5,1) | Ctrl-G |

  @REQ-025 @REQ-026 @REQ-027
  Scenario: 一致ゼロへの編集は開始位置へ戻して一時表示を消す
    Given Active で origin と異なる一致を選択している
    And H が true で他の一致にも一時強調がある
    When matches が空になる Original に変更する
    Then 実カーソルは origin で selected は未選択である
    And selectedHL と othersHL はない

  @REQ-028 @REQ-030 @REQ-031 @REQ-032 @REQ-036
  Scenario: Enter は選択中の一致をそのまま確定する
    Given Active で次の一致もある位置を selected としている
    When Enter で確定する
    Then 実カーソルは確定直前の selected の位置である
    And 検索履歴と @/ は Converted である
    And 確定結果には Original が表示される
    And 専用プレビューの一時状態は解除される

  @REQ-029 @REQ-030 @REQ-031 @REQ-032 @REQ-036
  Scenario: 未選択の Enter は標準設定で折り返さない
    Given Active で W が false で標準 wrapscan が true である
    And 元の検索方向の反対側にだけ一致があり selected は未選択である
    When Enter で確定する
    Then 実カーソルは確定直前の位置で検索失敗が示される
    And 検索履歴と @/ は Converted である
    And 確定結果には Original が表示される
    And 専用プレビューの一時状態は解除される

  @REQ-033 @REQ-034 @REQ-035 @REQ-036
  Scenario: 取消は位置と表示範囲を復元して確定しない
    Given Active で画面外の一致へ移動して originView と異なる表示範囲になっている
    When cancel する
    Then 実カーソルは origin で表示範囲は originView である
    And 検索は確定されない
    And 専用プレビューの一時状態は解除される

  @REQ-037 @REQ-038
  Scenario Outline: 確定後は元の検索方向と標準設定に戻る
    Given <direction> の Active で専用 H と W が標準設定と相反している
    And Ctrl-G または Ctrl-T で初回と異なる一致を選択して確定している
    When <key> で検索を繰り返す
    Then 移動先は同じ Converted と元の検索方向と標準設定による従来検索の移動先である
    And 確定後の強調は標準 hlsearch に従う
    Examples:
      | direction | key |
      | /         | n   |
      | /         | N   |
      | ?         | n   |
      | ?         | N   |

  @REQ-039
  Scenario Outline: 既存マッピングの定義と効果を保持する
    Given コマンドラインの <key> に既存マッピングがある
    When そのキーを含む対象検索を行う
    Then 既存マッピングの定義と実行効果は変更されない
    Examples:
      | key    |
      | Enter  |
      | Ctrl-G |
      | Ctrl-T |
      | Ctrl-J |

  @REQ-040
  Scenario Outline: 未割り当てキーの専用動作は Active に限る
    Given Ctrl-G と Ctrl-T は未割り当てで <phase> にいる
    When Ctrl-G または Ctrl-T を入力する
    Then キーの効果は <effect> である
    Examples:
      | phase  | effect                 |
      | Active | 本仕様の候補移動       |
      | Native | 同条件の従来のキー動作 |
      | Input  | 同条件の従来のキー動作 |

  @REQ-041 @REQ-036
  Scenario: Ctrl-J はプレビュー位置ではなく開始位置から原文検索する
    Given Active で origin と異なる位置を selected としている
    And Ctrl-J は未割り当てで Original の一致は Migemo 候補とは異なる位置にある
    When Ctrl-J で未変換検索を確定する
    Then 移動先は origin から Original を標準検索した位置である
    And @/ は Original で専用プレビューの一時状態は解除される

  @REQ-042 @REQ-043 @REQ-044
  Scenario Outline: 対象を外れた入力は一時状態を解除して標準動作に戻る
    Given Active で selected と一時強調がある
    When Original を <reason> に変更する
    Then selectedHL と othersHL はなく専用の選択は解除される
    And その入力の動作は同条件の標準動作に戻る
    Examples:
      | reason             |
      | 空入力             |
      | 変換対象外の入力   |
      | 変換に失敗する入力 |

  @REQ-045
  Scenario: 入力中の変換失敗では通知しない
    Given I が true で変換器が検出可能なエラーを返す
    When Eligible な Original を入力する
    Then 入力中の変換失敗通知はない

  @REQ-046 @REQ-047
  Scenario: 確定時の変換失敗では通知して原文検索する
    Given I が true で変換器が検出可能なエラーを返している
    And バッファ内に Original の一致がある
    When Enter で確定する
    Then 変換失敗が従来どおり通知される
    And Original による従来の標準検索が行われる

  @REQ-048 @REQ-007
  Scenario Outline: 回数指定検索は専用プレビューに切り替わらない
    Given I と H と W が true で Eligible な Original に複数の一致がある
    When <direction> を回数 2 で検索する
    Then 入力中と確定後は回数指定検索の従来動作と同じである
    Examples:
      | direction |
      | /         |
      | ?         |
