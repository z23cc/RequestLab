import { startApp } from "./js/nb_web_host.mjs";
import { connectHttpGroup } from "./js/http_client.mjs";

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
        transport = connectHttpGroup(context, 4);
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
  // The browser also owns shortcuts such as Find. Only claim enabled app chords.
  const apple = /Mac|iPhone|iPad|iPod/i.test(navigator.userAgentData?.platform || navigator.platform);
  function claimShortcut(event) {
    if (event.defaultPrevented || event.isComposing || event.altKey ||
        event.metaKey !== apple || event.ctrlKey === apple || !/^Key[A-Z]$/.test(event.code)) return;
    const chord = "Primary+" + (event.shiftKey ? "Shift+" : "") + event.code.slice(3);
    if (JSON.parse(handle.exports.nb_actions_json()).some(a => a.enabled && a.shortcut === chord)) {
      event.preventDefault();
    }
  }
  window.addEventListener("keydown", claimShortcut);
  window.addEventListener("pagehide", event => {
    if (!event.persisted) {
      window.removeEventListener("keydown", claimShortcut);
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
