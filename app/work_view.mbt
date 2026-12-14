///|
let draft_tab_base = 0x100000UL

///|
fn draft_tabs(
  w : Workspace,
  t : @base.Theme,
  panel : @element.Element[WorkMsg],
  gap : Float,
) -> @element.Element[WorkMsg] {
  let s = w.tabs.active()
  let labels = fn(key : UInt64) {
    let draft = w.tabs.get(key).unwrap()
    let verb = if draft.verb == Post { "POST" } else { "GET" }
    let name = if s.width < 530 { "R\{key}" } else { "Request \{key}" }
    (verb, if draft.phase is Loading(_) { name + "…" } else { name })
  }
  let entries = w.tabs
    .ids()
    .map(key => {
      let (verb, name) = labels(key)
      @headless.Choice::new(
        draft_tab_base + key,
        verb + " " + name,
        SelectTab(key),
      )
    })
  let (list, content) = @headless.tab_parts(
    "Requests",
    entries,
    draft_tab_base + w.tabs.active_id(),
    panel,
    710UL,
    state => {
      let style = t.control_style(
        if state.selected {
          Outline
        } else {
          Ghost
        },
        disabled=state.disabled,
      )
      let tab = style.surface().gap(t.space(Sm)).padding_xy(t.padding_pt, 0.0)
      if !state.selected {
        // Reserve the same border width on inactive tabs.
        ignore(tab.border(1.0, @nb.Color::rgba(0, 0, 0, 0)))
      }
      let (verb_label, name) = labels(state.key - draft_tab_base)
      if s.width >= 720 {
        let color = if state.disabled { style.foreground } else { t.accent }
        ignore(
          tab.child(
            @element.text(
              verb_label,
              size_pt=t.label_size_pt,
              color~,
              wrap=false,
            ).ax_hidden(),
          ),
        )
      }
      let text = if state.selected || state.disabled {
        style.foreground
      } else {
        t.text_muted
      }
      tab.child(
        @element.text(name, size_pt=13.0, color=text, wrap=false).ax_hidden(),
      )
    },
    disabled=composing(s),
  )
  @base.column(
    [list.row().gap(t.space(Xs)).flex_shrink(0.0), content.col().flex_grow(1.0)],
    gap~,
  ).key(710UL)
}

///|
fn WorkViews::render(
  self : WorkViews,
  w : Workspace,
) -> @element.Element[WorkMsg] {
  let id = w.tabs.active_id()
  let s = w.tabs.active()
  let t = @base.Theme::resolve(
    if s.shared.dark {
      Dark
    } else {
      Light
    },
    density=if s.shared.compact { Compact } else { Regular },
  )
  let (wide, pad, gap) = panel_layout(s.width, t)
  let actions = catalog(w)
  let invoke = key => Invoke(id, key)
  let lift = msg => draft_message(id, msg)
  let button = (title, key, k, variant) => {
    @headless.button(
      title,
      invoke(key),
      k,
      state => {
        let style = t.control_style(
          variant,
          size=Small,
          disabled=state.disabled,
        )
        style
        .surface()
        .child(
          @element.text(
            state.label,
            size_pt=style.font_size_pt,
            color=style.foreground,
            wrap=false,
          ).ax_hidden(),
        )
      },
      disabled=actions.resolve(key) is None,
    )
  }
  let (jump, popup) = @base.combo_box_view(
    w.jump,
    event => Jump(event),
    "Switch request",
    jump_options(w),
    id,
    t,
    703UL,
    disabled=w.palette.open || composing(s),
    trigger_text="Jump to",
    search_label="Filter requests",
    width_pt=100.0,
    popup_width_pt=(Float::from_int(s.width) - 32.0).min(420.0).max(180.0),
    placement=BottomEnd,
  )
  let tools = @base.row(
    [
      button("+ New", "tab.new", 700UL, Outline),
      button("Close", "tab.close", 701UL, Ghost),
      button("Commands", "palette.open", 702UL, Outline),
      jump,
    ],
    gap=t.space(Xs),
  ).align_items(Center)
  let header = toolbar(s, t).map(lift)
  if w.jump.open {
    ignore(header.ax_hidden())
  }
  let stacked = s.width < 820
  let heading = if stacked {
    @base.column([header, tools], gap=6.0).h_pt(70.0)
  } else {
    @base.row([header.w_pt(0.0).flex_grow(1.0), tools], gap~)
    .align_items(Center)
    .h_pt(34.0)
  }
  let bar_h = if s.width < 530 { 80.0F + t.space(Sm) } else { 40.0F }
  let header_h = if stacked { 70.0F } else { 34.0F }
  let tab_h = t.control_style(Ghost).height_pt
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
  let (left, right) = card_inputs(s, t, wide, gap, busy, height)
  let owner = w.tabs.active_ref()
  let editor = actions.bind(
    self.editor.render((owner, left)),
    invoke,
    context="editor",
  )
  let reply = actions.bind(
    self.response.render((owner, right)),
    invoke,
    context="response",
  )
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
  let tabs = draft_tabs(w, t, panel, gap)
  // The picker owns editing while open. Keep its trigger in the AX tree
  // for the ListBox owner link, but don't advertise inactive draft actions.
  if w.jump.open {
    ignore(tabs.ax_hidden())
  }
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
    match (palette, popup) {
      (Some(entry), _) | (_, Some(entry)) => [entry]
      _ => []
    },
  )
}
