///|
test "workspace keeps each draft and ignores inactive edits and actions" {
  let w = workspace()
  assert_eq(w.tabs.active_id(), 1UL)
  let url = "https://nativebit.test/first"
  let body = "{\"tab\":1}"
  let w = work_update(
    w,
    Draft(1UL, Input(Edit(@engine.TextEditState::new(text=url)))),
  )
  let w = work_update(w, Draft(1UL, SetMethod(Post)))
  let w = work_update(
    w,
    Draft(1UL, EditBody(Edit(@engine.TextEditState::new(text=body)))),
  )
  let w = work_update(w, Invoke(1UL, "tab.new"))
  assert_eq(w.tabs.active_id(), 2UL)
  assert_true(w.tabs.active().verb is Get)
  let second = "https://nativebit.test/second"
  let w = work_update(
    w,
    Draft(2UL, Input(Edit(@engine.TextEditState::new(text=second)))),
  )
  let w = work_update(w, Draft(1UL, SetMethod(Get)))
  let w = work_update(w, Invoke(1UL, "body.format"))
  let w = work_update(w, Invoke(1UL, "tab.close"))
  assert_eq(w.tabs.length(), 2)
  assert_eq(w.tabs.active_id(), 2UL)
  let w = work_update(w, SelectTab(1UL))
  let draft = w.tabs.active()
  assert_true(draft.verb is Post)
  assert_eq(draft.input.edit.committed_text(), url)
  assert_eq(draft.payload.edit.committed_text(), body)
  let w = work_update(w, Invoke(1UL, "body.format"))
  assert_eq(w.tabs.active().payload.edit.committed_text(), "{\n  \"tab\": 1\n}")
  let w = work_update(w, Invoke(1UL, "tab.next"))
  assert_eq(w.tabs.active_id(), 2UL)
  assert_eq(w.tabs.active().input.edit.committed_text(), second)
}

///|
test "workspace blocks concurrent sends and delivers a reply to its inactive draft" {
  let w = workspace()
  let w = work_update(w, Invoke(1UL, "tab.new"))
  let second = "https://nativebit.test/second"
  let w = work_update(
    w,
    Draft(2UL, Input(Edit(@engine.TextEditState::new(text=second)))),
  )
  let w = work_update(w, Draft(2UL, SetMethod(Post)))
  let w = work_update(w, SelectTab(1UL))
  let w = work_update(w, Invoke(1UL, "request.send"))
  guard w.request() is Some((ticket, request)) else { fail("no request") }
  let w = work_update(w, SelectTab(2UL))
  assert_eq(w.tabs.active_id(), 2UL)
  let w = work_update(w, Invoke(2UL, "request.send"))
  let w = work_update(w, Draft(2UL, Send))
  let w = work_update(w, Invoke(1UL, "request.cancel"))
  assert_eq(w.request(), Some((ticket, request)))
  assert_true(w.tabs.active().request() is None)
  let reply : Msg = Reply(
    ticket,
    Ok({ status: 200, elapsed_ms: 7, body: "first", }),
  )
  let w = work_update(w, Host(reply))
  assert_true(w.request() is None)
  assert_eq(w.tabs.active_id(), 2UL)
  assert_true(w.tabs.active().phase is Ready)
  guard w.tabs.get(1UL) is Some(first) else { fail("missing first draft") }
  assert_true(first.phase is Received(200, 7, "first"))
  assert_eq(w.history_revision(), 1)
  let w = work_update(w, Host(reply))
  assert_eq(w.history_revision(), 1)
  let reused = work_update(w, Draft(2UL, Reuse(0)))
  assert_true(reused.tabs.active().verb is Get)
  assert_eq(reused.tabs.active().input.edit.committed_text(), request.url)
  assert_true(reused.request() is None)
  let w = work_update(w, Invoke(2UL, "request.send"))
  guard w.request() is Some((next, { verb: Post, url, .. })) else {
    fail("second draft could not send after the reply")
  }
  assert_eq(url, second)
  assert_true(next > ticket)
  let w = work_update(w, Invoke(2UL, "request.cancel"))
  assert_true(w.request() is None)
}

///|
test "workspace cancels a closed draft and rejects its late events" {
  let w = workspace()
  let w = work_update(w, Invoke(1UL, "tab.new"))
  let w = work_update(w, SelectTab(1UL))
  let w = work_update(w, Invoke(1UL, "request.send"))
  guard w.request() is Some((closed, _)) else { fail("no request to cancel") }
  let w = work_update(w, Invoke(1UL, "tab.close"))
  assert_eq(w.tabs.active_id(), 2UL)
  assert_true(w.tabs.get(1UL) is None)
  assert_true(w.request() is None)
  let w = work_update(w, Draft(1UL, SetMethod(Post)))
  let w = work_update(w, Invoke(1UL, "tab.new"))
  let w = work_update(w, SelectTab(1UL))
  assert_eq(w.tabs.active_id(), 2UL)
  assert_eq(w.tabs.length(), 1)
  assert_true(w.tabs.active().verb is Get)
  let second = "https://nativebit.test/second"
  let w = work_update(
    w,
    Draft(2UL, Input(Edit(@engine.TextEditState::new(text=second)))),
  )
  let w = work_update(w, Invoke(2UL, "request.send"))
  guard w.request() is Some((live, request)) else { fail("no new request") }
  assert_true(live > closed)
  let w = work_update(
    w,
    Host(Reply(closed, Ok({ status: 200, elapsed_ms: 1, body: "late", }))),
  )
  assert_eq(w.request(), Some((live, request)))
  assert_eq(w.history_revision(), 0)
  let w = work_update(
    w,
    Host(Reply(live, Ok({ status: 201, elapsed_ms: 2, body: "live", }))),
  )
  assert_true(w.tabs.active().phase is Received(201, 2, "live"))
  assert_eq(w.history_revision(), 1)
}

///|
test "workspace limits new drafts to four and reopens capacity on close" {
  let mut w = workspace()
  for _ in 0..<3 {
    w = work_update(w, Invoke(w.tabs.active_id(), "tab.new"))
  }
  assert_eq(w.tabs.length(), 4)
  let last = w.tabs.active_id()
  w = work_update(w, Invoke(last, "tab.new"))
  assert_eq(w.tabs.active_id(), last)
  assert_eq(w.tabs.length(), 4)
  w = work_update(w, Invoke(last, "tab.close"))
  assert_eq(w.tabs.length(), 3)
  w = work_update(w, Invoke(w.tabs.active_id(), "tab.new"))
  assert_eq(w.tabs.length(), 4)
  assert_true(w.tabs.get(last) is None)
}

///|
test "a reply updates open commands without redirecting an old selection" {
  let busy = work_update(workspace(), Invoke(1UL, "request.send"))
  let open = work_update(busy, Invoke(1UL, "palette.open"))
  let cancel = open.choices[1].id
  assert_eq(catalog(open).id_for(cancel), Some("request.cancel"))
  let reply : WorkMsg = Host(
    Reply(1, Ok({ status: 200, elapsed_ms: 1, body: "ok", })),
  )
  let selected = work_update(open, Palette(SetActive(1)))
  let completed = work_update(selected, reply)
  assert_true(completed.palette.open)
  assert_eq(completed.palette.active, -1)
  let names = completed.choices.map(item => catalog(completed).id_for(item.id))
  assert_false(names.contains(Some("request.cancel")))
  assert_true(names.contains(Some("request.send")))
  assert_true(names.contains(Some("response.find")))
  assert_true(names.contains(Some("response.copy")))
  let stale = work_update(completed, Palette(ActivateId(cancel)))
  assert_true(stale.palette.open)
  assert_true(stale.request() is None)
  let last = open.choices.length() - 1
  let kept = work_update(work_update(open, Palette(SetActive(last))), reply)
  assert_eq(kept.choices[kept.palette.active].id, open.choices[last].id)
}

///|
test "a JSON diagnostic survives switching tabs without another autofocus" {
  let w = work_update(workspace(), Draft(1UL, SetMethod(Post)))
  let w = work_update(
    w,
    Draft(1UL, EditBody(Edit(@engine.TextEditState::new(text="[")))),
  )
  let w = work_update(w, Invoke(1UL, "body.format"))
  assert_true(w.tabs.active().error_focus_key != 0UL)
  let next = work_update(work_update(w, NewTab), SelectTab(1UL))
  assert_true(next.tabs.active().json_error)
  assert_eq(next.tabs.active().error_focus_key, 0UL)
  let retried = work_update(next, Invoke(1UL, "body.format"))
  assert_true(retried.tabs.active().error_focus_key != 0UL)
}
