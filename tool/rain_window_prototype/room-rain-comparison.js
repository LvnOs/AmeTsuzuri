"use strict";

// The window bounds in the original room_base.png. The PNG still covers the
// irregular inner edge of the frame when composited in front of the canvases.
const windowInImage = { left: 139, top: 46, right: 650, bottom: 608 };
const referenceWindowWidth = 258;
const seed = 912017;
const startingTime = 0;

// Fixed tracks and drawing values from Flutter's RainOverlay.
const currentTracks = [
  [0.48, 0.03], [0.57, 0.56], [0.66, 0.21], [0.75, 0.78],
  [0.82, 0.40], [0.52, 0.90], [0.62, 0.68], [0.71, 0.12],
  [0.80, 0.49], [0.55, 0.31], [0.68, 0.84], [0.77, 0.63],
  [0.50, 0.16], [0.60, 0.73], [0.73, 0.35], [0.85, 0.94],
  [0.54, 0.46], [0.64, 0.08], [0.79, 0.60], [0.88, 0.27],
];
const currentRain = {
  light: {
    tracks: [0, 1, 2, 3, 5, 10].map((index) => currentTracks[index]),
    period: 4.2, opacity: 0.50, length: 0.80,
  },
  normal: { tracks: currentTracks.slice(0, 12), period: 3, opacity: 0.67, length: 1 },
  heavy: { tracks: currentTracks, period: 2.25, opacity: 0.80, length: 1.25 },
};

// Seconds for glass timing, logical pixels per second for rain speeds.
const prototypeRain = {
  light: {
    far: { count: 8, speed: 49, opacity: 0.19 },
    near: { count: 4, speed: 91, opacity: 0.31 },
    glass: { count: 5, cycle: 7.8, dwell: 2.5, fall: 1.35, opacity: 0.57 },
  },
  normal: {
    far: { count: 14, speed: 66, opacity: 0.25 },
    near: { count: 8, speed: 120, opacity: 0.40 },
    glass: { count: 9, cycle: 6.5, dwell: 2.0, fall: 1.15, opacity: 0.64 },
  },
  heavy: {
    far: { count: 21, speed: 86, opacity: 0.32 },
    near: { count: 13, speed: 151, opacity: 0.50 },
    glass: { count: 15, cycle: 5.4, dwell: 1.5, fall: 0.95, opacity: 0.68 },
  },
};
const farStyle = { length: 7.5, width: 0.85, slope: 0.16, color: "#b4cbcc" };
const nearStyle = { length: 14, width: 1.2, slope: 0.23, color: "#bfd4d2" };
const glassFade = 0.95;

function seededRandom(initialSeed) {
  let value = initialSeed;
  return () => {
    value = (value * 16807) % 2147483647;
    return value / 2147483647;
  };
}

function makeStreaks(count, random) {
  return Array.from({ length: count }, () => ({
    x: random(), phase: random(),
    speed: 0.72 + random() * 0.65,
    length: 0.65 + random() * 0.65,
    opacity: 0.55 + random() * 0.45,
  }));
}

function makeDrops(count, random) {
  return Array.from({ length: count }, () => ({
    phase: random(), cycle: 0.90 + random() * 0.42,
    dwell: 0.70 + random() * 0.52, fall: 0.82 + random() * 0.36,
    radius: 1.55 + random() * 1.30,
    travel: 14 + random() * 29,
    drift: (random() - 0.5) * 3.8,
    positions: Array.from({ length: 8 }, () => ({
      x: 0.035 + random() * 0.93,
      y: 0.025 + random() * 0.74,
    })),
  }));
}

const farTracks = makeStreaks(prototypeRain.heavy.far.count, seededRandom(seed));
const nearTracks = makeStreaks(prototypeRain.heavy.near.count, seededRandom(seed + 1));
const glassTracks = makeDrops(prototypeRain.heavy.glass.count, seededRandom(seed + 2));

const room = document.querySelector("#room");
const roomBase = document.querySelector("#room-base");
const controls = document.querySelector("#controls");
const layerControls = document.querySelector("#prototype-layers");
const pauseButton = document.querySelector("#pause");
const restartButton = document.querySelector("#restart");
const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
const streaks = document.querySelector("#streaks").getContext("2d");
const glass = document.querySelector("#glass").getContext("2d");

let mode = controls.elements.mode.value;
let intensity = controls.elements.intensity.value;
let paused = reducedMotion.matches;
let drawFar = false;
let drawNear = false;
let drawGlass = false;
let drawRain = false;
let view;
let elapsed = startingTime;
let frameId = null;
let lastFrame = null;
let pixelRatioQuery;

function line(context, x1, y1, x2, y2) {
  context.beginPath();
  context.moveTo(x1, y1);
  context.lineTo(x2, y2);
  context.stroke();
}

function paintCurrentRain() {
  const preset = currentRain[intensity];
  const phase = (elapsed / preset.period) % 1;
  const top = view.roomHeight * 0.035 - 12;
  const travel = view.roomHeight * 0.435 - top;

  streaks.strokeStyle = "#b9d9ea";
  streaks.lineWidth = 1.5;
  streaks.lineCap = "round";
  streaks.globalAlpha = preset.opacity;
  for (const [topX, offset] of preset.tracks) {
    const progress = (phase + offset) % 1;
    const distance = travel * progress;
    const x = view.roomWidth * topX - distance / 3 - view.left;
    const y = top + distance - view.top;
    line(streaks, x, y, x - 4 * preset.length, y + 12 * preset.length);
  }
}

function paintStreaks(tracks, preset, style) {
  const scale = view.width / referenceWindowWidth;
  const margin = style.length * 1.4 * scale;
  const travel = view.height + 2 * margin;
  const horizontalWrap = view.width + 2 * margin;
  streaks.strokeStyle = style.color;
  streaks.lineWidth = style.width * scale;
  streaks.lineCap = "round";

  for (let index = 0; index < preset.count; index++) {
    const track = tracks[index];
    const distance = track.phase * travel + elapsed * preset.speed * track.speed * scale;
    const y = distance % travel - margin;
    const horizontalPosition = track.x * horizontalWrap - distance * style.slope;
    const x = ((horizontalPosition % horizontalWrap) + horizontalWrap) % horizontalWrap - margin;
    const length = style.length * track.length * scale;
    streaks.globalAlpha = preset.opacity * track.opacity;
    line(streaks, x, y, x - length * style.slope, y + length);
  }
}

function paintGlass(preset) {
  const scale = view.width / referenceWindowWidth;
  glass.lineCap = "round";

  for (let index = 0; index < preset.count; index++) {
    const track = glassTracks[index];
    const period = preset.cycle * track.cycle;
    const time = elapsed + track.phase * period;
    const age = time % period;
    const dwell = preset.dwell * track.dwell;
    const fall = preset.fall * track.fall;
    if (age >= dwell + fall + glassFade) continue;

    const position = track.positions[Math.floor(time / period) % track.positions.length];
    const fallProgress = Math.max(0, Math.min(1, (age - dwell) / fall));
    const fade = Math.max(0, (age - dwell - fall) / glassFade);
    const opacity = preset.opacity * Math.min(1, age / 0.32) * (1 - fade);
    const distance = track.travel * scale * fallProgress ** 2;
    const radius = track.radius * scale;
    const startX = view.width * position.x;
    const x = startX + track.drift * scale * fallProgress ** 2;
    const y = view.height * position.y + distance;

    if (distance > radius) {
      const trailLength = Math.min(distance, scale * 11);
      const trailStartX = x - (x - startX) * trailLength / distance;
      glass.strokeStyle = "#abc8c2";
      glass.lineWidth = 0.9 * scale;
      glass.globalAlpha = opacity * 0.34 * Math.min(1, distance / (8 * scale));
      line(glass, trailStartX, y - trailLength, x, y);
    }

    const beadOpacity = opacity * Math.max(0, 1 - fade * 2);
    if (beadOpacity === 0) continue;

    const stretch = 1.10 + 0.62 * fallProgress;
    glass.globalAlpha = beadOpacity * 0.83;
    glass.fillStyle = "#315555";
    glass.beginPath();
    glass.ellipse(x, y, radius, radius * stretch, -0.12, 0, Math.PI * 2);
    glass.fill();

    // A small, muted reflection gives the drop shape without outlining it.
    glass.globalAlpha = beadOpacity * 0.76;
    glass.strokeStyle = "#c6d8cb";
    glass.lineWidth = radius * 0.48;
    glass.beginPath();
    glass.moveTo(x - radius * 0.50, y - radius * 0.30);
    glass.quadraticCurveTo(x - radius * 0.54, y - radius * 0.87, x, y - radius * 0.91);
    glass.stroke();
  }
}

function paint(clearInactive) {
  if (!view || document.hidden) return;
  if (drawRain || clearInactive) streaks.clearRect(0, 0, view.width, view.height);
  if (drawGlass || clearInactive) glass.clearRect(0, 0, view.width, view.height);

  if (mode === "current") {
    paintCurrentRain();
    return;
  }

  const preset = prototypeRain[intensity];
  if (drawFar) paintStreaks(farTracks, preset.far, farStyle);
  if (drawNear) paintStreaks(nearTracks, preset.near, nearStyle);
  if (drawGlass) paintGlass(preset.glass);
}

function canAnimate() {
  return view && !document.hidden && !paused && (drawRain || drawGlass);
}

function updateLoop() {
  if (!canAnimate()) {
    if (frameId !== null) cancelAnimationFrame(frameId);
    frameId = null;
    lastFrame = null;
  } else if (frameId === null) {
    frameId = requestAnimationFrame(tick);
  }
}

function tick(now) {
  frameId = null;
  if (!canAnimate()) return;
  if (lastFrame !== null) elapsed += Math.min(0.1, (now - lastFrame) / 1000);
  lastFrame = now;
  // A browser can update DPR before delivering its media-query change event.
  if (view.dpr !== window.devicePixelRatio) {
    resizeRoom();
    return;
  }
  paint(false);
  updateLoop();
}

function refreshScene() {
  if (view && view.dpr !== window.devicePixelRatio) {
    resizeRoom();
  } else {
    paint(true);
    updateLoop();
  }
}

function updateControls() {
  layerControls.disabled = mode !== "prototype";
  drawFar = mode === "prototype" && controls.elements.far.checked;
  drawNear = mode === "prototype" && controls.elements.near.checked;
  drawGlass = mode === "prototype" && controls.elements.drops.checked;
  drawRain = mode === "current" || drawFar || drawNear;
  pauseButton.textContent = paused ? "再開" : "一時停止";
  pauseButton.disabled = restartButton.disabled = !drawRain && !drawGlass;
  refreshScene();
}

controls.addEventListener("change", () => {
  const nextMode = controls.elements.mode.value;
  const nextIntensity = controls.elements.intensity.value;
  if (nextMode !== mode || nextIntensity !== intensity) {
    elapsed = startingTime;
    lastFrame = null;
  }
  mode = nextMode;
  intensity = nextIntensity;
  updateControls();
});

pauseButton.addEventListener("click", () => {
  paused = !paused;
  updateControls();
});

restartButton.addEventListener("click", () => {
  elapsed = startingTime;
  lastFrame = null;
  refreshScene();
});

reducedMotion.addEventListener("change", (event) => {
  if (event.matches) {
    paused = true;
    updateControls();
  }
});

document.addEventListener("visibilitychange", refreshScene);

function resizeRoom() {
  const { width: roomWidth, height: roomHeight } = room.getBoundingClientRect();
  if (roomWidth === 0 || roomHeight === 0) return;
  const dpr = window.devicePixelRatio;
  if (view?.roomWidth === roomWidth && view.roomHeight === roomHeight && view.dpr === dpr) return;
  if (view?.dpr !== dpr) {
    pixelRatioQuery?.removeEventListener("change", resizeRoom);
    pixelRatioQuery = matchMedia(`(resolution: ${dpr}dppx)`);
    pixelRatioQuery.addEventListener("change", resizeRoom);
  }
  const { naturalWidth, naturalHeight } = roomBase;
  const cover = Math.max(roomWidth / naturalWidth, roomHeight / naturalHeight);
  const left = (roomWidth - naturalWidth * cover) / 2 + windowInImage.left * cover;
  const top = (roomHeight - naturalHeight * cover) / 2 + windowInImage.top * cover;
  const width = (windowInImage.right - windowInImage.left) * cover;
  const height = (windowInImage.bottom - windowInImage.top) * cover;
  view = { roomWidth, roomHeight, left, top, width, height, dpr };

  for (const context of [streaks, glass]) {
    const canvas = context.canvas;
    canvas.style.left = `${left}px`;
    canvas.style.top = `${top}px`;
    canvas.style.width = `${width}px`;
    canvas.style.height = `${height}px`;
    canvas.width = Math.ceil(width * dpr);
    canvas.height = Math.ceil(height * dpr);
    context.setTransform(canvas.width / width, 0, 0, canvas.height / height, 0, 0);
  }
  paint(true);
  updateLoop();
}

updateControls();
Promise.all(Array.from(room.querySelectorAll("img"), (image) => image.decode()))
  .then(() => {
    if (!streaks || !glass) throw new Error("Canvas 2D unavailable");
    resizeRoom();
    new ResizeObserver(resizeRoom).observe(room);
    window.addEventListener("resize", resizeRoom);
  })
  .catch(() => {
    document.querySelector("#load-error").hidden = false;
  });
