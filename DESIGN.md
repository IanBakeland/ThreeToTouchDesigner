# Design

How the web version of the A@W Materiaalmuur works, how it maps onto the TouchDesigner
original, and where it differs on purpose.

## 1. The image

A wall of 6 × 2.5 m, black background, seen by a camera that exactly fits the wall width.

- **Forms** (5 by default): large organic clouds, each made of ~75 000 particles in a
  gaussian spread around a centre. Each form drifts on its own slow path, turns, breathes,
  tilts in depth, and shows one product photo mapped across it.
- **Photo cycle**: every 20 s (`imageCycle`) each form moves on 3 photos in the list, each
  form at its own moment. During the last 45 % of a cycle particles switch one by one to the
  next photo and their colour eases over, so the image dissolves rather than cuts.
- **Overlaps**: where forms meet, each particle picks a form by weight and mixes in 15 % of
  the second strongest, so photos flow into each other.
- **Organic warp**: one shared, slowly evolving noise field bends all forms the same way.
- **Edge dust**: outside 1.2 sigma, particles stream outward and fade.
- **Web**: 7 % of the particles are spread evenly over the whole wall at low alpha.
- **Depth**: forms have volume (a lens shape) plus layered 3D turbulence, mostly in depth so
  photos stay readable. Points are scaled along the camera ray, so moving in depth does not
  blur the photo; depth shows through size, fade and the camera's parallax sway.
- **Folds**: a field of ridged noise over the wall acts as fabric folds lit from the
  top-left: crests catch light, creases fall into shadow.
- **Sprites**: every particle is a tiny lit sphere (2.4 px at 1280 px wide) times its colour.
- **Grade**: vibrance (lifts muted materials), soft S-curve contrast, warmth, exposure.

## 2. Interaction

A touch (mouse or finger) becomes a **slot** `{x, y, strength, radius}`:
strength fades in over `attack` (1.2 s) and out over `release` (2.5 s); the slot follows
the hand with a soft delay (`followLag` 0.25 s). Up to 8 slots.

Around each slot the material of the strongest form at that spot **assembles**:

- Particles join with a chance that falls off with distance (no hard boundary), each with
  its own delay, so the formation builds up gradually.
- 60 % of the joiners build the **product**: 2–4 merged lobes slightly off the hand with a
  noisy, evolving outline, flat on the wall, showing that photo sharply.
- 40 % (`freeFraction`) stay **free** and float in a loose cloud around it.
- The rest of the wall makes a little room and dims behind the formation.

The physics then moves every particle there with a slow damped spring, so formations
build up and dissolve smoothly.

## 3. Pipeline per frame

```
 pointer events ──► touch.js (slots, fades) ───────────────┐
                                                          ▼  uniforms
 time += dt · flowSpeed ──► camera.js (sway)     particles.wgsl  (compute, 1 thread / particle)
                                                   │  1. target = field(id, time, touches, photos)
 photos.csv + JPGs ──► photos.js ──► texture array ─┤  2. state  = spring(last state → target)
                                                   ▼
                                 storage buffers pos / vel / col (vec4 × 400 000)
                                                   │
                                                   ▼
                         THREE.Sprite × 400 000 (sprite.wgsl) ──► pass() (half float)
                                                                     │
                                                                     ▼
                                                    grade.wgsl ──► canvas
```

## 4. TouchDesigner → web mapping

| TouchDesigner | Web | Notes |
|---|---|---|
| `photo_lib` (`table_photos`, `loader`, `tex_photos`) | `src/photos.js` | Texture array, layer = photo id. No colour conversion, like TD. |
| `touch_input` (`panel_mouse`, `script_touches`) | `src/touch.js` | Same slot matching and fades; pointer events add real multi-touch. |
| `particle_field` custom parameters | `src/config.js`, `src/gui.js` | Same names (camelCase), same defaults and ranges. |
| `speed_time` → `null_time` | `time` in `src/main.js` | Integrated `flowSpeed`, loops at 10 000 s. |
| `geo_particles/pointgen_seed` + `glsl_field` | `particleStep()` part 1 in `particles.wgsl` | Line-by-line port. |
| `feedback_sim` + `glsl_sim` | `particleStep()` part 2 | Same spring; the feedback is the storage buffer itself. |
| `feedbackPOP` Initialize/Start, `parexec_reinit` | `particles.reset()` | Start: every particle on its target. Called on seed change. |
| `pointsprite_points` + `glsl_sphere` | `SpriteNodeMaterial` + `sprite.wgsl` | Fixed pixel size (TD `sizeaffectedbyfov` off), alpha blending, no depth test. |
| `cam_wall` | `src/camera.js` | Horizontal fov 40°, distance fits the wall, rx/ry sway around the wall centre. |
| `render_wall` (1280 × 533, rgba16float) | `pass(scene, camera)` | Half float; renders at screen resolution, point sizes scale with width. |
| `glsl_grade` | `grade.wgsl` | Identical. |
| `container_wall` (panel) | the canvas | Default `fill`: full window, wall 6 m wide, height = width × window aspect. `?fit=wall`: exactly 6 × 2.5 m with black bars, like TD. |

Because the hash functions are ported bit-exactly and the time is the same quantity, a
frame at `?t=<null_time>` with the same seed shows the same forms, positions, photos and
crossfades as TouchDesigner at that `null_time`.

## 5. Differences from TouchDesigner

| What | Why |
|---|---|
| **Noise**: `TDSimplexNoise` is replaced by Ashima simplex noise × 1.1. | TD's noise source is not public. Measured in TD: same feature size (1.21 vs 1.22 zero crossings per unit), amplitude matched with the gain. Warp, fold and outline shapes are therefore alike, not identical. |
| **Name labels** (`text_label`, `tex_labels`, `glsl_labels`, label particles) are not ported. | Off in the TD project (`Labelamount` = 0, `Labelopacity` = 0). The names are still in `photos.csv` for later. |
| `photoId`, `photoUV`, `blobW` attributes and the probe CHOP are not stored. | Only the labels used them. The first 8 particles stay invisible, like TD's probes. |
| Glsl field and sim are one compute pass instead of two. | Same result, fewer buffers; the sim only ever reads its own particle's target. |
| Fills the whole window by default: the wall gets taller on screens less wide than 2.4 : 1. | No black bars. Forms stay in the same horizontal band; the web and edge dust fill the extra height. `?fit=wall` gives the exact TD framing. |
| Renders at screen resolution (up to 2× pixel ratio) instead of 1280 × 533. | Sharper on Retina; point sizes are defined relative to 1280 px so the look is the same. |
| The sphere sprite is computed per pixel instead of read from a 64 × 64 texture. | Same formula, no texture. |

## 6. Colour pipeline

TouchDesigner works on the raw values: JPEG bytes go into the shader as they are, and the
output values go to the screen as they are. The web version does the same:

- photo texture `colorSpace = NoColorSpace`, bitmaps decoded with `colorSpaceConversion: 'none'`;
- `renderer.outputColorSpace = LinearSRGBColorSpace` and `NoToneMapping`, so three.js adds
  no conversion at the end;
- the particle pass is half float, so sprite highlights above 1.0 survive until the grade
  clamps them, like TD's rgba16float render.

## 7. Performance budget

| Item | Budget |
|---|---|
| Particles | 400 000 (TD default). `?points=` to change. |
| Compute | ~3–4 ms on Apple M4 (18 simplex lookups + up to 8 forms per particle). |
| Draw | ~1 ms on Apple M4 at 2560 × 1066 (alpha-blended sprites of ~5 px). |
| Pixel ratio | Capped at 2. |
| Touches | 8 (two `mat4x4f` uniforms). |
