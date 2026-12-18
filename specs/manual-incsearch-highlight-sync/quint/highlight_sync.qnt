module highlight_sync {
  // 観測境界ごとの要求モデル。実装の描画イベントや変換器は再実装しない。
  // セル番号は日本語の表示範囲の識別子でありバイト位置ではない。
  type Query = MatchA | MatchB | NoMatch | Excluded
  type Edit = Add | Delete | Replace
  type Frame = { selected: Set[int], other: Set[int] }
  type State = {
    query: Query,
    previous: Query,
    direction: str,
    highlight: bool,
    searchWindow: str,
    frames: str -> Frame,
    nativeVisible: bool,
    redrawWindows: Set[str],
    forcedWhole: bool,
    extraConversions: int,
    extraSearches: int,
    newTimers: int,
    newDelays: int,
    lastEdit: Edit,
    edited: bool
  }

  pure val windows = Set("w1", "w2")
  pure val plain: Frame = { selected: Set(), other: Set() }
  pure def matches(query: Query): Set[int] = match query {
    | MatchA => Set(1, 2)
    | MatchB => Set(2, 3)
    | NoMatch => Set()
    | Excluded => Set()
  }
  pure def selected(query: Query, direction: str): Set[int] =
    if (query == MatchA) {
      if (direction == "/") Set(1) else Set(2)
    } else if (query == MatchB) {
      if (direction == "/") Set(2) else Set(3)
    } else Set()
  pure def frame(query: Query, direction: str, highlight: bool): Frame = {
    selected: selected(query, direction),
    other: if (highlight) matches(query).exclude(selected(query, direction)) else Set()
  }

  var s: State

  action init = {
    nondet direction = Set("/", "?").oneOf()
    nondet highlight = Set(false, true).oneOf()
    nondet searchWindow = windows.oneOf()
    s' = {
      query: MatchA, previous: MatchA, direction: direction,
      highlight: highlight, searchWindow: searchWindow,
      frames: windows.mapBy(w =>
        if (w == searchWindow) frame(MatchA, direction, highlight) else plain),
      nativeVisible: true, redrawWindows: Set(), forcedWhole: false,
      extraConversions: 0, extraSearches: 0, newTimers: 0, newDelays: 0,
      lastEdit: Add, edited: false
    }
  }

  pure def updated(before: State, query: Query, edit: Edit, request: bool): State = {
    ...before,
    query: query,
    previous: before.query,
    frames: before.frames.set(before.searchWindow,
      frame(query, before.direction, before.highlight)),
    redrawWindows: if (request) Set(before.searchWindow) else Set(),
    forcedWhole: false,
    extraConversions: 0,
    extraSearches: 0,
    newTimers: 0,
    newDelays: 0,
    lastEdit: edit,
    edited: true
  }

  // REQ-001 REQ-002 REQ-003 REQ-004 REQ-005 REQ-012 REQ-013 REQ-014 REQ-015 REQ-016 REQ-017
  // 1遷移は編集を処理した画面更新の観測境界まで。待機キーを遷移に置かない。
  action edit(query: Query, kind: Edit, request: bool): bool =
    s' = updated(s, query, kind, request)

  action step = {
    nondet query = Set(MatchA, MatchB, NoMatch, Excluded).oneOf()
    nondet kind = Set(Add, Delete, Replace).oneOf()
    nondet request = Set(false, true).oneOf()
    edit(query, kind, request)
  }

  // REQ-001: 選択色が現在の入力に一致する。
  val selectedCurrent =
    s.frames.get(s.searchWindow).selected == selected(s.query, s.direction)
  // REQ-002: 他の一致は H に従い、選択色と区別する。
  val otherCurrent = all {
    s.frames.get(s.searchWindow).other ==
      (if (s.highlight) matches(s.query).exclude(selected(s.query, s.direction)) else Set()),
    s.frames.get(s.searchWindow).selected.intersect(s.frames.get(s.searchWindow).other) == Set()
  }
  // REQ-003: 古い入力クラスにかかわらず一致ゼロでは専用色が残らない。
  val noStaleNoMatch = s.query == NoMatch implies s.frames.get(s.searchWindow) == plain
  // REQ-004: 対象外では専用色が残らない。
  val noStaleExcluded = s.query == Excluded implies s.frames.get(s.searchWindow) == plain
  // REQ-005: 標準表示を専用表示の解除で抑止しない。
  val nativeUnobstructed = s.query == Excluded implies s.nativeVisible
  // REQ-012: 2窓を区別する。追加要求が不要な実装も許容する。
  val localRedraw = all {
    s.redrawWindows.subseteq(Set(s.searchWindow)),
    windows.filter(w => w != s.searchWindow).forall(w => s.frames.get(w) == plain)
  }
  // REQ-013: 全画面の強制再描画を導入しない。
  val noForcedWhole = not(s.forcedWhole)
  // REQ-014: 既存の必要処理の総数ではなく、本修正による追加分。
  val noExtraConversion = s.extraConversions == 0
  // REQ-015: 既存の必要処理の総数ではなく、本修正による追加分。
  val noExtraSearch = s.extraSearches == 0
  // REQ-016: 新たなタイマーを導入しない。
  val noNewTimer = s.newTimers == 0
  // REQ-017: 既存の調停処理を新たな遅延処理と同一視しない。
  val noNewDelay = s.newDelays == 0

  val allRequirements = all {
    selectedCurrent, otherCurrent, noStaleNoMatch, noStaleExcluded,
    nativeUnobstructed, localRedraw, noForcedWhole,
    noExtraConversion, noExtraSearch, noNewTimer, noNewDelay
  }

  val added = s.edited and s.lastEdit == Add
  val deleted = s.edited and s.lastEdit == Delete
  val replaced = s.edited and s.lastEdit == Replace
  val changedMatches = s.edited and s.previous == MatchA and s.query == MatchB
  val clearedNoMatch = s.edited and s.previous == MatchA and s.query == NoMatch
  val clearedExcluded = s.edited and s.previous == MatchA and s.query == Excluded
  val reactivated = s.edited and s.previous == Excluded and s.query == MatchB
}
