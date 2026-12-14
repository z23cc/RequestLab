///|
/// Project only what each builder reads. Keeping State out of these types
/// makes a new visual dependency explicit at its call site.
#derive(Eq)
priv struct EditorInput {
  theme : @base.Theme
  width : Int32
  height : Float
  busy : Bool
  composing : Bool
  verb : @http.Method
  pane : Pane
  field : @base.TextInputModel
  history : Array[Recent]
  json_error : Bool
  error_focus_key : UInt64
}

///|
/// Rows are never edited in place. Avoid scanning a whole response on
/// unrelated edits, including when the filter matched no rows.
priv struct VisibleRows {
  items : Array[@base.CodeRow]
}

///|
impl Eq for VisibleRows with fn equal(a, b) {
  physical_equal(a.items, b.items) || (a.items.is_empty() && b.items.is_empty())
}

///|
#derive(Eq)
priv enum Status {
  Ready
  Loading
  Cancelled
  Failed(String)
  Received(Int32, Int32, Bool)
}

///|
#derive(Eq)
priv struct ResponseInput {
  theme : @base.Theme
  height : Float
  phase : Status
  copying : Bool
  notice : String
  list : @base.VirtualListModel
  rows : VisibleRows
  query : @base.TextInputModel
  hits : Int32
  list_key : UInt64
  find_focus_key : UInt64
}

///|
priv struct WorkViews {
  editor : @element.ViewMemo[(@element.ModuleRef, EditorInput), WorkMsg]
  response : @element.ViewMemo[(@element.ModuleRef, ResponseInput), WorkMsg]
}

///|
fn WorkViews::new() -> WorkViews {
  {
    editor: @element.ViewMemo::new(pair => {
      let (owner, input) = pair
      editor_card(input).map(msg => draft_message(owner.id, msg))
    }),
    response: @element.ViewMemo::new(pair => {
      let (owner, input) = pair
      response_card(input).map(msg => draft_message(owner.id, msg))
    }),
  }
}

///|
fn editor_card(input : EditorInput) -> @element.Element[Msg] {
  let t = input.theme
  card(
    editor(input, t, input.busy, input.height - 2.0 * t.space(Md)),
    t,
    input.height,
  )
}

///|
fn response_card(input : ResponseInput) -> @element.Element[Msg] {
  let t = input.theme
  card(response(input, t, input.height - 2.0 * t.space(Md)), t, input.height)
}
