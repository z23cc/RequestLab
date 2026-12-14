import { startApp } from "./js/nb_web_host.mjs";
import { connectHttp } from "./js/http_client.mjs";

const key = "requestlab.history.v1";
const appearanceKey = "requestlab.appearance.v1";
let last = 0, appearance = 0, transport, wake;
function save(wasm) {
  const current = wasm.appearance();
  if (current >= 0 && current !== appearance) {
    appearance = current;
    try {
      localStorage.setItem(appearanceKey, String(current));
    } catch {
      console.warn("RequestLab appearance is only available for this session.");
    }
  }
  const revision = wasm.history_revision();
  if (!revision || revision === last) return;
  last = revision;
  try {
    const data = wasm.history_json();
    if (data) localStorage.setItem(key, data);
    else localStorage.removeItem(key);
  } catch {
    console.warn("RequestLab history is only available for this session.");
  }
}

try {
  const handle = await startApp(document.querySelector("#app"), document.querySelector("#mirror"),
    new URL("./web.wasm", import.meta.url), {
      setup(context) {
        transport = connectHttp(context);
        wake = context.wake;
        return {
          beforeStep() {
            transport.beforeStep();
            queueMicrotask(() => save(context.exports));
          }
        };
      }
    });
  try {
    const saved = Number(localStorage.getItem(appearanceKey));
    if (Number.isInteger(saved) && saved > 0 && saved <= 3 && handle.exports.restore_appearance(saved)) wake();
    const raw = localStorage.getItem(key);
    if (raw && handle.exports.restore_history(raw)) wake();
  } catch {
    console.warn("Could not restore RequestLab preferences.");
  }
  window.addEventListener("pagehide", event => {
    if (!event.persisted) {
      transport.dispose();
      handle.dispose();
    }
  });
} catch (error) {
  const output = document.querySelector("#failure");
  output.hidden = false;
  output.textContent = "RequestLab failed to start. " + error.message;
  throw error;
}
