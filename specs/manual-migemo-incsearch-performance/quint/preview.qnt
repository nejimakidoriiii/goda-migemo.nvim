module preview {
  // 検査用の順序位置。実装での候補表や製品の上限を意味しない。
  pure val positions = Set(0, 1, 2, 3, 4)
  pure val windows = Set(1, 2)
  pure val absent = -1
  type State = {
    phase: str, origin: int, cursor: int, selected: int,
    matches: Set[int], direction: int, wrap: bool, hl: bool, cpoC: bool,
    selectedHL: int -> Set[int], othersHL: int -> Set[int],
    foreignHL: int -> Set[int], startWindow: int, alive: Set[int],
    originView: int, view: int, event: str, result: str,
    history: str, register: str,
  }
  var state: State

  pure def closest(ms: Set[int], base: int, dir: int, wrap: bool): int = {
    val ahead = ms.filter(p => if (dir == 1) p > base else p < base)
    val pool = if (ahead != Set()) ahead else if (wrap) ms else Set()
    if (pool == Set()) absent
    else if (dir == 1) pool.fold(5, (a, p) => if (p < a) p else a)
    else pool.fold(-1, (a, p) => if (p > a) p else a)
  }

  // REQ-009 REQ-057: banana/ana の開始位置1,3を0始まりで表す。
  pure def nativeMatches(ms: Set[int], overlap: bool, cpoC: bool): Set[int] =
    if (overlap) (if (cpoC) Set(1) else Set(1, 3)) else ms

  // REQ-012 REQ-013 REQ-014 REQ-015 REQ-025 REQ-026 REQ-027 REQ-056 REQ-061
  pure def applySelection(s: State, ms: Set[int], target: int, fallbackCursor: int, ev: str): State = {
    val sh = if (target == absent) Set() else Set(target)
    {
      ...s, phase: "Active", matches: ms, selected: target,
      cursor: if (target == absent) fallbackCursor else target,
      selectedHL: s.selectedHL.set(s.startWindow, sh),
      othersHL: s.othersHL.set(s.startWindow, if (s.hl) ms.exclude(sh) else Set()),
      event: ev,
    }
  }

  action init = {
    nondet origin = positions.oneOf()
    nondet direction = Set(-1, 1).oneOf()
    nondet wrap = Set(false, true).oneOf()
    nondet hl = Set(false, true).oneOf()
    nondet cpoC = Set(false, true).oneOf()
    nondet startWindow = windows.oneOf()
    state' = {
      phase: "Input", origin: origin, cursor: origin, selected: absent,
      matches: Set(), direction: direction, wrap: wrap, hl: hl, cpoC: cpoC,
      selectedHL: windows.mapBy(_ => Set()), othersHL: windows.mapBy(_ => Set()),
      foreignHL: windows.mapBy(w => Set(90 + w)), startWindow: startWindow, alive: windows,
      originView: 0, view: 0, event: "start", result: "", history: "prior", register: "prior",
    }
  }

  // REQ-007 REQ-010 REQ-011 REQ-020 REQ-021 REQ-022
  action input(ms: Set[int], overlap: bool): bool = all {
    state.phase.in(Set("Input", "Native")),
    state.startWindow.in(state.alive),
    state' = applySelection(state, nativeMatches(ms, overlap, state.cpoC),
      closest(nativeMatches(ms, overlap, state.cpoC), state.origin, state.direction, state.wrap),
      state.origin, "input"),
  }

  // REQ-019 REQ-020 REQ-021 REQ-025 REQ-026 REQ-027
  action edit(ms: Set[int], overlap: bool): bool = all {
    state.phase == "Active",
    state' = applySelection(state, nativeMatches(ms, overlap, state.cpoC),
      closest(nativeMatches(ms, overlap, state.cpoC), state.origin, state.direction, state.wrap),
      state.origin, "edit"),
  }

  // REQ-017 REQ-018 REQ-020 REQ-021 REQ-023 REQ-024
  pure def applyMove(s: State, dir: int, ev: str): State = {
    val base = if (s.selected == absent) s.origin else s.selected
    val target = closest(s.matches, base, dir, s.wrap)
    if (target == absent) { ...s, event: ev }
    else applySelection(s, s.matches, target, s.cursor, ev)
  }
  // REQ-017 REQ-040: 既存マッピングがないキーだけをモデルの対象とする。
  action moveG = all { state.phase == "Active", state' = applyMove(state, 1, "moveG") }
  // REQ-018 REQ-040
  action moveT = all { state.phase == "Active", state' = applyMove(state, -1, "moveT") }

  // REQ-036 REQ-056 REQ-060 REQ-061
  pure def clear(s: State, phase: str, ev: str): State = {
    ...s, phase: phase, event: ev, selected: absent, matches: Set(),
    selectedHL: s.selectedHL.set(s.startWindow, Set()),
    othersHL: s.othersHL.set(s.startWindow, Set()),
  }
  // REQ-028 REQ-029 REQ-030 REQ-031 REQ-036
  action confirm = all {
    state.phase == "Active",
    state' = {
      ...clear(state, "Confirmed", "confirm"),
      result: if (state.selected == absent) "notFound" else "success",
      history: "Converted", register: "Converted",
    },
  }
  // REQ-033 REQ-034 REQ-035 REQ-036
  action cancel = all {
    state.phase.in(Set("Input", "Active", "Native")),
    state' = {
      ...clear(state, "Cancelled", "cancel"), cursor: state.origin,
      view: state.originView, result: "",
    },
  }
  // REQ-007 REQ-042 REQ-043 REQ-044 REQ-061
  action fallback(reason: str): bool = all {
    state.phase.in(Set("Input", "Active")),
    state' = clear(state, "Native", reason),
  }
  // REQ-060 REQ-061
  action close = all {
    state.phase.in(Set("Input", "Active", "Native")),
    state' = {
      ...clear(state, "Closed", "close"), alive: state.alive.exclude(Set(state.startWindow)),
    },
  }
  action changeView = all {
    state.phase == "Active", state.view == state.originView,
    state' = { ...state, view: 1, event: "changeView" },
  }
  action restart = all { state.phase.in(Set("Confirmed", "Cancelled", "Closed")), init }
  action step = {
    nondet ms = positions.powerset().oneOf()
    nondet overlap = Set(false, true).oneOf()
    nondet reason = Set("empty", "excluded", "failure").oneOf()
    any {
      input(ms, overlap), edit(ms, overlap), moveG, moveT, confirm, cancel,
      fallback(reason), close, changeView, restart,
    }
  }

  // REQ-012 REQ-013 REQ-014 REQ-015 REQ-025 REQ-026 REQ-027
  val selectionInvariant = (state.phase == "Active") implies all {
    state.selected == absent or state.selected.in(state.matches),
    state.selected != absent implies state.cursor == state.selected,
    state.selectedHL.get(state.startWindow) == (if (state.selected == absent) Set() else Set(state.selected)),
    state.othersHL.get(state.startWindow) ==
      (if (state.hl) state.matches.exclude(state.selectedHL.get(state.startWindow)) else Set()),
    state.matches == Set() implies state.cursor == state.origin and state.selected == absent,
  }
  // REQ-056 REQ-061
  val isolationInvariant = windows.forall(w => all {
    w != state.startWindow implies state.selectedHL.get(w) == Set() and state.othersHL.get(w) == Set(),
    state.foreignHL.get(w) == Set(90 + w),
  })
  val inputReached = state.event == "input"
  // REQ-026 REQ-027 REQ-036 REQ-042 REQ-043 REQ-044 REQ-060
  val cleanupInvariant = state.phase != "Active" implies all {
    state.selected == absent, state.matches == Set(),
    windows.forall(w => state.selectedHL.get(w) == Set() and state.othersHL.get(w) == Set()),
  }
  val editReached = state.event == "edit"
  val moveGReached = state.event == "moveG"
  val moveTReached = state.event == "moveT"
  val confirmSelectedReached = state.event == "confirm" and state.result == "success"
  val confirmNoneReached = state.event == "confirm" and state.result == "notFound"
  val cancelReached = state.event == "cancel"
  val emptyReached = state.event == "empty"
  val excludedReached = state.event == "excluded"
  val failureReached = state.event == "failure"
  val closeReached = state.event == "close"
  val changedViewReached = state.event == "changeView"
  val safety = selectionInvariant and isolationInvariant and cleanupInvariant
}
