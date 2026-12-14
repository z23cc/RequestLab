///|
extern "c" fn read_history() -> Bytes = "rl_history_read"

///|
#borrow(bytes)
extern "c" fn write_history(bytes : Bytes) -> Unit = "rl_history_write"

///|
extern "c" fn flush_history() -> Unit = "rl_history_flush"

///|
extern "c" fn read_appearance() -> Int32 = "rl_appearance_read"

///|
extern "c" fn write_appearance(bits : Int32) -> Unit = "rl_appearance_write"
