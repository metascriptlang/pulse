import { createFriction, timeAt, velocity as frictionVelocity } from "../src/friction";
import { createSpring, springByStiffness, isDone as springIsDone, velocity as springVelocity } from "../src/spring";
import {
	ScrollDecelerationRate,
	bouncingScrollSpring,
	createBouncingScroll,
	createClampingScroll,
	createScrollSpring,
	isDone,
	position,
	rubberBandSpring,
	scrollTolerance,
	velocity,
} from "../src/scrollSimulation";

function near(actual: float64, expected: float64, tolerance: float64): boolean {
	return Math.abs(actual - expected) <= tolerance;
}

function throws(run: () => void): string {
	let message = "";
	try { run(); } catch (e) { message = e.message; }
	return message;
}

function byDampingRatio(mass: float64, stiffness: float64, ratio: float64) {
	return springByStiffness(stiffness, ratio * 2 * Math.sqrt(mass * stiffness), mass);
}

test "Flutter newton overdamped_spring, through the scroll spring" {
	const over = createScrollSpring(byDampingRatio(1, 100, 1.25), 0, 500, 0, { distance: 0.01, velocity: 0.01 });
	assert !over.isDone(0);
	assert over.position(0) === 0;
	assert near(over.velocity(0), 0, 1e-10);
	assert Math.floor(over.position(500)) === 445;
	assert Math.floor(over.position(1000)) === 495;
	assert Math.floor(over.position(1500)) === 499;
	assert Math.floor(over.velocity(500)) === 273;
	assert Math.floor(over.velocity(1000)) === 22;
	assert Math.floor(over.velocity(1500)) === 1;
	assert over.isDone(3000);
}

test "a scroll spring keeps a velocity pointing away from its edge, where createSpring drops it" {
	const config = bouncingScrollSpring();
	const scroll = createScrollSpring(config, 1100, 1000, 500, scrollTolerance(2));
	assert near(scroll.velocity(0), 500, 1e-9);
	assert scroll.position(20) > 1100;
	assert springVelocity(createSpring(config, 1100, 1000, 500), 0) === 0;
}

test "a scroll spring ends on Flutter's distance and velocity tolerance, not createSpring's energy ratio" {
	const config = bouncingScrollSpring();
	const tolerance = scrollTolerance(2);
	const scroll = createScrollSpring(config, 1100, 1000, 0, tolerance);
	let doneMs = 0;
	while (!scroll.isDone(doneMs)) { doneMs += 1; }
	assert Math.abs(scroll.position(doneMs - 1) - 1000) >= tolerance.distance ||
		Math.abs(scroll.velocity(doneMs - 1)) >= tolerance.velocity;
	assert scroll.position(doneMs) === 1000;
	assert !springIsDone(createSpring(config, 1100, 1000, 0), doneMs);
}

test "Flutter newton test_kinetic_scroll" {
	const spring = byDampingRatio(1, 50, 0.5);
	const tolerance = { distance: 0.1, velocity: 0.5 };
	const scroll = createBouncingScroll(100, 800, 0, 300, spring, tolerance);
	assert !scroll.isDone(0);
	assert !scroll.isDone(500);
	assert scroll.isDone(3500);
	const scroll2 = createBouncingScroll(100, -800, 0, 300, spring, tolerance);
	assert !scroll2.isDone(0);
	assert !scroll2.isDone(500);
	assert scroll2.isDone(3500);
}

test "Flutter newton scroll_with_inf_edge_ends" {
	const scroll = createBouncingScroll(100, 400, 0, Infinity, byDampingRatio(1, 50, 0.5), { distance: 1e-3, velocity: 1 });
	assert !scroll.isDone(0);
	assert scroll.position(0) === 100;
	assert scroll.velocity(0) === 400;
	assert near(scroll.position(1000), 272, 1);
	assert near(scroll.velocity(1000), 54, 1);
	assert near(scroll.velocity(2000), 7, 1);
	assert scroll.velocity(3000) < 1;
	assert scroll.isDone(5000);
	assert near(scroll.position(5000), 300, 1);
}

test "Flutter newton over/under scroll spring: the leading edge passes an uncapped -6584 px/s" {
	const scroll = createBouncingScroll(500, -7500, 0, 1000, byDampingRatio(1, 170, 1.1), { distance: 1.5, velocity: 45 });
	assert !scroll.isDone(0);
	assert near(scroll.position(0), 500, 1e-10);
	assert near(scroll.velocity(0), -7500, 1e-10);
	assert !scroll.isDone(65);
	assert near(scroll.position(65), 42, 1);
	assert near(scroll.velocity(65), -6584, 1);
	assert !scroll.isDone(100);
	assert near(scroll.position(100), -123, 1);
	assert near(scroll.velocity(100), -2613, 1);
	assert !scroll.isDone(500);
	assert near(scroll.position(500), -15, 1);
	assert near(scroll.velocity(500), 124, 1);
	assert scroll.isDone(2000);
	assert scroll.position(2000) === 0;
	assert near(scroll.velocity(2000), 0, 1);
}

test "a fling of 2000 px/s from 900 hands off at friction's timeAt(1000) with position and velocity continuous" {
	const scroll = createBouncingScroll(900, 2000, 0, 1000, bouncingScrollSpring(), scrollTolerance(2));
	const handOff = createFriction(0.135, 900, 2000).timeAt(1000);
	assert scroll.springStartMs === handOff;
	assert near(scroll.position(handOff), 1000, 1e-9);
	assert near(scroll.position(handOff + 1e-3), 1000, 0.01);
	assert near(scroll.velocity(handOff - 1e-3), scroll.velocity(handOff + 1e-3), 0.5);
	assert near(scroll.velocity(handOff + 1e-3), frictionVelocity(createFriction(0.135, 900, 2000), handOff), 0.5);
	assert scroll.position(handOff + 100) > 1000;
}

test "the trailing edge caps the transferred velocity at 5000 px/s" {
	const scroll = createBouncingScroll(990, 20000, 0, 1000, bouncingScrollSpring(), scrollTolerance(2));
	assert near(scroll.velocity(scroll.springStartMs + 1e-6), 5000, 1);
}

test "a release outside the range starts on the spring at once" {
	const scroll = createBouncingScroll(1100, 500, 0, 1000, bouncingScrollSpring(), scrollTolerance(2));
	assert scroll.springStartMs === -Infinity;
	assert near(scroll.velocity(0), 500, 1e-9);
	assert scroll.position(20) > 1100;
	assert scroll.isDone(2000);
	assert scroll.position(2000) === 1000;
}

test "BouncingScrollPhysics springs and toleranceFor" {
	const normal = bouncingScrollSpring();
	assert normal.mass === 0.5 && normal.stiffness === 100 && near(normal.damping, 1.1 * 2 * Math.sqrt(50), 1e-12);
	const fast = bouncingScrollSpring(ScrollDecelerationRate.Fast);
	assert fast.mass === 0.3 && fast.stiffness === 75 && near(fast.damping, 1.3 * 2 * Math.sqrt(22.5), 1e-12);
	const tolerance = scrollTolerance(2);
	assert tolerance.distance === 0.5 && tolerance.velocity === 10;
}

test "the rubber band spring halves its overscroll every 70 ms" {
	const band = createScrollSpring(rubberBandSpring(), 1100, 1000, 0, scrollTolerance(2));
	assert near(band.position(70), 1050, 0.01);
	assert near(band.position(140), 1025, 0.01);
}

test "a bouncing scroll refuses a leading edge past its trailing edge" {
	assert throws(() => { createBouncingScroll(0, 0, 10, 0, bouncingScrollSpring(), scrollTolerance(1)); }) ===
		"motion: scroll leading 10 must not exceed trailing 0";
}

const CLAMPING_CASES: float64[][] = [
	[51.0, 2866.91537],
	[584.0, 2617.294734],
	[345.0, 1982.785934],
	[0.0, 1831.366634],
	[-156.2, 1541.57665],
	[4.0, 1139.250439],
	[4534.0, 1073.553798],
	[75.0, 614.2093],
	[5469.0, 182.114534],
];

test "Flutter ClampingScrollSimulation has stable initial conditions" {
	for (const c of CLAMPING_CASES) {
		const simulation = createClampingScroll(c[0], c[1]);
		assert near(simulation.position(0), c[0], 1e-10);
		assert near(simulation.velocity(0), c[1], 1e-10);
	}
}

test "Flutter ClampingScrollSimulation only decelerates, never speeds up" {
	const simulation = createClampingScroll(0, 8000);
	let ms: float64 = 0;
	let v = simulation.velocity(ms);
	while (!simulation.isDone(ms)) {
		assert ms < 3000;
		ms += 1000.0 / 60.0;
		const next = simulation.velocity(ms);
		assert next <= v;
		v = next;
	}
}

test "Flutter ClampingScrollSimulation reaches a smooth stop" {
	const maxDeceleration = 5130;
	const delta = 1.0 / 60.0;
	const simulation = createClampingScroll(0, 8000);
	let seconds: float64 = 0;
	let v = simulation.velocity(0);
	do {
		assert seconds < 3;
		seconds += delta;
		const next = simulation.velocity(seconds * 1000);
		assert Math.abs(next - v) < delta * maxDeceleration;
		v = next;
	} while (!simulation.isDone(seconds * 1000));
	assert near(v, 0, 1e-10);
}

test "Flutter ClampingScrollSimulation is ballistic" {
	const deltaMs = 1000.0 / 90.0;
	const undisturbed = createClampingScroll(0, 8000);
	let ms: float64 = 0;
	let restarted = undisturbed;
	do {
		assert ms < 4000;
		ms += deltaMs;
		restarted = createClampingScroll(restarted.position(deltaMs), restarted.velocity(deltaMs));
		assert near(restarted.position(0), undisturbed.position(ms), 1e-10);
		assert near(restarted.velocity(0), undisturbed.velocity(ms), 1e-10);
	} while (!restarted.isDone(0) || !undisturbed.isDone(ms));
}

test "Flutter ClampingScrollSimulation satisfies a physical acceleration formula" {
	const rate = Math.log(0.78) / Math.log(0.9);
	const referenceVelocity = 0.015 * 9.80665 * 39.37 * 160.0 * 0.84 / 0.35;
	const referenceDuration = rate * 0.35;
	const referenceDeceleration = (rate - 1) * referenceVelocity / referenceDuration;
	const acceleration = (v: float64): float64 => -Math.sign(v) * referenceDeceleration *
		Math.pow(Math.abs(v) / referenceVelocity, (rate - 2) / (rate - 1));
	const jerk = (v: float64): float64 => referenceVelocity / referenceDuration / referenceDuration *
		(rate - 1) * (rate - 2) * Math.pow(Math.abs(v) / referenceVelocity, (rate - 3) / (rate - 1));
	const delta = 1.0 / 60.0;
	for (const c of CLAMPING_CASES) {
		const simulation = createClampingScroll(c[0], c[1]);
		for (let t: float64 = 0; t < 2; t += delta) {
			const difference = simulation.velocity((t + delta) * 1000) - simulation.velocity(t * 1000);
			const predicted = delta * acceleration(simulation.velocity((t + delta / 2) * 1000));
			const maxThird = jerk(simulation.velocity((t + delta) * 1000));
			assert Math.abs(difference - predicted) < maxThird * delta * delta / 2;
		}
	}
}
