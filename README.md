# A@W Materiaalmuur — web

An interactive particle wall for **Architect@Work**, running in the browser.
400 000 tiny particles form large, slowly drifting clouds. Each cloud shows one of 213
product photos from 25 A@W categories and slowly changes to the next one.
Touch the wall and the material under your hand gathers into a sharp, dense product
shape; let go and it dissolves back into the flow. Visitors can also **choose a category
or product on their phone**: it gathers in their own zone on the wall, with a name tag.

**Live:** https://ianbakeland.com/ThreeToTouchDesigner/ (WebGPU browser needed; scan the QR
code on the wall with a phone)

![The wall at ?fit=wall: product photos as drifting particle clouds; on the left a material gathers under a held touch](docs/wall.png)

---

## 1. Project overview

**What it is.** A browser port of the TouchDesigner project `AW_materiaalmuur.9.toe`
(TouchDesigner 2025.33230). The TouchDesigner version is the source of truth for the
look; this version reproduces it with web technology. The shaders are line-by-line ports
of the GLSL in that project and every default value is copied from its parameters.
The phone filter (TD's `filter_zones` with its Web Server DAT) is ported too: a small
server inside Vite, a phone page, and an overlay on the wall that shows who is where.

**The experience.** At a trade fair, building materials are usually shown as samples
on a table or photos in a catalogue. The wall turns the exhibitors' products into one
living surface: from a distance it is an abstract, slowly moving image; up close a visitor
can "pick up" a material with their hand and see the product appear clearly.

**Why a web version.** TouchDesigner needs a Windows or Mac machine with a licence and the
`.toe` file. The web version runs from a plain folder of static files in any browser with
WebGPU, so it can be shown, shared and tested without TouchDesigner. It runs in two ways:

- **Online**: the wall and phone page on GitHub Pages, the phone zones through a small
  Cloudflare Worker. Visitors scan a QR code on the wall; any network works.
- **Local** (back-up without internet): `npm run dev` on the wall computer; phones on the
  same Wi-Fi.

## 2. Technology stack

| Technology | What it does here | Why |
|---|---|---|
| **JavaScript** (ES modules) | App logic: start-up, input, parameters, render loop | Runs directly in the browser; no compile step needed for the logic. |
| **WGSL** (WebGPU Shading Language) | All particle maths, the folds, the sprite and the colour grade (`src/wall/shaders/`) | 400 000 particles must be updated every frame. Only a GPU compute shader can do that in real time. |
| **WebGPU** (browser API) | Runs the compute shader and draws the particles | Unlike WebGL, WebGPU has compute shaders and storage buffers, so the simulation can stay entirely on the GPU. |
| **[Three.js](https://threejs.org) 0.187** (`three/webgpu`, `three/tsl`) | Renderer, camera, sprites, storage buffers, render pipeline | Handles the WebGPU boilerplate (devices, pipelines, buffers). Its `wgslFn()` lets the hand-written WGSL be used as-is. |
| **[lil-gui](https://lil-gui.georgealways.com) 0.21** | The parameter panel (press `H`) | Small, no dependencies, and maps directly onto the "Field", "Touch" and "Zones" parameter pages of TouchDesigner. |
| **[Vite](https://vite.dev) 8** (dev only) | Dev server with live reload, production build, runs the phone server | Fast, imports shader files as text with `?raw`, and has a plugin hook for its Node server. |
| **Vite plugin** (`server/`, Node built-ins only) | Local phone API + Server-Sent Events to the wall | Vite already runs a Node server; one plugin adds the routes, so one command starts everything on one port, without internet. |
| **[Cloudflare Workers](https://developers.cloudflare.com/workers/) + Durable Objects** (`worker/`) | Online phone API, one Durable Object per wall ("room") | GitHub Pages cannot run code; this runs the same `server/hub.js` for free. See §8. |
| **[wrangler](https://developers.cloudflare.com/workers/wrangler/) 4** (dev only) | Runs the Worker locally and deploys it | Cloudflare's own tool. |
| **[uqr](https://github.com/unjs/uqr) 0.1** | The QR code on the wall | Tiny, no dependencies, MIT. Writing a QR encoder by hand is not worth it. |
| **GitHub Pages + GitHub Actions** | Hosting of the wall and phone page | Free, https (needed for WebGPU), deploys on every push. |
| **HTML/CSS overlay** | Join panel and zone tags on the wall, the phone page | Text stays sharp at any size, is readable for screen readers and costs no GPU time. |
| **Node.js test runner** (`node:test`) | `npm test` | Built into Node, so tests need no extra package. |

**APIs and services:** the project's own phone API (`server/hub.js`, see section 3), hosted
locally by Vite or online on Cloudflare (free plan). GitHub Pages serves the files. The
photos are static files in `public/photos/`.

**Hardware:** a computer with a WebGPU-capable GPU and a screen. Input is a mouse or a
touch screen (multi-touch works through pointer events). Phones only need a browser
(no WebGPU) and the same Wi-Fi as the wall computer. A lidar sensor for touch on a
projected wall is **not** connected yet; `rawTouches()` in `src/wall/touch.js` is the
place where it would plug in.

## 3. Architecture overview

There are three programs: the **wall** (a browser page with WebGPU), the **phone page**
(any phone browser) and a small **phone server**. The wall works on its own; the server
only adds the phone zones. The server logic (`server/hub.js` + `zoneSessions.js`) has no
network code, so two hosts can run it:

| | Local | Online |
|---|---|---|
| Pages | Vite (`npm run dev` / `preview`) | GitHub Pages |
| Phone server | `server/phoneServer.js` (Vite plugin) | `worker/index.js` (Cloudflare Worker + Durable Object) |
| How phones join | same Wi-Fi, QR code or typed address | QR code with the wall's room code, any network |
| Chosen by | no `VITE_PHONE_SERVER` at build time | `VITE_PHONE_SERVER` = the Worker's address |

```
 phone page (src/phone/) ── GET /api/select|product|ping ──►  server/phoneServer.js
                                                                  │  zoneSessions.js:
                                                                  │  which phone owns which of 6 zones
                                                                  ▼
                                               Server-Sent Events /api/wall ("zones", "info")
                                                                  │
 ─────────────────────────────── wall (src/wall/) ────────────────┼─────────────────────────
                                                                  ▼
 pointer events ──► touch.js            phoneLink.js ──► zones.js (fades, drift) ──► zone texture
                       │                                     │                          │
 shared/config.js ◄── gui.js                                 └──► overlay.js (HTML tags) │
       │               │                                                                │
       ▼               ▼                                                                ▼
 main.js ── every frame ──► particles.js ── uniforms + textures ──► particles.wgsl (compute)
       │                      │   folds.js ──► fold texture ──────►   1. target per particle
       │                      │   photos.js ─► photo texture array ►  2. damped spring toward it
       │                      ▼                                              │
       │                storage buffers pos / vel / col ◄────────────────────┘
       ├──► camera.js                                 │
       └──► render pipeline: 400 000 sprites (sprite.wgsl) ──► grade.wgsl ──► canvas
```

Per frame, `src/wall/main.js`:

1. advances `time` by `dt × flowSpeed` (this is TouchDesigner's `null_time`);
2. moves the camera and updates the touch slots;
3. eases the phone zones (`zones.update()`), writes them into a small data texture and
   moves the HTML tags to their zones (`overlay.update()`);
4. renders the fold texture and copies all parameters into uniforms (`particles.update()`);
5. runs the compute shader once per particle, then draws the sprites and the colour grade.

The particle state (position, velocity, colour) never leaves the GPU. The CPU sends about
80 numbers per frame plus a 25 × 3 zone texture.

**Phone flow.** A phone picks a category (`/api/select`) or one product (`/api/product`)
and pings every 30 s while a filter is chosen. The server gives it one of 6 zones, or lets
it wait when all are taken. A phone that stays quiet for 90 s loses its zone; a freed zone
is only handed out again after the 2.5 s fade. The server pushes the slot list to the wall
over SSE whenever it changes. These rules are a port of `filter_zones/zones` in TD.

**Rooms (online).** Every wall has a random room code (16 characters, kept in the wall
browser's `localStorage`, or set with `?room=`). The QR code holds it
(`phone.html?room=…`), and the Worker gives every room its own Durable Object. Someone
who has not seen the wall cannot guess the code, so cannot steer it.

## 4. Project structure

```
index.html                  the wall: canvas, zone tags, join panel, status message
phone.html                  the phone page
vite.config.js              two pages + the phone server plugin, LAN access
src/
  shared/                   used by wall, phone page and server (plain data, no browser APIs)
    config.js               every tunable value, defaults from TouchDesigner
    library.js              photos.csv + groups.csv → { photos, groups }
    csv.js                  small CSV parser
  wall/
    main.js                 start-up, render loop, resize, keyboard, colour grade pass
    gui.js                  parameter panel (lil-gui)
    particles.js            GPU buffers, compute step, sprite material
    folds.js                fold texture pass (768 × 320)
    zones.js                phone zones: fades and drift → zone data texture
    phoneLink.js            SSE connection to the phone server
    overlay.js              join panel and zone tags (HTML)
    touch.js                mouse / touch → smoothed touch slots
    camera.js               wall camera with parallax sway
    photos.js               JPGs → one texture array
    style.css               black page, overlay style
    shaders/
      particles.wgsl        field + physics (port of glsl_field + glsl_sim)
      folds.wgsl            fold relief (port of glsl_folds)
      noise.wgsl            simplex noise, shared by both
      sprite.wgsl           lit sphere per particle (port of glsl_sphere)
      grade.wgsl            colour grade (port of glsl_grade)
  phone/
    main.js, phone.css      the phone page: categories, products, zone number, status
  shared/phoneApi.js        where the phone API is (local or Worker) and the wall's room code
server/
  hub.js                    the phone API without network code: checks, sessions, wall events
  zoneSessions.js           which phone owns which zone (pure logic, tested)
  phoneServer.js            local host: Vite plugin (port of TD's Web Server DAT)
worker/
  index.js                  online host: Cloudflare Worker + Durable Object per room
wrangler.toml               Cloudflare config
.github/workflows/deploy.yml  build and publish to GitHub Pages
public/photos/              213 product photos + photos.csv + groups.csv
test/                       Node tests: touch slots, CSV parser, zone sessions
docs/wall.png               screenshot used in this README
README.md                   this file
DESIGN.md                   look, interaction, TouchDesigner mapping, design rules
AGENTS.md (+ CLAUDE.md)     instructions for AI coding agents
```

**Where new code goes**

| You want to… | Put it in |
|---|---|
| change how particles move or look | `src/wall/shaders/particles.wgsl` (and its uniforms in `particles.js`) |
| add a parameter | `src/shared/config.js` (with the TouchDesigner name), then `src/wall/gui.js` |
| add an input source (e.g. lidar) | `rawTouches()` in `src/wall/touch.js` |
| change the final colour | `src/wall/shaders/grade.wgsl` |
| change zone rules (timeout, slots) | `server/zoneSessions.js` + its test |
| change what phones or the wall overlay show | `src/phone/` or `src/wall/overlay.js` + `style.css` |
| change the photos | `public/photos/` + the CSV files (see below) |

The split follows who runs the code: `wall/` (WebGPU page), `phone/` (phone page),
`server/` (Node) and `shared/` (all three).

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

**Phones.** The dev server listens on the local network (`host: true`). The wall shows the
phone address in its join panel (e.g. `192.168.1.20:5173/phone`); a phone on the same
Wi-Fi scans the QR code or opens the address, picks a category and sees its zone number.
To try it without a phone, open http://localhost:5173/phone in a second window, or use the
*Test Phone* fields in the panel.

**Trying the online version locally** (Worker on your own machine):

```bash
npx wrangler dev                                          # Worker on http://localhost:8787
VITE_PHONE_SERVER=http://localhost:8787/ npm run build    # in a second terminal
npm run preview                                           # wall on http://localhost:4173
```

The wall now shows a QR code with its room code and talks to the local Worker.

**Controls**

| Input | Action |
|---|---|
| Mouse click + hold / finger(s) on the wall | Touch: the material gathers under your hand (multi-touch works) |
| `H` | Show / hide the parameter panel (the "Field" and "Touch" pages from TouchDesigner) |
| `T` | Test touch on / off (a fixed touch, handy without a touch screen) |
| `U` | Show / hide the phone overlay (join panel and zone tags) |
| `F` | Fullscreen |

**URL options** (combine with `&`, e.g. `?fit=wall&t=3085`)

| Option | Example | Meaning |
|---|---|---|
| `points` | `?points=200000` | Number of particles (default 400 000). Must be a positive whole number. |
| `t` | `?t=3085` | Start time in seconds. Same time + same seed = same forms and photos as TouchDesigner. |
| `fit` | `?fit=wall` | Show exactly the 6 × 2.5 m wall of TouchDesigner (with black bars). Default `fill`: the wall fills the window, 6 m wide, its height following the window. |

**Changing the photos.** Replace the JPGs in `public/photos/` and edit
`photos.csv` (`id,file,group,group_id,source_nr,exhibitor,title,category`) and
`groups.csv` (`group_id,group,start,count`: the photos of a group must be one block of
ids). Rows are sorted by `id`; their order is the layer in the texture array. Photos are
stretched to 512 × 512 like TouchDesigner's loader, so square photos look best. At most
25 groups (`MAX_GROUPS` in `zones.js` and the shader).

## 7. Build and deployment

```bash
npm run build      # static site in dist/
npm run preview    # serve dist/ on http://localhost:4173 to check it
```

`dist/` is a static site with relative paths (`base: './'` in `vite.config.js`), so the
wall works from any web server, in a sub folder, or on a static host. WebGPU needs a
secure context: open the wall over **https** or from `localhost`.

### Online: GitHub Pages + Cloudflare (once)

1. **Cloudflare**: make a free account at [dash.cloudflare.com](https://dash.cloudflare.com/sign-up), then
   ```bash
   npx wrangler login     # opens the browser once
   npx wrangler deploy    # prints the address, e.g. https://aw-materiaalmuur-phones.<name>.workers.dev
   ```
2. **GitHub**: in the repository, Settings → Pages → Source: **GitHub Actions**.
   Settings → Secrets and variables → Actions → **Variables** → New variable
   `PHONE_SERVER` = the Worker address from step 1, ending in `/`.
3. Push to `main` (or run the workflow by hand under *Actions*). The workflow tests, builds
   and publishes; the site is at `https://<user>.github.io/<repo>/`.

After that, every push to `main` updates the site. Run `npx wrangler deploy` again only
when `worker/`, `server/hub.js`, `server/zoneSessions.js` or the photo CSV files change.

**On the day:** open the wall on the wall computer in Chrome or Edge, fullscreen (`F`).
The QR code stays the same after a reload (the room code is kept in that browser). To get a
new code (e.g. if a photo of the QR code ends up online), open the wall once with
`?room=<new code of 8–64 letters or digits>`, or clear the site data.

**Free plan limits** (Cloudflare, per day): 100 000 Worker requests and 100 000 Durable
Object requests. A visitor who plays for about 3 minutes makes about 10–15 requests (a few
choices + a ping every 30 s). With 6 000 visitors and roughly 1 in 4 using it, that is about
20 000 a day. If a limit is reached anyway, phones get an error until the next day (UTC)
and the wall keeps running without zones; Cloudflare does not charge on the free plan.
The connected wall keeps its Durable Object awake: about 10 800 of the 13 000 free
GB-seconds per day if the wall is connected 24 hours.

### Local: without internet

For a venue without internet, run `npm run build && npm run preview` (or `npm run dev`) on
the wall computer and open the wall at `http://localhost:4173` on that computer, so WebGPU
gets its secure context. Phones on the same Wi-Fi scan the QR code or type the address.

**Network security.** Locally the server listens on every network card so phones can
reach it: use it only on a trusted (event) network; anyone on that network can pick a
zone. Online, only people who scanned the wall's QR code can (room code). Both hosts
only accept validated session ids, room codes and whole numbers, and send no personal
data: a phone is a random id. Anyone could still use up the free daily requests by
flooding the Worker; Cloudflare's paid plan or a rate-limit rule would fix that if it
ever happens.

The build is about 0.9 MB of JavaScript for the wall (253 kB gzipped; almost all of it
Three.js; the QR encoder adds 11 kB), 3 kB for the phone page, plus 11 MB of photos.
The Worker is 34 kB.

For an installation: open the wall in Chrome or Edge in kiosk / fullscreen mode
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
| **Phone server as a Vite plugin, no Express / WebSocket library** | Same port and command as the page; Node's `http` is enough for 4 GET routes. Works without internet. | Phones must be on the same Wi-Fi. |
| **Online: Cloudflare Worker + Durable Object** (instead of Firebase or WebRTC, see below) | Free, runs the same `hub.js` as the local server, one consistent zone list per wall. | One more service to set up (`wrangler deploy`); needs internet at the venue. |
| **Room code in the QR code** | A public site must not let anyone on the internet steer the wall. Only people who see the wall get the code. | A photo of the QR code shared online would leak it: change the room then (§7). |
| **State in memory, not stored** | The zones only matter for minutes; storing them would cost writes on the free plan. | If Cloudflare restarts the Durable Object, phones see "nothing selected" and choose again. |
| **SSE (server → wall), plain GET (phone → server)** | Data flows one way to the wall; `EventSource` reconnects by itself. GET routes match the TD Web Server DAT API. | Two channels instead of one WebSocket. |
| **Zone sessions on the server, zone easing on the wall** | Sessions must be shared by all phones; the fades must run at frame rate. TD did both in one script. | The rules live in two files (`zoneSessions.js`, `zones.js`). |
| **Fold relief as a texture pass** (`folds.js`) | TD renders `glsl_folds` into a 768 × 320 texture and the field samples it. Kept the same for fidelity. | Measured: no speed gain over computing it per particle at 400 000 particles (see section 9). |
| **Few dependencies** | Each one has a clear job: renderer, panel, QR code; dev server and Worker tool for development. | — |

**Why Cloudflare, and not Firebase or WebRTC**

For the visitor all three feel the same: scan the QR code, choose, and the zone appears
within a second. The differences are in reliability and limits, for an expected 6 000
visitors:

| | Cloudflare Worker (chosen) | Firebase Realtime Database | WebRTC (phone ↔ wall directly) |
|---|---|---|---|
| Server needed | yes, one small Worker | no own code, Google's database | **still yes**: a "signalling" server to set up every connection |
| Free limit | 100 000 requests / day | **100 connections at the same time** | depends on the signalling server |
| What happens at the limit | errors until the next day | new phones are refused **at the busiest moment** | — |
| Mobile data / strict Wi-Fi | works (normal https) | works | often fails without an extra relay ("TURN") server, usually paid |
| Wall reload | phones keep their zone | phones keep their zone | every phone loses its connection |
| Who assigns the zones | the server (`hub.js`, same as locally) | the wall browser | the wall browser |
| Extra code in the pages | none | Firebase SDK (~100 kB) | WebRTC + reconnect logic |

**Why not WebRTC:** WebRTC would let phones talk to the wall directly, but it does not
remove the server (a signalling server is still needed to set up each connection), it
often fails on mobile networks and venue Wi-Fi without a paid relay server, and all
phones drop when the wall reloads. A small server is simpler and more reliable.

**Why not Firebase:** it would work, but its free plan allows only 100 open connections
at the same time, which a busy moment at the fair could reach; server code (Cloud
Functions) needs a paid plan with a credit card; and the pages would load a much larger SDK.

**Why Cloudflare:** free, far inside its daily limits for this fair, the Durable Object
gives every wall one consistent zone list, and it runs the exact same `server/hub.js` as
the local server, so both are tested by the same `npm test`.

**Technical challenges and how they were solved**

- **TouchDesigner's noise is not public.** `TDSimplexNoise` was replaced by Ashima
  simplex noise. In TD, both were sampled along 48 lines of 4096 points: same feature size
  (1.21 vs 1.22 zero crossings per unit), so only the strength is matched with a gain of
  1.1. Folds and outlines therefore look alike, not identical (`particles.wgsl`).
- **WGSL is stricter than GLSL.** `smoothstep` with reversed edges is undefined on Metal,
  so the port uses its own `sstep()`. GLSL's `mod()` differs from WGSL's `%` for negative
  numbers, hence `glslMod2()`. Words like `target` and `filter` are reserved in WGSL.
  WGSL also has no private globals in a `wgslFn`, so the per-particle zone state of the
  GLSL is passed around in a small `Ctx` struct.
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
- `csv.test.js`: the CSV parser handles quotes, commas in quotes, `""` escapes and
  CRLF, and the real `photos.csv` has 213 complete rows.
- `zoneSessions.test.js`: phones get zones in order and a third waits, a freed zone waits
  for the fade, quiet phones expire while pinging ones stay, a product sets its own
  category, and invalid input changes nothing or clears.
- `hub.test.js` (shared by the local server and the Worker): bad session ids, numbers and
  routes are refused, and a wall gets the zones at once and then only changes.

**Checked by hand for the online version:** with `wrangler dev` and a production build
pointing at it: rooms are kept apart, invalid rooms and session ids are refused, the CORS
header is set, the wall's QR code decodes to `phone.html?room=<code>` (checked with the
browser's `BarcodeDetector`), a choice on the phone page appears on the wall, and a phone
page without a room code asks to scan the QR code. 0 console errors.

**What is checked by hand**

The shaders cannot be unit-tested in Node; they are verified visually:

1. In the browser console: 0 errors.
2. The look against a TouchDesigner reference frame (AGENTS.md §9).
3. GPU time per frame with the snippet in AGENTS.md §9.

Measured on the development Mac (Apple Silicon, Chromium, 400 000 particles,
canvas 2048 × 1536), with the snippet in AGENTS.md §9, 3 runs of 60 frames each:

| Version | Compute | Total per frame |
|---|---|---|
| Before this port (old field) | 2.15 ms | 2.44 ms |
| `.9` field, no phone zones | 2.3–3.2 ms | 2.8–4.2 ms |
| `.9` field, 3 phone zones active | 3.3–3.9 ms | 4.6–5.0 ms |
| Folds per particle instead of the texture (A/B test) | | ~2.6 ms vs ~2.8 ms |

The numbers vary by up to ~1 ms between sessions on the same machine (other load on the
Mac), so only differences measured in one session mean much. Even the worst case is under
a third of a 60 fps frame. The `.9` field costs more than the old one because every
particle checks the 6 zones and the filaments. The fold texture pass itself takes about
0.36 ms and gave no measurable gain at 400 000 particles; it is kept because TD does it
that way.

**Known testing limits**

- No automated test for the GPU code or for the look.
- Real touch screens and multi-touch were not tested in this round; pointer events were
  simulated.
- The live chain (GitHub Pages → QR code → phone page → Cloudflare Worker → wall) was
  checked in a desktop browser with a mobile-size window as the phone, not yet with real
  phones on mobile data.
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
- `window.wall` exposes `time`, `stats`, `renderer`, `particles`, `zones` and
  `renderPipeline` for debugging in the console.
- When the SSE connection drops, the wall fades all phone zones out and hides the join
  panel; `EventSource` reconnects and the server re-sends the real state.
- A phone gets a random session id kept in `localStorage`, so a reload keeps its zone.
- The Worker only expires quiet phones while a wall is connected (once a second); without
  a wall nothing needs to be shown, and the next request catches up.
- Every 20 s the event stream sends a comment line, so proxies do not close an idle stream
  and a wall that went away is noticed.
- `npm audit` reports a `ws` advisory inside `wrangler`/`miniflare`. It only affects the
  local Worker dev tool, never the published pages or the Worker.

**Known issues and limitations**

- Needs WebGPU; there is no fallback for older browsers.
- Fold, warp and outline details differ slightly from TD (noise, see section 8).
- The name labels of TD are not ported (they are switched off in the TD project); the
  HTML zone tags show the names instead.
- Online phones need internet at the venue; without it, use the local mode.
- The QR code is the only way to join online (the address with the room code is too long
  to type).
- Not yet tested on real phones (see section 9).
- No lidar / sensor input yet; only mouse and touch.

**Possible future improvements**

- **Lidar input** in `rawTouches()` (`src/wall/touch.js`).
- **Precompute the forms once per frame.** Every particle now rebuilds the 5 forms
  itself. Measured: 1 form costs 1.4 ms of compute, 5 forms 2.4 ms. A small extra pass could
  save part of that, but it would break the line-by-line match with TD, and the frame budget
  is not tight. Worth doing only if the wall must run on a much weaker GPU.
- **Lint and format checks** (ESLint, Prettier). Not added, to keep the dependencies few.

## 11. Additional documentation

- [DESIGN.md](DESIGN.md): the look, interaction, motion, colour pipeline, TouchDesigner
  mapping and rules for design changes.
- [AGENTS.md](AGENTS.md): instructions for AI coding agents and conventions for anyone
  changing the code.
- The API of the phone server is documented at the top of `server/phoneServer.js`.

## Credits

- Original TouchDesigner project: A@W Materiaalmuur.
- Product photos: the exhibitors listed in `public/photos/photos.csv`.
- 3D simplex noise: Ashima Arts / Stefan Gustavson (MIT licence), in `src/wall/shaders/noise.wgsl`.
- [Three.js](https://threejs.org) (MIT), [lil-gui](https://lil-gui.georgealways.com) (MIT), [Vite](https://vite.dev) (MIT), [uqr](https://github.com/unjs/uqr) (MIT), [wrangler](https://github.com/cloudflare/workers-sdk) (MIT OR Apache-2.0).
