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
  let client = @http_client.ClientGroup::new(4)
  defer client.dispose()
  defer flush_history()
  let base = @app.work_app()
  // A reply may be the last event before the window closes.
  let app : @element.App[@app.Workspace, @app.WorkMsg] = {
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
      @app.workspace(),
      @app.Host(@app.RestoreAppearance(read_appearance())),
    ),
    @app.Host(@app.Restore(@utf8.decode_lossy(read_history()))),
  )
  let source : @element.WindowSource[@app.Workspace, @app.WorkMsg] = @element.WindowSource::new(
    state => {
      match client.poll(state.requests()) {
        Some((id, result)) => Message(@app.Host(@app.Reply(id, result)))
        None => Waiting
      }
    },
    active=() => client.active(),
  )
  @host.run_with_commands(
    app,
    initial,
    @app.work_commands(),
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
