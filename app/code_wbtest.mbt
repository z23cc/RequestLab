///|
test "response search counts a Unicode match across a wrap and survives resize" {
  let prefix = "[\"" + "a".repeat(23)
  let body = prefix + "x🙂好z\",\r\n\"skip\"]\r\n"
  let loaded = update(
    update(initial_state(width=320.0), Send),
    Reply(1, Ok({ status: 200, elapsed_ms: 7, body, })),
  )
  let query = "x🙂好z"
  let found = update(loaded, Find(Edit(@engine.TextEditState::new(text=query))))
  let theme = @base.Theme::light()
  assert_eq(found.hits, 1)
  assert_eq(found.lines.map(row => (row.text, row.number, row.continuation)), [
    (prefix + "x", 1, false),
    ("🙂好z\",", 1, true),
  ])
  assert_eq(
    found.lines.map(row => row.spans(theme).map(s => (s.start, s.end))),
    [[(25, 26)], [(0, 4)]],
  )

  let wider = update(found, Resize(500, 600))
  assert_eq(wider.query.edit.committed_text(), query)
  assert_eq(wider.hits, 1)
  guard wider.lines is [matched] else {
    fail("expected one reflowed match row")
  }
  assert_eq(matched.text, prefix + "x🙂好z\",")
  assert_eq(matched.spans(theme).map(s => (s.start, s.end)), [(25, 30)])
  guard update(wider, Copy).pending is [{ effect: Copy(text), .. }] else {
    fail("expected a clipboard command")
  }
  assert_eq(text, body)

  let fresh = update(wider, Send)
  assert_true(fresh.request() is Some((2, _)))
  assert_eq(fresh.query.edit.committed_text(), "")
  assert_eq(fresh.hits, 0)
  assert_true(fresh.lines.is_empty())
  let received = update(
    fresh,
    Reply(2, Ok({ status: 200, elapsed_ms: 7, body: "fresh", })),
  )
  assert_eq(received.lines.map(row => row.text), ["fresh"])
  assert_eq(received.hits, 0)
}

///|
test "format and send move the caret to JSON syntax and duplicate key errors" {
  let cases = [
    ("[\"🙂\", ?]", 7, "Unexpected character at line 1, column 7."),
    (
      "{\n  \"k\": \"🙂\", \"k\": 2\n}", 15, "Duplicate key at line 2, column 13.",
    ),
  ]
  for (text, offset, message) in cases {
    let edit = { ..@engine.TextEditState::new(text~), anchor: 0, focus: 1, }
    let draft = update(
      update(initial_state(), SetMethod(Post)),
      EditBody(Edit(edit)),
    )
    let sending = update(draft, Open(Headers))
    for result in [update(draft, Format), update(sending, Send)] {
      assert_true(result.phase is Failed(reason) && reason == message)
      assert_true(result.request() is None)
      assert_true(result.pane is JsonBody)
      assert_true(result.json_error)
      let caret = result.payload.edit.edit
      assert_eq(caret.text, text)
      assert_eq((caret.anchor, caret.focus), (offset, offset))
    }
  }
}

///|
test "URL and duplicate header errors preserve the active pane and body selection" {
  let cases = [
    ("invalid", "[", "", History, "Enter a full HTTP or HTTPS URL."),
    (
      "https://example.test",
      "{}",
      "X-Test: one\nx-test: two",
      Headers,
      "Duplicate header name.",
    ),
  ]
  for (url, text, headers, pane, message) in cases {
    let edit = { ..@engine.TextEditState::new(text~), anchor: 0, focus: 1, }
    let draft = update(initial_state(url~), SetMethod(Post))
    let draft = update(draft, EditBody(Edit(edit)))
    let draft = update(
      draft,
      EditHeaders(Edit(@engine.TextEditState::new(text=headers))),
    )
    let failed = update(update(draft, Open(pane)), Send)
    assert_true(failed.phase is Failed(reason) && reason == message)
    assert_true(failed.request() is None)
    assert_true(failed.pane == pane)
    assert_false(failed.json_error)
    assert_eq(failed.payload.edit.edit, edit)
  }
}

///|
test "invalid Send and repeated Format focus the JSON editor at the error" {
  let text = "[\"🙂\", ?]"
  let draft = update(update(initial_state(), SetMethod(Post)), Open(Headers))
  let draft = update(draft, EditBody(Edit(@engine.TextEditState::new(text~))))
  let rt = @element.Runtime::new(application(), draft, 900.0, 600.0, 1.0)
  rt.set_ax_capture(true)
  let shaper = @engine.DeterministicMetricsShaper::new()
  let render = fn(tick) raise {
    assert_true(rt.frame([], tick, shaper, _ => Accepted) is Some(Accepted))
    rt.capture_ax_snapshot().unwrap()
  }
  let first = render(1UL)
  guard first.nodes.filter(n => n.label == "Request URL") is [url] else {
    fail("expected the URL field")
  }
  for i, action in ["Send", "Format", "Format"] {
    let tick = 2UL + 2UL * i.to_uint64()
    assert_true(rt.apply_ax_action(Focus(url.packed_id)))
    let before = render(tick)
    assert_true(before.nodes.any(n => n.label == "Request URL" && n.focused))
    guard before.nodes.filter(n => n.label == action) is [button] else {
      fail("missing \{action} button")
    }
    assert_true(rt.apply_ax_action(Press(button.packed_id)))
    let after = render(tick + 1UL)
    guard after.nodes.filter(n => n.label == "JSON body" && n.focused) is [body] else {
      fail("\{action} did not focus the JSON body")
    }
    assert_eq((body.value, body.sel_start, body.sel_len), (text, 7, 0))
  }
}
