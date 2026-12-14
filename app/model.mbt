///|
priv enum Phase {
  Ready
  Loading(@http.Request)
  Cancelled
  Failed(String)
  Received(Int32, Int32, String)
}

///|
priv struct WindowState {
  dark : Bool
  compact : Bool
  history : Array[Recent]
  revision : Int32
}

///|
pub struct State {
  priv shared : WindowState
  priv input : @base.TextInputModel
  priv verb : @http.Method
  priv headers : @base.TextInputModel
  priv payload : @base.TextInputModel
  priv pane : Pane
  priv ticket : Int32
  priv phase : Phase
  priv list : @base.VirtualListModel
  priv document : @base.CodeDocument
  priv lines : Array[@base.CodeRow]
  priv query : @base.TextInputModel
  priv hits : Int32
  priv list_key : UInt64
  priv json_error : Bool
  priv error_focus_key : UInt64
  priv find_focus_key : UInt64
  priv width : Int32
  priv height : Int32
  priv pending : Array[@element.AppCommand]
  priv copy_id : UInt64
  priv notice : String
}

///|
#derive(Eq)
pub(all) enum Pane {
  Headers
  JsonBody
  History
}

///|
pub(all) enum Msg {
  ToggleDark
  ToggleDensity
  RestoreAppearance(Int32)
  SetMethod(@http.Method)
  Open(Pane)
  EditHeaders(@base.TextInputEvent)
  EditBody(@base.TextInputEvent)
  Format
  Restore(String)
  Reuse(Int32)
  ClearHistory
  Input(@base.TextInputEvent)
  Send
  Cancel
  Reply(Int32, Result[@http.Response, String])
  Find(@base.TextInputEvent)
  List(@base.VirtualListEvent)
  Resize(Int32, Int32)
  Copy
  Ack(UInt64, @element.CommandResult)
}

///|
pub fn initial_state(
  width~ : Float = 900.0,
  height~ : Float = 600.0,
  url~ : String = "http://127.0.0.1:36491/status",
) -> State {
  {
    shared: { dark: false, compact: false, history: [], revision: 0, },
    input: @base.TextInputModel::new(text=url),
    verb: Get,
    headers: @base.TextInputModel::new(),
    payload: @base.TextInputModel::new(text="{}"),
    pane: Headers,
    ticket: 0,
    phase: Ready,
    list: @base.VirtualListModel::new(),
    document: @base.CodeDocument::plain(""),
    lines: [],
    query: @base.TextInputModel::new(),
    hits: 0,
    list_key: 1000UL,
    json_error: false,
    error_focus_key: 0UL,
    find_focus_key: 0UL,
    width: width.to_int(),
    height: height.to_int(),
    pending: [],
    copy_id: 0UL,
    notice: "",
  }
}

///|
pub fn State::appearance(self : State) -> Int32 {
  self.shared.dark.to_int() + 2 * self.shared.compact.to_int()
}

///|
fn panel_layout(width : Int32, t : @base.Theme) -> (Bool, Float, Float) {
  if width >= 800 {
    (true, t.space(Xl), t.space(Lg))
  } else {
    (false, t.space(Md), t.space(Md))
  }
}

///|
/// Keep line breaks stable when toggling density by using the larger insets.
fn panel_width(width : Int32) -> Int32 {
  let (wide, pad, gap) = panel_layout(width, @base.Theme::resolve(Light))
  let available = width - 2 * pad.to_int()
  if wide {
    (available - gap.to_int()) / 2
  } else {
    available
  }
}

///|
pub fn State::request(self : State) -> (Int32, @http.Request)? {
  match self.phase {
    Loading(url) => Some((self.ticket, url))
    _ => None
  }
}

///|
fn composing(s : State) -> Bool {
  s.input.edit.has_marked() ||
  s.headers.edit.has_marked() ||
  s.payload.edit.has_marked() ||
  s.query.edit.has_marked()
}

///|
fn edited(s : State) -> State {
  {
    ..s,
    phase: Ready,
    notice: "",
    lines: [],
    document: @base.CodeDocument::plain(""),
    query: @base.TextInputModel::new(),
    hits: 0,
    json_error: false,
    find_focus_key: 0UL,
  }
}

///|
fn failed_draft(s : State, issue : @http.JsonIssue) -> State {
  let failed = { ..edited(s), phase: Failed(issue.message), }
  let payload : @base.TextInputModel = if issue.offset is Some(offset) {
    let edit = s.payload.edit.edit.apply_pointer_caret(offset, Downstream)
    { edit: @base.EditField::from_state(edit), }
  } else {
    s.payload
  }
  {
    ..failed,
    payload,
    pane: JsonBody,
    json_error: true,
    error_focus_key: s.error_focus_key + 1UL,
  }
}

///|
let max_request_ticket : Int32 = 2147483647

///|
fn send(s : State, address : String) -> State {
  guard !composing(s) &&
    !(s.phase is Loading(_)) &&
    s.ticket < max_request_ticket else {
    return s
  }
  let body = if s.verb == Post { s.payload.edit.committed_text() } else { "" }
  match
    @http.Request::prepare(
      s.verb,
      address,
      headers=s.headers.edit.committed_text(),
      body~,
    ) {
    Err(InvalidInput(reason)) => { ..edited(s), phase: Failed(reason), }
    Err(InvalidBody(issue)) => failed_draft(s, issue)
    Ok(request) =>
      {
        ..edited(s),
        ticket: s.ticket + 1,
        phase: Loading(request),
        list: @base.VirtualListModel::new(),
      }
  }
}

///|
fn reflow(s : State) -> State {
  let columns = ((panel_width(s.width) - 88) / 8).clamp(min=8, max=240)
  let (lines, hits) = s.document.rows(
    columns,
    query=s.query.edit.committed_text(),
  )
  {
    ..s,
    lines,
    hits,
    list: @base.VirtualListModel::new(),
    list_key: s.list_key + 1UL,
  }
}

///|
fn response_document(body : String) -> @base.CodeDocument {
  let first = body.trim()
  if first.has_prefix("{") ||
    first.has_prefix("[") ||
    first.has_prefix("\"") ||
    first == "true" ||
    first == "false" ||
    first == "null" ||
    (
      first.length() > 0 &&
      (first[0] == '-' || (first[0] >= '0' && first[0] <= '9'))
    ) {
    @base.CodeDocument::json(body)
  } else {
    @base.CodeDocument::plain(body)
  }
}

///|
fn update(s : State, msg : Msg) -> State {
  match msg {
    ToggleDark => { ..s, shared: { ..s.shared, dark: !s.shared.dark, }, }
    ToggleDensity =>
      { ..s, shared: { ..s.shared, compact: !s.shared.compact, }, }
    RestoreAppearance(prefs) =>
      if prefs >= 0 && prefs <= 3 {
        {
          ..s,
          shared: {
            ..s.shared,
            dark: (prefs & 1) != 0,
            compact: (prefs & 2) != 0,
          },
        }
      } else {
        s
      }
    Restore(raw) =>
      if s.shared.revision == 0 {
        { ..s, shared: { ..s.shared, history: load_history(raw), }, }
      } else {
        s
      }
    ClearHistory =>
      {
        ..s,
        shared: { ..s.shared, history: [], revision: s.shared.revision + 1, },
      }
    Reuse(i) => {
      guard !(s.phase is Loading(_)) &&
        !composing(s) &&
        i >= 0 &&
        i < s.shared.history.length() else {
        return s
      }
      let item = s.shared.history[i]
      let blank = initial_state(
        width=Float::from_int(s.width),
        height=Float::from_int(s.height),
        url=item.url,
      )
      {
        ..blank,
        shared: s.shared,
        verb: if item.post {
          Post
        } else {
          Get
        },
        pane: if item.post {
          JsonBody
        } else {
          Headers
        },
        ticket: s.ticket,
        copy_id: s.copy_id,
        pending: s.pending,
      }
    }
    SetMethod(verb) => {
      guard !(s.phase is Loading(_)) && !composing(s) else { return s }
      if verb == s.verb {
        s
      } else {
        edited({
          ..s,
          verb,
          pane: if verb == Post {
            JsonBody
          } else {
            Headers
          },
        })
      }
    }
    Open(pane) =>
      if composing(s) || (pane == JsonBody && s.verb == Get) {
        s
      } else if pane == s.pane {
        s
      } else {
        { ..s, pane, error_focus_key: 0UL, }
      }
    EditHeaders(ev) => {
      guard !(s.phase is Loading(_)) else { return s }
      let (headers, result) = @base.text_input_update(s.headers, ev)
      let next = { ..s, headers, }
      if result is Changed(_) {
        edited(next)
      } else {
        next
      }
    }
    EditBody(ev) => {
      guard s.verb == Post && !(s.phase is Loading(_)) else { return s }
      let (payload, result) = @base.text_input_update(s.payload, ev)
      let next = { ..s, payload, }
      if result is Changed(_) {
        edited(next)
      } else {
        next
      }
    }
    Format => {
      guard s.verb == Post && !(s.phase is Loading(_)) && !composing(s) else {
        return s
      }
      match @http.format_json_detailed(s.payload.edit.committed_text()) {
        Ok(text) => edited({ ..s, payload: @base.TextInputModel::new(text~), })
        Err(issue) => failed_draft(s, issue)
      }
    }
    Input(ev) => {
      guard !(s.phase is Loading(_)) else { return s }
      let (input, result) = @base.text_input_update(s.input, ev)
      match result {
        Submitted(text) => send({ ..s, input, }, text)
        Changed(_) => edited({ ..s, input, })
        Idle => { ..s, input, }
      }
    }
    Send => send(s, s.input.edit.committed_text())
    Cancel => if s.phase is Loading(_) { { ..s, phase: Cancelled, } } else { s }
    Reply(id, result) => {
      guard id == s.ticket && s.phase is Loading(request) else { return s }
      match result {
        Err(reason) => { ..s, phase: Failed(reason), }
        Ok({ status, elapsed_ms: elapsed, body, }) =>
          reflow({
            ..s,
            shared: {
              ..s.shared,
              history: remember(s.shared.history, request, status),
              revision: s.shared.revision + 1,
            },
            phase: Received(status, elapsed, body),
            document: response_document(body),
          })
      }
    }
    Find(ev) => {
      guard s.phase is Received(_, _, body) && !body.is_empty() else {
        return s
      }
      let (query, outcome) = @base.text_input_update(s.query, ev)
      let next = { ..s, query, }
      if outcome is Changed(_) {
        reflow(next)
      } else {
        next
      }
    }
    List(event) => {
      let (list, _) = @base.virtual_list_update(s.list, event, s.lines.length())
      { ..s, list, }
    }
    Resize(width, height) => {
      let next = { ..s, width, height, }
      if width != s.width && s.phase is Received(_, _, _) {
        reflow(next)
      } else {
        next
      }
    }
    Copy => {
      guard s.phase is Received(_, _, body) &&
        !body.is_empty() &&
        s.pending.is_empty() else {
        return s
      }
      let id = s.copy_id + 1UL
      {
        ..s,
        copy_id: id,
        pending: [{ id, effect: Copy(body), }],
        notice: "Copying",
      }
    }
    Ack(id, result) => {
      guard id == s.copy_id && !s.pending.is_empty() else { return s }
      let notice = if s.notice != "Copying" {
        ""
      } else if result is Done {
        "Copied"
      } else {
        "Copy failed"
      }
      { ..s, pending: [], notice, }
    }
  }
}

///|
fn viewport(w : Int32, h : Int32, scale : Float) -> Msg {
  let ratio = if scale > 0.0 { scale } else { 1.0 }
  Resize(
    (Float::from_int(w) / ratio).to_int(),
    (Float::from_int(h) / ratio).to_int(),
  )
}

///|
pub fn resize(s : State, w : Int32, h : Int32, scale : Float) -> Msg? {
  let next = viewport(w, h, scale)
  if next is Resize(width, height) && width == s.width && height == s.height {
    None
  } else {
    Some(next)
  }
}

///|
pub fn application() -> @element.App[State, Msg] {
  {
    update,
    view,
    on_host: signal => {
      match signal {
        ViewportChanged(w, h, scale) => Some(viewport(w, h, scale))
        _ => None
      }
    },
  }
}

///|
pub fn commands() -> @element.CommandBindings[State, Msg] {
  {
    pending: s => s.pending,
    on_result: (id, result) => Ack(id, result),
    append: None,
  }
}
