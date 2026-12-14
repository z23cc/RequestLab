///|
test "Jump isolates background actions and keeps Enter out of the URL editor" {
  let w = work_update(workspace(), NewTab)
  let rt = @element.Runtime::new(work_app(), w, 900.0, 600.0, 1.0)
  rt.set_host_caps(@engine.host_cap_all)
  rt.set_ax_capture(true)
  let s = @engine.DeterministicMetricsShaper::new()
  let icons = @engine.DeterministicIconPort::new()
  let host = @element.RecordingHostOutbound::new()
  let clip = @element.MemoryClipboard::new()
  let mut time = 0UL
  let frame = fn(events : Array[@engine.HostEvent]) raise {
    time += 1000000UL
    ignore(
      rt.frame_with_host_ext(events, time, s, icons, host, clip, (_, _) => {
        Accepted
      }),
    )
  }
  let node = fn(label) {
    rt.capture_ax_snapshot().unwrap().nodes.filter(n => n.label == label)[0]
  }
  let click = fn(r : @nb.Rect) raise {
    let x = r.x + r.w / 2.0
    let y = r.y + r.h / 2.0
    frame([
      Pointer(1U, time, 1U, Down, Primary, 0U, x, y),
      Pointer(1U, time, 1U, Up, Primary, 0U, x, y),
    ])
  }

  let option = fn(index) {
    rt.capture_ax_snapshot().unwrap().nodes.filter(n => {
      n.role is ListOption(_, _)
    })[index]
  }
  frame([])
  let url = node("Request URL")
  let dark = node("Dark mode")
  let tab = node("GET Request 1")
  assert_true(rt.apply_ax_action(Expand(node("Switch request").packed_id)))
  assert_false(rt.apply_ax_action(Press(tab.packed_id)))
  frame([])
  assert_true(node("Filter requests").focused)
  assert_false(
    rt.apply_ax_action(SetValue(url.packed_id, "https://example.test/")),
  )
  assert_false(rt.apply_ax_action(Press(dark.packed_id)))
  assert_false(rt.apply_ax_action(Press(tab.packed_id)))
  for n in rt.capture_ax_snapshot().unwrap().nodes {
    assert_false(
      n.label == "Request URL" || n.label == "Dark mode" || n.role is Tab(_),
    )
  }
  let row = option(0).rect
  click({ ..row, x: row.x - 4.0, w: 2.0, })
  assert_true(node("Filter requests").focused)
  frame([
    Key(1U, time, 0U, 0U, Down, false, false, 0U, 0UL, "r", [
      InsertText(-1, 0, "r"),
    ]),
  ])
  assert_eq(rt.state().jump.query.committed_text(), "r")
  click(option(1).rect)
  assert_true(node("Switch request").focused)
  assert_eq(rt.state().tabs.active_id(), 2UL)
  frame([
    Key(1U, time, @engine.vk_return, 0U, Down, false, false, 0U, 0UL, "", [
      Selector(@engine.sel_insert_newline),
    ]),
  ])
  assert_true(rt.state().requests().is_empty())
  assert_true(node("Filter requests").focused)
  click(dark.rect)
  assert_true(node("Switch request").focused)
  assert_false(rt.state().tabs.active().shared.dark)
}
