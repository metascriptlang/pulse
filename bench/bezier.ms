import { bezierAt } from "../src/easing";

const TABLE_SIZE: int32 = 11;
const STEP = 0.1;
const ROUNDS: int32 = 2000000;

function coefA(a1: float64, a2: float64): float64 { return 1.0 - 3.0 * a2 + 3.0 * a1; }
function coefB(a1: float64, a2: float64): float64 { return 3.0 * a2 - 6.0 * a1; }
function coefC(a1: float64): float64 { return 3.0 * a1; }

function calc(t: float64, a1: float64, a2: float64): float64 {
	return ((coefA(a1, a2) * t + coefB(a1, a2)) * t + coefC(a1)) * t;
}

function slope(t: float64, a1: float64, a2: float64): float64 {
	return 3.0 * coefA(a1, a2) * t * t + 2.0 * coefB(a1, a2) * t + coefC(a1);
}

class CachedBezier {
	x1: float64;
	y1: float64;
	x2: float64;
	y2: float64;
	table: float64[] = [];

	constructor(x1: float64, y1: float64, x2: float64, y2: float64) {
		this.x1 = x1;
		this.y1 = y1;
		this.x2 = x2;
		this.y2 = y2;
		for (let i: int32 = 0; i < TABLE_SIZE; i += 1) { this.table.push(calc(i * STEP, x1, x2)); }
	}

	at(x: float64): float64 {
		if (this.x1 === this.y1 && this.x2 === this.y2) { return x; }
		if (x === 0) { return 0; }
		if (x === 1) { return 1; }
		let start = 0.0;
		let current: int32 = 1;
		while (current !== TABLE_SIZE - 1 && this.table[current] <= x) {
			start += STEP;
			current += 1;
		}
		current -= 1;
		const dist = (x - this.table[current]) / (this.table[current + 1] - this.table[current]);
		let t = start + dist * STEP;
		const initial = slope(t, this.x1, this.x2);
		if (initial >= 0.001) {
			for (let i: int32 = 0; i < 4; i += 1) {
				const s = slope(t, this.x1, this.x2);
				if (s === 0.0) { break; }
				t -= (calc(t, this.x1, this.x2) - x) / s;
			}
		} else if (initial !== 0.0) {
			let low = start;
			let high = start + STEP;
			let current2 = 0.0;
			let i: int32 = 0;
			let error = 1.0;
			while (Math.abs(error) > 0.0000001 && i < 10) {
				current2 = low + (high - low) / 2.0;
				error = calc(current2, this.x1, this.x2) - x;
				if (error > 0.0) { high = current2; } else { low = current2; }
				i += 1;
			}
			t = current2;
		}
		return calc(t, this.y1, this.y2);
	}
}

function main(): void {
	const x1 = 0.42;
	const y1 = 0;
	const x2 = 0.58;
	const y2 = 1;
	const cached = new CachedBezier(x1, y1, x2, y2);
	let worst: float64 = 0;
	for (let i: int32 = 0; i <= 10000; i += 1) {
		const x = (i as float64) / 10000;
		worst = Math.max(worst, Math.abs(bezierAt(x1, y1, x2, y2, x) - cached.at(x)));
	}
	console.log("bezier.maxDiff " + worst.toFixed(12));
	for (let pass = 0; pass < 2; pass += 1) {
		let sinkA: float64 = 0;
		const a = performance.now();
		for (let i: int32 = 0; i < ROUNDS; i += 1) { sinkA += bezierAt(x1, y1, x2, y2, (((i * 97) % 100000) as float64) / 100000); }
		const b = performance.now();
		let sinkB: float64 = 0;
		for (let i: int32 = 0; i < ROUNDS; i += 1) { sinkB += cached.at((((i * 97) % 100000) as float64) / 100000); }
		const c = performance.now();
		if (pass === 1) {
			console.log("bezier.uncachedNs " + ((b - a) * 1e6 / ROUNDS).toFixed(2));
			console.log("bezier.cachedNs " + ((c - b) * 1e6 / ROUNDS).toFixed(2));
			console.log("bezier.uncachedSum " + sinkA.toFixed(6));
			console.log("bezier.cachedSum " + sinkB.toFixed(6));
		}
	}
}
main();
