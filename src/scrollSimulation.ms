import {
	FrictionSimulation,
	Tolerance,
	createFriction,
	timeAt,
	finalPosition,
	position as frictionPosition,
	velocity as frictionVelocity,
	isDone as frictionIsDone,
} from "./friction";
import { SpringConfig, SpringSimulation, displacementAt, rateAt, solveSpring, springByStiffness } from "./spring";

export enum ScrollDecelerationRate {
	Normal,
	Fast,
}

export struct ScrollSpringSimulation {
	spring: SpringSimulation;
	tolerance: Tolerance;
}

export struct BouncingScrollSimulation {
	leading: float64;
	trailing: float64;
	friction: FrictionSimulation;
	spring: ScrollSpringSimulation | null;
	springStartMs: float64;
}

export struct ClampingScrollSimulation {
	from: float64;
	velocityPerSecond: float64;
	durationSeconds: float64;
	distance: float64;
}

const BOUNCING_DRAG = 0.135;
const MAX_SPRING_TRANSFER_VELOCITY = 5000;
const RUBBER_BAND_HALF_LIFE_SECONDS = 0.07;
const CLAMPING_DECELERATION_RATE = Math.log(0.78) / Math.log(0.9);
const CLAMPING_INFLEXION = 0.35;
const CLAMPING_PHYSICAL_COEFFICIENT = 9.80665 * 39.37 * 160.0 * 0.84;

function requireFinite(value: float64, name: string): void {
	if (!Number.isFinite(value)) {
		throw new Error("motion: scroll " + name + " must be finite, got " + value);
	}
}

function requireTime(tMs: float64): float64 {
	requireFinite(tMs, "time");
	return Math.max(tMs, 0);
}

function springByDampingRatio(mass: float64, stiffness: float64, ratio: float64): SpringConfig {
	return springByStiffness(stiffness, ratio * 2 * Math.sqrt(mass * stiffness), mass);
}

export function bouncingScrollSpring(rate: ScrollDecelerationRate = ScrollDecelerationRate.Normal): SpringConfig {
	return rate === ScrollDecelerationRate.Fast
		? springByDampingRatio(0.3, 75, 1.3)
		: springByDampingRatio(0.5, 100, 1.1);
}

export function rubberBandSpring(): SpringConfig {
	const lambda = Math.log(2) / RUBBER_BAND_HALF_LIFE_SECONDS;
	return springByStiffness(1e5 * lambda * lambda, (1e5 + 1) * lambda, 1);
}

export function scrollTolerance(devicePixelRatio: float64): Tolerance {
	requireFinite(devicePixelRatio, "devicePixelRatio");
	if (devicePixelRatio <= 0) {
		throw new Error("motion: scroll devicePixelRatio must be greater than zero, got " + devicePixelRatio);
	}
	return { distance: 1 / devicePixelRatio, velocity: 1 / (0.050 * devicePixelRatio) };
}

export function createScrollSpring(
	config: SpringConfig,
	from: float64,
	to: float64,
	velocityPerSecond: float64,
	tolerance: Tolerance,
): ScrollSpringSimulation {
	return { spring: solveSpring(config, from, to, velocityPerSecond), tolerance };
}

function nearZero(value: float64, epsilon: float64): boolean {
	return (value > -epsilon && value < epsilon) || value === 0;
}

function doneAt(this s: ScrollSpringSimulation, seconds: float64): boolean {
	return nearZero(s.spring.displacementAt(seconds), s.tolerance.distance) &&
		nearZero(s.spring.rateAt(seconds), s.tolerance.velocity);
}

export function position(this s: ScrollSpringSimulation, tMs: float64): float64 {
	const seconds = requireTime(tMs) / 1000;
	return s.doneAt(seconds) ? s.spring.to : s.spring.to + s.spring.displacementAt(seconds);
}

export function velocity(this s: ScrollSpringSimulation, tMs: float64): float64 {
	return s.spring.rateAt(requireTime(tMs) / 1000);
}

export function isDone(this s: ScrollSpringSimulation, tMs: float64): boolean {
	return s.doneAt(requireTime(tMs) / 1000);
}

export function createBouncingScroll(
	from: float64,
	velocityPerSecond: float64,
	leading: float64,
	trailing: float64,
	spring: SpringConfig,
	tolerance: Tolerance,
	constantDeceleration: float64 = 0,
): BouncingScrollSimulation {
	if (!(leading <= trailing)) {
		throw new Error("motion: scroll leading " + leading + " must not exceed trailing " + trailing);
	}
	const friction = createFriction(BOUNCING_DRAG, from, velocityPerSecond, constantDeceleration, tolerance);
	let simulation: BouncingScrollSimulation = {
		leading,
		trailing,
		friction,
		spring: null,
		springStartMs: Infinity,
	};
	if (from < leading || from > trailing) {
		const edge = from < leading ? leading : trailing;
		simulation.spring = createScrollSpring(spring, from, edge, velocityPerSecond, tolerance);
		simulation.springStartMs = -Infinity;
		return simulation;
	}
	const end = friction.finalPosition();
	const crosses = (velocityPerSecond > 0 && end > trailing) || (velocityPerSecond < 0 && end < leading);
	if (crosses) {
		const edge = velocityPerSecond > 0 ? trailing : leading;
		const startMs = friction.timeAt(edge);
		const transfer = Math.min(frictionVelocity(friction, startMs), MAX_SPRING_TRANSFER_VELOCITY);
		simulation.spring = createScrollSpring(spring, edge, edge, transfer, tolerance);
		simulation.springStartMs = startMs;
	}
	return simulation;
}

function springAt(this b: BouncingScrollSimulation, tMs: float64): ScrollSpringSimulation | null {
	return tMs > b.springStartMs ? b.spring : null;
}

function springTime(this b: BouncingScrollSimulation, tMs: float64): float64 {
	return Number.isFinite(b.springStartMs) ? tMs - b.springStartMs : tMs;
}

export function position(this b: BouncingScrollSimulation, tMs: float64): float64 {
	const at = requireTime(tMs);
	const spring = b.springAt(at);
	return spring !== null ? spring.position(b.springTime(at)) : frictionPosition(b.friction, at);
}

export function velocity(this b: BouncingScrollSimulation, tMs: float64): float64 {
	const at = requireTime(tMs);
	const spring = b.springAt(at);
	return spring !== null ? spring.velocity(b.springTime(at)) : frictionVelocity(b.friction, at);
}

export function isDone(this b: BouncingScrollSimulation, tMs: float64): boolean {
	const at = requireTime(tMs);
	const spring = b.springAt(at);
	return spring !== null ? spring.isDone(b.springTime(at)) : frictionIsDone(b.friction, at);
}

export function createClampingScroll(
	from: float64,
	velocityPerSecond: float64,
	friction: float64 = 0.015,
): ClampingScrollSimulation {
	requireFinite(from, "from");
	requireFinite(velocityPerSecond, "velocity");
	requireFinite(friction, "friction");
	if (friction <= 0) {
		throw new Error("motion: scroll friction must be greater than zero, got " + friction);
	}
	const referenceVelocity = friction * CLAMPING_PHYSICAL_COEFFICIENT / CLAMPING_INFLEXION;
	const androidSeconds = Math.pow(Math.abs(velocityPerSecond) / referenceVelocity, 1 / (CLAMPING_DECELERATION_RATE - 1));
	const durationSeconds = CLAMPING_DECELERATION_RATE * CLAMPING_INFLEXION * androidSeconds;
	return {
		from,
		velocityPerSecond,
		durationSeconds,
		distance: velocityPerSecond * durationSeconds / CLAMPING_DECELERATION_RATE,
	};
}

function progressAt(this c: ClampingScrollSimulation, tMs: float64): float64 {
	const seconds = requireTime(tMs) / 1000;
	return c.durationSeconds > 0 ? Math.min(seconds / c.durationSeconds, 1) : 1;
}

export function position(this c: ClampingScrollSimulation, tMs: float64): float64 {
	return c.from + c.distance * (1 - Math.pow(1 - c.progressAt(tMs), CLAMPING_DECELERATION_RATE));
}

export function velocity(this c: ClampingScrollSimulation, tMs: float64): float64 {
	return c.velocityPerSecond * Math.pow(1 - c.progressAt(tMs), CLAMPING_DECELERATION_RATE - 1);
}

export function isDone(this c: ClampingScrollSimulation, tMs: float64): boolean {
	return requireTime(tMs) / 1000 >= c.durationSeconds;
}
