///|
test "equal Copy and HTTP tickets deliver to their inactive owners" {
  let commands = work_commands()
  let w = work_update(workspace(), Invoke(1UL, "request.send"))
  let w = work_update(
    w,
    Host(Reply(1, Ok({ status: 200, elapsed_ms: 1, body: "clipboard", }))),
  )
  let w = work_update(w, Invoke(1UL, "response.copy"))
  guard (commands.pending)(w) is [{ id: first_copy, .. }] else {
    fail("first Copy missing")
  }
  let w = work_update(w, (commands.on_result)(first_copy, Done))
  let w = work_update(w, Invoke(1UL, "response.copy"))
  let w = work_update(w, NewTab)
  let w = work_update(w, Invoke(2UL, "request.send"))
  guard (commands.pending)(w) is [{ id: copy, effect: Copy("clipboard"), }] &&
    w.requests() is [(http, request)] else {
    fail("inactive Copy and active request should both be pending")
  }
  assert_eq(copy, http.to_uint64())

  let w = work_update(w, (commands.on_result)(copy, Done))
  assert_eq(w.tabs.active_id(), 2UL)
  assert_eq(w.tabs.active().notice, "")
  assert_eq(w.requests(), [(http, request)])
  assert_true((commands.pending)(w).is_empty())
  let w = work_update(w, SelectTab(1UL))
  assert_eq(w.tabs.active().notice, "Copied")
  let w = work_update(
    w,
    Host(Reply(http, Ok({ status: 202, elapsed_ms: 2, body: "network", }))),
  )
  assert_eq(w.tabs.active_id(), 1UL)
  assert_true(w.tabs.active().phase is Received(200, 1, "clipboard"))
  assert_eq(w.tabs.active().notice, "Copied")
  assert_true(w.requests().is_empty())
  let w = work_update(w, SelectTab(2UL))
  assert_true(w.tabs.active().phase is Received(202, 2, "network"))
  assert_eq(w.tabs.active().notice, "")
}

///|
test "closing a tab with Copy and HTTP pending discards both deliveries" {
  let commands = work_commands()
  let w = work_update(
    workspace(),
    Draft(1UL, Input(Submit("https://nativebit.test/closed"))),
  )
  let w = work_update(
    w,
    Host(Reply(1, Ok({ status: 200, elapsed_ms: 1, body: "closed", }))),
  )
  let w = work_update(w, Invoke(1UL, "response.copy"))
  let w = work_update(w, Invoke(1UL, "request.send"))
  let w = work_update(w, NewTab)
  let w = work_update(
    w,
    Draft(2UL, Input(Submit("https://nativebit.test/live"))),
  )
  let w = work_update(
    w,
    Host(Reply(3, Ok({ status: 201, elapsed_ms: 2, body: "live", }))),
  )
  let w = work_update(w, Invoke(2UL, "response.copy"))
  guard (commands.pending)(w)
    is [
      { id: closed_copy, effect: Copy("closed"), },
      { effect: Copy("live"), .. } as live_copy,
    ] &&
    w.requests() is [(closed_http, _)] else {
    fail("both copies and the first tab's next request should be pending")
  }
  let w = work_update(work_update(w, SelectTab(1UL)), CloseTab)
  assert_eq(w.tabs.active_id(), 2UL)
  assert_eq((commands.pending)(w), [live_copy])
  assert_true(w.requests().is_empty())
  let history = w.history_json()
  let revision = w.history_revision()

  let w = work_update(w, (commands.on_result)(closed_copy, Denied))
  let w = work_update(
    w,
    Host(Reply(closed_http, Ok({ status: 500, elapsed_ms: 4, body: "late", }))),
  )
  assert_eq(w.tabs.length(), 1)
  assert_true(w.tabs.active().phase is Received(201, 2, "live"))
  assert_eq(w.tabs.active().notice, "Copying")
  assert_eq((commands.pending)(w), [live_copy])
  assert_eq(w.history_json(), history)
  assert_eq(w.history_revision(), revision)
  let w = work_update(w, (commands.on_result)(live_copy.id, Done))
  assert_eq(w.tabs.active().notice, "Copied")
  assert_true((commands.pending)(w).is_empty())
}

///|
test "resize and shared appearance reach background and newly opened tabs" {
  let body = "hello 🙂".repeat(80)
  let w = work_update(workspace(width=790.0), Invoke(1UL, "request.send"))
  let w = work_update(
    w,
    Host(Reply(1, Ok({ status: 200, elapsed_ms: 1, body, }))),
  )
  let original_rows = w.tabs.active().lines.length()
  let history = w.history_json()
  let w = work_update(w, NewTab)
  let url = "https://nativebit.test/second"
  let w = work_update(w, Draft(2UL, Input(Submit(url))))
  let requests = w.requests()
  assert_true(requests is [(_, { url: live_url, .. })] && live_url == url)
  let w = work_update(w, Host(RestoreAppearance(3)))
  guard work_resize(w, 1800, 1320, 2.0) is Some(resize) else {
    fail("scaled host resize did not produce a message")
  }
  let w = work_update(w, resize)
  assert_eq(w.tabs.active_id(), 2UL)
  assert_eq(w.appearance(), 3)
  assert_eq(w.requests(), requests)
  assert_true(work_resize(w, 1800, 1320, 2.0) is None)

  let w = work_update(w, SelectTab(1UL))
  let received = w.tabs.active()
  assert_true(work_resize(w, 1800, 1320, 2.0) is None)
  assert_eq(w.appearance(), 3)
  assert_true(received.phase is Received(200, 1, text) && text == body)
  assert_true(received.lines.length() > original_rows)
  assert_eq(received.lines.map(row => row.text).join(""), body)
  assert_eq(w.history_json(), history)
  let w = work_update(w, NewTab)
  assert_true(work_resize(w, 1800, 1320, 2.0) is None)
  assert_eq(w.appearance(), 3)
  assert_eq(w.history_json(), history)
  assert_eq(w.requests(), requests)
  assert_true(w.tabs.active().phase is Ready)
}
