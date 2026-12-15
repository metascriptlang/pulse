import {
	createFriction,
	finalPosition,
	isDone,
	position,
	timeAt,
	velocity,
} from "../src/friction";

function near(actual: float64, expected: float64, tolerance: float64): boolean {
	return Math.abs(actual - expected) <= tolerance;
}

function throws(run: () => void): string {
	let message = "";
	try { run(); } catch (e) { message = e.message; }
	return message;
}

test "Flutter friction simulation, positive velocity" {
	const friction = createFriction(0.135, 100, 100);
	assert near(friction.position(0), 100, 1e-10);
	assert near(friction.velocity(0), 100, 1e-10);
	assert near(friction.position(100), 110, 1);
	assert near(friction.position(500), 131, 1);
	assert near(friction.position(2000), 149, 1);
	assert near(friction.finalPosition(), 149, 1);
	assert friction.timeAt(100) === 0;
	assert near(friction.timeAt(friction.position(100)), 100, 1e-7);
	assert near(friction.timeAt(friction.position(500)), 500, 1e-7);
	assert near(friction.timeAt(friction.position(2000)), 2000, 1e-7);
	assert friction.timeAt(-1) === Infinity;
	assert friction.timeAt(200) === Infinity;
}

test "Flutter friction simulation, negative velocity" {
	const friction = createFriction(0.135, 100, -100);
	assert near(friction.position(0), 100, 1e-10);
	assert near(friction.velocity(0), -100, 1e-10);
	assert near(friction.position(100), 91, 1);
	assert near(friction.position(500), 68, 1);
	assert near(friction.position(2000), 51, 1);
	assert near(friction.finalPosition(), 50, 1);
	assert friction.timeAt(100) === 0;
	assert near(friction.timeAt(friction.position(100)), 100, 1e-7);
	assert near(friction.timeAt(friction.position(500)), 500, 1e-7);
	assert near(friction.timeAt(friction.position(2000)), 2000, 1e-7);
	assert friction.timeAt(101) === Infinity;
	assert friction.timeAt(40) === Infinity;
}

test "Flutter friction simulation, constant deceleration" {
	const friction = createFriction(0.135, 100, -100, 100);
	assert near(friction.position(0), 100, 1e-10);
	assert near(friction.velocity(0), -100, 1e-10);
	assert near(friction.position(100), 91, 1);
	assert near(friction.position(500), 80, 1);
	assert near(friction.position(2000), 80, 1);
	assert near(friction.finalPosition(), 80, 1);
	assert friction.timeAt(100) === 0;
	assert near(friction.timeAt(friction.position(100)), 100, 1e-7);
	assert near(friction.timeAt(friction.position(200)), 200, 1e-7);
	assert near(friction.timeAt(friction.position(300)), 300, 1e-7);
	assert friction.timeAt(101) === Infinity;
	assert friction.timeAt(40) === Infinity;
}

test "Flutter newton test_friction" {
	const friction = createFriction(0.3, 100, 400, 0, { distance: 1e-3, velocity: 1 });
	assert !friction.isDone(0);
	assert friction.position(0) === 100;
	assert friction.velocity(0) === 400;
	assert friction.position(1000) > 330 && friction.position(1000) < 335;
	assert near(friction.velocity(1000), 120, 1e-10);
	assert near(friction.velocity(2000), 36, 1e-10);
	assert near(friction.velocity(3000), 10.8, 1e-10);
	assert friction.velocity(4000) < 3.5;
	assert friction.isDone(5000);
	assert friction.position(5000) > 431 && friction.position(5000) < 432;
}

test "a friction at rest stays where it is and is done" {
	const friction = createFriction(0.135, 42, 0);
	assert friction.position(0) === 42;
	assert friction.position(1000) === 42;
	assert friction.finalPosition() === 42;
	assert friction.isDone(0);
}

test "a friction refuses a drag outside (0, 1) and a negative constant deceleration" {
	assert throws(() => { createFriction(1, 0, 100); }) === "motion: friction drag must be between 0 and 1, got 1";
	assert throws(() => { createFriction(0.135, 0, 100, -1); }) ===
		"motion: friction constantDeceleration can't be negative, got -1";
}
