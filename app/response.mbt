///|
fn response(
  s : State,
  t : @base.Theme,
  height : Float,
) -> @element.Element[Msg] {
  let (status, tone, detail) : (String, @base.BadgeTone, String) = match
    s.phase {
    Ready => ("Idle", Neutral, "Send a request to see the response.")
    Loading(_) => ("Sending", Highlight, "Waiting for a response…")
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
  if s.phase is Received(_, ms, body) {
    info.push(label("\{ms} ms", t.label_size_pt, t.text_muted))
    if !body.is_empty() {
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
          disabled=!s.pending.is_empty(),
        ).h_pt(28.0),
      )
    }
  }
  let heading = @base.row(info, gap=t.space(Sm)).h_pt(34.0).align_items(Center)
  let h = (height - 35.0 - t.space(Sm)).max(32.0)
  let content = if s.phase is Received(_, _, text) && !text.is_empty() {
    @base.virtual_list_view(
      s.list,
      event => List(event),
      t,
      1000UL + s.ticket.to_uint64(),
      s.lines.length(),
      h.to_double(),
      fn(i, active, _) {
        @base.row(
          [
            @base.row([label((i + 1).to_string(), 12.0, t.text_muted)])
            .w_pt(46.0)
            .h_pt(Float::from_double(t.row_h_pt))
            .padding_xy(6.0, 0.0)
            .align_items(Center)
            .justify_content(End)
            .bg(t.bg_input)
            .ax_hidden(),
            label(s.lines[i], 13.0, t.text_primary).flex_grow(1.0).w_pt(0.0),
          ],
          gap=t.space(Sm),
        )
        .align_items(Center)
        .bg(if active { t.bg_hover } else { t.bg_elevated })
        .ax(role=Row, label=s.lines[i])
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
  @base.column([
    heading,
    @base.divider(t),
    @base.column([content]).padding_xy(0.0, t.space(Sm)),
  ])
}
