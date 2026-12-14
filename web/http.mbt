///|
fn requests() -> Array[(Int32, @http.Request)] {
  if driver.runtime() is Some(rt) {
    rt.state().requests()
  } else {
    []
  }
}

///|
#export_name("request_count")
pub fn request_count() -> Int32 {
  requests().length()
}

///|
#export_name("request_ticket")
pub fn request_ticket(index : Int32) -> Int32 {
  if requests().get(index) is Some((id, _)) {
    id
  } else {
    0
  }
}

///|
#export_name("request_url")
pub fn request_url(index : Int32) -> String {
  if requests().get(index) is Some((_, req)) {
    req.url
  } else {
    ""
  }
}

///|
#export_name("request_headers")
pub fn request_headers(index : Int32) -> String {
  if requests().get(index) is Some((_, req)) {
    req.headers
  } else {
    ""
  }
}

///|
#export_name("request_body")
pub fn request_body(index : Int32) -> String {
  if requests().get(index) is Some((_, req)) {
    req.body
  } else {
    ""
  }
}

///|
#export_name("receive")
pub fn receive(id : Int32, status : Int32, ms : Int32, text : String) -> Int32 {
  let result : Result[@http.Response, String] = if status == 0 {
    Err(text)
  } else {
    Ok({ status, elapsed_ms: ms, body: text, })
  }
  driver.post_message(@app.Host(@app.Reply(id, result))).to_int()
}

///|
#export_name("restore_history")
pub fn restore_history(raw : String) -> Int32 {
  driver.post_message(@app.Host(@app.Restore(raw))).to_int()
}

///|
#export_name("history_revision")
pub fn history_revision() -> Int32 {
  if driver.runtime() is Some(rt) {
    rt.state().history_revision()
  } else {
    0
  }
}

///|
#export_name("history_json")
pub fn history_json() -> String {
  if driver.runtime() is Some(rt) {
    rt.state().history_json()
  } else {
    ""
  }
}

///|
#export_name("appearance")
pub fn appearance() -> Int32 {
  if driver.runtime() is Some(rt) {
    rt.state().appearance()
  } else {
    -1
  }
}

///|
#export_name("restore_appearance")
pub fn restore_appearance(bits : Int32) -> Int32 {
  driver.post_message(@app.Host(@app.RestoreAppearance(bits))).to_int()
}
