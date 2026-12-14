///|
#export_name("nb_wb_finish_copy")
pub fn nb_wb_finish_copy(
  lo : Int32,
  hi : Int32,
  result : Int32,
  generation : Int32,
) -> Unit {
  driver.finish_copy(lo, hi, result, generation)
}

///|
#export_name("nb_actions_json")
pub fn nb_actions_json() -> String {
  if driver.runtime() is Some(rt) {
    rt.state().actions_json()
  } else {
    "[]"
  }
}

///|
#export_name("nb_invoke_action")
pub fn nb_invoke_action(id : String) -> Int32 {
  guard driver.runtime() is Some(rt) && rt.state().invoke(id) is Some(msg) else {
    return 0
  }
  driver.post_message(msg).to_int()
}
