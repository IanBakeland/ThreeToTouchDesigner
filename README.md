# A@W Materiaalmuur — web

An interactive particle wall for **Architect@Work**, running in the browser.
400 000 tiny particles form large, slowly drifting clouds. Each cloud shows a product
photo (textile, carpet, stone, brick, wood/metal) and slowly changes to the next one.
Touch the wall and the material under your hand gathers into a sharp, dense product
shape; let go and it dissolves back into the flow.

![The wall at ?fit=wall: product photos as drifting particle clouds; on the left a material gathers under a held touch](docs/wall.png)

---

## 1. Project overview

**What it is.** A browser port of the TouchDesigner project `AW_materiaalmuur.toe`
(TouchDesigner 2025.33230). The TouchDesigner version is the source of truth for the
look; this version reproduces it with web technology. The shaders are line-by-line ports
of the GLSL in that project and every default value is copied from its parameters.

**The experience.** At a trade fair, building materials are usually shown as samples
on a table or photos in a catalogue. The wall turns the exhibitors' products into one
living surface: from a distance it is an abstract, slowly moving image; up close a visitor
can "pick up" a material with their hand and see the product appear clearly.

**Why a web version.** TouchDesigner needs a Windows or Mac machine with a licence and the
`.toe` file. The web version runs from a plain folder of static files in any browser with
WebGPU, so it can be shown, shared and tested without TouchDesigner.

## 2. Technology stack

| Technology | What it does here | Why |
|---|---|---|
| **JavaScript** (ES modules) | App logic: start-up, input, parameters, render loop | Runs directly in the browser; no compile step needed for the logic. |
| **WGSL** (WebGPU Shading Language) | All particle maths, the sprite and the colour grade (`src/shaders/`) | 400 000 particles must be updated every frame. Only a GPU compute shader can do that in real time. |
| **WebGPU** (browser API) | Runs the compute shader and draws the particles | Unlike WebGL, WebGPU has compute shaders and storage buffers, so the simulation can stay entirely on the GPU. |
| **[Three.js](https://threejs.org) 0.187** (`three/webgpu`, `three/tsl`) | Renderer, camera, sprites, storage buffers, render pipeline | Handles the WebGPU boilerplate (devices, pipelines, buffers). Its `wgslFn()` lets the hand-written WGSL be used as-is. |
| **[lil-gui](https://lil-gui.georgealways.com) 0.21** | The parameter panel (press `H`) | Small, no dependencies, and maps directly onto the "Field" and "Touch" parameter pages of TouchDesigner. |
| **[Vite](https://vite.dev) 8** (dev only) | Dev server with live reload, production build | Fast, and imports shader files as text with `?raw`. |
| **Node.js test runner** (`node:test`) | `npm test` | Built into Node, so tests need no extra package. |

**APIs and services:** none. Everything runs locally in the browser; the photos are
static files in `public/photos/`.

**Hardware:** a computer with a WebGPU-capable GPU and a screen. Input is a mouse or a
touch screen (multi-touch works through pointer events). A lidar sensor for touch on a
projected wall is **not** connected yet; `rawTouches()` in `src/touch.js` is the place
where it would plug in.

## 3. Architecture overview

The app has four parts that each own one job. They talk through plain objects and
GPU uniforms, never through global state.

```
 pointer events ──► touch.js  (fingers → 8 smoothed touch slots)
                        │
 config.js ◄── gui.js   │  (all parameters, edited live by the panel)
     │                  │
     ▼                  ▼
 main.js  ── every frame ──►  particles.js  ── uniforms ──►  particles.wgsl (compute)
     │                         │                              1. target per particle
     │                         │                              2. damped spring toward it
     │                         ▼                                     │
     │         photos.js ──► photo texture array          storage buffers pos / vel / col
     │                                                               │
     ├──► camera.js (slow parallax sway)                             ▼
     │                                                 400 000 sprites (sprite.wgsl)
     └──► render pipeline: scene pass ──► grade.wgsl ──► canvas
```

Per frame, `main.js`:

1. advances `time` by `dt × flowSpeed` (this is TouchDesigner's `null_time`);
2. moves the camera (`camera.js`) and updates the touch slots (`touch.js`);
3. copies all parameters into uniforms (`particles.update()`);
4. runs the compute shader once per particle, then draws the sprites and the colour grade.

The particle state (position, velocity, colour) never leaves the GPU. The CPU only sends
about 70 numbers per frame (the uniforms).

## 4. Project structure

```
index.html                  the canvas and a one-line status message
src/
  main.js                   start-up, render loop, resize, keyboard, colour grade pass
  config.js                 every tunable value, defaults from TouchDesigner
  gui.js                    parameter panel (lil-gui)
  particles.js              GPU buffers, compute step, sprite material
  touch.js                  mouse / touch → smoothed touch slots
  camera.js                 wall camera with parallax sway
  photos.js                 photos.csv + JPGs → one texture array
  style.css                 full-window black page, cursor, message line
  shaders/
    particles.wgsl          field + physics (port of glsl_field + glsl_sim)
    sprite.wgsl             lit sphere per particle (port of glsl_sphere)
    grade.wgsl              colour grade (port of glsl_grade)
public/photos/              the 20 product photos + photos.csv
test/                       Node tests for touch.js and the CSV parser
docs/wall.png               screenshot used in this README
README.md                   this file
DESIGN.md                   look, interaction, TouchDesigner mapping, design rules
AGENTS.md (+ CLAUDE.md)     instructions for AI coding agents
```

**Where new code goes**

| You want to… | Put it in |
|---|---|
| change how particles move or look | `src/shaders/particles.wgsl` (and its uniforms in `particles.js`) |
| add a parameter | `src/config.js` (with the TouchDesigner name), then `src/gui.js` |
| add an input source (e.g. lidar) | `rawTouches()` in `src/touch.js` |
| change the final colour | `src/shaders/grade.wgsl` |
| change the photos | `public/photos/` + `photos.csv` (see below) |

The folders are deliberately flat: seven small JavaScript modules and three shaders
do not need deeper nesting.

## 5. Installation

**Prerequisites**

- [Node.js](https://nodejs.org) `^20.19` or `>=22.12` (what Vite 8 needs).
- A browser with **WebGPU**: Chrome / Edge 113+, Safari 26+ (macOS 26),
  Firefox 141+ on Windows.

**Install the dependencies** (once):

```bash
npm install
```

There are no environment variables, API keys or `.env` files.

## 6. Running the project

```bash
npm run dev
```

Open the address Vite prints (usually http://localhost:5173).

**Controls**

| Input | Action |
|---|---|
| Mouse click + hold / finger(s) on the wall | Touch: the material gathers under your hand (multi-touch works) |
| `H` | Show / hide the parameter panel (the "Field" and "Touch" pages from TouchDesigner) |
| `T` | Test touch on / off (a fixed touch, handy without a touch screen) |
| `F` | Fullscreen |

**URL options** (combine with `&`, e.g. `?fit=wall&t=3085`)

| Option | Example | Meaning |
|---|---|---|
| `points` | `?points=200000` | Number of particles (default 400 000). Must be a positive whole number. |
| `t` | `?t=3085` | Start time in seconds. Same time + same seed = same forms and photos as TouchDesigner. |
| `fit` | `?fit=wall` | Show exactly the 6 × 2.5 m wall of TouchDesigner (with black bars). Default `fill`: the wall fills the window, 6 m wide, its height following the window. |

**Changing the photos.** Replace the JPGs in `public/photos/` and edit
`public/photos/photos.csv` (`id,file,group,group_id,source_nr,exhibitor,title`). Rows are
sorted by `id`; their order is the layer in the texture array. Photos are stretched to
1024 × 1024, so square photos look best. Any number of photos (at least one) works.

## 7. Build and deployment

```bash
npm run build      # static site in dist/
npm run preview    # serve dist/ on http://localhost:4173 to check it
```

`dist/` is a plain static site with relative paths (`base: './'` in `vite.config.js`), so
it works from any web server, in a sub folder, or on a static host. WebGPU needs a
secure context: serve it over **https** or from `localhost`.

The build is about 0.9 MB of JavaScript (245 kB gzipped; almost all of it Three.js) plus
10 MB of photos.

For an installation: open the page in Chrome or Edge in kiosk / fullscreen mode
(`F`). If the GPU is reset while it runs, the page reloads itself (see section 10).

## 8. Technical decisions

| Decision | Reason | Trade-off |
|---|---|---|
| **WebGPU instead of WebGL** | The simulation is a compute shader over 400 000 particles with storage buffers. WebGL has no compute shaders. | Needs a recent browser. There is no fallback: without WebGPU the page shows a message. |
| **Hand-written WGSL instead of TSL node code** | The shaders must match the TouchDesigner GLSL line by line, so a change in TD can be ported the same way. WGSL reads almost like GLSL. | Three.js's `wgslFn()` has rules: the main function must be first in the file and parameters are matched by name (see AGENTS.md). |
| **Field and physics fused into one compute pass** | TD runs them as two passes with a Feedback POP. Here the storage buffer itself is the feedback, and the physics only reads its own particle's target. | Same result, fewer buffers and one dispatch per frame. |
| **Same hash functions and salts as TD** | With bit-exact random numbers, a frame at `?t=<time>` shows the same forms, positions and photos as TD at that time. This makes the port verifiable. | Constants and salts must never be "tidied up". |
| **Raw colour pipeline** (no sRGB conversion, no tone mapping) | TD samples the JPEG bytes as they are and shows the output as it is. Any conversion makes the colours washed out or too dark. | Deliberately against Three.js's defaults; see DESIGN.md §4. |
| **Sprite sphere computed per pixel** | TD reads a 64 × 64 sphere texture; the same formula per pixel needs no texture. | Costs a few instructions per pixel; drawing is still only 0.2–0.5 ms. |
| **Plain JavaScript, no framework** | There is one canvas and one panel; there is no UI state that a framework would help with. | No type checking. |
| **Dependencies kept to three** | Each one has a clear job (renderer, panel, dev server). | — |

**Technical challenges and how they were solved**

- **TouchDesigner's noise is not public.** `TDSimplexNoise` was replaced by Ashima
  simplex noise. In TD, both were sampled along 48 lines of 4096 points: same feature size
  (1.21 vs 1.22 zero crossings per unit), so only the strength is matched with a gain of
  1.1. Folds and outlines therefore look alike, not identical (`particles.wgsl`).
- **WGSL is stricter than GLSL.** `smoothstep` with reversed edges is undefined on Metal,
  so the port uses its own `sstep()`. GLSL's `mod()` differs from WGSL's `%` for negative
  numbers, hence `glslMod2()`. Words like `target` are reserved in WGSL.
- **Wall shape vs screen shape.** TD renders a fixed 6 × 2.5 m wall. On the web the
  default `fill` mode keeps the width and lets the height follow the window, so there are
  no black bars; `?fit=wall` restores the exact TD framing for comparisons.
- **Point size.** TD sizes points in pixels of a 1280 px render. `particles.js` converts
  that to a Three.js sprite scale, so the look stays the same at any resolution.

## 9. Testing

```bash
npm test           # Node tests (no browser needed)
npm run build      # must pass without errors
```

**What the tests check** (`test/`)

- `touch.test.js`: a touch fades in over *Attack* at the right spot on the wall, fades out
  over *Release*, is released when the browser drops the pointer, keeps its slot while
  moving, gets a new slot when far away, survives more fingers than slots, and respects
  *Use Mouse* and *Test Touch*.
- `photos.test.js`: the CSV parser handles quotes, commas in quotes, `""` escapes and
  CRLF, and the real `photos.csv` has 20 complete rows.

**What is checked by hand**

The shaders cannot be unit-tested in Node; they are verified visually:

1. In the browser console: 0 errors.
2. The look against a TouchDesigner reference frame (AGENTS.md §6).
3. GPU time per frame with the snippet in AGENTS.md §6.

Measured on an **Apple M4** (macOS 27, Chromium 156, headless, 400 000 particles):

| Resolution | Compute | Draw | Total per frame |
|---|---|---|---|
| 1280 × 800 | 2.7 ms | 0.2 ms | 2.8 ms |
| 2560 × 1600 | 2.6 ms | 0.5 ms | 3.0 ms |

That is under 20 % of a 60 fps frame. Time to the first frame on localhost was
0.15–0.35 s; the very first start after a shader change adds about 0.7 s while the
GPU driver compiles the shader (macOS caches the result).

**Known testing limits**

- No automated test for the GPU code or for the look.
- Real touch screens and multi-touch were not tested in this round; pointer events were
  simulated.
- The restart after a GPU reset was tested by calling the handler directly, not by a real
  GPU crash.

## 10. Development notes

**Implementation details worth knowing**

- `time` (TD's `null_time`) loops at 10 000 s like TD's `speed_time`. At flow speed 1 that is
  every 2 h 47 min; the forms then jump to new places and the particles follow (or snap, for
  jumps over 2.5 m), the same as in TD.
- The first 8 particles are invisible, like TD's probe points.
- On a seed change the physics restarts: every particle starts on its target.
- If the WebGPU device is lost (GPU reset, driver update), the page shows a message and
  reloads after 2 s.
- A touch is released on `pointerup`, `pointercancel` and `lostpointercapture`, so a
  formation can never get stuck on the wall.
- `window.wall` exposes `time`, `stats`, `renderer`, `particles` and `renderPipeline` for
  debugging in the console.

**Known issues and limitations**

- Needs WebGPU; there is no fallback for older browsers.
- Fold, warp and outline details differ slightly from TD (noise, see section 8).
- The name labels of TD are not ported (they are switched off in the TD project).
- No lidar / sensor input yet; only mouse and touch.

**Possible future improvements**

- **Lidar input** in `rawTouches()` (`src/touch.js`).
- **Precompute the forms once per frame.** Every particle now rebuilds the 5 forms
  itself. Measured: 1 form costs 1.4 ms of compute, 5 forms 2.4 ms. A small extra pass could
  save part of that, but it would break the line-by-line match with TD, and the frame budget
  is not tight. Worth doing only if the wall must run on a much weaker GPU.
- **Labels** with the exhibitor name and product title (already in `photos.csv`).
- **Lint and format checks** (ESLint, Prettier). Not added, to keep the dependencies at
  three.

## 11. Additional documentation

- [DESIGN.md](DESIGN.md): the look, interaction, motion, colour pipeline, TouchDesigner
  mapping and rules for design changes.
- [AGENTS.md](AGENTS.md): instructions for AI coding agents and conventions for anyone
  changing the code.

## Credits

- Original TouchDesigner project: A@W Materiaalmuur.
- Product photos: the exhibitors listed in `public/photos/photos.csv`.
- 3D simplex noise: Ashima Arts / Stefan Gustavson (MIT licence), in `src/shaders/particles.wgsl`.
- [Three.js](https://threejs.org) (MIT), [lil-gui](https://lil-gui.georgealways.com) (MIT), [Vite](https://vite.dev) (MIT).
