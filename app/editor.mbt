///|
fn history_url(url : String, width : Int32) -> String {
  let limit = ((panel_width(width) - 126) / 8).max(12)
  if url.length() <= limit {
    return url
  }
  let chars = url.to_array()
  if chars.length() <= limit {
    return url
  }
  let head = limit / 2
  let tail = chars.length() - (limit - head - 1)
  String::from_array(chars[:head]) + "…" + String::from_array(chars[tail:])
}

///|
fn history_list(
  s : State,
  t : @base.Theme,
  busy : Bool,
  height : Float,
) -> @element.Element[Msg] {
  if s.shared.history.is_empty() {
    return @base.column([
        label("No saved requests", t.font_size_pt, t.text_muted),
      ])
      .h_pt(height)
      .align_items(Center)
      .justify_content(Center)
  }
  let items : Array[@element.Element[Msg]] = []
  let row_h = ((height + 4.0) / Float::from_int(s.shared.history.length()) - 4.0).min(
    38.0,
  )
  for i, item in s.shared.history {
    let verb = if item.post { "POST" } else { "GET" }
    let shown = history_url(item.url, s.width)
    items.push(
      @base.button(
        "\{verb}    \{item.status}    \{shown}",
        Reuse(i),
        t,
        300UL + i.to_uint64(),
        disabled=busy,
      )
      .h_pt(row_h)
      .justify_content(Start)
      .ax_label("\{verb} \{item.status} \{item.url}"),
    )
  }
  @base.column(items, gap=4.0).h_pt(height)
}

///|
fn editor(
  s : State,
  t : @base.Theme,
  busy : Bool,
  height : Float,
) -> @element.Element[Msg] {
  let off = busy || composing(s)
  let small = { ..t, font_size_pt: t.label_size_pt, padding_pt: 6.0, }
  let edit = if s.pane == JsonBody {
    s.payload.edit.edit
  } else {
    s.headers.edit.edit
  }
  let (line, col) = @base.code_position(edit.text, edit.focus)
  let (selected, hint, clear) = match s.pane {
    Headers =>
      (
        201UL,
        if edit.text.is_empty() {
          "One Name: value per line"
        } else {
          "Ln \{line}   Col \{col}"
        },
        @base.button(
          "Clear",
          EditHeaders(Clear),
          small,
          207UL,
          disabled=off || s.headers.edit.committed_text().is_empty(),
        ),
      )
    JsonBody =>
      (
        202UL,
        "Ln \{line}   Col \{col}",
        @base.button(
          "Clear",
          EditBody(Clear),
          small,
          206UL,
          disabled=off || s.payload.edit.committed_text().is_empty(),
        ),
      )
    History =>
      (
        203UL,
        "Recent requests",
        @base.button(
          "Clear",
          ClearHistory,
          small,
          205UL,
          disabled=s.shared.history.is_empty(),
        ),
      )
  }
  let actions = [
    label(
      hint,
      t.label_size_pt,
      if s.pane == JsonBody && s.json_error {
        t.text_error
      } else {
        t.text_muted
      },
    ),
    @base.spacer(),
  ]
  if s.pane == JsonBody {
    actions.push(
      @base.button("Format", Format, small, 204UL, disabled=off).h_pt(28.0),
    )
  }
  actions.push(clear.h_pt(28.0))
  let gap = t.space(Sm)
  let h = (height - 35.0 - 28.0 - 2.0 * gap).max(36.0)
  let content = if s.pane == History {
    history_list(s, t, busy, h)
  } else {
    let json = s.pane == JsonBody
    @base.text_input_view(
      if json {
        s.payload
      } else {
        s.headers
      },
      event => if json { EditBody(event) } else { EditHeaders(event) },
      t,
      if json {
        212UL
      } else {
        211UL
      },
      label=if json { "JSON body" } else { "Request headers" },
      code=if json && !busy && edit.text.length() <= 262144 {
        @base.CodeDocument::json(edit.text).spans(t)
      } else {
        []
      },
      show_label=false,
      multiline=true,
      input_h_pt=h,
      disabled=busy,
    )
    .w(Auto)
    .h_pt(h)
    // Remount the focus scope on each failed attempt, even for the same error.
    .key(if json { 5000UL + s.error_focus_key } else { 0UL })
    .focus_scope(autofocus=json && s.json_error && s.error_focus_key != 0UL)
  }
  let panel = @base.column(
    [@base.row(actions, gap~).align_items(Center).h_pt(28.0), content],
    gap~,
  )
  @base.tabs(
    "Request",
    [
      @base.TabItem::new(201UL, "Headers", Open(Headers)),
      @base.TabItem::new(202UL, "JSON", Open(JsonBody), disabled=s.verb == Get),
      @base.TabItem::new(203UL, "History", Open(History)),
    ],
    selected,
    panel,
    t,
    200UL,
    gap~,
  )
}
