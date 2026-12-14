///|
fn work_view(w : Workspace) -> @element.Element[WorkMsg] {
  let id = w.tabs.active_id()
  let s = w.tabs.active()
  let t = @base.Theme::resolve(
    if s.dark {
      Dark
    } else {
      Light
    },
    density=if s.compact { Compact } else { Regular },
  )
  let (wide, pad, gap) = panel_layout(s.width, t)
  let small = { ..t, padding_pt: 5.0, font_size_pt: 13.0, }
  let actions = catalog(w)
  let invoke = key => Invoke(id, key)
  let lift = msg => draft_message(id, msg)
  let button = (title, key, k) => {
    @base.button(
      title,
      invoke(key),
      small,
      k,
      disabled=actions.resolve(key) is None,
    ).h_pt(30.0)
  }
  let tools = @base.row(
    [
      button("+ New", "tab.new", 700UL),
      button("Close", "tab.close", 701UL),
      button("Commands", "palette.open", 702UL),
    ],
    gap=6.0,
  ).align_items(Center)
  let header = toolbar(s, t).map(lift)
  let stacked = s.width < 720
  let heading = if stacked {
    @base.column([header, tools], gap=6.0).h_pt(70.0)
  } else {
    @base.row([header.w_pt(0.0).flex_grow(1.0), tools], gap~)
    .align_items(Center)
    .h_pt(34.0)
  }
  let entries = w.tabs
    .ids()
    .map(key => {
      let label = if s.width < 530 { "R\{key}" } else { "Request \{key}" }
      let busy = w.tabs.get(key) is Some(d) && d.phase is Loading(_)
      @base.TabItem::new(
        0x100000UL + key,
        if busy {
          label + "…"
        } else {
          label
        },
        SelectTab(key),
      )
    })
  let bar_h = if s.width < 530 { 80.0F + t.space(Sm) } else { 40.0F }
  let header_h = if stacked { 70.0F } else { 34.0F }
  let tab_h = Float::from_double(t.row_h_pt).max(34.0) + 1.0
  let height = (Float::from_int(s.height) -
  2.0 * pad -
  3.0 * gap -
  header_h -
  tab_h -
  bar_h).max(120.0)
  let busy = s.phase is Loading(_)
  let disabled = actions.resolve(
      if busy {
        "request.cancel"
      } else {
        "request.send"
      },
    )
    is None
  let bar = w.tabs.view(d => request_bar(d, t, busy, disabled~), draft_message)
  let (left, right) = draft_cards(s, t, wide, gap, busy, height)
  let editor = actions.bind(left.map(lift), invoke, context="editor")
  let reply = actions.bind(right.map(lift), invoke, context="response")
  let panels = if wide {
    @base.row(
      [editor.w_pt(0.0).flex_grow(1.0), reply.w_pt(0.0).flex_grow(1.0)],
      gap~,
    )
  } else {
    @base.column([editor, reply], gap~)
  }
  let panel = @base.column([bar, panels.h_pt(height)], gap~).key(
    0x200000UL + id,
  )
  let tabs = @base.tabs(
    "Requests",
    entries,
    0x100000UL + id,
    panel,
    small,
    710UL,
    gap~,
    disabled=composing(s),
  )
  let page = @base.column([heading, tabs], gap~)
    .w(Pct(100.0))
    .h(Pct(100.0))
    .padding(pad)
    .bg(t.bg_surface)
    .overflow(Clip)
  let root = actions.bind(@base.focus_scope(page), invoke)
  let palette = @base.command_palette_view(
    w.palette,
    event => {
      // Resolve the row against the rendered choices before a reply can reorder them.
      if event is Activate(row) {
        let matches = @base.filter_commands(
          w.choices,
          w.palette.query.committed_text(),
        )
        if row >= 0 && row < matches.length() {
          Palette(ActivateId(matches[row].id))
        } else {
          Palette(ActivateId(0U))
        }
      } else {
        Palette(event)
      }
    },
    t,
    720UL,
    w.choices,
    width_pt=(Float::from_int(s.width) - 32.0).min(460.0).max(180.0),
    list_h_pt=(s.height - 160).to_double().min(300.0).max(40.0),
    placeholder_header="Commands",
  )
  @element.layer_stack(
    root,
    match palette {
      Some(entry) => [entry]
      None => []
    },
  )
}
