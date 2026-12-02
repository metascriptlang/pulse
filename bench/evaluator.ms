import { argv } from "std/process";
import { AnimatedValue } from "../src/value";
import { ManualClock } from "../src/clock";
import { stagger, staggerOptions } from "../src/compose";
import { DecayConfig, decayConfig } from "../src/decay";
import { MotionDocument, MotionKeyframe, MotionSlotMapping, MotionTrack, MotionValue, ValueKind, colorValue, linearKeyframe, numberValue } from "../src/document";
import { MotionBinding, MotionPlayer, motionOptions } from "../src/player";
import { MotionPolicy } from "../src/policy";
import { SpringConfig, springByStiffness } from "../src/spring";
import { decay, spring } from "../src/value";

const FRAME_MS: float64 = 16;
const LONG_MS: float64 = 1e7;
const WARM_FRAMES = 20;
const SPRING_STIFFNESS: float64 = 100;
const SPRING_DAMPING: float64 = 0.2;
const SPRING_MASS: float64 = 1;
const DECAY_VELOCITY: float64 = 1000000;
const STORM_BIG_FRAMES = 20;
const STAGGER_EACH_MS: float64 = 0.01;

const writes: int32[] = [0];

function springConfig(): SpringConfig {
	return springByStiffness(SPRING_STIFFNESS, SPRING_DAMPING, SPRING_MASS);
}

function batchOf(n: int32): int32 {
	return Math.max(1, Math.floor(1000 / n)) as int32;
}

function elapsedMs(from: float64): float64 {
	return performance.now() - from;
}

function percentile(sorted: float64[], p: float64): float64 {
	const index = Math.min(sorted.length - 1, Math.floor(p * sorted.length)) as int32;
	return sorted[index];
}

function row(name: string, value: float64): void {
	console.log(name + " " + value.toFixed(6));
}

function report(scenario: string, n: int32, frames: float64[], setupMs: float64, sinkOut: float64[], expectedWrites: int32): float64 {
	const sorted = frames.slice(0).sort((a: float64, b: float64): float64 => a - b);
	const p50 = percentile(sorted, 0.5);
	const p99 = percentile(sorted, 0.99);
	let sum: float64 = 0;
	for (const x of sinkOut) { sum += x; }
	const prefix = scenario + ".n" + n.toString();
	row(prefix + ".p50Ms", p50);
	row(prefix + ".p99Ms", p99);
	row(prefix + ".p50Ns", p50 * 1e6 / n);
	row(prefix + ".p99Ns", p99 * 1e6 / n);
	row(prefix + ".setupMs", setupMs);
	row(prefix + ".writes", writes[0] as float64);
	row(prefix + ".writesExpected", expectedWrites as float64);
	row(prefix + ".checksum", sum);
	return p50;
}

function slotName(i: int32): string {
	return "s" + i.toString();
}

function sink(out: float64[], i: int32): (value: MotionValue) => void {
	return (value: MotionValue): void => {
		out[i] += value.number;
		writes[0] += 1;
	};
}

function colorSink(out: float64[], i: int32): (value: MotionValue) => void {
	return (value: MotionValue): void => {
		out[i] += value.color.r + value.color.g + value.color.b + value.color.a;
		writes[0] += 1;
	};
}

function easedKeyframe(id: string, time: float64, value: MotionValue): MotionKeyframe {
	return {
		id,
		time,
		value,
		handles: { leftX: 0.58, leftY: 1, rightX: 0.42, rightY: 0 },
		connectedRight: true,
	};
}

function plainKeyframe(id: string, time: float64, value: MotionValue): MotionKeyframe {
	const k = linearKeyframe(id, time, 0);
	return { ...k, value };
}

function trackOf(slot: string, kind: ValueKind, a: MotionKeyframe, b: MotionKeyframe): MotionTrack {
	return { slot, property: "x", kind, keyframes: [a, b] };
}

function singleClipDocument(tracks: MotionTrack[]): MotionDocument {
	return { version: 1, root: "main", clips: [{ id: "main", duration: LONG_MS, tracks, placements: [], labels: [] }] };
}

function playerFrames(doc: MotionDocument, bindings: MotionBinding[], manual: ManualClock, frames: int32): [float64[], float64] {
	const built = performance.now();
	const player = new MotionPlayer(doc, bindings, motionOptions(manual.clock));
	player.play();
	const setupMs = elapsedMs(built);
	for (let f = 0; f < WARM_FRAMES; f += 1) { manual.advance(FRAME_MS); }
	writes[0] = 0;
	const times: float64[] = [];
	const batch = batchOf(bindings.length);
	for (let f = 0; f < frames; f += 1) {
		const start = performance.now();
		for (let b = 0; b < batch; b += 1) { manual.advance(FRAME_MS); }
		times.push(elapsedMs(start) / batch);
	}
	return [times, setupMs];
}

function numberBindings(n: int32, out: float64[]): MotionBinding[] {
	const bindings: MotionBinding[] = [];
	for (let i: int32 = 0; i < n; i += 1) {
		bindings.push({ slot: slotName(i), property: "x", write: sink(out, i), read: null });
	}
	return bindings;
}

function zeros(n: int32): float64[] {
	const out: float64[] = [];
	for (let i: int32 = 0; i < n; i += 1) { out.push(0); }
	return out;
}

function documentScenario(scenario: string, n: int32, frames: int32, eased: boolean, colour: boolean): float64 {
	const out = zeros(n);
	const tracks: MotionTrack[] = [];
	for (let i: int32 = 0; i < n; i += 1) {
		const a = colour ? colorValue(0.9, 0.1, 0.2, 1) : numberValue(0);
		const b = colour ? colorValue(0.1, 0.8, 0.9, 0.5) : numberValue(100);
		const left = eased ? easedKeyframe("a", 0, a) : plainKeyframe("a", 0, a);
		const right = eased ? easedKeyframe("b", LONG_MS, b) : plainKeyframe("b", LONG_MS, b);
		tracks.push(trackOf(slotName(i), colour ? ValueKind.Color : ValueKind.Number, left, right));
	}
	const bindings: MotionBinding[] = [];
	for (let i: int32 = 0; i < n; i += 1) {
		bindings.push({ slot: slotName(i), property: "x", write: colour ? colorSink(out, i) : sink(out, i), read: null });
	}
	const manual = new ManualClock();
	writes[0] = 0;
	const [times, setupMs] = playerFrames(singleClipDocument(tracks), bindings, manual, frames);
		return report(scenario, n, times, setupMs, out, n * frames * batchOf(n));
}

function composedScenario(n: int32, frames: int32): float64 {
	const out = zeros(n);
	const item: MotionTrack = trackOf("s", ValueKind.Number, easedKeyframe("a", 0, numberValue(0)), easedKeyframe("b", LONG_MS, numberValue(100)));
	const slots: MotionSlotMapping[][] = [];
	for (let i: int32 = 0; i < n; i += 1) { slots.push([{ from: "s", to: slotName(i) }]); }
	const placements = stagger("item", 1, slots, staggerOptions(STAGGER_EACH_MS));
	const doc: MotionDocument = {
		version: 1,
		root: "main",
		clips: [
			{ id: "item", duration: LONG_MS, tracks: [item], placements: [], labels: [] },
			{ id: "main", duration: LONG_MS + STAGGER_EACH_MS * n + 1000, tracks: [], placements, labels: [] },
		],
	};
	const manual = new ManualClock();
	const [times, setupMs] = playerFrames(doc, numberBindings(n, out), manual, frames);
	return report("composed", n, times, setupMs, out, n * frames * batchOf(n));
}

function animatedValues(n: int32, manual: ManualClock, out: float64[]): AnimatedValue[] {
	const policy = new MotionPolicy(false);
	const values: AnimatedValue[] = [];
	for (let i: int32 = 0; i < n; i += 1) {
		const value = new AnimatedValue(0, manual.clock, policy);
		const k = i;
		value.subscribe((v: float64): void => {
			out[k] += v;
			writes[0] += 1;
		});
		values.push(value);
	}
	return values;
}

function liveCount(values: AnimatedValue[]): int32 {
	let live: int32 = 0;
	for (const value of values) {
		if (value.isAnimating()) { live += 1; }
	}
	return live;
}

function animatedScenario(scenario: string, n: int32, frames: int32, start: (value: AnimatedValue, i: int32) => void): float64 {
	const out = zeros(n);
	const manual = new ManualClock();
	const built = performance.now();
	const values = animatedValues(n, manual, out);
	for (let i: int32 = 0; i < n; i += 1) { start(values[i], i); }
	const setupMs = elapsedMs(built);
	for (let f = 0; f < WARM_FRAMES; f += 1) { manual.advance(FRAME_MS); }
	writes[0] = 0;
	const times: float64[] = [];
	const batch = batchOf(n);
	for (let f = 0; f < frames; f += 1) {
		const t = performance.now();
		for (let b = 0; b < batch; b += 1) { manual.advance(FRAME_MS); }
		times.push(elapsedMs(t) / batch);
	}
	row(scenario + ".n" + n.toString() + ".live", liveCount(values) as float64);
	return report(scenario, n, times, setupMs, out, n * frames * batch);
}

function springScenario(n: int32, frames: int32): float64 {
	const config = springConfig();
	return animatedScenario("spring", n, frames, (value: AnimatedValue, i: int32): void => {
		value.animate(spring(100, config));
	});
}

function decayScenario(n: int32, frames: int32): float64 {
	const config: DecayConfig = decayConfig();
	return animatedScenario("decay", n, frames, (value: AnimatedValue, i: int32): void => {
		value.animate(decay(config, DECAY_VELOCITY));
	});
}

function stormScenario(n: int32, frames: int32): float64 {
	const out = zeros(n);
	const manual = new ManualClock();
	const config = springConfig();
	const values = animatedValues(n, manual, out);
	const built = performance.now();
	for (let i: int32 = 0; i < n; i += 1) { values[i].animate(spring(100, config)); }
	const setupMs = elapsedMs(built);
	let flip = false;
	const total = WARM_FRAMES + frames;
	const times: float64[] = [];
	for (let f = 0; f < total; f += 1) {
		flip = !flip;
		const to: float64 = flip ? 0 : 100;
		if (f === WARM_FRAMES) { writes[0] = 0; }
		const t = performance.now();
		for (let i: int32 = 0; i < n; i += 1) { values[i].animate(spring(to, config)); }
		manual.advance(FRAME_MS);
		const spent = elapsedMs(t);
		if (f >= WARM_FRAMES) { times.push(spent); }
	}
	row("storm.n" + n.toString() + ".live", liveCount(values) as float64);
	return report("storm", n, times, setupMs, out, n * frames);
}

function handTimed(scenario: string, n: int32, frames: int32, step: (t: float64, out: float64[]) => void): float64 {
	const out = zeros(n);
	const reps = Math.max(1, Math.floor(20000 / n)) as int32;
	let t: float64 = 0;
	for (let f = 0; f < WARM_FRAMES; f += 1) { t += FRAME_MS; step(t, out); }
	const times: float64[] = [];
	for (let f = 0; f < frames; f += 1) {
		const start = performance.now();
		for (let r = 0; r < reps; r += 1) {
			t += FRAME_MS;
			step(t, out);
		}
		times.push(elapsedMs(start) / reps);
	}
	const sorted = times.slice(0).sort((a: float64, b: float64): float64 => a - b);
	const p50 = percentile(sorted, 0.5);
	let sum: float64 = 0;
	for (const x of out) { sum += x; }
	const prefix = "hand." + scenario + ".n" + n.toString();
	row(prefix + ".p50Ms", p50);
	row(prefix + ".p50Ns", p50 * 1e6 / n);
	row(prefix + ".checksum", sum);
	return p50;
}

function bezierX(t: float64, x1: float64, x2: float64): float64 {
	const u = 1 - t;
	return 3 * u * u * t * x1 + 3 * u * t * t * x2 + t * t * t;
}

function bezierY(t: float64, y1: float64, y2: float64): float64 {
	const u = 1 - t;
	return 3 * u * u * t * y1 + 3 * u * t * t * y2 + t * t * t;
}

function bezierSolved(x: float64, x1: float64, y1: float64, x2: float64, y2: float64): float64 {
	let t = x;
	for (let i = 0; i < 8; i += 1) {
		const slope = 3 * (1 - t) * (1 - t) * x1 + 6 * (1 - t) * t * (x2 - x1) + 3 * t * t * (1 - x2);
		if (slope === 0) { break; }
		t -= (bezierX(t, x1, x2) - x) / slope;
	}
	return bezierY(t, y1, y2);
}

function ratio(scenario: string, n: int32, pulse: float64, hand: float64): void {
	row(scenario + ".n" + n.toString() + ".ratio", pulse / hand);
}

const TRACK_SKEW_MS: float64 = 0.001;

function oklabOf(r: float64, g: float64, b: float64): float64[] {
	const lr = r >= 0.04045 ? Math.pow((r + 0.055) / 1.055, 2.4) : r / 12.92;
	const lg = g >= 0.04045 ? Math.pow((g + 0.055) / 1.055, 2.4) : g / 12.92;
	const lb = b >= 0.04045 ? Math.pow((b + 0.055) / 1.055, 2.4) : b / 12.92;
	const l = Math.cbrt(0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb);
	const m = Math.cbrt(0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb);
	const s = Math.cbrt(0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb);
	return [
		0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
		1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
		0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s,
	];
}

function compress(x: float64): float64 {
	const c = x >= 0.0031308 ? 1.055 * Math.pow(x, 1 / 2.4) - 0.055 : 12.92 * x;
	return Math.min(Math.max(c, 0), 1);
}

function handScenarios(scenario: string, n: int32, frames: int32): float64 {
	if (scenario === "linear") {
		return handTimed(scenario, n, frames, (t: float64, out: float64[]): void => {
			for (let i: int32 = 0; i < n; i += 1) {
				const p = (t + i * TRACK_SKEW_MS) / LONG_MS;
				out[i] += 0 + p * (100 - 0);
			}
		});
	}
	if (scenario === "bezier" || scenario === "composed") {
		return handTimed(scenario, n, frames, (t: float64, out: float64[]): void => {
			for (let i: int32 = 0; i < n; i += 1) {
				const p = bezierSolved((t + i * TRACK_SKEW_MS) / LONG_MS, 0.42, 0, 0.58, 1);
				out[i] += 0 + p * (100 - 0);
			}
		});
	}
	if (scenario === "colour") {
		const from = oklabOf(0.9, 0.1, 0.2);
		const to = oklabOf(0.1, 0.8, 0.9);
		return handTimed(scenario, n, frames, (t: float64, out: float64[]): void => {
			for (let i: int32 = 0; i < n; i += 1) {
				const p = (t + i * TRACK_SKEW_MS) / LONG_MS;
				const l = from[0] + p * (to[0] - from[0]);
				const a = from[1] + p * (to[1] - from[1]);
				const b = from[2] + p * (to[2] - from[2]);
				const lc = Math.pow(l + 0.3963377774 * a + 0.2158037573 * b, 3);
				const mc = Math.pow(l - 0.1055613458 * a - 0.0638541728 * b, 3);
				const sc = Math.pow(l - 0.0894841775 * a - 1.291485548 * b, 3);
				out[i] += compress(4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc)
					+ compress(-1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc)
					+ compress(-0.0041960863 * lc - 0.7034186147 * mc + 1.707614701 * sc)
					+ 0.9 + p * (0.5 - 1);
			}
		});
	}
	const omega = Math.sqrt(SPRING_STIFFNESS / SPRING_MASS);
	const zeta = SPRING_DAMPING / (2 * Math.sqrt(SPRING_STIFFNESS * SPRING_MASS));
	const damped = omega * Math.sqrt(1 - zeta * zeta);
	if (scenario === "spring") {
		return handTimed(scenario, n, frames, (t: float64, out: float64[]): void => {
			for (let i: int32 = 0; i < n; i += 1) {
				const s = (t + i * TRACK_SKEW_MS) / 1000;
				const decayed = Math.exp(-zeta * omega * s);
				out[i] += 100 - decayed * (100 * Math.cos(damped * s) + (zeta * omega * 100 / damped) * Math.sin(damped * s));
			}
		});
	}
	if (scenario === "decay") {
		const k = (1 - 0.998) * 0.1 * 1000;
		return handTimed(scenario, n, frames, (t: float64, out: float64[]): void => {
			for (let i: int32 = 0; i < n; i += 1) {
				out[i] += DECAY_VELOCITY * (1 - Math.exp(-k * (t + i * TRACK_SKEW_MS) / 1000)) / k;
			}
		});
	}
	const state: float64[] = [0, 0, 100];
	const s = FRAME_MS / 1000;
	const decayed = Math.exp(-zeta * omega * s);
	return handTimed(scenario, n, frames, (t: float64, out: float64[]): void => {
		const target: float64 = state[2] === 0 ? 100 : 0;
		const d = state[0] - state[2];
		const x = state[2] + decayed * (d * Math.cos(damped * s) + ((state[1] + zeta * omega * d) / damped) * Math.sin(damped * s));
		const v = decayed * (state[1] * Math.cos(damped * s) - ((zeta * omega * state[1] + omega * omega * d) / damped) * Math.sin(damped * s));
		state[0] = x;
		state[1] = v;
		state[2] = target;
		for (let i: int32 = 0; i < n; i += 1) {
			const a = target - x - i * TRACK_SKEW_MS;
			const b = (v + zeta * omega * a) / damped;
			out[i] += target + decayed * (a * Math.cos(damped * s) + b * Math.sin(damped * s));
		}
	});
}

function scenarioNames(filter: string): string[] {
	const all = ["linear", "bezier", "spring", "colour", "decay", "composed", "storm"];
	return filter === "all" ? all : filter.split(",");
}

function runOne(scenario: string, n: int32, frames: int32, withHand: boolean): void {
	let pulse: float64 = 0;
	if (scenario === "linear") { pulse = documentScenario("linear", n, frames, false, false); }
	else if (scenario === "bezier") { pulse = documentScenario("bezier", n, frames, true, false); }
	else if (scenario === "colour") { pulse = documentScenario("colour", n, frames, false, true); }
	else if (scenario === "composed") { pulse = composedScenario(n, frames); }
	else if (scenario === "spring") { pulse = springScenario(n, frames); }
	else if (scenario === "decay") { pulse = decayScenario(n, frames); }
	else if (scenario === "storm") { pulse = stormScenario(n, frames); }
	else { throw new Error("bench: unknown scenario " + scenario); }
	if (withHand) { ratio(scenario, n, pulse, handScenarios(scenario, n, frames)); }
}

function main(): void {
	const sizes = (argv.length > 1 ? argv[1] : "100,1000,10000").split(",");
	const frames = (argv.length > 2 ? parseInt(argv[2]) : 300) as int32;
	const filter = argv.length > 3 ? argv[3] : "all";
	const stormFrames = (argv.length > 4 ? parseInt(argv[4]) : frames) as int32;
	for (const scenario of scenarioNames(filter)) {
		for (const size of sizes) {
			const n = parseInt(size) as int32;
			const run = scenario === "storm" && n >= 10000 ? Math.min(stormFrames, STORM_BIG_FRAMES) as int32 : frames;
			if (scenario === "storm") { row("storm.n" + size + ".frames", run as float64); }
			runOne(scenario, n, run, true);
		}
	}
}
main();
