export {
	MOTION_VERSION,
	ValueKind,
	MotionColor,
	MotionValue,
	MotionHandles,
	MotionKeyframe,
	MotionTrack,
	MotionSlotMapping,
	MotionPlacement,
	MotionLabel,
	MotionClip,
	MotionDocument,
	numberValue,
	colorValue,
	linearKeyframe,
	findClip,
	validate,
} from "./document";
export {
	StaggerFrom,
	StaggerGrid,
	StaggerOptions,
	resolvePosition,
	stagger,
	staggerOptions,
} from "./compose";
export { interpolate, sampleTrack } from "./evaluate";
export { Clock, ManualClock } from "./clock";
export { MotionBinding, MotionOptions, MotionPlayer, motionOptions } from "./player";
export {
	ScrollAxis,
	ScrollSource,
	TimeSource,
	TimeSourceKind,
	ViewInset,
	ViewRange,
	ViewSubject,
	scrollSource,
	sourceProgress,
	timeSource,
	viewSource,
} from "./scroll";
export { Composition, MotionTarget } from "./target";
export { SpringKind, SpringConfig, SpringSimulation, springByStiffness, springByDuration, createSpring } from "./spring";
export { DecayConfig, DecaySimulation, decayConfig, createDecay } from "./decay";
export { Tolerance, FrictionSimulation, defaultTolerance, createFriction } from "./friction";
export {
	ScrollDecelerationRate,
	ScrollSpringSimulation,
	BouncingScrollSimulation,
	ClampingScrollSimulation,
	bouncingScrollSpring,
	rubberBandSpring,
	scrollTolerance,
	createScrollSpring,
	createBouncingScroll,
	createClampingScroll,
} from "./scrollSimulation";
export { ProgressCurve, sampleEasing, sampleSpring, cssLinear } from "./progress";
export { MotionPolicy, ReduceMotion, shouldReduce } from "./policy";
export {
	AnimatedValue,
	AnimationKind,
	AnimationSpec,
	TimingOptions,
	timing,
	spring,
	decay,
	sequence,
	delay,
	repeat,
} from "./value";
export {
	ColorInterpolationConfig,
	DerivedColor,
	DerivedValue,
	Extrapolate,
	InterpolationConfig,
	ValueSource,
	add,
	diffClamp,
	divide,
	modulo,
	multiply,
	subtract,
} from "./derived";
export {
	CompositeAnimation,
	animation,
	loop,
	parallel,
	staggered,
} from "./composite";
export { AnimatedValueXY, PointXY } from "./valueXY";
export {
	EventMapping,
	EventPayload,
	EventValue,
	WritableValue,
	event,
} from "./event";
