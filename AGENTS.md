# AGENTS.md — A@W Materiaalmuur (web)

Instructions for AI coding agents (Claude Code reads this through `CLAUDE.md`) and for
anyone changing the code. Read this file, [README.md](README.md) and [DESIGN.md](DESIGN.md)
before changing code.

## 1. What this is

A browser version of a TouchDesigner particle wall: 400 000 particles that form product
photos and react to touch.

**The TouchDesigner project is the source of truth for the look.**
`AW_materiaalmuur.toe` (TouchDesigner 2025.33230), originally in
`/Users/ian/Downloads/AW_materiaalmuur_delen/`. When the user says "make it look like
TouchDesigner", compare with the live project, not with your own idea of it.

**Stack:** plain JavaScript (ES modules, no TypeScript, no framework), WGSL shaders,
Three.js 0.187 `WebGPURenderer` + TSL (`wgslFn`, `instancedArray`, `pass`), lil-gui 0.21,
Vite 8, Node's built-in test runner. See README §2 for why each is used.

## 2. Commands

```bash
npm install        # once (Node ^20.19 or >=22.12)
npm run dev        # dev server on http://localhost:5173
npm test           # Node tests in test/ (touch slots, CSV parser)
npm run build      # static build in dist/
npm run preview    # serve dist/ on http://localhost:4173
```

"Done" means: `npm test` and `npm run build` pass, the page runs with 0 console errors, and
the visual check in section 9 looks right. There is no linter or formatter; follow the
conventions in section 4 by hand.

## 3. Rules

1. **Port, don't reinvent.** Shader maths in `src/shaders/*.wgsl` is a line-by-line port of
   the GLSL in TouchDesigner. Keep the same names, constants, salts and order so a frame at
   the same time and seed matches TD. When TD changes, port the change the same way.
   Never "tidy up" hash salts or constants: that silently breaks the frame match.
2. **Every tunable value lives in `src/config.js`**, with the TouchDesigner parameter name in
   the comment. Defaults come from the TD project. No magic numbers in JS.
3. **Shaders are WGSL files** imported with `?raw` and wrapped with `wgslFn()`.
   The **main function must be first** in the file (three parses the first declaration);
   helpers, structs and constants go below it. Parameters are matched **by name**.
4. Pass a texture node **twice** for a `texture_*` + `sampler` parameter pair.
5. Keep the colour pipeline raw (DESIGN.md §4). Do not switch textures to sRGB or turn on
   tone mapping.
6. Comment every file and every non-obvious block with what it is, **why** it is done that
   way, and which TD operator it ports. Explain shader changes in plain language to the user.
7. Ask before adding a dependency. Current ones: `three`, `lil-gui`, `vite` (dev).
8. Never commit `node_modules/`, `dist/` or `.claude/settings.local.json`. Commit only when
   the user asks.
9. Measure before optimising (section 9 snippet) and report the numbers. Do not claim a
   speed-up you did not measure.

## 4. Coding conventions

- **Formatting:** tabs for indentation, single quotes, semicolons, trailing commas in
  multi-line literals. Keep lines under ~110 characters (shader ports may follow the GLSL
  original).
- **Naming:** `camelCase` for variables, functions and config keys (TD names converted:
  `Blobfraction` → `blobFraction`); `UPPER_SNAKE` for shared constants (`MAX_TOUCHES`);
  WGSL uses the names of the GLSL original.
- **Modules:** one responsibility per file. A module exports a factory
  `createX(...)` that returns a small object (`{ mesh, compute, update, reset }`) or a plain
  async function (`loadPhotos`). No classes, no global state; `main.js` wires everything.
- **Per-frame code** (`update()` functions, the render loop) must not create GPU objects;
  create them once and only change uniform values.
- **Uniforms** are packed as `vec4` / `mat4x4` exactly like the GLSL originals; document each
  component in the shader header and in `particles.update()`.
- **Errors:** start-up errors are thrown and shown in `#message` by `main.js`; write the
  message for a person at the wall, not for a developer.
- **Tests:** pure JavaScript logic gets a `node:test` check in `test/`. GPU code is checked
  visually (section 9).

## 5. Adding functionality

| Task | How |
|---|---|
| New parameter | Add to `config.js` (TD name in comment) → `gui.js` (Title Case label, unit) → pack into a free uniform component in `particles.update()` → document it in the `particles.wgsl` header. |
| New input source (lidar, OSC, …) | Append its touches in wall meters to `rawTouches()` in `touch.js`. Handle disconnects so no touch stays held. |
| Shader change | Port from TD if it exists there; otherwise add it to the "Differences" table in DESIGN.md §13. |
| New photos | `public/photos/` + `photos.csv`; no code change. |
| Experiments | Keep them out of the main flow: a URL option (like `?fit=`) or a branch, documented in README. |

## 6. Map of the code

| File | Ports (TouchDesigner) |
|---|---|
| `src/shaders/particles.wgsl` | `particle_field/geo_particles/glsl_field` + `glsl_sim` |
| `src/shaders/sprite.wgsl` | `geo_particles/glsl_sphere` × `pointsprite_points` |
| `src/shaders/grade.wgsl` | `particle_field/glsl_grade` |
| `src/particles.js` | `geo_particles` (buffers, compute, sprites) |
| `src/touch.js` | `touch_input/script_touches_callbacks` |
| `src/camera.js` | `particle_field/cam_wall` |
| `src/photos.js` | `photo_lib` |
| `src/config.js`, `src/gui.js` | custom pars of `particle_field` (Field) and `touch_input` (Touch) |
| `src/main.js` | `speed_time`, `render_wall`, `container_wall`; start-up, loop, keys, device loss |
| `test/*.test.js` | — (Node tests for `touch.js` and `parseCsv`) |

The visible wall size comes from `resize()` in `src/main.js` (`wall` object), not directly from
`field.wallSizeY`: in the default `fill` mode the height follows the window. Shaders, touch
and camera all use that `wall` object.

## 7. Git

- Small commits, one logical change each, with conventional messages
  (`fix:`, `feat:`, `perf:`, `refactor:`, `docs:`, `test:`, `chore:`) and a body that says why.
- Run `npm test` and `npm run build` before committing.
- Do not add AI co-author or attribution lines to commit messages.
- Never amend, rebase or force-push existing commits without asking.

## 8. Using the TouchDesigner MCP tools

When the TD project is open and the `touchdesigner` MCP server is connected:

- Read shaders: `get_dat_content` on `/project1/particle_field/geo_particles/glsl_field_compute`,
  `.../glsl_sim_compute`, `/project1/particle_field/glsl_grade_pixel`, `.../glsl_sphere_pixel`.
- Read parameters: `execute_code` with `{p.name: p.eval() for p in op('/project1/particle_field').customPars}`.
- Current time: `op('/project1/particle_field/null_time')['time'].eval()`.
- Reference frame: `execute_code` → `op('/project1/particle_field/null_output').cook(force=True)`,
  then `view_operator` on `null_output` (resolution `high`), then read `null_time` again.
  `null_output` only cooks when something views it; without the forced cook you get a stale image.
- **Read only.** Do not change or save the TD project unless the user asks. Remove any
  temporary operators you create (e.g. a probe `glslTOP`) in the same turn.
- TD pitfall: `feedback_sim.par.initializepulse` alone **freezes** the simulation (Initialize
  snapshots and waits for Start). Use `startpulse`, or Initialize followed by Start.

## 9. Verifying the look against TouchDesigner

1. Grab a TD reference frame and its `null_time` T (section 8).
2. Open `http://localhost:5173/?fit=wall&t=<T - 10>` at 1280 px wide; `fit=wall` gives TD's
   exact 6 × 2.5 m framing, and starting 10 s early lets the spring settle like in TD.
3. In the browser console wait until `window.wall.time` reaches T, then take a screenshot.
4. Compare side by side at the same size. Forms, positions, photos and crossfades should
   match; fold/warp details differ slightly (noise, DESIGN.md §13).

Debug handles on `window.wall`: `time`, `stats.fps`, `renderer`, `particles`
(`particles.buffers.pos.value` can be read with `renderer.getArrayBufferAsync()`),
`renderPipeline`.

GPU timing without frame-rate limits (a hidden browser tab throttles `requestAnimationFrame`):

```js
const { renderer, particles, renderPipeline } = window.wall;
const device = renderer.backend.device;
await device.queue.onSubmittedWorkDone();
const t0 = performance.now();
for (let i = 0; i < 60; i++) { renderer.compute(particles.compute); renderPipeline.render(); }
await device.queue.onSubmittedWorkDone();
(performance.now() - t0) / 60; // ms per frame
```

## 10. Pitfalls

| Symptom | Cause |
|---|---|
| WGSL error `'target' is a reserved word` (or similar) | WGSL reserves many words (`target`, `filter`, `shared`, `type`, `mod`, …). Rename. |
| `wgslFn` calls the wrong function / parameter not found | Main function not first in the file, or a key in the JS call does not match the WGSL parameter name. |
| `m.elements.set is not a function` | `Matrix4.elements` is a plain Array: assign per index. |
| `smoothstep(a, b, x)` with `a > b` behaves oddly | Not guaranteed in WGSL / Metal: use `sstep()` from `particles.wgsl`. |
| Colours washed out or too dark | Something added an sRGB conversion: see DESIGN.md §4. |
| Particles do not move / touch does nothing | The restart flag (`wall.z`) stuck at 1, or `dt` (`sim.x`) is 0. |
| Black page, "no WebGPU" message | Browser without WebGPU; the WebGL fallback cannot run WGSL compute. |
| FPS looks like 30 or lower in an automated browser | The tab is hidden and throttled: measure with the snippet in section 9. |
| A formation stays on the wall after letting go | A pointer was not released: every exit path (`pointerup`, `pointercancel`, `lostpointercapture`) must delete it in `touch.js`. |
| `npm test` fails importing a module | Tests run in Node: modules they import must not touch `window` / `document` at load time. |
