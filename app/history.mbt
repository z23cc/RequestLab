///|
#derive(Eq, ToJson, FromJson)
priv struct Recent {
  post : Bool
  url : String
  status : Int32
}

///|
fn remember(
  items : Array[Recent],
  request : @http.Request,
  status : Int32,
) -> Array[Recent] {
  let url = request.url
  let end = url.find_by(c => c == '?' || c == '#').unwrap_or(url.length())
  let item : Recent = {
    post: request.verb == Post,
    url: url[:end].to_owned(),
    status,
  }
  let next = [item]
  for old in items {
    if old.post != item.post || old.url != item.url {
      next.push(old)
    }
    if next.length() == 5 {
      break
    }
  }
  next
}

///|
fn load_history(raw : String) -> Array[Recent] {
  guard !raw.is_empty() && raw.length() <= 100000 else { return [] }
  let entries : Array[Recent] = @json.from_json(@json.parse(raw)) catch {
    _ => return []
  }
  guard entries.length() <= 5 else { return [] }
  for item in entries {
    if item.status < 100 ||
      item.status > 599 ||
      item.url.contains_any(chars="?#") ||
      @http.Request::new(Get, item.url) is Err(_) {
      return []
    }
  }
  entries
}

///|
pub fn State::history_revision(self : State) -> Int32 {
  self.shared.revision
}

///|
pub fn State::history_json(self : State) -> String {
  if self.shared.history.is_empty() {
    ""
  } else {
    @json.ToJson::to_json(self.shared.history).stringify()
  }
}
