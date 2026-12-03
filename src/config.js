// Every tunable value of the wall, in one place.
// Defaults are copied from the live TouchDesigner project (AW_materiaalmuur.toe):
// the custom parameters on /project1/particle_field (page "Field") and
// /project1/touch_input (page "Touch"). The TouchDesigner name is in the comment.

export const field = {
	numPoints: 400000,     // Numpoints      number of particles (change = page reload)
	wallSizeX: 6.0,        // Wallsizex      wall width (m)
	wallSizeY: 2.5,        // Wallsizey      wall height (m)
	seed: 4,               // Seed

	blobs: 5,              // Blobs          number of forms
	blobFraction: 0.93,    // Blobfraction   particles in forms
	blobSizeMin: 0.95,     // Blobsizex      form radius min (m)
	blobSizeMax: 1.4,      // Blobsizey      form radius max (m)
	warp: 0.7,             // Warp           organic warp
	edgeDust: 0.8,         // Edgedust
	webAlpha: 0.06,        // Webalpha       web brightness
	pointSize: 2.4,        // Pointsize      point size (px at 1280 px wide)

	flowSpeed: 1.0,        // Flowspeed
	drift: 0.45,           // Drift          form drift (m)
	shimmer: 0.3,          // Shimmer
	turbulence: 0.8,       // Turbulence     3D turbulence
	depth: 1.2,            // Depth          depth range (m)
	depthFog: 0.25,        // Depthfog       depth fade
	shading: 0.7,          // Shading        surface light & shadow
	cameraSway: 1.5,       // Camerasway     camera parallax (deg)
	imageCycle: 20,        // Imagecycle     image cycle (s)

	response: 1.0,         // Response       response speed of the spring
	damping: 1.0,          // Damping
	orbit: 0.0,            // Orbit          orbit around hand
	freeFraction: 0.4,     // Freefraction   free particles around hand

	vibrance: 0.6,         // Vibrance
	contrast: 0.25,        // Contrast
	warmth: 0.04,          // Warmth
	exposure: 0.1,         // Exposure
};

export const touch = {
	radius: 0.45,          // Radius         formation radius (m)
	attack: 1.2,           // Attack         seconds to fade a touch in
	release: 2.5,          // Release        seconds to fade a touch out
	followLag: 0.25,       // Followlag      seconds the formation trails the hand
	useMouse: true,        // Usemouse       mouse / finger on the canvas
	testTouch: false,      // Testtouch      a fixed touch for testing
	testPosX: 0.3,         // Testposx       (m)
	testPosY: -0.2,        // Testposy       (m)
	matchDist: 0.8,        // MATCH_DIST in script_touches_callbacks (m)
};

export const view = {
	// 'fill': the wall fills the whole window; its width stays wallSizeX and its height
	//         follows the window's aspect ratio (wallSizeY is ignored).
	// 'wall': exactly wallSizeX x wallSizeY like TouchDesigner, with black bars.
	// The URL can override it: ?fit=wall
	fit: 'fill',
	fov: 40,               // cam_wall fov: horizontal, degrees (TouchDesigner default)
	renderWidth: 1280,     // render_wall width in TouchDesigner; point sizes are relative to it
	maxPixelRatio: 2,      // cap for Retina screens
};

export const MAX_TOUCHES = 8; // must match MAX_TOUCHES in shaders/particles.wgsl
