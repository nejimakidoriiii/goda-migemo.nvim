module preview_observer {
  import preview.* from "./preview"
  var before: State
  action observeInit = all {
    init,
    before' = {
      phase: "Input", origin: 0, cursor: 0, selected: -1,
      matches: Set(), direction: 1, wrap: false, hl: false, cpoC: false,
      selectedHL: windows.mapBy(_ => Set()), othersHL: windows.mapBy(_ => Set()),
      foreignHL: windows.mapBy(w => Set(90 + w)), startWindow: 1, alive: windows,
      originView: 0, view: 0, event: "start", result: "", history: "prior", register: "prior",
    },
  }
  action observeStep = all { step, before' = state }

  // REQ-009 REQ-010 REQ-011 REQ-017 REQ-018 REQ-020 REQ-021 REQ-022 REQ-023 REQ-024
  // 生成側の closest を使わず、候補全部との順序比較で期待値を定義する。
  pure def nearestExpected(ms: Set[int], base: int, dir: int, wrap: bool, target: int): bool = {
    val ahead = ms.filter(p => if (dir == 1) p > base else p < base)
    if (ahead != Set())
      target.in(ahead) and ahead.forall(p => if (dir == 1) target <= p else target >= p)
    else if (wrap and ms != Set())
      target.in(ms) and ms.forall(p => if (dir == 1) target <= p else target >= p)
    else target == -1
  }
  // REQ-007 REQ-010 REQ-011 REQ-012 REQ-019 REQ-020 REQ-021 REQ-022 REQ-025 REQ-026 REQ-027
  val inputEditExpected = state.event.in(Set("input", "edit")) implies all {
    if (state.event == "input") before.phase.in(Set("Input", "Native")) else before.phase == "Active",
    state.phase == "Active", state.origin == before.origin, state.direction == before.direction,
    nearestExpected(state.matches, before.origin, before.direction, before.wrap, state.selected),
    state.cursor == (if (state.selected == -1) before.origin else state.selected),
  }
  // REQ-017 REQ-018 REQ-020 REQ-021 REQ-023 REQ-024 REQ-040
  val moveExpected = state.event.in(Set("moveG", "moveT")) implies {
    val base = if (before.selected == -1) before.origin else before.selected
    val dir = if (state.event == "moveG") 1 else -1
    val destination = before.matches.exists(p => if (dir == 1) p > base else p < base)
      or (before.wrap and before.matches != Set())
    all {
      before.phase == "Active", state.phase == "Active",
      state.direction == before.direction, state.matches == before.matches,
      if (destination)
        nearestExpected(before.matches, base, dir, before.wrap, state.selected)
          and state.cursor == state.selected
      else state.selected == before.selected and state.cursor == before.cursor,
    }
  }
  // REQ-028 REQ-029 REQ-030 REQ-031 REQ-036
  val confirmExpected = state.event == "confirm" implies all {
    before.phase == "Active", state.phase == "Confirmed",
    state.cursor == before.cursor, state.direction == before.direction,
    state.result == (if (before.selected == -1) "notFound" else "success"),
    state.history == "Converted", state.register == "Converted",
  }
  // REQ-033 REQ-034 REQ-035 REQ-036
  val cancelExpected = state.event == "cancel" implies all {
    before.phase.in(Set("Input", "Active", "Native")), state.phase == "Cancelled",
    state.cursor == before.origin, state.view == before.originView, state.result == "",
    state.history == before.history, state.register == before.register,
  }
  // REQ-007 REQ-042 REQ-043 REQ-044 REQ-056 REQ-060 REQ-061
  val lifecycleExpected = all {
    state.event.in(Set("empty", "excluded", "failure")) implies
      before.phase.in(Set("Input", "Active")) and state.phase == "Native",
    state.event == "close" implies state.phase == "Closed" and not(state.startWindow.in(state.alive)),
    state.event != "start" implies state.foreignHL == before.foreignHL,
  }
  // REQ-057: 専用検索はネイティブの候補を消費する。一般の正規表現処理は対象外。
  val overlapWithoutC = state.event.in(Set("input", "edit")) and
    not(state.cpoC) and state.matches == Set(1, 3)
  // REQ-057
  val overlapWithC = state.event.in(Set("input", "edit")) and
    state.cpoC and state.matches == Set(1)

  // REQ-007 REQ-009 REQ-010 REQ-011 REQ-012 REQ-013 REQ-014 REQ-015
  // REQ-017 REQ-018 REQ-019 REQ-020 REQ-021 REQ-022 REQ-023 REQ-024
  // REQ-025 REQ-026 REQ-027 REQ-028 REQ-029 REQ-030 REQ-031
  // REQ-033 REQ-034 REQ-035 REQ-036 REQ-040 REQ-042 REQ-043 REQ-044 REQ-056 REQ-060 REQ-061
  val observedSafety = all {
    safety, inputEditExpected, moveExpected, confirmExpected, cancelExpected, lifecycleExpected,
  }
  val cancelAfterChangedView = state.event == "cancel" and before.view != before.originView
  val editAfterMove = state.event == "edit" and before.event.in(Set("moveG", "moveT"))
  val moveFromNone = state.event.in(Set("moveG", "moveT")) and before.selected == -1
  val reactivate = state.event == "input" and before.phase == "Native"
  val restartReached = state.event == "start" and before.phase.in(Set("Confirmed", "Cancelled", "Closed"))
}
