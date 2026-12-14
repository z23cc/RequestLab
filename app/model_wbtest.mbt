///|
test "only a matching live reply can commit, including HTTP errors" {
  let first = update(initial_state(), Send)
  assert_true(
    first.request()
    is Some((1, { verb: Get, url: "http://127.0.0.1:36491/status", .. })),
  )
  let cancelled = update(first, Cancel)
  assert_eq(cancelled.request(), None)
  let late : Msg = Reply(1, Ok({ status: 200, elapsed_ms: 10, body: "stale", }))
  assert_true(update(cancelled, late).phase is Cancelled)
  let second = update(cancelled, Send)
  assert_true(update(second, late).phase is Loading(_))
  let done = update(
    second,
    Reply(2, Ok({ status: 404, elapsed_ms: 22, body: "not found", })),
  )
  assert_true(done.phase is Received(404, 22, "not found"))
  assert_true(update(done, Reply(2, Err("late"))).phase is Received(_, _, _))
  assert_true(
    update(second, Reply(2, Err("timeout"))).phase is Failed("timeout"),
  )
}

///|
test "reject non HTTP URLs, userinfo and malformed hosts before dispatch" {
  for
    url in [
      "file:///tmp/data", "", "http://", "https:///oops", "https://x@y", "http://a\nb",
      "http://x\\y",
    ] {
    assert_true(update(initial_state(url~), Send).phase is Failed(_))
  }
  let s = update(
    initial_state(),
    Input(Submit(" HTTPS://example.test/path?q=1 ")),
  )
  assert_true(
    s.request() is Some((1, { url: "HTTPS://example.test/path?q=1", .. })),
  )
}

///|
test "wrapping preserves scalars and copy keeps the original response" {
  let body = "abc🙂中国".repeat(100) + "\r\nlast"
  let s = update(
    update(initial_state(width=390.0), Send),
    Reply(1, Ok({ status: 200, elapsed_ms: 7, body, })),
  )
  assert_eq(
    s.lines.map(row => row.text).join(""),
    body.replace(old="\r\n", new=""),
  )
  let copy = update(s, Copy)
  guard copy.pending is [{ effect: Copy(text), .. }] else { fail("no copy") }
  assert_eq(text, body)
  assert_eq(update(copy, Ack(1UL, Done)).notice, "Copied")
  let next = update(copy, Send)
  assert_eq(update(next, Ack(1UL, Done)).notice, "")
}

///|
test "desktop and compact frames render the real response list" {
  for width in [390.0F, 900.0F] {
    let state = initial_state(width~)
    let rt = @element.Runtime::new(application(), state, width, 600.0, 1.0)
    let shaper = @engine.DeterministicMetricsShaper::new()
    assert_true(rt.frame([], 1UL, shaper, _ => Accepted) is Some(Accepted))
    rt.dispatch_msg(Send)
    assert_true(rt.frame([], 2UL, shaper, _ => Accepted) is Some(Accepted))
    rt.dispatch_msg(
      Reply(
        1,
        Ok({ status: 200, elapsed_ms: 5, body: "你好\n".repeat(1000), }),
      ),
    )
    assert_true(rt.frame([], 3UL, shaper, _ => Accepted) is Some(Accepted))
  }
}

///|
test "POST keeps edited JSON and headers, GET never inherits a body" {
  let state = update(initial_state(), SetMethod(Post))
  let state = update(
    state,
    EditHeaders(Edit(@engine.TextEditState::new(text="X-Test: phase7"))),
  )
  let state = update(
    state,
    EditBody(Edit(@engine.TextEditState::new(text="{"))),
  )
  assert_true(update(state, Send).phase is Failed(_))
  assert_true(update(state, Format).phase is Failed(_))
  let state = update(
    state,
    EditBody(Edit(@engine.TextEditState::new(text="{\"n\":1.00}"))),
  )
  let formatted = update(state, Format)
  assert_true(formatted.payload.edit.committed_text().contains("\n"))
  guard update(formatted, Send).request() is Some((1, req)) else {
    fail("no request")
  }
  assert_true(req.verb is Post)
  assert_eq(req.body, formatted.payload.edit.committed_text())
  assert_eq(req.headers, "X-Test: phase7\nContent-Type: application/json")
  assert_true(
    update(update(formatted, SetMethod(Get)), Send).request()
    is Some((_, { verb: Get, body: "", .. })),
  )
}

///|
test "history is bounded, redacted, restorable, and never sends on selection" {
  let mut s = update(initial_state(), SetMethod(Post))
  s = update(
    s,
    EditHeaders(Edit(@engine.TextEditState::new(text="X-Test: private"))),
  )
  s = update(s, EditBody(Edit(@engine.TextEditState::new(text="\"private\""))))
  for i in 1..<8 {
    s = update(s, Input(Submit("https://example.test/\{i}?private#private")))
    s = update(
      s,
      Reply(i, Ok({ status: 201, elapsed_ms: 2, body: "private", })),
    )
  }
  let raw = s.history_json()
  assert_false(raw.contains("private"))
  let restored = update(initial_state(), Restore(raw))
  assert_eq(restored.shared.history.length(), 5)
  let reopened = update(restored, Reuse(0))
  assert_eq(reopened.input.edit.committed_text(), "https://example.test/7")
  assert_true(reopened.verb is Post)
  assert_eq(reopened.headers.edit.committed_text(), "")
  assert_eq(reopened.payload.edit.committed_text(), "{}")
  assert_true(reopened.request() is None)
  assert_eq(update(reopened, ClearHistory).history_json(), "")
  assert_eq(load_history("invalid").length(), 0)
}

///|
test "appearance survives an active request, history reuse and clearing history" {
  let pending = update(update(initial_state(), SetMethod(Post)), Send)
  let themed = update(update(pending, ToggleDark), ToggleDensity)
  assert_eq(themed.appearance(), 3)
  assert_eq(themed.request(), pending.request())
  let received = update(
    themed,
    Reply(1, Ok({ status: 201, elapsed_ms: 12, body: "ok", })),
  )
  assert_eq(update(received, Reuse(0)).appearance(), 3)
  assert_eq(update(received, ClearHistory).appearance(), 3)
  assert_true(update(received, ToggleDark).phase is Received(201, 12, "ok"))
  for prefs in 0..<4 {
    let restored = update(initial_state(), RestoreAppearance(prefs))
    assert_eq(restored.appearance(), prefs)
    assert_eq(update(restored, RestoreAppearance(17)).appearance(), prefs)
  }
}

///|
test "layout change rewraps response and preserves the original text and history" {
  let body = "hello 🙂".repeat(80)
  let loaded = update(
    update(initial_state(width=790.0), Send),
    Reply(1, Ok({ status: 200, elapsed_ms: 12, body, })),
  )
  let wide = update(loaded, Resize(900, 660))
  assert_true(wide.lines.length() > loaded.lines.length())
  assert_eq(wide.lines.map(row => row.text).join(""), body)
  assert_eq(wide.history_json(), loaded.history_json())
  assert_true(
    update(wide, Copy).pending is [{ effect: Copy(text), .. }] && text == body,
  )
  let url = "http://127.0.0.1:36491/status"
  assert_eq(history_url(url, 390), url)
  assert_true(history_url(url, 320).has_suffix("/status"))
}

///|
test "compact and regular views expose semantic controls and status" {
  for w in [320.0F, 390.0F, 800.0F, 1000.0F] {
    let rt = @element.Runtime::new(
      application(),
      initial_state(width=w),
      w,
      600.0,
      1.0,
    )
    let shaper = @engine.DeterministicMetricsShaper::new()
    for prefs in 0..<4 {
      rt.dispatch_msg(RestoreAppearance(prefs))
      assert_true(
        rt.frame([], prefs.to_uint64() + 1UL, shaper, _ => Accepted)
        is Some(Accepted),
      )
      let nodes = rt.capture_ax_snapshot().unwrap().nodes
      assert_true(
        nodes.any(n => n.label == "GET" && n.role is RadioButton(true)),
      )
      assert_true(
        nodes.any(n => n.label == "JSON" && n.role is Tab(false) && !n.enabled),
      )
      assert_true(
        nodes.any(n => n.label == "Request URL" && n.role is TextField),
      )
      assert_true(nodes.any(n => n.label == "Idle" && n.role is Status))
    }
  }
}
