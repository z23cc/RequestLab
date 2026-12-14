///|
fn memo_render_counts(
  views : WorkViews,
  w : Workspace,
) -> ((UInt64, UInt64), (UInt64, UInt64)) {
  ignore(views.render(w))
  let editor = views.editor.stats()
  let response = views.response.stats()
  ((editor.builds, editor.reuses), (response.builds, response.reuses))
}

///|
test "workspace card memos reuse unchanged views and rebuild for tab identity and theme" {
  let views = WorkViews::new()
  let first = workspace()
  assert_eq(memo_render_counts(views, first), ((1UL, 0UL), (1UL, 0UL)))
  assert_eq(memo_render_counts(views, first), ((1UL, 1UL), (1UL, 1UL)))
  assert_eq(memo_render_counts(views, first), ((1UL, 2UL), (1UL, 2UL)))

  let second = work_update(first, NewTab)
  assert_eq(second.tabs.active_id(), 2UL)
  assert_eq(memo_render_counts(views, second), ((2UL, 2UL), (2UL, 2UL)))
  let first = work_update(second, SelectTab(1UL))
  assert_eq(first.tabs.active_id(), 1UL)
  assert_eq(memo_render_counts(views, first), ((3UL, 2UL), (3UL, 2UL)))

  let dark = work_update(first, Draft(1UL, ToggleDark))
  assert_eq(dark.appearance(), 1)
  assert_eq(memo_render_counts(views, dark), ((4UL, 2UL), (4UL, 2UL)))
  assert_eq(memo_render_counts(views, dark), ((4UL, 3UL), (4UL, 3UL)))
}

///|
test "a background reply invalidates only the visible History card" {
  for (pane, expected_editor) in [(Headers, (1UL, 1UL)), (History, (2UL, 0UL))] {
    let views = WorkViews::new()
    let w = work_update(workspace(), Invoke(1UL, "request.send"))
    let w = work_update(w, NewTab)
    let w = work_update(w, Draft(2UL, Open(pane)))
    let w = work_update(w, Invoke(2UL, "request.send"))
    guard w.requests() is [(background, _), (active, active_request)] else {
      fail("expected requests from both tabs")
    }
    assert_true(w.tabs.active().pane == pane)
    assert_eq(memo_render_counts(views, w), ((1UL, 0UL), (1UL, 0UL)))

    let w = work_update(
      w,
      Host(
        Reply(background, Ok({ status: 201, elapsed_ms: 3, body: "other", })),
      ),
    )
    assert_eq(w.tabs.active_id(), 2UL)
    assert_eq(w.tabs.active().request(), Some((active, active_request)))
    assert_eq(w.history_revision(), 1)
    assert_eq(memo_render_counts(views, w), (expected_editor, (1UL, 1UL)))

    let w = work_update(
      w,
      Host(Reply(active, Ok({ status: 200, elapsed_ms: 6, body: "active", }))),
    )
    assert_true(w.tabs.active().phase is Received(200, 6, "active"))
    let (builds, reuses) = expected_editor
    assert_eq(
      memo_render_counts(views, w),
      ((builds + 1UL, reuses), (2UL, 1UL)),
    )
  }
}

///|
test "Find and editor selection invalidate their own card" {
  let views = WorkViews::new()
  let headers = @engine.TextEditState::new(text="X-Example: one")
  let w = work_update(workspace(), Draft(1UL, EditHeaders(Edit(headers))))
  let w = work_update(w, Invoke(1UL, "request.send"))
  guard w.requests() is [(ticket, _)] else { fail("expected a live request") }
  let w = work_update(
    w,
    Host(
      Reply(ticket, Ok({ status: 200, elapsed_ms: 4, body: "alpha\nbeta", })),
    ),
  )
  assert_eq(memo_render_counts(views, w), ((1UL, 0UL), (1UL, 0UL)))

  let query = @engine.TextEditState::new(text="beta")
  let found = work_update(w, Draft(1UL, Find(Edit(query))))
  assert_eq(found.tabs.active().hits, 1)
  assert_eq(memo_render_counts(views, found), ((1UL, 1UL), (2UL, 0UL)))

  let selection = { ..headers, anchor: 0, focus: 4, }
  let selected = work_update(found, Draft(1UL, EditHeaders(Edit(selection))))
  assert_eq(selected.tabs.active().headers.edit.edit, selection)
  assert_eq(selected.tabs.active().hits, 1)
  assert_eq(memo_render_counts(views, selected), ((2UL, 1UL), (2UL, 1UL)))
  assert_eq(memo_render_counts(views, selected), ((2UL, 2UL), (2UL, 2UL)))
}
