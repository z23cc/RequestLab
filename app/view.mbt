///|
fn label(
  text : String,
  size : Float,
  color : @nb.Color,
) -> @element.Element[Msg] {
  @element.text(text, size_pt=size, color~, wrap=false)
}

///|
fn toolbar(s : State, t : @base.Theme) -> @element.Element[Msg] {
  let narrow = s.width < 530
  let controls = if narrow {
    { ..t, font_size_pt: 12.0, padding_pt: 4.0, }
  } else {
    t
  }
  let mark = @base.row(
      [10.0F, 20.0F, 14.0F].map(h => {
        @element.div().w_pt(4.0).h_pt(h).radius(2.0).bg(t.bg_surface)
      }),
      gap=3.0,
    )
    .align_items(Center)
    .justify_content(Center)
    .w_pt(32.0)
    .h_pt(32.0)
    .radius(9.0)
    .bg(t.accent)
    .ax_hidden()
  let items : Array[@element.Element[Msg]] = []
  if s.width >= 360 {
    items.push(mark)
  }
  items.push(
    label("RequestLab", if narrow { 17.0 } else { 21.0 }, t.text_primary),
  )
  items.push(@base.spacer())
  items.push(
    @base.toggle_switch(
      "Compact",
      s.shared.compact,
      ToggleDensity,
      controls,
      114UL,
    ).w_pt(if narrow { 100.0 } else { 126.0 }),
  )
  items.push(
    @base.toggle_switch(
      if narrow {
        "Dark"
      } else {
        "Dark mode"
      },
      s.shared.dark,
      ToggleDark,
      controls,
      115UL,
    ).w_pt(if narrow { 80.0 } else { 138.0 }),
  )
  @base.row(items, gap=if narrow { 4.0 } else { t.space(Sm) })
  .align_items(Center)
  .h_pt(34.0)
}

///|
fn request_bar(
  s : State,
  t : @base.Theme,
  busy : Bool,
  disabled~ : Bool = false,
) -> @element.Element[Msg] {
  let selector = @base.segmented_control(
    "Method",
    [
      @base.RadioOption::new(110UL, "GET", SetMethod(Get)),
      @base.RadioOption::new(111UL, "POST", SetMethod(Post)),
    ],
    if s.verb == Get {
      110UL
    } else {
      111UL
    },
    t,
    109UL,
    disabled=busy,
  )
  let field = @base.text_input_view(
      s.input,
      ev => Input(ev),
      { ..t, bg_input: t.bg_elevated, },
      101UL,
      label="Request URL",
      show_label=false,
      input_h_pt=40.0,
      disabled=busy,
      show_clear=s.width >= 360,
    )
    .w_pt(0.0)
    .flex_grow(1.0)
  let action = @base.button(
      if busy {
        "Cancel"
      } else {
        "Send"
      },
      if busy {
        Cancel
      } else {
        Send
      },
      if busy {
        { ..t, accent: t.text_error, }
      } else {
        t
      },
      102UL,
      disabled~,
      primary=true,
    )
    .h_pt(40.0)
    .w_pt(if s.width < 530 { 78.0 } else { 108.0 })
  if s.width < 530 {
    @base.column(
      [
        @base.row([
          label("Request", t.font_size_pt, t.text_primary),
          @base.spacer(),
          selector,
        ])
        .align_items(Center)
        .h_pt(40.0),
        @base.row([field, action], gap=t.space(Sm))
        .align_items(Center)
        .h_pt(40.0),
      ],
      gap=t.space(Sm),
    )
  } else {
    @base.row([selector, field, action], gap=t.space(Md))
    .align_items(Center)
    .h_pt(40.0)
  }
}

///|
fn card(
  content : @element.Element[Msg],
  t : @base.Theme,
  height : Float,
) -> @element.Element[Msg] {
  content
  .h_pt(height)
  .padding(t.space(Md))
  .bg(t.bg_elevated)
  .radius(t.radius_pt + 4.0)
  .border(1.0, t.border)
  .overflow(Clip)
}

///|
fn view(s : State) -> @element.Element[Msg] {
  let t = @base.Theme::resolve(
    if s.shared.dark {
      Dark
    } else {
      Light
    },
    density=if s.shared.compact { Compact } else { Regular },
  )
  let (wide, pad, gap) = panel_layout(s.width, t)
  let busy = s.phase is Loading(_)
  let bar_h = if s.width < 530 { 80.0F + t.space(Sm) } else { 40.0F }
  let height = Float::from_int(s.height) - 2.0 * (pad + gap) - 34.0 - bar_h
  let (edit, reply) = card_inputs(s, t, wide, gap, busy, height)
  let left = editor_card(edit)
  let right = response_card(reply)
  let panels = if wide {
    @base.row(
      [left.w_pt(0.0).flex_grow(1.0), right.w_pt(0.0).flex_grow(1.0)],
      gap~,
    )
  } else {
    @base.column([left, right], gap~)
  }
  let page = @base.column(
      [toolbar(s, t), request_bar(s, t, busy), panels.h_pt(height)],
      gap~,
    )
    .w(Pct(100.0))
    .h(Pct(100.0))
    .padding(pad)
    .bg(t.bg_surface)
    .overflow(Clip)
  @base.focus_scope(page)
}

///|
fn card_inputs(
  s : State,
  t : @base.Theme,
  wide : Bool,
  gap : Float,
  busy : Bool,
  height : Float,
) -> (EditorInput, ResponseInput) {
  let edit_h = if wide {
    height
  } else {
    let min_h : Float = if s.pane == History {
      (104.0F + Float::from_int(s.shared.history.length()) * 30.0).max(156.0)
    } else {
      156.0
    }
    ((height - gap) * 0.45).max(min_h).min(320.0)
  }
  let reply_h = if wide { height } else { (height - gap - edit_h).max(100.0) }
  let edit : EditorInput = {
    theme: t,
    width: s.width,
    height: edit_h,
    busy,
    composing: composing(s),
    verb: s.verb,
    pane: s.pane,
    field: if s.pane == JsonBody {
      s.payload
    } else {
      s.headers
    },
    history: if s.pane == History {
      s.shared.history
    } else {
      []
    },
    json_error: s.json_error,
    error_focus_key: s.error_focus_key,
  }
  let reply : ResponseInput = {
    theme: t,
    height: reply_h,
    phase: match s.phase {
      Ready => Ready
      Loading(_) => Loading
      Failed(reason) => Failed(reason)
      Cancelled => Cancelled
      Received(code, ms, body) => Received(code, ms, !body.is_empty())
    },
    copying: !s.pending.is_empty(),
    notice: s.notice,
    list: s.list,
    rows: { items: s.lines, },
    query: s.query,
    hits: s.hits,
    list_key: s.list_key,
    find_focus_key: s.find_focus_key,
  }
  (edit, reply)
}
