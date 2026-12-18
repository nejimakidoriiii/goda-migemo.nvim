module work {
  // 実装の証明ではなく、各操作が満たすべき処理契約。
  // n は検査用の一致数であり、ネイティブ検索の走査量を制限しない。
  type Work = {
    event: str, n: int, hasSelection: bool, hl: bool,
    fullRead: int, enumeration: int, candidateDrawVisits: int,
    search: str, ordinary: str, selected: str, timeout: bool,
    converterChanged: bool, nativeReimplemented: bool, delayedOrAsync: bool,
  }
  var state: Work
  action init = state' = {
    event: "start", n: 0, hasSelection: false, hl: false,
    fullRead: 0, enumeration: 0, candidateDrawVisits: 0,
    search: "", ordinary: "", selected: "", timeout: false,
    converterChanged: false, nativeReimplemented: false, delayedOrAsync: false,
  }
  // REQ-049 REQ-050 REQ-051 REQ-052 REQ-053 REQ-054 REQ-055 REQ-058 REQ-081 REQ-082 REQ-083
  action previewOperation(op: str, n: int, hl: bool, hasSelection: bool): bool = all {
    op.in(Set("input", "edit", "moveG", "moveT")),
    hasSelection implies n > 0,
    state' = {
      event: op, n: n, hasSelection: hasSelection, hl: hl,
      fullRead: 0, enumeration: 0, candidateDrawVisits: 0,
      search: "searchpos", ordinary: if (hl and n > 0) "matchadd" else "",
      selected: if (hasSelection) "matchaddpos" else "", timeout: false,
      converterChanged: false, nativeReimplemented: false, delayedOrAsync: false,
    },
  }
  action step = {
    nondet op = Set("input", "edit", "moveG", "moveT").oneOf()
    nondet n = Set(0, 1, 1000).oneOf()
    nondet hl = Set(false, true).oneOf()
    nondet hasSelection = Set(false, true).oneOf()
    previewOperation(op, n, hl, hasSelection)
  }
  // REQ-049 REQ-050 REQ-051 REQ-052
  val noEnumeration = state.fullRead == 0 and state.enumeration == 0 and state.candidateDrawVisits == 0
  // REQ-053 REQ-054 REQ-055 REQ-058
  val mechanisms = state.event != "start" implies all {
    state.search == "searchpos", not(state.timeout),
    state.ordinary == (if (state.hl and state.n > 0) "matchadd" else ""),
    state.selected == (if (state.hasSelection) "matchaddpos" else ""),
  }
  // REQ-081 REQ-082 REQ-083
  val scope = not(state.converterChanged) and not(state.nativeReimplemented) and not(state.delayedOrAsync)
  val safety = noEnumeration and mechanisms and scope
  val inputReached = state.event == "input"
  val editReached = state.event == "edit"
  val moveGReached = state.event == "moveG"
  val moveTReached = state.event == "moveT"
  val manyReached = state.n == 1000
  val emptyReached = state.event != "start" and state.n == 0
  val unselectedWithMatches = state.event != "start" and state.n > 0 and not(state.hasSelection)
}
