// 変換成功後の単一検索を扱う。実装方式・実時間・辞書処理はモデル化しない。
// Confirming と Searching は観測可能な中間 Frame を表す抽象段階である。
// Size は描画長の同値類であり、入力長や実装上の長さ制限ではない。
module search_confirmation {
  type State = {
    Phase: str,
    Direction: str,
    Entry: str,
    Original: str,
    Converted: str,
    Outcome: str,
    Size: str,
    DisplayKind: str,
    DisplayDirection: str,
    DisplayOriginal: str,
    NoMatchShown: bool,
    Exposed: bool,
    Wait: str,
    ExtraInputs: int,
    Position: int,
    SearchHistory: str,
    SearchRegister: str,
    Stage: int,
  }

  var state: State

  action init = {
    nondet direction = Set("/", "?").oneOf()
    nondet entry = Set("StandardEnter", "PublicPlugEnter").oneOf()
    nondet original = Set("n", "a", "ka", "toukyou").oneOf()
    nondet outcome = Set("Match", "NoMatch").oneOf()
    nondet extent = Set("Oversized", "WithinScreen").oneOf()
    state' = {
      Phase: "Input",
      Direction: direction,
      Entry: entry,
      Original: original,
      Converted: "ConvertedToken",
      Outcome: outcome,
      Size: extent,
      DisplayKind: "OriginalDisplay",
      DisplayDirection: direction,
      DisplayOriginal: original,
      NoMatchShown: false,
      Exposed: false,
      Wait: "None",
      ExtraInputs: 0,
      Position: 3,
      SearchHistory: "Previous",
      SearchRegister: "Previous",
      Stage: 0,
    }
  }

  // REQ-001: 確定操作の開始 Frame に Converted を露出させない。
  // REQ-002: 開始時に Converted に起因する待ちを発生させない。
  // REQ-003: Entry は一つの確定操作であり、追加操作を数えない。
  action beginConfirmation = {
    nondet blank = Set(false, true).oneOf()
    all {
      state.Phase == "Input",
      state' = {
        ...state,
        Phase: "Confirming",
        DisplayKind: if (blank) "Empty" else "OriginalDisplay",
        DisplayDirection: if (blank) "" else state.Direction,
        DisplayOriginal: if (blank) "" else state.Original,
        Stage: 1,
      },
    }
  }

  // REQ-001: 処理中の Frame も非露出とする。
  // REQ-002: 画面を超える式も待ちを発生させない。
  // REQ-003: Confirming から内部処理だけで Searching に進む。
  action search = {
    nondet blank = Set(false, true).oneOf()
    all {
      state.Phase == "Confirming",
      state' = {
        ...state,
        Phase: "Searching",
        DisplayKind: if (blank) "Empty" else "OriginalDisplay",
        DisplayDirection: if (blank) "" else state.Direction,
        DisplayOriginal: if (blank) "" else state.Original,
        Stage: state.Stage + 1,
      },
    }
  }

  pure def candidatePosition(direction: str): int =
    if (direction == "/") 5 else 1

  pure def completed(s: State): State = {
    ...s,
    Phase: "Confirmed",
    DisplayKind: if (s.Outcome == "Match") "OriginalDisplay" else "NoMatchDisplay",
    DisplayDirection: s.Direction,
    DisplayOriginal: s.Original,
    NoMatchShown: s.Outcome == "NoMatch",
    Position: if (s.Outcome == "Match") candidatePosition(s.Direction) else s.Position,
    SearchHistory: s.Converted,
    SearchRegister: s.Converted,
    Stage: s.Stage + 1,
  }

  // REQ-003: Searching から追加入力なしで完了する。
  // REQ-004: Match では Direction の候補へ移動する。
  // REQ-005: Match の直後は OriginalDisplay とする。
  // REQ-006: NoMatch の直後は NoMatchDisplay とする。
  // REQ-009: 検索履歴に Converted を保存する。
  // REQ-010: 検索レジスタに Converted を保存する。
  action finish = all {
    state.Phase == "Searching",
    state' = completed(state),
  }

  // 検査区間の完了後に画面を観察し続けるための停留。
  // Confirmed は実際のエディタの終端ではなく、次の利用者操作は範囲外。
  action observeConfirmed = all {
    state.Phase == "Confirmed",
    state' = state,
  }

  action step = any { beginConfirmation, search, finish, observeConfirmed }

  // REQ-001: 中間 Frame も含め、Converted の露出を禁止する。
  val noExposure = not(state.Exposed) and state.DisplayKind != "Converted"

  // REQ-002: 対象は Converted に起因する MoreWait と EnterWait。
  val noInputWait = state.Wait != "MoreWait" and state.Wait != "EnterWait"

  // REQ-003: 確定開始後も追加入力を必要としない。
  val noExtraInput = state.ExtraInputs == 0

  // REQ-003: Stage は検査用の抽象段階であり、実時間の上限ではない。
  val progressStages = and {
    (state.Phase == "Input") == (state.Stage == 0),
    (state.Phase == "Confirming") == (state.Stage == 1),
    (state.Phase == "Searching") == (state.Stage == 2),
    (state.Phase == "Confirmed") == (state.Stage == 3),
  }

  // REQ-003: 確定操作開始後、内部処理が実行され続ければ結果へ到達する。
  // TLA+ の暗黙の停留に対して内部処理の弱い公平性を仮定する。
  // 利用者の追加操作の公平性は仮定しない。OS 停止・プロセス停止は範囲外。
  temporal eventualCompletion =
    (search.weakFair(Set(state)) and finish.weakFair(Set(state))) implies
      always((state.Phase == "Confirming" or state.Phase == "Searching") implies
        eventually(state.Phase == "Confirmed"))

  // REQ-004: candidatePosition の再利用ではなく、方向別の期待位置と比較する。
  val correctCandidate =
    (state.Phase == "Confirmed" and state.Outcome == "Match") implies
      ((state.Direction == "/" and state.Position == 5) or
       (state.Direction == "?" and state.Position == 1))

  // REQ-005: 一致時に元入力と方向が確認できる。
  val matchDisplay =
    (state.Phase == "Confirmed" and state.Outcome == "Match") implies and {
      state.DisplayKind == "OriginalDisplay",
      state.DisplayDirection == state.Direction,
      state.DisplayOriginal == state.Original,
      not(state.NoMatchShown),
      not(state.Exposed),
    }

  // REQ-006: 文言を固定せず、必要な 3 情報を確認できる。
  val noMatchDisplay =
    (state.Phase == "Confirmed" and state.Outcome == "NoMatch") implies and {
      state.DisplayKind == "NoMatchDisplay",
      state.DisplayDirection == state.Direction,
      state.DisplayOriginal == state.Original,
      state.NoMatchShown,
      not(state.Exposed),
    }

  // REQ-009: 両結果で履歴に展開式を保存する。
  val historySaved =
    state.Phase == "Confirmed" implies state.SearchHistory == state.Converted

  // REQ-010: 両結果でレジスタに展開式を保存する。
  val registerSaved =
    state.Phase == "Confirmed" implies state.SearchRegister == state.Converted

  val confirmationContract = and {
    noExposure, noInputWait, noExtraInput, progressStages,
    correctCandidate, matchDisplay, noMatchDisplay, historySaved, registerSaved,
  }

  val reachedConfirming = state.Phase == "Confirming"
  val reachedSearching = state.Phase == "Searching"
  val reachedConfirmed = state.Phase == "Confirmed"
  val reachedMatch = reachedConfirmed and state.Outcome == "Match"
  val reachedNoMatch = reachedConfirmed and state.Outcome == "NoMatch"
}
