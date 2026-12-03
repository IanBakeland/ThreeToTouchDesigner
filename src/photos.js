// Loads photos.csv and every photo into one 2D texture array (layer = photo id).
// Port of /project1/photo_lib (table_photos + loader + tex_photos).
//
// Pixels are copied as-is (no colour-space conversion), exactly like TouchDesigner,
// which samples the JPEG values directly in the shader.

import * as THREE from 'three/webgpu';

// size = 512: the resolution of photo_lib/moviefilein_loader. 213 layers of 512 x 512 RGBA
// are ~223 MB of GPU memory; 1024 would need ~890 MB.
export async function loadPhotos(folder = 'photos/', size = 512) {
	const csv = await fetchText(folder + 'photos.csv');
	const [header, ...rows] = parseCsv(csv);
	const photos = rows
		.filter((r) => r.length === header.length)
		.map((r) => Object.fromEntries(header.map((h, i) => [h, r[i]])))
		.sort((a, b) => Number(a.id) - Number(b.id));
	// A texture array needs at least one layer; without it WebGPU fails with an unclear error.
	if (!photos.length) throw new Error(`${folder}photos.csv lists no photos`);

	const bitmaps = await Promise.all(photos.map((p) => loadBitmap(folder + p.file)));

	const canvas = new OffscreenCanvas(size, size);
	const ctx = canvas.getContext('2d', { willReadFrequently: true });
	const layerBytes = size * size * 4;
	const data = new Uint8Array(layerBytes * photos.length);
	bitmaps.forEach((bitmap, i) => {
		ctx.clearRect(0, 0, size, size);
		ctx.drawImage(bitmap, 0, 0, size, size); // TouchDesigner also stretches to 512 x 512
		data.set(ctx.getImageData(0, 0, size, size).data, i * layerBytes);
		bitmap.close();
	});

	const tex = new THREE.DataArrayTexture(data, size, size, photos.length);
	tex.colorSpace = THREE.NoColorSpace;
	tex.minFilter = THREE.LinearFilter;  // sampler0filter = linear
	tex.magFilter = THREE.LinearFilter;
	tex.wrapS = THREE.ClampToEdgeWrapping; // sampler0extend = hold
	tex.wrapT = THREE.ClampToEdgeWrapping;
	tex.generateMipmaps = false;
	tex.needsUpdate = true;

	return tex;
}

async function fetchText(url) {
	const res = await fetch(url);
	if (!res.ok) throw new Error(`Could not load ${url} (${res.status})`);
	return res.text();
}

async function loadBitmap(url) {
	const res = await fetch(url);
	if (!res.ok) throw new Error(`Could not load ${url} (${res.status})`);
	return createImageBitmap(await res.blob(), { colorSpaceConversion: 'none' });
}

// Minimal CSV parser: commas, quoted fields and "" escapes (photos.csv uses all three).
// Exported for test/photos.test.js.
export function parseCsv(text) {
	const rows = [];
	let row = [];
	let field = '';
	let quoted = false;
	for (let i = 0; i < text.length; i++) {
		const c = text[i];
		if (quoted) {
			if (c === '"' && text[i + 1] === '"') { field += '"'; i++; }
			else if (c === '"') quoted = false;
			else field += c;
		} else if (c === '"') quoted = true;
		else if (c === ',') { row.push(field); field = ''; }
		else if (c === '\n' || c === '\r') {
			if (c === '\r' && text[i + 1] === '\n') i++;
			row.push(field); rows.push(row); row = []; field = '';
		} else field += c;
	}
	if (field || row.length) { row.push(field); rows.push(row); }
	return rows.filter((r) => r.some((v) => v !== ''));
}
