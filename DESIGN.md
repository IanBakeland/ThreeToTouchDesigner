# Design

How the web version of the A@W Materiaalmuur looks and behaves, the rules that keep it
that way, how it maps onto the TouchDesigner original, and where it differs on purpose.

**The TouchDesigner project `AW_materiaalmuur.9.toe` is the design reference.** There is no
Figma file; when this document and TouchDesigner disagree, TouchDesigner wins. The wall
overlay and the phone page follow the A@W house style of TD's phone page (`page_html`).

## 1. Design direction

The wall is an **ambient showcase for building materials**. From a distance it is a calm,
abstract image of light; up close it becomes a catalogue you can touch.

- **Material first.** The only colours on screen come from the product photos. The
  particles are a way to show the material, not decoration.
- **Calm, never busy.** Everything moves slowly (periods of 30 s to 3 min). Nothing flashes,
  pops or cuts.
- **The hand reveals.** Touch turns the soft, mixed image into one sharp product. Letting
  go gives it back to the flow.
- **A whisper of interface.** No buttons or menus on the wall. Only a small join panel
  (how to use your phone) and a quiet name tag per phone zone, in the A@W style; `U` hides
  both. The parameter panel is a tool for the team and is hidden by default.
- **Your phone, your zone.** A visitor chooses on the phone; the wall answers in one zone
  with the same number on both screens, so the link between the two is obvious.

## 2. Visual principles

1. **Black is the canvas.** Pure black background; light only where there is material.
2. **Depth through light, not blur.** Depth shows as size, fade, fold shading and camera
   parallax. Photos stay sharp at every depth (points are scaled along the camera ray).
3. **Soft edges everywhere.** Forms are gaussian clouds with dust at the edges; product
   formations have a noisy, evolving outline; colours cross-fade.
4. **One light, top-left.** The sprite spheres and the fabric folds are lit from the top
   left (`sprite.wgsl`, `surfShade()` in `particles.wgsl`). Keep that consistent.
5. **The photo stays readable.** Sideways turbulence is kept small and most movement goes
   into depth, so the photo mapped across a form can still be recognised.

## 3. The image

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
- **Web and ambient currents**: 7 % of the particles are spread over the whole wall at low
  alpha and drift along slow currents.
- **Phone zones** (up to 6): a chosen category gathers in its own zone (radius 0.9 m). An
  energy wave runs outward when a choice is made, particles are recruited mostly from
  nearby and spiral in, and two or three photos of that category share the formation.
  A chosen product forms one bigger, denser shape with a frayed edge (`edgeFray`).
- **Filaments**: around a hand, fine curved streams (40 per hand, 3 % of the particles)
  flow into the formation and glow slightly.
- **Depth**: forms have volume (a lens shape) plus layered 3D turbulence, mostly in depth so
  photos stay readable. Points are scaled along the camera ray, so moving in depth does not
  blur the photo; depth shows through size, fade and the camera's parallax sway.
- **Folds**: a field of ridged noise over the wall, rendered into a 768 × 320 texture like
  TD's `glsl_folds`, acts as fabric folds lit from the top-left: crests catch light,
  creases fall into shadow.
- **Sprites**: every particle is a tiny lit sphere (2.4 px at 1280 px wide) times its colour.
- **Grade**: vibrance (lifts muted materials), soft S-curve contrast, warmth, exposure.

## 4. Colour

**Palette**

| Role | Value | Where |
|---|---|---|
| Background | `#000000` | `style.css`, `renderer.setClearColor`, `grade.wgsl` keeps black black |
| Content | the 213 product photos in 25 A@W categories | `public/photos/` |
| Accent | `#0072B6` (Belgium blue: RGB 0 114 182, CMYK 100 34 0 10, Pantone 300, HSB 202 100 71) | zone numbers, the phone address, chosen category / product, join panel bar, selected card, focus ring (`--accent`) |
| Overlay / phone text | `#FFFFFF` titles, `#CFCFCF` body, `#8C8C8C` labels (`--muted`) | `src/wall/style.css`, `src/phone/phone.css` |
| Panel background | black at 72 % with a 6 px blur, 3 px accent bar on the left | join panel |
| Status text | `#bbbbbb` on black | `#message` in `style.css` |
| Parameter panel | lil-gui's default dark theme | `gui.js` |

On the wall itself the exhibitors' materials are the palette; the orange accent is only
used for small details that link the wall to a phone. (TouchDesigner's phone page used
A@W orange `#E97903`; replaced by Belgium blue on request.)

**Contrast note:** `#0072B6` on black is about 4.1 : 1. That passes WCAG AA for large or
bold text from 18.7 px (the phone's zone number, the wall's phone address), but not for the
smallest labels ("ZONE 03" on the wall, 12–14 px on the phone). Keep blue text large and
bold. White text on a blue card is about 5 : 1 (passes AA).

**Grade** (`grade.wgsl`, defaults from TD): vibrance 0.6 (lifts muted stone, linen and metal
much more than already colourful photos), contrast 0.25 (soft S-curve, black stays black),
warmth 0.04, exposure 0.1. The product shape under a hand is lifted by 18 % because the
sphere sprite darkens every point a little.

**Colour pipeline.** TouchDesigner works on the raw values: JPEG bytes go into the shader
as they are, and the output values go to the screen as they are. The web version does the
same:

- photo texture `colorSpace = NoColorSpace`, bitmaps decoded with `colorSpaceConversion: 'none'`;
- `renderer.outputColorSpace = LinearSRGBColorSpace` and `NoToneMapping`, so three.js adds
  no conversion at the end;
- the particle pass is half float, so sprite highlights above 1.0 survive until the grade
  clamps them, like TD's rgba16float render.

Never "fix" this by switching textures to sRGB or turning on tone mapping: the colours
would no longer match TouchDesigner.

## 5. Typography and on-screen text

All interface text uses **Helvetica** (`'Helvetica Neue', Helvetica, Arial`), like the TD
phone page: bold **uppercase** for titles and names, light weight for running text, wide
letter spacing for small labels.

- the **join panel** (bottom left): "ARCHITECT@WORK" mark, the title "The material
  network", a **QR code** (black on white, 9 × `--ui` wide, with a quiet border so phones
  read it from a distance), one line of instructions, plus "n / 6 zones in use". Locally
  the address is also shown in blue so it can be typed; online the address holds the
  room code and is too long, so only the QR code. Shown only while the phone server is
  reachable;
- the **zone tags**: "ZONE 03" (blue, small), the category (bold uppercase) and, when a
  product is chosen, "PRODUCT · EXHIBITOR". Centred just above the zone, or below it when
  there is no room at the top (TD's `labelCenter()` rule). They fade with the zone;
- all overlay text scales with the screen: `--ui: clamp(11px, 0.85vw, 22px)`, so it stays
  readable on a laptop and on a 6 m LED wall;
- the **status line** (`#message`): `system-ui`, 0.9 rem, centred, 2 rem above the bottom
  edge, only visible while loading or when something is wrong. Messages are one short,
  plain sentence that says what happened and, if possible, what to do
  ("This browser has no WebGPU. Use a recent Chrome, Edge or Safari 26.");
- the **parameter panel**: lil-gui's own type. Labels use Title Case and give the unit in
  brackets, e.g. `Form Radius Min (m)`, `Attack (s)`.

TD's particle name labels are not ported; the zone tags carry the names instead (§13).

**Phone page** (`phone.html`): black page, A@W mark top left and the zone number top right
(40 px, blue). Title 34 px bold uppercase. Categories are a two-column grid of cards with
the category's first photo under a dark gradient (white text stays readable); a selected
card turns blue with white text. Products are a list with an 84 × 56 thumbnail, title
and exhibitor. A fixed status bar at the bottom says what is on the wall and has a
"Clear my selection" button.

## 6. Layout and spacing

- **Everything on the wall is measured in meters**, with (0, 0) at the wall centre and y up.
  Default wall: 6 × 2.5 m. Touch radius 0.45 m, forms 0.95–1.4 m.
- **Forms** start spread evenly along the width and within the middle 45 % of the height,
  then drift up to 0.45 m (`drift`).
- **Point sizes** are pixels of a 1280 px wide render (TD's `render_wall`), so the look is the
  same at any resolution.
- The canvas is centred in a black page; there is no other layout.

## 7. Interaction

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

**Interaction patterns**

| Pattern | Behaviour |
|---|---|
| Press and hold | Formation builds over ~1–2 s. |
| Drag | The formation follows with a soft delay; it never snaps to the finger. |
| Release (or the browser drops the pointer) | The formation dissolves over ~2.5 s. A touch can never stay stuck. |
| Several fingers / people | Each gets its own formation, up to 8. Each frame a finger takes over the nearest formation within 0.8 m (`matchDist`), so a moving finger keeps its own. |
| Phone: choose a category | The phone shows its zone number; the zone fades in over 2.5 s with an energy wave and the category's photos gather. |
| Phone: choose a product | Same zone, now one dense product shape; the tag adds product and exhibitor. |
| Phone: change category | The old zone fades out first, then the new one fades in (no hard switch). |
| Phone: clear, or quiet for 90 s | The zone fades out; it is handed to a waiting phone only after the fade. |
| All 6 zones taken | The phone says it is waiting and gets the next free zone automatically. |
| `H` / `T` / `U` / `F` | Panel, test touch, phone overlay, fullscreen. Ignored while typing in a panel field. |

## 8. Motion and animation guidelines

Motion is what makes the wall feel alive, and its slowness is what makes it calm.
Approximate periods at flow speed 1:

| Motion | Timing | Source |
|---|---|---|
| Form drift | 40–90 s per sway | `makeForm()` |
| Form breathing | ~30 s | `makeForm()` |
| Camera parallax | ~2 and ~3 min; amplitude 0 by default in `.9` (`cameraSway`) | `camera.js` |
| Zone in / out | 2.5 s (`zones.fade`), eased exponentially; zones drift a few cm | `zones.js` |
| Filter event | wave → acceleration → redistribution → formation → settle, over a few seconds | `zoneEnergy()` |
| Overlay | tags fade with their zone (CSS opacity 0.3 s); join panel rises in once (0.8 s) | `style.css` |
| Photo change | every 20 s per form, cross-fade over the last 9 s | `imageCycle` |
| Colour settling | ~0.7 s (small changes 0.06 s, so textures stay sharp) | `COLOR_TIME` |
| Spring toward target | 0.8–2.0 rad/s, critically damped | `response`, `damping` |
| Touch in / out | 1.2 s / 2.5 s, follow delay 0.25 s | `attack`, `release`, `followLag` |

Rules:

- All motion goes through the shader's damped spring or eased fades. Do not add jumps or
  linear tweens.
- Give every particle a slightly different speed or delay (a `rnd(id, salt, seed)`), so
  changes ripple through the image instead of happening all at once.
- Everything runs on `time`, never on the frame count, so speed is the same at 60 and 120 fps.

## 9. Responsive behaviour

- **Default `fill`**: the canvas fills the window. The wall stays 6 m wide; its height follows
  the window, so wider screens see a shorter wall and taller screens a taller one. The web
  and edge dust fill the extra space.
- **`?fit=wall`**: exactly 6 × 2.5 m with black bars, like TouchDesigner.
- The pixel ratio is capped at 2 (sharp on Retina, bounded GPU cost).
- Touch screens work: `touch-action: none` makes finger drags touches instead of page
  scrolls. Phones and tablets work only if their browser has WebGPU.

## 10. Accessibility

This is an ambient art installation, so some guidelines apply differently, but the basics
are covered:

- The canvas has `role="img"` and a short description; the status line is a
  `role="status"` live region, so loading and error messages are read out.
- Status text `#bbb` on black has a contrast ratio of about 10:1.
- No flashing: the fastest visible change is a cross-fade of several seconds, well below
  the frequencies that can trigger photosensitive reactions.
- The whole wall is the touch target; any spot works, with one finger or many.
- The zone tags are an `aria-live` region, so a screen reader hears which category appears;
  faded-out tags are `aria-hidden`. The QR code is an image with a text label.
- **Phone page**: real `<button>`s with `aria-pressed` for the selected card / product, an
  `aria-live` status line, a visible blue focus ring (`:focus-visible`), large touch
  targets and `prefers-reduced-motion` support. Names are shown as text, not images.
- Limits: the wall image itself has no non-visual equivalent, and the wall does not use
  `prefers-reduced-motion` (the slow motion is the content).

## 11. Pipeline per frame

```
 pointer events ──► touch.js (slots, fades) ───────────────┐
 phones ─► server ─SSE─► zones.js (fades) ─► zone texture ──┤  ──► overlay.js (HTML tags)
 folds.js ─► fold texture (768 × 320) ─────────────────────┤
                                                          ▼  uniforms + textures
 time += dt · flowSpeed ──► camera.js (sway)     particles.wgsl  (compute, 1 thread / particle)
                                                   │  1. target = field(id, time, touches, zones, photos)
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

## 12. TouchDesigner → web mapping

| TouchDesigner | Web | Notes |
|---|---|---|
| `photo_lib` (`table_photos`, `table_groups`, `loader`, `tex_photos`) | `src/wall/photos.js`, `src/shared/library.js` | Texture array (512 × 512 per layer), layer = photo id. No colour conversion, like TD. |
| `touch_input` (`panel_mouse`, `script_touches`) | `src/wall/touch.js` | Same slot matching and fades; pointer events add real multi-touch. |
| `particle_field` / `filter_zones` custom parameters | `src/shared/config.js`, `src/wall/gui.js` | Same names (camelCase), same defaults and ranges. |
| `speed_time` → `null_time` | `time` in `src/wall/main.js` | Integrated `flowSpeed`, loops at 10 000 s. |
| `glsl_folds` | `src/wall/folds.js` + `folds.wgsl` | Same 768 × 320 texture, sampled by the field. |
| `filter_zones/zones` (sessions, `Update`) | `server/zoneSessions.js` (sessions) + `src/wall/zones.js` (easing) | Split: sessions on the server, fades at frame rate on the wall. |
| `filter_zones/webserver_filters` (port 9980) | `server/phoneServer.js` (same port as the page) | Same GET routes; the wall listens over SSE. |
| `filter_zones/page_html` | `phone.html` + `src/phone/` | Same style; adds cover photos, zone number and a status bar. |
| `geo_particles/pointgen_seed` + `glsl_field` | `particleStep()` part 1 in `particles.wgsl` | Line-by-line port. |
| `feedback_sim` + `glsl_sim` | `particleStep()` part 2 | Same spring; the feedback is the storage buffer itself. |
| `feedbackPOP` Initialize/Start, `parexec_reinit` | `particles.reset()` | Start: every particle on its target. Called on seed change. |
| `pointsprite_points` + `glsl_sphere` | `SpriteNodeMaterial` + `sprite.wgsl` | Fixed pixel size (TD `sizeaffectedbyfov` off), alpha blending, no depth test. |
| `cam_wall` | `src/wall/camera.js` | Horizontal fov 40°, distance fits the wall, rx/ry sway around the wall centre. |
| `render_wall` (1280 × 533, rgba16float) | `pass(scene, camera)` | Half float; renders at screen resolution, point sizes scale with width. |
| `glsl_grade` | `grade.wgsl` | Identical. |
| `container_wall` (panel) | the canvas | Default `fill`: full window, wall 6 m wide, height = width × window aspect. `?fit=wall`: exactly 6 × 2.5 m with black bars, like TD. |

Because the hash functions are ported bit-exactly and the time is the same quantity, a
frame at `?t=<null_time>` with the same seed shows the same forms, positions, photos and
crossfades as TouchDesigner at that `null_time`.

## 13. Differences from TouchDesigner

| What | Why |
|---|---|
| **Noise**: `TDSimplexNoise` is replaced by Ashima simplex noise × 1.1. | TD's noise source is not public. Measured in TD: same feature size (1.21 vs 1.22 zero crossings per unit), amplitude matched with the gain. Warp, fold and outline shapes are therefore alike, not identical. |
| **Name labels** (`text_label`, `tex_labels`, `glsl_labels`, label particles) are not ported. | Off in the TD project (`Labelamount` = 0, `Labelopacity` = 0). |
| **HTML overlay**: join panel and zone tags (new). | In TD the phone address is only in `LEESMIJ.txt`, so visitors could not know the wall reacts to phones. Kept small, A@W style, hideable (`U`). |
| **Phone page** shows a zone number, cover photos and a status bar (new). | Links the phone to its tag on the wall and tells the visitor when it is waiting. |
| **Phone server** runs inside Vite on the page's port instead of a Web Server DAT on 9980, or online as a Cloudflare Worker. | One command and one address locally; online, phones can use any network. The API routes are the same. |
| **QR code with a room code** on the join panel (new). | Joining must take one scan; the room code keeps people elsewhere on the internet from steering the wall. |
| **Phones ping every 30 s** instead of 15 s (timeout still 90 s). | Halves the requests on the free Cloudflare plan; two missed pings are still allowed. |
| **Camera sway** is 0. | In `.9` the sway expressions are inactive (constant mode) and `Camerasway` is 0; the code keeps the sway so it can be turned on. |
| **Test phone** (`testGroup`, `testSlot`) is a panel control, as in TD, but only affects this wall. | It fakes one phone locally without the server. |
| `photoId`, `photoUV`, `blobW` attributes and the probe CHOP are not stored. | Only the labels used them. The first 8 particles stay invisible, like TD's probes. |
| Glsl field and sim are one compute pass instead of two. | Same result, fewer buffers; the sim only ever reads its own particle's target. |
| Fills the whole window by default: the wall gets taller on screens less wide than 2.4 : 1. | No black bars. Forms spread over the middle 45 % of the (taller) wall; the web and edge dust fill the rest. `?fit=wall` gives the exact TD framing. |
| Renders at screen resolution (up to 2× pixel ratio) instead of 1280 × 533. | Sharper on Retina; point sizes are defined relative to 1280 px so the look is the same. |
| The sphere sprite is computed per pixel instead of read from a 64 × 64 texture. | Same formula, no texture. |

## 14. Performance budget

| Item | Budget | Measured (development Mac, 2048 × 1536) |
|---|---|---|
| Particles | 400 000 (TD default). `?points=` to change. | |
| Compute | simplex lookups, up to 8 forms, 6 zones, 8 touches per particle | 2.3–3.2 ms without zones, 3.3–3.9 ms with 3 zones |
| Fold texture | 768 × 320 pass per frame | ~0.36 ms |
| Whole frame | | 2.8–4.2 ms without zones, 4.6–5.0 ms with 3 zones |
| Pixel ratio | capped at 2 | |
| Touches / zones | 8 touches (two `mat4x4f` uniforms), 6 zones (25 × 3 float texture) | |
| Overlay | DOM only; text rewritten only when a zone's content changes | not measurable in GPU time |

A frame needs 3–5 ms of a 16.7 ms (60 fps) or 8.3 ms (120 fps) budget. See README §9 for
how this was measured and how much it varies.

## 15. Making design changes

1. **Check TouchDesigner first.** If the change is in the TD project, port it from there
   (same names, constants, salts and order). If it is web-only, add it to §13.
2. **New look parameters go in `src/shared/config.js`** with a TD-style name, and in `gui.js` with a
   Title Case label and unit.
3. **Keep the principles** in §1–2: material colours only, slow eased motion, one light from
   the top-left, sharp photos.
4. **Compare against a reference frame** (AGENTS.md §9) before and after, at the same `?t=`.
5. **Watch the frame time** (README §9): stay well under 8 ms on the target machine.
6. **Update this file** in the same commit as the change.
