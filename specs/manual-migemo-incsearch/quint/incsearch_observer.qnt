module incsearch_observer {
  import incsearch.* from "./incsearch"

  var before: State

  action observeInit = all {
    init,
    before' = {
      phase: "Input", origin: 0, cursor: 0, selected: -1,
      matches: Set(), direction: 1, wrap: false, hl: false,
      selectedHL: Set(), othersHL: Set(), originView: 0, view: 0, event: "start", result: "",
    },
  }

  action observeStep = all { step, before' = state }

  // 生成側の closest と applySelection を使わず、最寄りの定義を全称比較で照合する。
  // REQ-010 REQ-011 REQ-017 REQ-018 REQ-020 REQ-021 REQ-022 REQ-023 REQ-024
  pure def nearestExpected(ms: Set[int], base: int, dir: int, wrap: bool, target: int): bool = {
    val ahead = ms.filter(p => if (dir == 1) p > base else p < base)
    if (ahead != Set())
      target.in(ahead) and ahead.forall(p => if (dir == 1) target <= p else target >= p)
    else if (wrap and ms != Set())
      target.in(ms) and ms.forall(p => if (dir == 1) target <= p else target >= p)
    else target == -1
  }

  // REQ-007 REQ-010 REQ-011 REQ-012 REQ-019 REQ-020 REQ-021 REQ-022
  // REQ-025 REQ-026 REQ-027
  val inputEditExpected = state.event.in(Set("input", "edit")) implies all {
    before.phase == (if (state.event == "input") "Input" else "Active"),
    state.phase == "Active",
    state.origin == before.origin,
    state.direction == before.direction,
    nearestExpected(state.matches, before.origin, before.direction, before.wrap, state.selected),
    state.cursor == (if (state.selected == -1) before.origin else state.selected),
  }

  // REQ-017 REQ-018 REQ-020 REQ-021 REQ-023 REQ-024 REQ-040
  val moveExpected = state.event.in(Set("moveG", "moveT")) implies {
    val base = if (before.selected == -1) before.origin else before.selected
    val dir = if (state.event == "moveG") 1 else -1
    val hasDestination = before.matches.exists(p =>
      if (dir == 1) p > base else p < base) or (before.wrap and before.matches != Set())
    all {
      before.phase == "Active", state.phase == "Active",
      state.direction == before.direction, state.matches == before.matches,
      if (hasDestination)
        nearestExpected(before.matches, base, dir, before.wrap, state.selected)
          and state.cursor == state.selected
      else state.selected == before.selected and state.cursor == before.cursor,
    }
  }

  // REQ-028 REQ-029 REQ-036
  val confirmExpected = state.event == "confirm" implies all {
    before.phase == "Active", state.phase == "Confirmed",
    state.cursor == before.cursor, state.direction == before.direction,
    state.result == (if (before.selected == -1) "notFound" else "success"),
  }

  // REQ-033 REQ-034 REQ-035 REQ-036
  val cancelExpected = state.event == "cancel" implies all {
    before.phase.in(Set("Input", "Active")), state.phase == "Cancelled",
    state.cursor == before.origin, state.view == before.originView, state.result == "",
  }

  // REQ-007 REQ-042 REQ-043 REQ-044
  val fallbackExpected = state.event.in(Set("empty", "excluded", "failure")) implies all {
    before.phase.in(Set("Input", "Active")), state.phase == "Native",
    state.selected == -1, state.selectedHL == Set(), state.othersHL == Set(),
  }

  // REQ-012 REQ-013 REQ-014 REQ-015 REQ-026 REQ-027 REQ-036
  val observedSafety = all {
    safety, inputEditExpected, moveExpected, confirmExpected, cancelExpected, fallbackExpected,
  }

  val cancelAfterChangedView = state.event == "cancel" and before.view != before.originView
  val editAfterMove = state.event == "edit" and before.event.in(Set("moveG", "moveT"))
  val moveFromNone = state.event.in(Set("moveG", "moveT")) and before.selected == -1
  val restartReached = state.event == "start" and before.phase.in(Set("Confirmed", "Cancelled", "Native"))
}
