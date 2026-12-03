# A@W Materiaalmuur — web

The interactive particle wall of **Architect@Work**, rebuilt for the browser with
**Three.js (WebGPU)** and **WGSL compute shaders**.

400 000 particles form a few large, slowly drifting shapes. Each shape shows a product
photo (textile, carpet, stone, brick, wood/metal) and slowly cycles through all of them.
Touch the wall and the material under your hand gathers into a dense product formation;
let go and it dissolves back into the flow.

This is a port of the TouchDesigner project `AW_materiaalmuur.toe` (TouchDesigner
2025.33230). The shaders are line-by-line ports of the GLSL in that project and all
default values are copied from its parameters. See [DESIGN.md](DESIGN.md) for how it
works and where it differs.

## Requirements

- A browser with **WebGPU**: Chrome / Edge 113+, Safari 26+ (macOS 26), Firefox 141+ on Windows.
- Tested on a MacBook with **Apple M4**: about 4 ms GPU time per frame for 400 000
  particles at 2560 × 1066 px, so a steady 60 fps (120 fps on ProMotion screens).
- [Node.js](https://nodejs.org) 20 or newer (for the dev server and the build).

## Run it

```bash
npm install
npm run dev
```

Open the address Vite prints (usually http://localhost:5173).

Build a static version (into `dist/`, works from any web server or sub folder):

```bash
npm run build
npm run preview
```

## Controls

| Input | Action |
|---|---|
| Mouse click + hold / finger(s) on the wall | Touch: the material gathers under your hand (multi-touch works) |
| `H` | Show / hide the parameter panel (the "Field" and "Touch" pages from TouchDesigner) |
| `T` | Test touch on / off (a fixed touch, handy without a touch screen) |
| `F` | Fullscreen |

URL options:

| Option | Example | Meaning |
|---|---|---|
| `points` | `?points=200000` | Number of particles (default 400 000) |
| `t` | `?t=3085` | Start time in seconds. Same time + same seed = same forms and photos as TouchDesigner |
| `fit` | `?fit=wall` | Show exactly the 6 × 2.5 m wall of TouchDesigner (with black bars). Default `fill`: the wall fills the whole window, 6 m wide, its height following the window |

Options combine with `&`, e.g. `?fit=wall&t=3085`.

## Project structure

```
index.html                  canvas + message line
src/
  main.js                   start-up, render loop, colour grade pass
  config.js                 every parameter, defaults from TouchDesigner
  particles.js              GPU buffers, compute step, sprites
  photos.js                 photos.csv + photos -> one texture array
  touch.js                  mouse / touch -> smoothed touch slots
  camera.js                 wall camera with parallax sway
  gui.js                    parameter panel (lil-gui)
  style.css
  shaders/
    particles.wgsl          field + physics (port of glsl_field + glsl_sim)
    sprite.wgsl             lit sphere per particle (port of glsl_sphere)
    grade.wgsl              colour grade (port of glsl_grade)
public/photos/              the 20 product photos + photos.csv
README.md                   this file
DESIGN.md                   how it works, TouchDesigner mapping, differences
AGENTS.md / CLAUDE.md       instructions for AI coding agents
```

## Changing the photos

Replace the JPGs in `public/photos/` and edit `public/photos/photos.csv`
(`id,file,group,group_id,source_nr,exhibitor,title`). Ids must run from 0 without gaps;
the id is the layer in the texture array. Photos are stretched to 1024 × 1024, so square
photos look best. Any number of photos works.

## Credits

- Original TouchDesigner project: A@W Materiaalmuur.
- Product photos: the exhibitors listed in `public/photos/photos.csv`.
- 3D simplex noise: Ashima Arts / Stefan Gustavson (MIT licence), in `src/shaders/particles.wgsl`.
- [Three.js](https://threejs.org) (MIT), [lil-gui](https://lil-gui.georgealways.com) (MIT), [Vite](https://vite.dev) (MIT).
