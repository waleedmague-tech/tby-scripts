"use strict";
const $ = (id) => document.getElementById(id);
const hud = $("hud"),
  overlay = $("overlay"),
  panel = document.querySelector(".panel"),
  feedback = $("feedback");
let menuOpen = false,
  installed = false,
  powered = false,
  visible = false,
  lastMessage = Date.now(),
  pending = false,
  engineRunning = false;
let audio,
  gain,
  lowpass,
  noiseSource,
  audioReport,
  lastSound = 0;
function reportAudio(state) {
  if (audioReport !== state) {
    audioReport = state;
    post("rcsAudioStatus", { state });
  }
}
const clamp = (n, lo, hi) => Math.min(hi, Math.max(lo, Number(n) || 0));
async function post(action, body = {}) {
  try {
    const response = await fetch(
      "https://" + GetParentResourceName() + "/" + action,
      {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(body),
      },
    );
    return await response.json();
  } catch {
    feedback.textContent = "Vehicle controls are unavailable.";
    return { ok: false };
  }
}
function pressureSound(intensity, volume, enabled) {
  if (!enabled || menuOpen) intensity = 0;
  if (!audio && intensity > 0.01) {
    try {
      audio = new (window.AudioContext || window.webkitAudioContext)();
      const buffer = audio.createBuffer(
          1,
          audio.sampleRate * 2,
          audio.sampleRate,
        ),
        samples = buffer.getChannelData(0);
      for (let i = 0; i < samples.length; i++)
        samples[i] = Math.random() * 2 - 1;
      noiseSource = audio.createBufferSource();
      noiseSource.buffer = buffer;
      noiseSource.loop = true;
      lowpass = audio.createBiquadFilter();
      lowpass.type = "lowpass";
      lowpass.frequency.value = 1800;
      gain = audio.createGain();
      gain.gain.value = 0;
      noiseSource.connect(lowpass);
      lowpass.connect(gain);
      gain.connect(audio.destination);
      noiseSource.start();
      audio.onstatechange = () => reportAudio(audio.state);
      reportAudio(audio.state);
    } catch (error) {
      audio = null;
      gain = null;
      reportAudio("error: " + error.message);
      return;
    }
  }
  if (audio && gain) {
    if (intensity > 0 && audio.state === "suspended")
      audio
        .resume()
        .then(() => reportAudio(audio.state))
        .catch((error) => reportAudio("blocked: " + error.message));
    gain.gain.setTargetAtTime(
      clamp(intensity, 0, 1) * clamp(volume, 0, 1),
      audio.currentTime,
      0.06,
    );
  }
}
function state() {
  panel.classList.toggle("installed", installed);
  panel.classList.toggle("engine-off", !engineRunning);
  $("engine-state").textContent = engineRunning
    ? "Engine running"
    : "Start the engine";
  $("power-word").textContent = powered ? "ON" : "OFF";
  hud.classList.toggle("active", powered);
  $("installed-content").hidden = !installed;
  $("install-note").hidden = installed;
  $("module-state").innerHTML =
    "<i></i>" + (installed ? "Module connected" : "No module installed");
  $("stabilization-label").textContent = installed
    ? "AUTOMATIC STABILIZATION"
    : "MODULE REQUIRED";
  $("enabled").textContent = powered ? "ACTIVE" : "STANDBY";
  $("toggle").classList.toggle("on", powered);
  $("toggle").disabled = !installed || pending || !engineRunning;
  $("toggle").setAttribute("aria-pressed", String(powered));
  $("toggle").setAttribute(
    "aria-label",
    powered ? "Disable RCS" : "Enable RCS",
  );
  $("power-caption").textContent = !engineRunning
    ? "Start the engine first"
    : powered
      ? "Assistance engaged"
      : "Ready when you are";
  $("menu-status").textContent = powered
    ? "System enabled"
    : "System in standby";
  hud.hidden = !visible || menuOpen || !installed;
}
function charge(data) {
  const value = clamp(data.charge, 0, 1),
    full = Math.max(1, Number(data.fullChargePercent) || 100),
    unlimited = !!data.unlimited;
  const amount = unlimited ? "âˆž" : String(Math.round(value * full));
  $("amount").textContent = amount;
  $("menu-amount").textContent = amount;
  $("unit").textContent = unlimited ? "" : "%";
  $("menu-amount").nextElementSibling.textContent = unlimited ? "" : "%";
  $("fill").style.width = (unlimited ? 100 : value * 100) + "%";
  document.documentElement.style.setProperty("--charge", unlimited ? 1 : value);
  const track = document.querySelector(".track");
  track.setAttribute("aria-valuemax", full);
  track.setAttribute(
    "aria-valuenow",
    unlimited ? full : Math.round(value * full),
  );
  hud.classList.toggle("low", !unlimited && value <= 0.15);
}
function status(text) {
  const s = String(text || "");
  if (s.startsWith("STABILIZED ")) {
    const direction = s.slice(11).toLowerCase().replaceAll("_", "-");
    return direction === "left" || direction === "right"
      ? "Body roll"
      : direction + " flip";
  }
  if (s.startsWith("RECOVERING")) return "Self-righting";
  if (s.startsWith("FUEL EMPTY")) return "Fuel depleted";
  if (s.startsWith("OFF")) return "Standby";
  if (s.startsWith("READY")) return "Ready";
  return (
    {
      "HOVERING - BRAKING": "Air braking",
      "DESCENDING - BRAKING": "Air braking",
      ASCENDING: "Ascending",
      HOVERING: "Hovering",
      DESCENDING: "Descending",
      "AUTOMATIC LEVELING": "Stabilizing",
      PAUSED: "Standby",
      CONNECTING: "Connecting",
      "ENGINE OFF": "Engine off",
    }[s] || "Ready"
  );
}
window.addEventListener("message", ({ data }) => {
  if (!data || typeof data !== "object") return;
  lastMessage = Date.now();
  if (typeof data.engineRunning === "boolean")
    engineRunning = data.engineRunning;
  if (typeof data.installed === "boolean") installed = data.installed;
  if (typeof data.enabled === "boolean") powered = data.enabled && installed;
  if (typeof data.plate === "string")
    $("plate").textContent = data.plate.trim() || "â€”";
  if (data.type === "sound") {
    lastSound = Date.now();
    pressureSound(data.intensity || 0, data.volume || 0, !!data.audio);
    return;
  }
  if (data.type === "menu") {
    menuOpen = !!data.open;
    overlay.hidden = !menuOpen;
    feedback.textContent = "";
    if (data.charge !== undefined) charge(data);
    if (menuOpen) {
      pressureSound(0, 0, false);
      panel.focus();
    }
  } else if (data.type === "hide") {
    visible = false;
    installed = false;
    powered = false;
    menuOpen = false;
    overlay.hidden = true;
    pressureSound(0, 0, false);
  } else if (data.type === "installation") {
    if (!installed) powered = false;
  } else if (data.type === "hud") {
    visible = !!data.visible;
    charge(data);
    $("status").textContent = status(data.status);
    document.documentElement.style.setProperty(
      "--effort",
      clamp(data.intensity, 0, 1),
    );
    if (typeof data.right === "string") hud.style.right = data.right;
    if (typeof data.bottom === "string") hud.style.bottom = data.bottom;
    if (typeof data.left === "string") hud.style.left = data.left;
    if (typeof data.top === "string") hud.style.top = data.top;
    // Audio is driven by the dedicated sound heartbeat, independently of HUD visibility.
  }
  state();
});
async function close() {
  menuOpen = false;
  overlay.hidden = true;
  state();
  await post("close");
}
$("close").addEventListener("click", close);
document.addEventListener("keydown", (event) => {
  if ((event.key === "Escape" || event.key === "F7") && menuOpen) {
    event.preventDefault();
    close();
  }
});
$("toggle").addEventListener("click", async () => {
  if (!installed || pending) return;
  pending = true;
  feedback.textContent = "";
  state();
  const result = await post("toggle");
  if (result.ok) powered = !!result.enabled;
  else if (!feedback.textContent)
    feedback.textContent = !engineRunning
      ? "Start the engine before using RCS."
      : "Unable to enable RCS. Try again.";
  pending = false;
  state();
});
setInterval(() => {
  if (Date.now() - lastMessage > 700) hud.hidden = true;
  if (Date.now() - lastSound > 700) pressureSound(0, 0, false);
}, 350);
for (const event of ["pointerdown", "keydown"])
  document.addEventListener(event, () => {
    if (audio && audio.state === "suspended")
      audio
        .resume()
        .then(() => reportAudio(audio.state))
        .catch(() => {});
  });
state();
