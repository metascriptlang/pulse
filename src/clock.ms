export const PLAYHEAD_EPSILON: float64 = 1e-8;

export interface Clock {
	now: () => float64;
	request: (callback: (time: float64) => void) => int32;
	cancel: (id: int32) => void;
	requestAt?: (time: float64, callback: (time: float64) => void) => int32;
	subscribe?: (callback: (time: float64) => void) => int32;
}

class FrameRequest {
	id: int32;
	callback: (time: float64) => void;
	live: boolean = true;
	due: float64;
	kept: boolean;

	constructor(id: int32, callback: (time: float64) => void, due: float64 = -Infinity, kept: boolean = false) {
		this.id = id;
		this.callback = callback;
		this.due = due;
		this.kept = kept;
	}
}

export class ManualClock {
	time: float64 = 0;
	nextId: int32 = 1;
	requests: FrameRequest[] = [];
	firing: FrameRequest[] = [];
	cancelled: Set<int32> = new Set<int32>();
	clock: Clock;

	constructor() {
		this.clock = {
			now: (): float64 => this.now(),
			request: (callback: (time: float64) => void): int32 => this.request(callback),
			cancel: (id: int32): void => this.cancel(id),
			requestAt: (time: float64, callback: (time: float64) => void): int32 =>
				this.requestAt(time, callback),
			subscribe: (callback: (time: float64) => void): int32 => this.subscribe(callback),
		};
	}

	now(): float64 {
		return this.time;
	}

	request(callback: (time: float64) => void): int32 {
		return this.requestAt(-Infinity, callback);
	}

	requestAt(time: float64, callback: (time: float64) => void): int32 {
		const id = this.nextId;
		this.nextId += 1;
		this.requests.push(new FrameRequest(id, callback, time));
		return id;
	}

	subscribe(callback: (time: float64) => void): int32 {
		const id = this.nextId;
		this.nextId += 1;
		this.requests.push(new FrameRequest(id, callback, -Infinity, true));
		return id;
	}

	cancel(id: int32): void {
		this.cancelled.add(id);
	}

	pending(): int32 {
		let count: int32 = 0;
		for (const request of this.requests) {
			if (request.live && !this.cancelled.has(request.id)) { count += 1; }
		}
		return count;
	}

	advance(ms: float64): void {
		if (!Number.isFinite(ms) || ms < 0) { throw new Error("motion: a clock advances by a finite, non-negative time"); }
		this.time += ms;
		this.firing = this.requests;
		this.requests = [];
		for (const request of this.firing) {
			if (!request.live || (this.cancelled.size > 0 && this.cancelled.delete(request.id))) { continue; }
			if (request.due > this.time) {
				this.requests.push(request);
			} else if (request.kept) {
				request.callback(this.time);
				if (!this.cancelled.delete(request.id)) { this.requests.push(request); }
			} else {
				request.live = false;
				request.callback(this.time);
			}
		}
		this.forgetStaleCancels();
	}

	private forgetStaleCancels(): void {
		if (this.cancelled.size === 0) { return; }
		const pending = new Set<int32>();
		for (const request of this.requests) {
			if (this.cancelled.has(request.id)) { pending.add(request.id); }
		}
		this.cancelled = pending;
	}
}
