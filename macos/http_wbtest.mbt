///|
fn loopback(
  path : String,
  post~ : Bool = false,
) -> Result[@http.Response, String] raise {
  let client = @http_client.Client::new()
  defer client.dispose()
  let url = "http://127.0.0.1:36491/" + path
  let req = if post {
    @http.Request::new(
      Post,
      url,
      headers="X-Test: phase71",
      body="{\"message\":\"你好🙂\"}",
    )
  } else {
    @http.Request::new(Get, url)
  }
  let pending = Some((1, req.unwrap()))
  let deadline = @env.now() + 20000UL
  while @env.now() < deadline {
    if client.poll(pending) is Some((1, result)) {
      assert_false(client.active())
      assert_true(client.poll(pending) is None)
      return result
    }
    ignore(pause_poll(1000))
  }
  fail("request timed out in fixture test")
}

///|
extern "c" fn pause_poll(us : UInt32) -> Int32 = "usleep"

///|
test "GET status and limits" {
  assert_true(
    loopback("status") is Ok({ status: 200, body, .. }) &&
    body.contains("你好"),
  )
  assert_true(loopback("empty") is Ok({ status: 204, body: "", .. }))
  assert_true(loopback("missing") is Ok({ status: 404, body: "not found", .. }))
  assert_true(loopback("large") is Err("Response exceeds 256 KiB."))
}

///|
test "POST echoes custom header and UTF-8 JSON" {
  guard loopback("status", post=true) is Ok({ status: 201, body, .. }) else {
    fail("POST failed")
  }
  assert_true(
    body.contains("phase71") &&
    body.contains("application/json") &&
    body.contains("你好🙂"),
  )
}

///|
test "cancel drops the UI reference before a slow response" {
  let client = @http_client.Client::new()
  defer client.dispose()
  let app = @app.application()
  let s = (app.update)(
    @app.initial_state(url="http://127.0.0.1:36491/slow"),
    @app.Send,
  )
  assert_true(client.poll(s.request()) is None)
  assert_true(client.active())
  ignore(pause_poll(100000))
  assert_true(client.poll((app.update)(s, @app.Cancel).request()) is None)
  assert_false(client.active())
}

///|
test "stop stalled requests after 15 seconds" {
  assert_true(loopback("timeout") is Err("Request timed out."))
}

///|
test "deliver a fast request while a slow request is active, then cancel" {
  let client = @http_client.ClientGroup::new(4)
  defer client.dispose()
  let slow = @http.Request::new(Get, "http://127.0.0.1:36491/slow").unwrap()
  let fast = @http.Request::new(Get, "http://127.0.0.1:36491/status").unwrap()
  let deadline = @env.now() + 3000UL
  assert_true(client.poll([(1, slow)]) is None)
  assert_true(client.active())

  let pending = [(1, slow), (2, fast)]
  while @env.now() < deadline {
    if client.poll(pending) is Some((ticket, result)) {
      assert_true(@env.now() < deadline)
      assert_eq(ticket, 2)
      assert_true(
        result is Ok({ status: 200, body, .. }) && body.contains("你好"),
      )
      assert_true(client.active())

      let completed = [(2, fast)]
      assert_true(client.poll(completed) is None)
      assert_false(client.active())
      assert_true(client.poll(completed) is None)
      assert_false(client.active())
      return
    }
    ignore(pause_poll(1000))
  }
  fail("fast request did not finish before the slow response")
}
