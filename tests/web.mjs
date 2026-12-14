import { strict as assert } from "node:assert";
import { pathToFileURL } from "node:url";
import { resolve } from "node:path";
import { setTimeout as wait } from "node:timers/promises";
const { connectHttp, connectHttpGroup } = await import(pathToFileURL(resolve(process.argv[2], "js/http_client.mjs")));
let id = 0, path = "", wakes = 0;
const replies = [];
const transport = connectHttp({
  wake() { wakes++; },
  exports: {
    request_ticket: () => id,
    request_url: () => "http://127.0.0.1:36491/" + path,
    request_headers: () => id === 8 ? "X-Test: phase71\nContent-Type: application/json" : "",
    request_body: () => id === 8 ? JSON.stringify({ message: "你好🙂" }) : "",
    receive(ticket, status, ms, body) {
      replies.push({ ticket, status, ms, body });
      return 1;
    }
  }
});

async function start(ticket, route) {
  id = ticket;
  path = route;
  transport.beforeStep();
  await wait(20);
}

async function check(ticket, route, status, expected) {
  await start(ticket, route);
  transport.beforeStep();
  for (let i = 0; !replies.length && i < 950; i++) await wait(20);
  const reply = replies.shift();
  assert.equal(reply?.ticket, ticket);
  assert.equal(reply.status, status);
  assert.ok(reply.ms >= 0);
  assert.match(reply.body, expected);
}

await check(1, "status", 200, /你好/);
await check(2, "missing", 404, /not found/);
await check(3, "empty", 204, /^$/);
await check(4, "large", 0, /256 KiB/);
await start(5, "slow");
await start(0, "");
await check(6, "status", 200, /你好/);
await check(7, "timeout", 0, /timed out/);
await start(8, "status");
for (let i = 0; !replies.length && i < 100; i++) await wait(20);
const post = replies.shift();
assert.equal(post.status, 201);
assert.deepEqual(JSON.parse(post.body), {
  method: "POST", type: "application/json", test: "phase71", body: {message: "你好🙂"}
});
await start(9, "slow");
transport.dispose();
await wait(4100);
assert.equal(replies.length, 0);
assert.equal(wakes, 7);
console.log("Web GET, POST, error status, empty body, size limit, timeout, cancel and dispose passed");

const slowUrl = "http://127.0.0.1:36491/slow";
const fastUrl = "http://127.0.0.1:36491/status";
let pending = [{ ticket: 1, url: slowUrl }, { ticket: 2, url: fastUrl }];
let groupWakes = 0;
const groupReplies = [];
const group = connectHttpGroup({
  wake() { groupWakes++; },
  exports: {
    request_count: () => pending.length,
    request_ticket: (i) => pending[i].ticket,
    request_url: (i) => pending[i].url,
    request_headers: () => "",
    request_body: () => "",
    receive(ticket, status, ms, body) {
      groupReplies.push({ ticket, status, ms, body });
      return 1;
    }
  }
}, 4);

const originalFetch = globalThis.fetch;
const requests = [];
globalThis.fetch = (url, options) => {
  const response = originalFetch(url, options);
  requests.push({ url, signal: options.signal, response });
  return response;
};
try {
  group.beforeStep();
  const deadline = performance.now() + 3000;
  while (groupReplies.length === 0 && performance.now() < deadline) await wait(20);
  assert.deepEqual(groupReplies.map(({ ticket }) => ticket), [2]);
  const [fastReply] = groupReplies;
  assert.equal(fastReply.status, 200);
  assert.ok(fastReply.ms >= 0);
  assert.match(fastReply.body, /你好/);

  assert.deepEqual(requests.map(({ url }) => url).sort(), [slowUrl, fastUrl]);
  const slowRequest = requests.find(({ url }) => url === slowUrl);
  assert.equal(slowRequest.signal.aborted, false);

  pending = pending.slice(1);
  group.beforeStep();
  await wait(0);
  assert.equal(slowRequest.signal.aborted, true);
  await assert.rejects(slowRequest.response);

  group.beforeStep();
  await wait(0);
  assert.equal(requests.length, 2);
  assert.deepEqual(groupReplies, [fastReply]);
  assert.equal(groupWakes, 1);
} finally {
  group.dispose();
  globalThis.fetch = originalFetch;
}
console.log("Web request group delivers the fast response once and aborts the slow fetch");
