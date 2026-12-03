// Phone filters: a small HTTP API inside the Vite server (dev and preview).
// Port of /project1/filter_zones/webserver_filters_callbacks (a Web Server DAT on port 9980).
//
// Why inside Vite: a web page cannot run a server, but phones need one address to send
// their choice to, and the wall needs to hear about it. Vite already runs a Node server
// for the page, so a plugin adds a few routes to it: one command (npm run dev / preview)
// starts everything, on one port, without extra dependencies.
//
//   GET /phone                      -> redirect to the phone page (phone.html)
//   GET /api/select?sid=&g=         -> pick subcategory g (0..24), or -1 to clear
//   GET /api/product?sid=&p=        -> form product (photo id) p in this phone's zone
//   GET /api/ping?sid=              -> keep this phone's zone alive
//   GET /api/info                   -> { phoneUrls } the addresses phones can use
//   GET /api/wall                   -> Server-Sent Events stream for the wall:
//                                      event "zones": slot list, event "info": phone URLs
// Every /api answer to a phone is { slot, group, product } (slot null = waiting).
//
// The categories and products themselves are plain files (public/photos/*.csv) that the
// phone page reads directly, so they need no API.

import { readFileSync } from 'node:fs';
import { networkInterfaces } from 'node:os';
import { join } from 'node:path';

import { MAX_ZONES, zones as zoneConfig } from '../src/shared/config.js';
import { parseLibrary } from '../src/shared/library.js';
import { createZoneSessions } from './zoneSessions.js';

const SID_PATTERN = /^[A-Za-z0-9_-]{1,64}$/;
const HEARTBEAT_MS = 1000; // also expires quiet phones while nobody sends requests

export function phoneServer() {
	return {
		name: 'aw-phone-server',
		configureServer(server) {
			attach(server);
		},
		configurePreviewServer(server) {
			attach(server);
		},
	};
}

function attach(server) {
	const { photos, groups } = readLibrary(server.config.publicDir);
	const sessions = createZoneSessions({
		maxZones: MAX_ZONES,
		timeout: zoneConfig.timeout,
		fade: zoneConfig.fade,
		groupCount: groups.length,
		photoGroups: photos.map((p) => p.groupId),
		now: () => Date.now() / 1000,
	});

	const walls = new Set(); // open SSE responses
	let lastZones = '';

	function send(res, event, data) {
		res.write(`event: ${event}\ndata: ${JSON.stringify(data)}\n\n`);
	}

	// Send the slot list to every wall, but only when it changed.
	function broadcast(force = false) {
		const json = JSON.stringify(sessions.snapshot());
		if (!force && json === lastZones) return;
		lastZones = json;
		for (const res of walls) res.write(`event: zones\ndata: ${json}\n\n`);
	}
	const heartbeat = setInterval(() => broadcast(), HEARTBEAT_MS);
	heartbeat.unref(); // never keep Node alive just for this timer
	server.httpServer?.on('close', () => clearInterval(heartbeat));

	server.middlewares.use((req, res, next) => {
		const url = new URL(req.url, 'http://localhost');
		if (url.pathname === '/phone' || url.pathname === '/phone/') {
			res.statusCode = 302;
			res.setHeader('Location', '/phone.html');
			return res.end();
		}
		if (!url.pathname.startsWith('/api/')) return next();
		if (req.method !== 'GET') return reply(res, 405, { error: 'GET only' });

		const route = url.pathname.slice(5);
		if (route === 'wall') {
			res.writeHead(200, {
				'Content-Type': 'text/event-stream',
				'Cache-Control': 'no-store',
				Connection: 'keep-alive',
			});
			walls.add(res);
			send(res, 'info', { phoneUrls: phoneUrls(server) });
			res.write(`event: zones\ndata: ${JSON.stringify(sessions.snapshot())}\n\n`);
			req.on('close', () => walls.delete(res));
			return;
		}
		if (route === 'info') return reply(res, 200, { phoneUrls: phoneUrls(server) });

		// Everything below comes from a phone: check the input before using it.
		const sid = url.searchParams.get('sid') ?? '';
		if (!SID_PATTERN.test(sid)) return reply(res, 400, { error: 'invalid sid' });
		const int = (name) => {
			const v = url.searchParams.get(name);
			return v !== null && /^-?\d+$/.test(v) ? Number(v) : NaN;
		};

		let result;
		if (route === 'select') result = sessions.select(sid, int('g'));
		else if (route === 'product') result = sessions.product(sid, int('p'));
		else if (route === 'ping') result = sessions.ping(sid);
		else return reply(res, 404, { error: 'unknown route' });

		broadcast();
		return reply(res, 200, result);
	});
}

function reply(res, status, body) {
	res.statusCode = status;
	res.setHeader('Content-Type', 'application/json');
	res.setHeader('Cache-Control', 'no-store');
	res.end(JSON.stringify(body));
}

function readLibrary(publicDir) {
	const read = (name) => readFileSync(join(publicDir, 'photos', name), 'utf8');
	return parseLibrary(read('photos.csv'), read('groups.csv'));
}

// The addresses a phone on the same network can open: one per network card (Wi-Fi,
// Ethernet). Internal (127.0.0.1) and IPv6 addresses are useless to type on a phone.
function phoneUrls(server) {
	const address = server.httpServer?.address();
	const port = typeof address === 'object' && address ? address.port : server.config.server.port;
	return Object.values(networkInterfaces())
		.flat()
		.filter((a) => a && a.family === 'IPv4' && !a.internal)
		.map((a) => `http://${a.address}:${port}/phone`);
}
