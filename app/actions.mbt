///|
let max_tabs = 4

///|
fn catalog(w : Workspace) -> @base.ActionCatalog[WorkMsg] {
  let s = w.tabs.active()
  let id = w.tabs.active_id()
  let ready = !w.jump.open && !w.palette.open && !composing(s)
  let busy = s.phase is Loading(_)
  let body = s.phase is Received(_, _, text) && !text.is_empty()
  let multiple = w.tabs.length() > 1
  let actions : Array[@base.Action[WorkMsg]] = [
    @base.action(
      "tab.new",
      "New request",
      NewTab,
      shortcut="F2",
      enabled=ready && w.tabs.length() < max_tabs,
    ),
    @base.action(
      "tab.close",
      "Close request",
      CloseTab,
      shortcut="Shift+F2",
      enabled=ready && multiple,
    ),
    @base.action(
      "tab.next",
      "Next request",
      NextTab,
      shortcut="F6",
      enabled=ready && multiple,
    ),
    @base.action(
      "request.send",
      "Send request",
      Draft(id, Send),
      shortcut="Primary+Enter",
      enabled=ready && !busy && w.ticket < max_request_ticket,
    ),
    @base.action(
      "request.cancel",
      "Cancel request",
      Draft(id, Cancel),
      shortcut="Escape",
      enabled=ready && busy,
    ),
    @base.action(
      "body.format",
      "Format JSON",
      Draft(id, Format),
      context="editor",
      shortcut="Primary+Shift+F",
      enabled=ready && !busy && s.verb == Post && s.pane == JsonBody,
    ),
    @base.action(
      "response.find",
      "Find in response",
      FocusFind,
      shortcut="Primary+F",
      enabled=ready && body,
    ),
    @base.action(
      "response.copy",
      "Copy response",
      Draft(id, Copy),
      context="response",
      shortcut="Primary+Shift+C",
      enabled=ready && body && s.pending.is_empty(),
    ),
    @base.action(
      "theme.toggle",
      "Toggle dark mode",
      Draft(id, ToggleDark),
      enabled=ready,
    ),
    @base.action(
      "density.toggle",
      "Toggle compact mode",
      Draft(id, ToggleDensity),
      enabled=ready,
    ),
    @base.action(
      "palette.open",
      "Show commands",
      Palette(Open),
      shortcut="Primary+Shift+P",
      enabled=ready,
    ),
    @base.action(
      "palette.close",
      "Dismiss commands",
      Palette(Close),
      context="palette",
      shortcut="Escape",
      enabled=w.palette.open && !w.palette.query.has_marked(),
    ),
  ]
  @base.ActionCatalog::new(actions, primary_mod=w.primary) catch {
    _ => abort("invalid RequestLab action declarations")
  }
}

///|
pub fn Workspace::actions_json(self : Workspace) -> String {
  catalog(self).json()
}

///|
pub fn Workspace::invoke(self : Workspace, key : String) -> WorkMsg? {
  if catalog(self).resolve(key) is Some(_) {
    Some(Invoke(self.tabs.active_id(), key))
  } else {
    None
  }
}

///|
fn draft_message(id : UInt64, msg : Msg) -> WorkMsg {
  match msg {
    Send => Invoke(id, "request.send")
    Cancel => Invoke(id, "request.cancel")
    Format => Invoke(id, "body.format")
    Copy => Invoke(id, "response.copy")
    ToggleDark => Invoke(id, "theme.toggle")
    ToggleDensity => Invoke(id, "density.toggle")
    _ => Draft(id, msg)
  }
}
