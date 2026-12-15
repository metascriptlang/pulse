export struct Tolerance {
	distance: float64;
	velocity: float64;
}

export struct FrictionSimulation {
	drag: float64;
	dragLog: float64;
	from: float64;
	initialVelocityPerSecond: float64;
	constantDeceleration: float64;
	finalSeconds: float64;
	tolerance: Tolerance;
}

const NEWTON_ITERATIONS = 10;

export function defaultTolerance(): Tolerance {
	return { distance: 1e-3, velocity: 1e-3 };
}

function requireFinite(value: float64, name: string): void {
	if (!Number.isFinite(value)) {
		throw new Error("motion: friction " + name + " must be finite, got " + value);
	}
}

function xAt(this f: FrictionSimulation, seconds: float64): float64 {
	if (seconds > f.finalSeconds) {
		return f.finalPosition();
	}
	return f.from +
		f.initialVelocityPerSecond * Math.pow(f.drag, seconds) / f.dragLog -
		f.initialVelocityPerSecond / f.dragLog -
		(f.constantDeceleration / 2) * seconds * seconds;
}

function dxAt(this f: FrictionSimulation, seconds: float64): float64 {
	if (seconds > f.finalSeconds) {
		return 0;
	}
	return f.initialVelocityPerSecond * Math.pow(f.drag, seconds) - f.constantDeceleration * seconds;
}

export function createFriction(
	drag: float64,
	from: float64,
	velocityPerSecond: float64,
	constantDeceleration: float64 = 0,
	tolerance: Tolerance = defaultTolerance(),
): FrictionSimulation {
	requireFinite(drag, "drag");
	if (drag <= 0 || drag >= 1) {
		throw new Error("motion: friction drag must be between 0 and 1, got " + drag);
	}
	requireFinite(from, "from");
	requireFinite(velocityPerSecond, "velocity");
	requireFinite(constantDeceleration, "constantDeceleration");
	if (constantDeceleration < 0) {
		throw new Error("motion: friction constantDeceleration can't be negative, got " + constantDeceleration);
	}
	let simulation: FrictionSimulation = {
		drag,
		dragLog: Math.log(drag),
		from,
		initialVelocityPerSecond: velocityPerSecond,
		constantDeceleration: constantDeceleration * Math.sign(velocityPerSecond),
		finalSeconds: Infinity,
		tolerance,
	};
	let guess: float64 = 0;
	for (let i: int32 = 0; i < NEWTON_ITERATIONS; i++) {
		const slope = simulation.initialVelocityPerSecond * Math.pow(drag, guess) * simulation.dragLog -
			simulation.constantDeceleration;
		guess = guess - simulation.dxAt(guess) / slope;
	}
	simulation.finalSeconds = guess;
	return simulation;
}

function requireTime(tMs: float64): float64 {
	requireFinite(tMs, "time");
	return Math.max(tMs, 0) / 1000;
}

export function position(this f: FrictionSimulation, tMs: float64): float64 {
	return f.xAt(requireTime(tMs));
}

export function velocity(this f: FrictionSimulation, tMs: float64): float64 {
	return f.dxAt(requireTime(tMs));
}

export function isDone(this f: FrictionSimulation, tMs: float64): boolean {
	return Math.abs(f.dxAt(requireTime(tMs))) < f.tolerance.velocity;
}

export function finalPosition(this f: FrictionSimulation): float64 {
	if (f.constantDeceleration === 0) {
		return f.from - f.initialVelocityPerSecond / f.dragLog;
	}
	return f.xAt(f.finalSeconds);
}

export function timeAt(this f: FrictionSimulation, x: float64): float64 {
	requireFinite(x, "position");
	if (x === f.from) {
		return 0;
	}
	const v = f.initialVelocityPerSecond;
	const end = f.finalPosition();
	if (v === 0 || (v > 0 ? (x < f.from || x > end) : (x > f.from || x < end))) {
		return Infinity;
	}
	let guess: float64 = 0;
	for (let i: int32 = 0; i < NEWTON_ITERATIONS; i++) {
		guess = guess - (f.xAt(guess) - x) / f.dxAt(guess);
	}
	return guess * 1000;
}
