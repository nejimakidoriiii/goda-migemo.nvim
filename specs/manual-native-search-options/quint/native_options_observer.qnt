module native_options_observer {
  import native_options.* from "./native_options"
  var previous: Search

  action observeInit = all { init, previous' = empty }
  action observeStep = all { step, previous' = s }

  // 実モデルの nearest や apply 関数を使わず、3一致の順序から期待値を列挙する。
  pure def expected(p: int, d: int, wrap: bool): int =
    if (d == 1)
      (if (p == 0 or p == 1) 2 else if (p == 2 or p == 3) 4 else if (wrap) 0 else -1)
    else
      (if (p == 4 or p == 3) 2 else if (p == 2 or p == 1) 0 else if (wrap) 4 else -1)

  // REQ-004 REQ-005: 遷移直前の標準値を取得し、それ以外の操作では固定する。
  val snapshotContract = s.event == "Init" or
    (if (s.event == "Begin") s.snapshot == previous.options
     else s.snapshot == previous.snapshot)

  // REQ-006: 利用者の changeOptions 以外からの標準設定変更を禁止する。
  val optionsUnchanged = s.event == "Init" or s.event == "Options" or s.options == previous.options

  // REQ-007 REQ-009 REQ-012: 入力の直前の開始時設定と開始位置から期待選択を決める。
  val inputContract = if (s.event == "Input") {
    val hit = if (previous.snapshot.incsearch)
      expected(previous.origin, previous.direction, previous.snapshot.wrapscan) else -1
    all {
      previous.phase == "Searching",
      s.selected == hit,
      s.position == (if (hit == -1) previous.origin else hit),
      s.view == (if (hit == -1) previous.originView else hit)
    }
  } else true

  // REQ-008 REQ-009 REQ-011: 一時的な標準強調抑止はプレビュー条件に加えない。
  val displayContract = if (s.phase == "Searching" and s.hasInput)
    all {
      s.selectedHighlight == (s.selected != -1),
      s.others == (s.snapshot.incsearch and s.snapshot.hlsearch),
      not(s.snapshot.incsearch) implies
        (s.selected == -1 and s.position == s.origin and not(s.others) and not(s.selectedHighlight))
    }
    else not(s.selectedHighlight) and not(s.others)

  // REQ-012 REQ-013 REQ-014: 移動前の有効性、絶対方向、折り返しを照合する。
  val movementContract = if (s.event == "Forward" or s.event == "Backward") {
    val d = if (s.event == "Forward") 1 else -1
    val hit = expected(previous.position, d, previous.snapshot.wrapscan)
    all {
      previous.phase == "Searching", previous.hasInput, previous.snapshot.incsearch,
      s.selected == (if (hit == -1) previous.selected else hit),
      s.position == (if (hit == -1) previous.position else hit)
    }
  } else true

  // REQ-015: 確定直前の選択位置を比較し、次の一致への余分な移動を禁止する。
  val confirmContract = if (s.event == "Confirm")
    all {
      previous.phase == "Searching", previous.hasInput, previous.snapshot.incsearch,
      s.phase == "Confirmed", s.position == previous.position,
      not(s.selectedHighlight), not(s.others)
    }
    else true

  // REQ-016 REQ-017: 取消前の開始位置と開始表示範囲に戻り、一時強調を終了する。
  val cancelContract = if (s.event == "Escape" or s.event == "Interrupt")
    all {
      previous.phase == "Searching", s.phase == "Cancelled",
      s.position == previous.origin, s.view == previous.originView,
      not(s.selectedHighlight), not(s.others)
    }
    else true

  val allContracts = all {
    snapshotContract, optionsUnchanged, inputContract, displayContract,
    movementContract, confirmContract, cancelContract
  }
  val fixedAfterChangeSeen = s.event == "Input" and s.options != s.snapshot
  val nextSettingsSeen = s.event == "Begin" and previous.phase == "Cancelled"
    and previous.options != previous.snapshot and s.snapshot == previous.options
  val editedAfterMovementSeen = s.event == "Input"
    and (previous.event == "Forward" or previous.event == "Backward")
    and previous.position != previous.origin
  val edgeForwardSeen = s.event == "Forward" and previous.position == 4
  val edgeBackwardSeen = s.event == "Backward" and previous.position == 0
  val cancelMovedSeen = (s.event == "Escape" or s.event == "Interrupt")
    and previous.view != previous.originView
}
