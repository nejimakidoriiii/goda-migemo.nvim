module native_options {
  type Options = { incsearch: bool, hlsearch: bool, wrapscan: bool }
  type Search = {
    phase: str, options: Options, snapshot: Options,
    origin: int, originView: int, position: int, view: int,
    direction: int, hasInput: bool, selected: int,
    selectedHighlight: bool, others: bool, suppressed: bool, event: str
  }
  pure val off: Options = { incsearch: false, hlsearch: false, wrapscan: false }
  pure val empty: Search = {
    phase: "Idle", options: off, snapshot: off,
    origin: 1, originView: 1, position: 1, view: 1,
    direction: 1, hasInput: false, selected: -1,
    selectedHighlight: false, others: false, suppressed: false, event: "Init"
  }
  var s: Search

  action init = {
    nondet i = Set(false, true).oneOf()
    nondet h = Set(false, true).oneOf()
    nondet w = Set(false, true).oneOf()
    s' = { ...empty, options: { incsearch: i, hlsearch: h, wrapscan: w } }
  }

  // REQ-004: beginSearch の直前の標準3値を取得する。
  action beginSearch(d: int, p: int): bool = all {
    s.phase != "Searching",
    s' = { ...s, phase: "Searching", snapshot: s.options,
      origin: p, originView: p, position: p, view: p, direction: d,
      hasInput: false, selected: -1, selectedHighlight: false, others: false, event: "Begin" }
  }

  // 一致は位置0・2・4。-1は選択なし。現在位置の一致は折り返した場合だけ選ぶ。
  pure def nearest(p: int, d: int, wrap: bool): int =
    if (d == 1)
      (if (p < 0) 0 else if (p < 2) 2 else if (p < 4) 4 else if (wrap) 0 else -1)
    else
      (if (p > 4) 4 else if (p > 2) 2 else if (p > 0) 0 else if (wrap) 4 else -1)

  pure def applyInput(x: Search): Search = {
    val hit = if (x.snapshot.incsearch) nearest(x.origin, x.direction, x.snapshot.wrapscan) else -1
    val pos = if (hit >= 0) hit else x.origin
    { ...x, hasInput: true, selected: hit, position: pos, view: pos,
      selectedHighlight: hit >= 0, others: x.snapshot.incsearch and x.snapshot.hlsearch, event: "Input" }
  }

  // REQ-007 REQ-008 REQ-009 REQ-011 REQ-012: 入力更新は開始時設定と開始位置を使う。
  action input = all {
    s.phase == "Searching",
    s' = applyInput(s)
  }

  // REQ-005 REQ-006: 利用者だけが標準設定を変更する。現在の snapshot は保持する。
  action changeOptions(i: bool, h: bool, w: bool): bool =
    s' = { ...s, options: { incsearch: i, hlsearch: h, wrapscan: w }, event: "Options" }

  // REQ-011: nohlsearch は表示抑止であり、hlsearch の値ではない。
  action noHighlight = all {
    not(s.suppressed),
    s' = { ...s, suppressed: true, event: "NoHighlight" }
  }

  pure def applyMove(x: Search, d: int, event: str): Search = {
    val hit = nearest(x.position, d, x.snapshot.wrapscan)
    if (hit < 0) { ...x, event: event }
    else { ...x, selected: hit, position: hit, view: hit, selectedHighlight: true, event: event }
  }

  // REQ-012 REQ-013: Ctrl-G は常に前方。候補がなければ現在の選択を保持する。
  action forward = all {
    s.phase == "Searching", s.hasInput, s.snapshot.incsearch,
    s' = applyMove(s, 1, "Forward")
  }

  // REQ-012 REQ-014: Ctrl-T は常に後方。
  action backward = all {
    s.phase == "Searching", s.hasInput, s.snapshot.incsearch,
    s' = applyMove(s, -1, "Backward")
  }

  // REQ-015: プレビューの確定。標準経路の Enter 変換は Gherkin と実装検証で扱う。
  action confirm = all {
    s.phase == "Searching", s.hasInput, s.snapshot.incsearch,
    s' = { ...s, phase: "Confirmed", selectedHighlight: false, others: false, event: "Confirm" }
  }

  pure def applyCancel(x: Search, event: str): Search =
    { ...x, phase: "Cancelled", position: x.origin, view: x.originView,
      selected: -1, selectedHighlight: false, others: false, event: event }

  // REQ-016: Esc で開始位置と開始表示範囲に戻る。
  action escape = all {
    s.phase == "Searching",
    s' = applyCancel(s, "Escape")
  }

  // REQ-017: Ctrl-C でも同じ開始状態に戻る。
  action interrupt = all {
    s.phase == "Searching",
    s' = applyCancel(s, "Interrupt")
  }

  action step = {
    nondet d = Set(-1, 1).oneOf()
    nondet p = Set(0, 1, 3, 4).oneOf()
    nondet i = Set(false, true).oneOf()
    nondet h = Set(false, true).oneOf()
    nondet w = Set(false, true).oneOf()
    any { beginSearch(d, p), input, changeOptions(i, h, w), noHighlight,
      forward, backward, confirm, escape, interrupt }
  }
  val began = s.event == "Begin"
  val inputSeen = s.event == "Input"
  val optionsSeen = s.event == "Options"
  val noHighlightSeen = s.event == "NoHighlight"
  val forwardSeen = s.event == "Forward"
  val backwardSeen = s.event == "Backward"
  val confirmSeen = s.event == "Confirm"
  val escapeSeen = s.event == "Escape"
  val interruptSeen = s.event == "Interrupt"
  val offInputSeen = s.event == "Input" and not(s.snapshot.incsearch)
  val noHighlightInputSeen = s.event == "Input" and s.snapshot.incsearch and s.snapshot.hlsearch and s.suppressed
  val changedDuringSearchSeen = s.phase == "Searching" and s.options != s.snapshot
  // REQ-008 REQ-009 REQ-011: 検索中の表示と有効性の条件。
  val previewPolicy = if (s.phase == "Searching" and s.hasInput)
    all {
      s.selectedHighlight == (s.selected >= 0),
      s.others == (s.snapshot.incsearch and s.snapshot.hlsearch),
      not(s.snapshot.incsearch) implies
        (s.selected == -1 and s.position == s.origin and not(s.selectedHighlight) and not(s.others))
    }
    else not(s.selectedHighlight) and not(s.others)
}
