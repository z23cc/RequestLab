///|
fn main {
  if @env.args().contains("--probe") {
    @element.check_host_protocol(@host.host_protocol_versions()) catch {
      err => {
        println(@debug.to_string(err))
        @env.exit(1)
      }
    }
    println("NATIVEBIT_PROBE_OK")
    return
  }
  let client = @http_client.Client::new()
  defer client.dispose()
  defer flush_history()
  let base = @app.application()
  // A reply may be the last event before the window closes.
  let app : @element.App[@app.State, @app.Msg] = {
    ..base,
    update: (state, msg) => {
      let next = (base.update)(state, msg)
      if next.appearance() != state.appearance() {
        write_appearance(next.appearance())
      }
      if next.history_revision() != state.history_revision() {
        write_history(@utf8.encode(next.history_json()))
      }
      next
    },
  }
  let initial = (base.update)(
    (base.update)(
      @app.initial_state(),
      @app.RestoreAppearance(read_appearance()),
    ),
    @app.Restore(@utf8.decode_lossy(read_history())),
  )
  let source : @element.WindowSource[@app.State, @app.Msg] = @element.WindowSource::new(
    state => {
      match client.poll(state.request()) {
        Some((id, result)) => Message(@app.Reply(id, result))
        None => Waiting
      }
    },
    active=() => client.active(),
  )
  @host.run_with_commands(
    app,
    initial,
    @app.commands(),
    source~,
    nbax_v4=true,
    title="RequestLab",
    width=900,
    height=600,
  ) catch {
    err => {
      println(@debug.to_string(err))
      @env.exit(1)
    }
  }
}
