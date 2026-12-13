// Q10 承認済みの分担: 単一検索文脈の表示分岐・通知条件だけを扱う。
// 対象キーで優先される ExistingMapping がない文脈を前提にする。
// Native は標準処理への委譲。位置・選択・操作範囲・履歴の同値性は
// Gherkin の標準検索比較に残し、このモデルで証明したとは扱わない。
// 長短は独立した有限の入力区分。文字列の幅や描画中の各フレームは計算しない。
module repeat_display {
  // Settings の実効的な通知条件を入力する。
  // 各 bool は同じ設定・検索結果の標準検索が当該通知を表示する場合に true。
  // 生のオプションや件数の計算法は再実装せず、許される入力を過大近似する。
  type NoticeSettings = { Count: bool, Wrap: bool, NotFound: bool }
  type Observation = {
    Valid: bool,
    BeforeOriginal: str,
    BeforeExpanded: str,
    BeforeCurrentPattern: str,
    BeforeSeedDirection: str,
    RepeatKey: str,
    Mode: str,
    Count: int,
    Outcome: str,
    Settings: NoticeSettings,
    Path: str,
    DisplayOriginal: str,
    ActualDirection: str,
    ExpandedShown: bool,
    ExtraInput: bool,
    CountNotice: bool,
    WrapNotice: bool,
    NotFoundNotice: bool,
    NoticeExpanded: bool,
  }
  type State = {
    Original: str,
    Expanded: str,
    CurrentPattern: str,
    SeedDirection: str,
    OriginalLong: bool,
    ExpandedLong: bool,
    Last: Observation,
  }
  var state: State

  pure val noObservation: Observation = {
    Valid: false,
    BeforeOriginal: "", BeforeExpanded: "", BeforeCurrentPattern: "",
    BeforeSeedDirection: "/", RepeatKey: "n", Mode: "ノーマル", Count: 0,
    Outcome: "一致", Settings: { Count: false, Wrap: false, NotFound: false },
    Path: "None", DisplayOriginal: "", ActualDirection: "",
    ExpandedShown: false, ExtraInput: false,
    CountNotice: false, WrapNotice: false, NotFoundNotice: false,
    NoticeExpanded: false,
  }

  pure def confirmed(original: str, expanded: str, seed: str,
    originalLong: bool, expandedLong: bool): State = {
    Original: original, Expanded: expanded, CurrentPattern: expanded,
    SeedDirection: seed, OriginalLong: originalLong, ExpandedLong: expandedLong,
    Last: noObservation,
  }

  pure def matches(s: State): bool = s.CurrentPattern == s.Expanded
  pure def applyPatternChange(s: State, pattern: str): State =
    { ...s, CurrentPattern: pattern, Last: noObservation }
  pure def direction(seed: str, key: str): str =
    if (key == "n") seed else if (seed == "/") "?" else "/"

  // Native の表示フィールドは「専用表示を作らない」を表す。
  // 標準検索自体の表示可否を false にする仕様ではない。
  pure def applyRepeat(s: State, key: str, mode: str, count: int,
    outcome: str, settings: NoticeSettings, path: str): State = {
    ...s,
    Last: {
      Valid: true,
      BeforeOriginal: s.Original,
      BeforeExpanded: s.Expanded,
      BeforeCurrentPattern: s.CurrentPattern,
      BeforeSeedDirection: s.SeedDirection,
      RepeatKey: key, Mode: mode, Count: count, Outcome: outcome, Settings: settings,
      Path: path,
      DisplayOriginal: if (path == "Migemo") s.Original else "",
      ActualDirection: if (path == "Migemo") direction(s.SeedDirection, key) else "",
      ExpandedShown: false,
      ExtraInput: false,
      CountNotice: path == "Migemo" and settings.Count,
      WrapNotice: path == "Migemo" and settings.Wrap,
      NotFoundNotice: path == "Migemo" and settings.NotFound,
      NoticeExpanded: false,
    },
  }

  // 初期状態は / または ? で OriginalA の Migemo 検索を確定した直後。
  action init = {
    nondet seed = Set("/", "?").oneOf()
    nondet originalLong = Set(false, true).oneOf()
    nondet expandedLong = Set(false, true).oneOf()
    state' = confirmed("OriginalA", "ExpandedA", seed, originalLong, expandedLong)
  }

  // REQ-001 REQ-002 REQ-003 REQ-004 REQ-005 REQ-006 REQ-007 REQ-008
  action migemoRepeat(key: str, mode: str, count: int, outcome: str,
    settings: NoticeSettings): bool = all {
    matches(state),
    state' = applyRepeat(state, key, mode, count, outcome, settings, "Migemo"),
  }

  // REQ-015 REQ-016: 直前の検索式が別の式なら通常処理へ委譲する。
  action nativeRepeat(key: str, mode: str, count: int, outcome: str,
    settings: NoticeSettings): bool = all {
    not(matches(state)),
    state' = applyRepeat(state, key, mode, count, outcome, settings, "Native"),
  }

  action repeat = {
    nondet key = Set("n", "N").oneOf()
    nondet mode = Set("ノーマル", "ビジュアル", "オペレータ待機").oneOf()
    nondet count = Set(0, 3).oneOf()
    nondet outcome = Set("一致", "折り返し", "該当なし").oneOf()
    nondet countEnabled = Set(false, true).oneOf()
    nondet wrapEnabled = Set(false, true).oneOf()
    nondet notFoundEnabled = Set(false, true).oneOf()
    val settings = { Count: countEnabled, Wrap: wrapEnabled, NotFound: notFoundEnabled }
    any {
      migemoRepeat(key, mode, count, outcome, settings),
      nativeRepeat(key, mode, count, outcome, settings),
    }
  }

  // 通常検索の確定と検索レジスタの直接変更を、別の式への変更に抽象化する。
  action changePattern = {
    nondet pattern = Set("NativePattern", "ExpandedA", "ExpandedB").oneOf()
    all {
      pattern != state.Expanded,
      state' = applyPatternChange(state, pattern),
    }
  }

  // REQ-003: 後続の確定は、その検索の Original と Expanded を基準にする。
  // 確定処理の内部は対象外。完了後の文脈を置き換える操作として表す。
  action confirmMigemo = {
    nondet original = Set("OriginalA", "OriginalB").oneOf()
    nondet seed = Set("/", "?").oneOf()
    nondet originalLong = Set(false, true).oneOf()
    nondet expandedLong = Set(false, true).oneOf()
    state' = confirmed(original,
      if (original == "OriginalA") "ExpandedA" else "ExpandedB",
      seed, originalLong, expandedLong)
  }

  action step = any { repeat, changePattern, confirmMigemo }

  // matches(state) ガードとは別に、記録した操作前条件から期待値を判定する。
  val matchedBefore = state.Last.Valid and
    state.Last.BeforeCurrentPattern == state.Last.BeforeExpanded

  // REQ-001: 操作前に一致していた再検索では展開式を露出させない。
  val req001 = matchedBefore implies not(state.Last.ExpandedShown)

  // REQ-002: 表示の期待方向を遷移の direction 関数から独立に列挙する。
  val req002 = matchedBefore implies
    all {
      (state.Last.BeforeSeedDirection == "/" and state.Last.RepeatKey == "n") implies
        state.Last.ActualDirection == "/",
      (state.Last.BeforeSeedDirection == "/" and state.Last.RepeatKey == "N") implies
        state.Last.ActualDirection == "?",
      (state.Last.BeforeSeedDirection == "?" and state.Last.RepeatKey == "n") implies
        state.Last.ActualDirection == "?",
      (state.Last.BeforeSeedDirection == "?" and state.Last.RepeatKey == "N") implies
        state.Last.ActualDirection == "/",
    }

  // REQ-003
  val req003 = matchedBefore implies
    state.Last.DisplayOriginal == state.Last.BeforeOriginal

  // REQ-004
  val req004 = matchedBefore implies
    not(state.Last.ExtraInput)

  // REQ-005: 標準検索の検索件数の実効的な通知条件を保持する。
  val req005 = matchedBefore implies
    state.Last.CountNotice == state.Last.Settings.Count

  // REQ-006
  val req006 = matchedBefore implies
    state.Last.WrapNotice == state.Last.Settings.Wrap

  // REQ-007
  val req007 = matchedBefore implies
    state.Last.NotFoundNotice == state.Last.Settings.NotFound

  // REQ-008
  val req008 = matchedBefore implies
    not(state.Last.NoticeExpanded)

  // REQ-015: 操作前に別の式なら専用経路を選ばない。
  val req015 = (state.Last.Valid and
    state.Last.BeforeCurrentPattern != state.Last.BeforeExpanded) implies
      state.Last.Path == "Native"

  // REQ-016: 操作前に別の式なら古い入力による専用表示を作らない。
  val req016 = (state.Last.Valid and
    state.Last.BeforeCurrentPattern != state.Last.BeforeExpanded) implies
      state.Last.DisplayOriginal == ""

  val displayContract = all {
    req001, req002, req003, req004, req005, req006, req007, req008,
    req015, req016,
  }

  val matchedRepeatSeen = state.Last.Valid and state.Last.Path == "Migemo"
  val nativeRepeatSeen = state.Last.Valid and state.Last.Path == "Native"
  val changedPatternSeen = state.CurrentPattern != state.Expanded
  val newOriginalSeen = state.Original == "OriginalB"
  val replacementRepeatSeen = matchedRepeatSeen and state.Last.BeforeOriginal == "OriginalB"
  val longOriginalSeen = matchedRepeatSeen and state.OriginalLong
  val longExpandedSeen = matchedRepeatSeen and state.ExpandedLong
  val countNoticeSeen = matchedRepeatSeen and state.Last.CountNotice
  val wrapNoticeSeen = matchedRepeatSeen and state.Last.WrapNotice
  val notFoundNoticeSeen = matchedRepeatSeen and state.Last.NotFoundNotice
}
