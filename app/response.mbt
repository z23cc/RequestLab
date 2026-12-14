///|
fn search(s : ResponseInput, t : @base.Theme) -> @element.Element[Msg] {
  let has_query = !s.query.edit.committed_text().is_empty()
  let count = if has_query {
    if s.hits == 1 {
      "1 match"
    } else {
      "\{s.hits} matches"
    }
  } else {
    let n = if s.rows.items.is_empty() {
      0
    } else {
      s.rows.items[s.rows.items.length() - 1].number
    }
    if n == 1 {
      "1 line"
    } else {
      "\{n} lines"
    }
  }
  let small = { ..t, padding_pt: 5.0, font_size_pt: 13.0, }
  @base.row(
    [
      label("Find", t.label_size_pt, t.text_muted),
      @base.text_input_view(
        s.query,
        event => Find(event),
        small,
        104UL,
        label="Find in response",
        show_label=false,
        input_h_pt=28.0,
        show_clear=true,
      )
      .key(
        if s.find_focus_key == 0UL {
          0UL
        } else {
          0x300000UL + s.find_focus_key
        },
      )
      .focus_scope(autofocus=s.find_focus_key != 0UL)
      .w_pt(0.0)
      .flex_grow(1.0),
      label(
        count,
        t.label_size_pt,
        if has_query {
          t.accent
        } else {
          t.text_muted
        },
      ).ax(role=Status, label=count),
    ],
    gap=t.space(Sm),
  )
  .align_items(Center)
  .h_pt(28.0)
}

///|
fn response(
  s : ResponseInput,
  t : @base.Theme,
  height : Float,
) -> @element.Element[Msg] {
  let (status, tone, detail) : (String, @base.BadgeTone, String) = match
    s.phase {
    Ready => ("Idle", Neutral, "Send a request to see the response.")
    Loading => ("Sending", Highlight, "Waiting for a response…")
    Cancelled => ("Cancelled", Neutral, "Request cancelled.")
    Failed(reason) => ("Failed", Negative, reason)
    Received(code, _, _) =>
      (
        "HTTP \{code}",
        if code < 400 {
          Highlight
        } else {
          Negative
        },
        "Empty response body",
      )
  }
  let info = [
    label("Response", t.font_size_pt, t.text_primary),
    @base.status_badge(status, tone, t),
  ]
  if s.phase is Received(_, ms, nonempty) {
    info.push(label("\{ms} ms", t.label_size_pt, t.text_muted))
    if nonempty {
      info.push(@base.spacer())
      info.push(
        @base.button(
          if s.notice == "" {
            "Copy"
          } else {
            s.notice
          },
          Copy,
          { ..t, font_size_pt: t.label_size_pt, padding_pt: 5.0, },
          103UL,
          disabled=s.copying,
        ).h_pt(28.0),
      )
    }
  }
  let heading = @base.row(info, gap=t.space(Sm)).h_pt(34.0).align_items(Center)
  let has_body = s.phase is Received(_, _, true)
  let gap = t.space(Sm)
  let tools = [heading, @base.divider(t)]
  if has_body {
    tools.push(search(s, t).h_pt(28.0 + gap).padding_xy(0.0, gap / 2.0))
  }
  let h = (height - 35.0 - gap - (if has_body { 28.0 + gap } else { 0.0 })).max(
    28.0,
  )
  let content = if has_body && s.rows.items.is_empty() {
    @base.column([label("No matching text", t.font_size_pt, t.text_muted)])
    .h_pt(h)
    .align_items(Center)
    .justify_content(Center)
  } else if has_body {
    @base.virtual_list_view(
      s.list,
      event => List(event),
      t,
      s.list_key,
      s.rows.items.length(),
      h.to_double(),
      fn(i, active, _) {
        let row = s.rows.items[i]
        let number = if row.continuation &&
          i > 0 &&
          s.rows.items[i - 1].number == row.number {
          ""
        } else {
          row.number.to_string()
        }
        @base.row(
          [
            @base.row([
              @element.text(
                number,
                code=[],
                size_pt=11.0,
                color=t.text_muted,
                wrap=false,
              ),
            ])
            .w_pt(46.0)
            .h_pt(Float::from_double(t.row_h_pt))
            .padding_xy(6.0, 0.0)
            .align_items(Center)
            .justify_content(End)
            .bg(t.bg_input)
            .ax_hidden(),
            @element.text(
              row.text,
              code=row.spans(t),
              size_pt=13.0,
              color=t.text_primary,
              wrap=false,
            )
            .flex_grow(1.0)
            .w_pt(0.0)
            .ax_hidden(),
          ],
          gap=t.space(Sm),
        )
        .align_items(Center)
        .bg(if active { t.bg_hover } else { t.bg_elevated })
        .ax(role=Row, label="Line \{row.number}: \{row.text}")
      },
    )
    .w(Auto)
    .ax(role=List, label="Response body")
  } else {
    let color = if tone == Negative { t.text_error } else { t.text_muted }
    let items : Array[@element.Element[Msg]] = []
    if s.phase is Ready && h > 115.0 {
      items.push(
        @base.column([label("{  }", 22.0, t.accent)])
        .w_pt(56.0)
        .h_pt(52.0)
        .bg(t.bg_selected)
        .radius(14.0)
        .align_items(Center)
        .justify_content(Center)
        .ax_hidden(),
      )
    }
    items.push(@element.text(detail, size_pt=t.font_size_pt, color~))
    @base.column(items, gap=t.space(Md))
    .h_pt(h)
    .align_items(Center)
    .justify_content(Center)
  }
  tools.push(@base.column([content]).padding_xy(0.0, gap / 2.0))
  @base.column(tools)
}
