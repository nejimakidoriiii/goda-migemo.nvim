module incsearch {
  // 1 セッションの抽象モデル。整数は行・列の辞書式順序を保つ一致先頭。
  // 3 位置の全部分集合を検査し、正規表現の生成と実描画はモデル化しない。
  pure val positions = Set(0, 1, 2)
  pure val absent = -1
  type State = {
    phase: str, origin: int, cursor: int, selected: int,
    matches: Set[int], direction: int, wrap: bool, hl: bool,
    selectedHL: Set[int], othersHL: Set[int],
    originView: int, view: int, event: str, result: str,
  }
  var state: State

  pure def closest(ms: Set[int], base: int, dir: int, wrap: bool): int = {
    val ahead = ms.filter(p => if (dir == 1) p > base else p < base)
    val pool = if (ahead != Set()) ahead else if (wrap) ms else Set()
    if (pool == Set()) absent
    else if (dir == 1) pool.fold(3, (a, p) => if (p < a) p else a)
    else pool.fold(-1, (a, p) => if (p > a) p else a)
  }

  // REQ-012 REQ-013 REQ-014 REQ-015 REQ-025 REQ-026 REQ-027
  pure def applySelection(s: State, ms: Set[int], target: int, fallbackCursor: int, ev: str): State = {
    val sh = if (target == absent) Set() else Set(target)
    {
      ...s, phase: "Active", matches: ms, selected: target,
      cursor: if (target == absent) fallbackCursor else target,
      selectedHL: sh, othersHL: if (s.hl) ms.exclude(sh) else Set(),
      event: ev,
    }
  }

  action init = {
    nondet origin = positions.oneOf()
    nondet direction = Set(-1, 1).oneOf()
    nondet wrap = Set(false, true).oneOf()
    nondet hl = Set(false, true).oneOf()
    state' = {
      phase: "Input", origin: origin, cursor: origin, selected: absent,
      matches: Set(), direction: direction, wrap: wrap, hl: hl,
      selectedHL: Set(), othersHL: Set(), originView: 0, view: 0, event: "start", result: "",
    }
  }

  // REQ-007 REQ-010 REQ-011 REQ-020 REQ-021 REQ-022
  action input(ms: Set[int]): bool = all {
    state.phase == "Input",
    state' = applySelection(state, ms,
      closest(ms, state.origin, state.direction, state.wrap), state.origin, "input"),
  }

  // REQ-019 REQ-020 REQ-021 REQ-025 REQ-026 REQ-027
  action edit(ms: Set[int]): bool = all {
    state.phase == "Active",
    state' = applySelection(state, ms,
      closest(ms, state.origin, state.direction, state.wrap), state.origin, "edit"),
  }

  // REQ-017 REQ-018 REQ-020 REQ-021 REQ-023 REQ-024 REQ-040
  pure def applyMove(s: State, dir: int, ev: str): State = {
    val base = if (s.selected == absent) s.origin else s.selected
    val target = closest(s.matches, base, dir, s.wrap)
    if (target == absent) { ...s, event: ev }
    else applySelection(s, s.matches, target, s.cursor, ev)
  }

  // REQ-017 REQ-040: 未割り当ての Ctrl-G の効果だけを表す。
  action moveG = all {
    state.phase == "Active",
    state' = applyMove(state, 1, "moveG"),
  }

  // REQ-018 REQ-040: 未割り当ての Ctrl-T の効果だけを表す。
  action moveT = all {
    state.phase == "Active",
    state' = applyMove(state, -1, "moveT"),
  }

  // REQ-028 REQ-029 REQ-036
  action confirm = all {
    state.phase == "Active",
    state' = {
      ...state, phase: "Confirmed", selected: absent, matches: Set(),
      selectedHL: Set(), othersHL: Set(), event: "confirm",
      result: if (state.selected == absent) "notFound" else "success",
    },
  }

  // REQ-033 REQ-034 REQ-035 REQ-036
  action cancel = all {
    state.phase.in(Set("Input", "Active")),
    state' = {
      ...state, phase: "Cancelled", cursor: state.origin, view: state.originView,
      selected: absent, matches: Set(), selectedHL: Set(), othersHL: Set(),
      event: "cancel", result: "",
    },
  }

  // REQ-007 REQ-042 REQ-043 REQ-044
  action fallback(reason: str): bool = all {
    state.phase.in(Set("Input", "Active")),
    state' = {
      ...state, phase: "Native", selected: absent, matches: Set(),
      selectedHL: Set(), othersHL: Set(), event: reason,
    },
  }

  // view の内容や更新方式は規定せず、取消前に表示範囲が変わる可能性を表す。
  action changeView = all {
    state.phase == "Active",
    state.view == state.originView,
    state' = { ...state, view: 1, event: "changeView" },
  }

  action restart = all {
    state.phase.in(Set("Confirmed", "Cancelled", "Native")),
    init,
  }

  action step = {
    nondet ms = positions.powerset().oneOf()
    nondet reason = Set("empty", "excluded", "failure").oneOf()
    any {
      input(ms), edit(ms), moveG, moveT, confirm, cancel,
      fallback(reason), changeView, restart,
    }
  }

  // REQ-012 REQ-013 REQ-014 REQ-015 REQ-025 REQ-026 REQ-027
  val selectionInvariant =
    (state.phase == "Active") implies all {
      state.selected == absent or state.selected.in(state.matches),
      state.selected != absent implies state.cursor == state.selected,
      state.selectedHL == (if (state.selected == absent) Set() else Set(state.selected)),
      state.othersHL == (if (state.hl) state.matches.exclude(state.selectedHL) else Set()),
      state.matches == Set() implies state.cursor == state.origin and state.selected == absent,
    }

  val inputReached = state.event == "input"
  val editReached = state.event == "edit"
  val moveGReached = state.event == "moveG"
  val moveTReached = state.event == "moveT"
  val confirmSelectedReached = state.event == "confirm" and state.result == "success"
  val confirmNoneReached = state.event == "confirm" and state.result == "notFound"
  val cancelChangedViewReached = state.event == "cancel" and state.view == 0
  val emptyReached = state.event == "empty"
  val excludedReached = state.event == "excluded"
  val failureReached = state.event == "failure"
  val changedViewReached = state.event == "changeView"

  // REQ-026 REQ-027 REQ-036 REQ-042 REQ-043 REQ-044
  val cleanupInvariant = state.phase != "Active" implies all {
    state.selected == absent, state.matches == Set(),
    state.selectedHL == Set(), state.othersHL == Set(),
  }
  val safety = selectionInvariant and cleanupInvariant
}
