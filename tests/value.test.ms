import { Easing } from "../src/easing";
import { Clock, ManualClock } from "../src/clock";
import {
	createDecay,
	decayConfig,
	isDone as decayIsDone,
	position as decayPosition,
} from "../src/decay";
import { MotionPolicy, ReduceMotion } from "../src/policy";
import { createSpring, position, springByStiffness, velocity } from "../src/spring";
import {
	AnimatedValue,
	AnimationSpec,
	decay,
	delay,
	repeat,
	sequence,
	spring,
	timing,
} from "../src/value";

function near(actual: float64, expected: float64, tolerance: float64): boolean {
	return Math.abs(actual - expected) <= tolerance;
}

function throws(run: () => void): string {
	let message = "";
	try { run(); } catch (e) { message = e.message; }
	return message;
}

class Ends {
	finished: int32 = 0;
	cancelled: int32 = 0;
	handler: (finished: boolean) => void;

	constructor() {
		this.handler = (finished: boolean): void => {
			if (finished) { this.finished += 1; } else { this.cancelled += 1; }
		};
	}
}

function linear(to: float64, duration: float64): AnimationSpec {
	return timing(to, { duration, easing: Easing.linear });
}

test "set is immediate, notifies once and skips an unchanged value" {
	const clock = new ManualClock();
	const value = new AnimatedValue(3, clock.clock, new MotionPolicy());
	const seen: float64[] = [];
	value.subscribe((v: float64): void => { seen.push(v); });
	assert value.get() === 3;
	value.set(8);
	assert value.get() === 8;
	value.set(8);
	assert seen.length === 1 && seen[0] === 8;
	assert !value.isAnimating();
	assert clock.pending() === 0;
}

test "a linear timing reaches each fraction of its duration" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const ends = new Ends();
	value.animate(linear(100, 100), ends.handler);
	assert value.get() === 0, "the first frame is the start";
	assert value.isAnimating();
	assert clock.pending() === 1;
	clock.advance(25);
	assert value.get() === 25;
	clock.advance(25);
	assert value.get() === 50;
	assert ends.finished === 0;
	clock.advance(50);
	assert value.get() === 100;
	assert ends.finished === 1 && ends.cancelled === 0;
	assert !value.isAnimating();
	assert clock.pending() === 0;
	clock.advance(50);
	assert ends.finished === 1;
}

test "a timing ends on the frame its duration elapses, whatever fraction the clock started at" {
	const clock = new ManualClock();
	clock.advance(0.3);
	clock.advance(500);
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const ends = new Ends();
	value.animate(linear(100, 500), ends.handler);
	clock.advance(500);
	assert value.get() === 100;
	assert ends.finished === 1;
}

test "a timing defaults to 300 ms of Easing.inOut(Easing.quad)" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	value.animate(timing(100));
	clock.advance(75);
	assert near(value.get(), 12.5, 1e-12);
	clock.advance(75);
	assert near(value.get(), 50, 1e-12);
	clock.advance(75);
	assert near(value.get(), 87.5, 1e-12);
	clock.advance(75);
	assert value.get() === 100;
	assert !value.isAnimating();
}

test "animating to the value already held ends at once, finished" {
	const clock = new ManualClock();
	const value = new AnimatedValue(5, clock.clock, new MotionPolicy());
	const ends = new Ends();
	value.animate(linear(5, 100), ends.handler);
	assert ends.finished === 1;
	assert !value.isAnimating();
	assert clock.pending() === 0;
}

test "set during an animation stops it and reports it unfinished once" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const ends = new Ends();
	value.animate(linear(100, 100), ends.handler);
	clock.advance(40);
	value.set(7);
	assert value.get() === 7;
	assert ends.cancelled === 1 && ends.finished === 0;
	assert clock.pending() === 0;
	clock.advance(100);
	assert value.get() === 7;
	assert ends.cancelled === 1 && ends.finished === 0;
}

test "a new animation interrupts the running one, which ends unfinished once" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const first = new Ends();
	const second = new Ends();
	value.animate(linear(100, 100), first.handler);
	clock.advance(50);
	value.animate(linear(0, 100), second.handler);
	assert first.cancelled === 1 && first.finished === 0;
	clock.advance(50);
	assert value.get() === 25;
	clock.advance(50);
	assert value.get() === 0;
	assert second.finished === 1 && second.cancelled === 0;
	assert first.cancelled === 1 && first.finished === 0;
	assert clock.pending() === 0;
}

test "an end handler that animates again is superseded by the call that interrupted it" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const inner = new Ends();
	const outer = new Ends();
	value.animate(linear(100, 100), (finished: boolean): void => {
		if (!finished) { value.animate(linear(-50, 100), inner.handler); }
	});
	clock.advance(40);
	const seen: float64[] = [];
	value.subscribe((v: float64): void => { seen.push(v); });
	value.animate(linear(200, 100), outer.handler);
	assert inner.cancelled === 1 && inner.finished === 0;
	assert clock.pending() === 1;
	clock.advance(50);
	assert value.get() === 120;
	clock.advance(50);
	assert value.get() === 200;
	assert outer.finished === 1 && outer.cancelled === 0;
	assert inner.cancelled === 1 && inner.finished === 0;
	assert seen.every((v: float64): boolean => v >= 40), "no frame of the superseded run writes";
	assert clock.pending() === 0;
}

test "set supersedes an animation an end handler starts while set interrupts" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const inner = new Ends();
	value.animate(linear(100, 100), (finished: boolean): void => {
		if (!finished) { value.animate(linear(-50, 100), inner.handler); }
	});
	clock.advance(40);
	value.set(7);
	assert value.get() === 7;
	assert inner.cancelled === 1 && inner.finished === 0;
	assert !value.isAnimating();
	assert clock.pending() === 0;
	clock.advance(100);
	assert value.get() === 7;
}

test "a timing over a running timing to the same target keeps its timeline" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	value.animate(linear(100, 100));
	clock.advance(40);
	value.animate(linear(100, 100));
	clock.advance(20);
	assert value.get() === 60;
	clock.advance(40);
	assert value.get() === 100;
	assert !value.isAnimating();
}

test "cancel holds the value, ends unfinished and releases the frame" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const ends = new Ends();
	const seen: float64[] = [];
	value.animate(linear(100, 100), ends.handler);
	clock.advance(30);
	value.subscribe((v: float64): void => { seen.push(v); });
	value.cancel();
	assert value.get() === 30;
	assert ends.cancelled === 1 && ends.finished === 0;
	assert seen.length === 0, "cancel does not change the value";
	assert !value.isAnimating();
	assert clock.pending() === 0;
	value.cancel();
	assert ends.cancelled === 1;
}

test "a spring retargeted mid-flight keeps its position and velocity" {
	const clock = new ManualClock();
	const config = springByStiffness(100, 10, 1);
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	value.animate(spring(1, config));
	clock.advance(100);
	const reference = createSpring(config, 0, 1);
	assert near(value.get(), reference.position(100), 1e-12);
	const x = value.get();
	const v = value.velocity();
	assert near(v, reference.velocity(100), 1e-12);
	value.animate(spring(3, config));
	assert near(value.get(), x, 1e-12);
	assert near(value.velocity(), v, 1e-12);
	clock.advance(10);
	const carried = createSpring(config, x, 3, v);
	assert near(value.get(), carried.position(10), 1e-12);
	assert near(value.velocity(), carried.velocity(10), 1e-12);
	clock.advance(20000);
	assert value.get() === 3;
	assert value.velocity() === 0;
}

test "a spring interrupting a wrapped spring carries the inner spring's velocity" {
	const clock = new ManualClock();
	const config = springByStiffness(100, 10, 1);
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	value.animate(repeat(delay(10, spring(1, config)), 2));
	clock.advance(10);
	clock.advance(100);
	const v = value.velocity();
	assert near(v, createSpring(config, 0, 1).velocity(100), 1e-12);
	value.animate(spring(5, config));
	assert near(value.velocity(), v, 1e-12);
}

test "the same spring started again on the same target continues" {
	const clock = new ManualClock();
	const config = springByStiffness(100, 10, 1);
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	value.animate(spring(1, config));
	clock.advance(100);
	value.animate(spring(1, config));
	clock.advance(50);
	assert near(value.get(), createSpring(config, 0, 1).position(150), 1e-12);
}

test "a spring after a timing starts from rest, plus its own velocity" {
	const clock = new ManualClock();
	const config = springByStiffness(100, 10, 1);
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	value.animate(linear(100, 100));
	clock.advance(50);
	value.animate(spring(200, config));
	assert value.velocity() === 0;
	value.animate(spring(300, config, 40));
	assert near(value.velocity(), 40, 1e-12);
}

test "a decay follows the decay simulation from the current value" {
	const clock = new ManualClock();
	const value = new AnimatedValue(10, clock.clock, new MotionPolicy());
	const ends = new Ends();
	value.animate(decay(decayConfig(), 2000), ends.handler);
	const reference = createDecay(decayConfig(), 10, 2000);
	clock.advance(100);
	assert near(value.get(), reference.decayPosition(100), 1e-12);
	assert value.velocity() > 0;
	assert !reference.decayIsDone(50000);
	for (let i: int32 = 0; i < 1100; i++) { clock.advance(50); }
	assert ends.finished === 1;
	assert near(value.get(), reference.decayPosition(55000), 1e-12);
}

test "a sequence starts each step on the frame the step before it ends" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const ends = new Ends();
	value.animate(sequence(linear(100, 100), linear(0, 50)), ends.handler);
	clock.advance(50);
	assert value.get() === 50;
	clock.advance(50);
	assert value.get() === 100;
	assert value.isAnimating();
	clock.advance(25);
	assert value.get() === 50;
	clock.advance(25);
	assert value.get() === 0;
	assert ends.finished === 1 && ends.cancelled === 0;
	assert clock.pending() === 0;
}

test "a delay holds the value, then starts its animation" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const ends = new Ends();
	value.animate(delay(40, linear(100, 100)), ends.handler);
	clock.advance(39);
	assert value.get() === 0;
	clock.advance(1);
	assert value.get() === 0;
	clock.advance(50);
	assert value.get() === 50;
	clock.advance(50);
	assert value.get() === 100;
	assert ends.finished === 1;
}

test "a delay keeps the interrupted animation moving until it starts" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const first = new Ends();
	value.animate(linear(100, 100), first.handler);
	clock.advance(50);
	value.animate(delay(40, linear(0, 100)));
	assert first.cancelled === 1;
	clock.advance(20);
	assert value.get() === 70;
	clock.advance(20);
	assert value.get() === 90, "the delayed step starts from the value at the delay's end";
	clock.advance(50);
	assert value.get() === 45;
	assert first.finished === 0, "the interrupted animation never reports again";
}

test "a repeat restarts from the start value on the frame it ends" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const ends = new Ends();
	value.animate(repeat(linear(100, 100), 3), ends.handler);
	clock.advance(100);
	assert value.get() === 0;
	assert value.isAnimating();
	clock.advance(50);
	assert value.get() === 50;
	clock.advance(50);
	assert value.get() === 0;
	clock.advance(100);
	assert value.get() === 100;
	assert ends.finished === 1 && ends.cancelled === 0;
	assert clock.pending() === 0;
}

test "a reverse repeat alternates its direction" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const ends = new Ends();
	value.animate(repeat(linear(100, 100), 3, true), ends.handler);
	clock.advance(50);
	assert value.get() === 50;
	clock.advance(50);
	assert value.get() === 100;
	clock.advance(25);
	assert value.get() === 75;
	clock.advance(75);
	assert value.get() === 0;
	clock.advance(30);
	assert value.get() === 30;
	clock.advance(70);
	assert value.get() === 100;
	assert ends.finished === 1;
}

test "a repeat of -1 runs until it is cancelled" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const ends = new Ends();
	value.animate(repeat(linear(100, 100), -1, true), ends.handler);
	for (let i: int32 = 0; i < 100; i++) { clock.advance(25); }
	assert value.isAnimating();
	assert value.get() === 100, "the 25th pass ends on the target";
	value.cancel();
	assert ends.cancelled === 1 && ends.finished === 0;
	assert clock.pending() === 0;
}

test "reduced motion: a timing or a spring jumps to its target and ends finished" {
	const clock = new ManualClock();
	const policy = new MotionPolicy(true);
	const value = new AnimatedValue(0, clock.clock, policy);
	const ends = new Ends();
	const seen: float64[] = [];
	value.subscribe((v: float64): void => { seen.push(v); });
	value.animate(linear(100, 100), ends.handler);
	assert value.get() === 100;
	assert ends.finished === 1;
	assert seen.length === 1 && seen[0] === 100;
	assert clock.pending() === 0;
	value.animate(spring(-4, springByStiffness(100, 10, 1)), ends.handler);
	assert value.get() === -4;
	assert ends.finished === 2;
	assert clock.pending() === 0;
}

test "reduced motion: a decay stays put, or moves into its clamp" {
	const clock = new ManualClock();
	const value = new AnimatedValue(50, clock.clock, new MotionPolicy(true));
	const ends = new Ends();
	value.animate(decay(decayConfig(), 3000), ends.handler);
	assert value.get() === 50;
	assert ends.finished === 1;
	value.set(500);
	value.animate(decay({ ...decayConfig(), clampMin: 0, clampMax: 100 }, 3000), ends.handler);
	assert value.get() === 100;
	assert ends.finished === 2;
	assert clock.pending() === 0;
}

test "Never overrides a reduced policy and Always overrides a full one" {
	const clock = new ManualClock();
	const reduced = new AnimatedValue(0, clock.clock, new MotionPolicy(true));
	reduced.animate({ ...linear(100, 100), reduceMotion: ReduceMotion.Never });
	clock.advance(50);
	assert reduced.get() === 50;
	const full = new AnimatedValue(0, clock.clock, new MotionPolicy(false));
	full.animate({ ...linear(100, 100), reduceMotion: ReduceMotion.Always });
	assert full.get() === 100;
}

test "the policy is read when an animation starts" {
	const clock = new ManualClock();
	const policy = new MotionPolicy();
	const value = new AnimatedValue(0, clock.clock, policy);
	value.animate(linear(100, 100));
	policy.reducedMotion = true;
	clock.advance(50);
	assert value.get() === 50;
	value.animate(linear(0, 100));
	assert value.get() === 0;
}

test "reduced motion: a sequence skips to its last step, a delay does not wait" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy(true));
	const ends = new Ends();
	value.animate(sequence(linear(100, 100), linear(30, 100)), ends.handler);
	assert value.get() === 30;
	assert ends.finished === 1;
	value.animate(delay(500, linear(60, 100)), ends.handler);
	assert value.get() === 60;
	assert ends.finished === 2;
	assert clock.pending() === 0;
}

test "reduced motion: an inner Never step of a sequence still plays" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy(true));
	const ends = new Ends();
	const kept: AnimationSpec = { ...linear(100, 100), reduceMotion: ReduceMotion.Never };
	value.animate(sequence(kept, linear(30, 100)), ends.handler);
	clock.advance(50);
	assert value.get() === 50;
	clock.advance(50);
	assert value.get() === 30, "the reduced step settles in the frame the kept one ends";
	assert ends.finished === 1;
}

test "reduced motion: a repeat that would return to its start stays there" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy(true));
	const ends = new Ends();
	value.animate(repeat(linear(100, 100), 2, true), ends.handler);
	assert value.get() === 0;
	assert ends.finished === 1;
	value.animate(repeat(linear(100, 100), -1, true), ends.handler);
	assert value.get() === 0;
	assert ends.finished === 2;
	value.animate(repeat(linear(100, 100), 3, true), ends.handler);
	assert value.get() === 100;
	assert ends.finished === 3;
	value.set(0);
	value.animate(repeat(linear(100, 100), -1), ends.handler);
	assert value.get() === 100;
	assert ends.finished === 4;
	assert clock.pending() === 0;
}

test "dispose ends the animation unfinished, never notifies and refuses later calls" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const ends = new Ends();
	const seen: float64[] = [];
	value.subscribe((v: float64): void => { seen.push(v); });
	value.animate(linear(100, 100), ends.handler);
	clock.advance(10);
	const before = seen.length;
	value.dispose();
	assert ends.cancelled === 1 && ends.finished === 0;
	assert clock.pending() === 0;
	clock.advance(100);
	assert seen.length === before;
	assert throws(() => { value.get(); }).startsWith("motion: ");
	assert throws(() => { value.set(1); }).startsWith("motion: ");
	assert throws(() => { value.animate(linear(1, 1)); }).startsWith("motion: ");
	assert throws(() => { value.dispose(); }).startsWith("motion: ");
}

test "an unsubscribed listener hears nothing more" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	let heard = 0;
	const stop = value.subscribe((v: float64): void => { heard += 1; });
	value.set(1);
	stop();
	stop();
	value.set(2);
	assert heard === 1;
}

test "a listener may stop the animation it is hearing" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const ends = new Ends();
	value.subscribe((v: float64): void => { if (v >= 50) { value.cancel(); } });
	value.animate(linear(100, 100), ends.handler);
	clock.advance(50);
	assert value.get() === 50;
	assert ends.cancelled === 1 && ends.finished === 0;
	assert clock.pending() === 0;
}

test "invalid specs fail loud" {
	assert throws(() => { timing(1, { duration: -1 }); }).startsWith("motion: timing duration");
	assert throws(() => { timing(NaN); }).startsWith("motion: timing to");
	assert throws(() => { delay(-5, timing(1)); }).startsWith("motion: delay");
	assert throws(() => { sequence(); }).startsWith("motion: sequence");
	assert throws(() => { spring(1, springByStiffness(100, -1, 1)); }).startsWith("motion: spring");
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	assert throws(() => { value.set(NaN); }).startsWith("motion: ");
}

const FRAMES_PER_100_MS: int32[] = [25, 6, 3, 12];

function traced(
	framesPer100: int32,
	horizon: int32,
	spec: AnimationSpec,
): float64[] {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	const probe = new AnimatedValue(0, clock.clock, new MotionPolicy());
	value.animate(spec, (finished: boolean): void => {
		probe.animate(linear(1e6, 1e6));
	});
	const samples: float64[] = [];
	for (let frame: int32 = 1; frame <= framesPer100 * horizon; frame++) {
		const time = ((frame * 100) as float64) / (framesPer100 as float64);
		clock.advance(time - clock.time);
		if (frame % framesPer100 === 0) { samples.push(value.get()); }
	}
	samples.push(clock.time - probe.get());
	return samples;
}

function sameAtEveryFrameRate(
	horizon: int32,
	spec: AnimationSpec,
	end: float64,
): boolean {
	const reference = traced(FRAMES_PER_100_MS[0], horizon, spec);
	if (!near(reference[reference.length - 1], end, 1e-9)) { return false; }
	for (const framesPer100 of FRAMES_PER_100_MS) {
		const samples = traced(framesPer100, horizon, spec);
		for (let i: int32 = 0; i < samples.length; i++) {
			if (!near(samples[i], reference[i], 1e-9)) { return false; }
		}
	}
	return true;
}

test "a sequence is the same at every frame rate: each step starts where the last ended" {
	assert sameAtEveryFrameRate(
		4,
		sequence(linear(100, 110), linear(0, 100), linear(50, 95)),
		305,
	);
}

test "a delay is the same at every frame rate, alone and inside a sequence" {
	assert sameAtEveryFrameRate(3, delay(105, linear(100, 110)), 215);
	assert sameAtEveryFrameRate(
		3,
		sequence(linear(40, 55), delay(65, linear(100, 110))),
		230,
	);
}

test "a repeat is the same at every frame rate" {
	assert sameAtEveryFrameRate(5, repeat(linear(100, 70), 5, true), 350);
}

test "a spring step inside a sequence is the same at every frame rate" {
	const springy = spring(0, springByStiffness(1000, 60, 1));
	const settled = traced(25, 15, sequence(linear(100, 110), springy));
	const end = settled[settled.length - 1];
	assert end > 110 && end < 1000;
	assert sameAtEveryFrameRate(
		15,
		sequence(linear(100, 110), springy, linear(30, 70)),
		end + 70,
	);
}

test "an endless repeat of an iteration that takes no time is refused" {
	const clock = new ManualClock();
	const value = new AnimatedValue(1, clock.clock, new MotionPolicy());
	assert throws((): void => {
		value.animate(repeat(linear(1, 0), -1));
	}) === "motion: an endless repeat needs an iteration that takes time";
}

class CountedValue extends AnimatedValue {
	subscribers: int32 = 0;

	subscribe(callback: (value: float64) => void): () => void {
		this.subscribers += 1;
		return super.subscribe(callback);
	}
}

test "follow hears every write as subscribe does, without going through an adapter's subscribe" {
	const clock = new ManualClock();
	const value = new CountedValue(0, clock.clock, new MotionPolicy());
	const heard: float64[] = [];
	const leave = value.follow((v: float64): void => { heard.push(v); });
	value.set(4);
	value.animate(linear(8, 100));
	clock.advance(50);
	assert value.subscribers === 0, "follow is not a subscriber";
	assert heard.length === 2 && heard[0] === 4 && near(heard[1], 6, 1e-9), heard.length.toString();
	leave();
	clock.advance(50);
	assert heard.length === 2, "nothing after leaving";
	value.dispose();
}

function stopGap(spec: AnimationSpec, from: float64 = 0): float64 {
	const clock = new ManualClock();
	const value = new AnimatedValue(from, clock.clock, new MotionPolicy());
	value.animate(spec);
	const predicted = value.endTime();
	let steps: int32 = 0;
	while (value.isAnimating() && steps < 5000) {
		clock.advance(10);
		steps += 1;
	}
	return value.isAnimating() ? Infinity : clock.now() - predicted;
}

function stopsAtItsEnd(spec: AnimationSpec, from: float64 = 0): boolean {
	const gap = stopGap(spec, from);
	return gap > -1e-6 && gap < 10;
}

test "endTime of a timing, a spring and a decay is the time the value stops" {
	const config = springByStiffness(100, 10, 1);
	assert stopsAtItsEnd(linear(8, 95));
	assert stopsAtItsEnd(spring(1, config));
	assert stopsAtItsEnd(spring(1, config, 3));
	assert stopsAtItsEnd(decay(decayConfig(), 800));
}

test "endTime of a delay, a sequence and a spring inside a sequence is the time the value stops" {
	const config = springByStiffness(100, 10, 1);
	assert stopsAtItsEnd(delay(35, linear(4, 95)));
	assert stopsAtItsEnd(delay(35, spring(4, config)));
	assert stopsAtItsEnd(sequence(linear(2, 95), linear(5, 45)));
	assert stopsAtItsEnd(sequence(linear(2, 95), spring(5, config), linear(1, 25)));
	assert stopsAtItsEnd(sequence(spring(5, config), spring(0, config)));
	assert stopsAtItsEnd(sequence(linear(2, 55), decay(decayConfig(), 600), linear(1, 25)));
}

test "endTime of a repeat counts reverse and even and odd counts" {
	const config = springByStiffness(100, 10, 1);
	assert stopsAtItsEnd(repeat(linear(4, 55), 3));
	assert stopsAtItsEnd(repeat(linear(4, 55), 4, true));
	assert stopsAtItsEnd(repeat(linear(4, 55), 3, true));
	assert stopsAtItsEnd(repeat(spring(4, config), 3));
	assert stopsAtItsEnd(repeat(spring(4, config), 4, true));
	assert stopsAtItsEnd(repeat(spring(4, config), 3, true));
	assert stopsAtItsEnd(repeat(sequence(linear(2, 35), spring(4, config)), 3, true));
	assert stopsAtItsEnd(sequence(repeat(linear(2, 35), 3, true), spring(9, config)));
	assert stopsAtItsEnd(delay(25, repeat(linear(4, 55), 2)));
}

test "endTime stays right in the middle of a run" {
	const config = springByStiffness(100, 10, 1);
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	value.animate(sequence(repeat(linear(2, 55), 3, true), spring(9, config), linear(1, 45)));
	const predicted = value.endTime();
	for (let step: int32 = 0; step < 17; step += 1) {
		clock.advance(10);
		assert near(value.endTime(), predicted, 1e-6), `step ${step}: ${value.endTime()} against ${predicted}`;
	}
}

test "endTime of an endless repeat is Infinity" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	value.animate(repeat(linear(2, 55), 0));
	assert value.endTime() === Infinity;
	value.animate(delay(10, repeat(linear(2, 55), -1, true)));
	assert value.endTime() === Infinity;
	value.cancel();
	assert value.endTime() === clock.now();
}

test "endTime of an idle value is the time of the last end, the clock before any" {
	const clock = new ManualClock();
	clock.advance(40);
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	assert value.endTime() === 40;
	value.animate(linear(3, 95));
	assert value.endTime() === 135;
	clock.advance(100);
	assert !value.isAnimating() && value.endTime() === 135;
}

test "endTime of a chained start counts from the end of the animation it follows, not the frame that saw it" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy());
	let chained: float64 = -1;
	value.animate(linear(3, 55), (finished: boolean): void => {
		value.animate(linear(6, 100));
		chained = value.endTime();
	});
	clock.advance(60);
	assert chained === 155, `${chained}`;
	let steps: int32 = 0;
	while (value.isAnimating() && steps < 100) {
		clock.advance(10);
		steps += 1;
	}
	assert clock.now() === 160;
}

test "endTime of a reduced-motion run is the time it starts" {
	const clock = new ManualClock();
	const policy = new MotionPolicy(true);
	const value = new AnimatedValue(0, clock.clock, policy);
	value.animate(sequence(linear(3, 55), linear(6, 100)));
	assert value.endTime() <= clock.now() && !value.isAnimating();
}

test "retargeting a running spring notifies nothing until the next frame, whatever the start value" {
	const clock = new ManualClock();
	const value = new AnimatedValue(0, clock.clock, new MotionPolicy(false));
	let notified = 0;
	value.subscribe((): void => { notified += 1; });
	const config = springByStiffness(100, 0.2, 1);
	value.animate(spring(100, config));
	let toward: float64 = 0;
	for (let frame: int32 = 0; frame < 60; frame += 1) {
		clock.advance(16);
		toward = toward === 0 ? 100 : 0;
		const before = notified;
		value.animate(spring(toward, config));
		assert notified === before, "a retarget starts from the shown value, so it changes nothing";
	}
}

class CountedClock {
	manual: ManualClock = new ManualClock();
	requests: int32 = 0;
	subscriptions: int32 = 0;
	clock: Clock;

	constructor(subscribing: boolean) {
		const inner = this.manual.clock;
		this.clock = {
			now: inner.now,
			request: (callback: (time: float64) => void): int32 => {
				this.requests += 1;
				return this.manual.request(callback);
			},
			cancel: inner.cancel,
		};
		if (subscribing) {
			this.clock.subscribe = (callback: (time: float64) => void): int32 => {
				this.subscriptions += 1;
				return this.manual.subscribe(callback);
			};
		}
	}
}

function samplesOf(counted: CountedClock, spec: AnimationSpec): float64[] {
	const value = new AnimatedValue(0, counted.clock, new MotionPolicy());
	const seen: float64[] = [];
	value.subscribe((next: float64): void => { seen.push(next); });
	value.animate(spec);
	for (let i = 0; i < 80; i += 1) { counted.manual.advance(16); }
	return seen;
}

test "a running value subscribes once per run on a clock that offers it, and writes what a re-requesting clock writes" {
	const kept = new CountedClock(true);
	const asked = new CountedClock(false);
	const spec = spring(100);
	const withSubscribe = samplesOf(kept, spec);
	const withRequests = samplesOf(asked, spec);
	assert kept.subscriptions === 1 && kept.requests === 0, "subscriptions " + kept.subscriptions.toString() + " requests " + kept.requests.toString();
	assert asked.subscriptions === 0 && asked.requests > 10, "requests " + asked.requests.toString();
	assert withSubscribe.length === withRequests.length && withSubscribe.length > 10, "frames written " + withSubscribe.length.toString();
	for (let i = 0; i < withSubscribe.length; i += 1) {
		assert withSubscribe[i] === withRequests[i], "frame " + i.toString();
	}
	assert kept.manual.pending() === 0, "a finished run leaves no subscription";
}

test "a retarget on a subscribed value drops the old subscription and starts one for the new run" {
	const kept = new CountedClock(true);
	const value = new AnimatedValue(0, kept.clock, new MotionPolicy());
	value.animate(timing(100, { duration: 1000, easing: Easing.linear }));
	kept.manual.advance(16);
	value.animate(timing(0, { duration: 1000, easing: Easing.linear }));
	assert kept.subscriptions === 2 && kept.manual.pending() === 1, "pending " + kept.manual.pending().toString();
	value.dispose();
	assert kept.manual.pending() === 0, "dispose cancels the subscription";
}
