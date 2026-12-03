// Relative asset paths, so the build also works from a sub folder or a file server.
export default {
	base: './',
	build: {
		chunkSizeWarningLimit: 1200, // three.js WebGPU alone is ~900 kB minified
	},
};
