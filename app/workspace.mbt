///|
/// HTTP tickets and clipboard IDs are allocated across the window and survive tab removal.
pub struct Workspace {
  priv tabs : @element.ModuleSet[State]
  priv ticket : Int32
  priv copy_id : UInt64
  priv primary : UInt32
  priv jump : @base.ComboBoxModel
  priv palette : @base.CommandPaletteModel
  priv choices : Array[@base.CommandItem]
}

///|
pub(all) enum WorkMsg {
  Draft(UInt64, Msg)
  Host(Msg)
  SelectTab(UInt64)
  Invoke(UInt64, String)
  Jump(@base.ComboBoxEvent)
  Palette(@base.CommandPaletteEvent)
  NewTab
  CloseTab
  NextTab
  FocusFind
}

///|
pub fn workspace(
  width~ : Float = 900.0,
  height~ : Float = 600.0,
  primary~ : UInt32 = @engine.mod_meta,
) -> Workspace {
  {
    tabs: @element.ModuleSet::subscribed(
      initial_state(width~, height~),
      subscriptions,
    ),
    ticket: 0,
    copy_id: 0UL,
    primary,
    jump: @base.ComboBoxModel::closed(),
    palette: @base.CommandPaletteModel::closed(),
    choices: [],
  }
}

///|
pub fn Workspace::requests(self : Workspace) -> Array[(Int32, @http.Request)] {
  let requests : Array[(Int32, @http.Request)] = []
  for id in self.tabs.ids() {
    if self.tabs.get(id) is Some(s) && s.request() is Some(req) {
      requests.push(req)
    }
  }
  requests.sort_by((a, b) => a.0.compare(b.0))
  requests
}

///|
pub fn Workspace::appearance(self : Workspace) -> Int32 {
  self.tabs.active().appearance()
}

///|
pub fn Workspace::history_json(self : Workspace) -> String {
  self.tabs.active().history_json()
}

///|
pub fn Workspace::history_revision(self : Workspace) -> Int32 {
  self.tabs.active().history_revision()
}

///|
pub fn work_resize(
  w : Workspace,
  width : Int32,
  height : Int32,
  scale : Float,
) -> WorkMsg? {
  resize(w.tabs.active(), width, height, scale).map(event => Host(event))
}

///|
fn subscriptions(s : State) -> Array[@element.ModuleSubscription] {
  let topics : Array[@element.ModuleSubscription] = [
    Topic("window"),
    Topic("viewport"),
  ]
  if s.request() is Some((ticket, _)) {
    topics.push(Ticket("http", ticket.to_uint64()))
  }
  for command in s.pending {
    topics.push(Ticket("clipboard", command.id))
  }
  topics
}

///|
fn share(s : State, shared : WindowState) -> State {
  { ..s, shared, }
}

///|
fn apply_draft(w : Workspace, id : UInt64, msg : Msg) -> Workspace {
  guard w.tabs.get(id) is Some(s) else { return w }
  let next = match msg {
    Send | Input(Submit(_)) => {
      guard s.request() is None else { return w }
      let sent = update({ ..s, ticket: w.ticket, }, msg)
      if sent.phase is Loading(_) {
        sent
      } else {
        { ..sent, ticket: s.ticket, }
      }
    }
    Copy => {
      guard s.pending.is_empty() else { return w }
      update({ ..s, copy_id: w.copy_id, }, msg)
    }
    _ => update(s, msg)
  }
  let mut tabs = w.tabs.replace(id, next)
  if !physical_equal(next.shared, s.shared) {
    tabs = tabs.publish("window", next.shared, share)
  }
  {
    ..w,
    tabs,
    ticket: w.ticket.max(next.ticket),
    copy_id: w.copy_id.max(next.copy_id),
  }
}

///|
fn deliver(w : Workspace, msg : Msg) -> Workspace {
  let owner = match msg {
    Reply(ticket, _) => w.tabs.owner("http", ticket.to_uint64())
    Ack(token, _) => w.tabs.owner("clipboard", token)
    Resize(_, _) =>
      return { ..w, tabs: w.tabs.publish("viewport", msg, update), }
    RestoreAppearance(_) | Restore(_) =>
      return apply_draft(w, w.tabs.active_id(), msg)
    _ => return w
  }
  guard owner is Some(target) else { return w }
  apply_draft(w, target.id, msg)
}

///|
fn leave_panel(w : Workspace) -> @element.ModuleSet[State] {
  // Remounts must not repeat a previous request to focus a field.
  w.tabs.replace(w.tabs.active_id(), {
    ..w.tabs.active(),
    find_focus_key: 0UL,
    error_focus_key: 0UL,
  })
}

///|
fn palette_choices(w : Workspace) -> Array[@base.CommandItem] {
  let actions = catalog({ ..w, palette: @base.CommandPaletteModel::closed(), })
  actions
  .items()
  .filter(item => actions.id_for(item.id) != Some("palette.open"))
}

///|
fn refresh_palette(w : Workspace) -> Workspace {
  guard w.palette.open else { return w }
  let choices = palette_choices(w)
  guard w.choices != choices else { return w }
  let q = w.palette.query.committed_text()
  let old = @base.filter_commands(w.choices, q)
  let matches = @base.filter_commands(choices, q)
  let row = w.palette.active
  // If the selected action disappeared, require another explicit selection.
  let mut active = -1
  if row >= 0 && row < old.length() {
    for i, item in matches {
      if item.id == old[row].id {
        active = i
      }
    }
  }
  { ..w, choices, palette: { ..w.palette, active, bucket: 0, }, }
}

///|
/// Only include validated addresses, without query strings or fragments.
fn jump_options(w : Workspace) -> Array[@base.SelectOption] {
  w.tabs
  .ids()
  .map(id => {
    let draft = w.tabs.get(id).unwrap()
    let verb = if draft.verb == Post { "POST" } else { "GET" }
    let url = draft.input.edit.committed_text()
    let suffix = if @http.Request::new(Get, url) is Ok(_) {
      let end = url.find_by(c => c == '?' || c == '#').unwrap_or(url.length())
      " · " + url[:end].to_owned()
    } else {
      ""
    }
    @base.SelectOption::new(id, verb + " Request " + id.to_string() + suffix)
  })
}

///|
fn work_update(w : Workspace, msg : WorkMsg) -> Workspace {
  let id = w.tabs.active_id()
  let s = w.tabs.active()
  match msg {
    Host(event) => refresh_palette(deliver(w, event))
    Jump(event) => {
      guard !w.palette.open && !composing(s) else { return w }
      let (jump, outcome) = @base.combo_box_update(
        w.jump,
        event,
        jump_options(w),
        id,
      )
      let next = { ..w, jump, }
      if outcome is Picked(target) {
        work_update(next, SelectTab(target))
      } else {
        next
      }
    }
    _ if w.jump.open => w
    Palette(Open) => {
      guard !w.palette.open && !composing(s) else { return w }
      let choices = palette_choices(w)
      let (palette, _) = @base.command_palette_update(w.palette, Open, choices)
      { ..w, choices, palette, }
    }
    Palette(event) => {
      guard w.palette.open else { return w }
      let (palette, outcome) = @base.command_palette_update(
        w.palette,
        event,
        w.choices,
      )
      let next = {
        ..w,
        palette,
        choices: if palette.open {
          w.choices
        } else {
          []
        },
      }
      if outcome is Run(command) && catalog(next).id_for(command) is Some(key) {
        return work_update(next, Invoke(id, key))
      }
      next
    }
    Invoke(owner, key) => {
      guard owner == id && catalog(w).resolve(key) is Some(action) else {
        return w
      }
      work_update(w, action)
    }
    _ if w.palette.open => w
    Draft(owner, event) => {
      guard owner == id else { return w }
      match event {
        Reply(_, _)
        | Ack(_, _)
        | Resize(_, _)
        | Restore(_)
        | RestoreAppearance(_) => w
        _ => apply_draft(w, id, event)
      }
    }
    SelectTab(target) =>
      if composing(s) || id == target || w.tabs.get(target) is None {
        w
      } else {
        { ..w, tabs: leave_panel(w).activate(target), }
      }
    NewTab => {
      guard !composing(s) && w.tabs.length() < max_tabs else { return w }
      let blank = initial_state(
        width=Float::from_int(s.width),
        height=Float::from_int(s.height),
      )
      { ..w, tabs: leave_panel(w).open(share(blank, s.shared)), }
    }
    CloseTab => if composing(s) { w } else { { ..w, tabs: w.tabs.close(id), } }
    NextTab => {
      let ids = w.tabs.ids()
      for i, target in ids {
        if target == id {
          return work_update(w, SelectTab(ids[(i + 1) % ids.length()]))
        }
      }
      w
    }
    FocusFind =>
      {
        ..w,
        tabs: w.tabs.replace(id, {
          ..s,
          find_focus_key: s.find_focus_key + 1UL,
        }),
      }
  }
}

///|
pub fn work_app(
  on_updates? : (Array[(String, @element.ViewMemoStats)]) -> Unit,
) -> @element.App[Workspace, WorkMsg] {
  let views = WorkViews::new()
  {
    update: work_update,
    view: w => {
      let root = views.render(w)
      if on_updates is Some(report) {
        report([
          ("editor", views.editor.stats()),
          ("response", views.response.stats()),
        ])
      }
      root
    },
    on_host: signal => {
      match signal {
        ViewportChanged(w, h, scale) => Some(Host(viewport(w, h, scale)))
        _ => None
      }
    },
  }
}

///|
pub fn work_commands() -> @element.CommandBindings[Workspace, WorkMsg] {
  {
    pending: w => {
      let pending : Array[@element.AppCommand] = []
      for id in w.tabs.ids() {
        if w.tabs.get(id) is Some(s) {
          pending.append(s.pending)
        }
      }
      pending
    },
    on_result: (id, result) => Host(Ack(id, result)),
    append: None,
  }
}
