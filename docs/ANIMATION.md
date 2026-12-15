# Animation — one motion model for Neon, Void and the editor

State: design agreed on 2026-10-11, prototyped on 2026-10-12, built in Neon's `src/motion/` from
2026-10-29, and moved with its history into this repo, Pulse, on 2026-11-01 (entry `src/index.ms`,
tests `tests/`). The adapters live with their consumers: Neon's `src/motion/neon.ms` and `waapi.ms`,
and Void's `src/motion/bindings.ms` and `clock.ms` (moved from Neon on 2026-11-01, Void `2e9bf349`). The older animation code is separate:
Neon's `src/animation/` is React Native's `Animated` surface on Neon signals, and Neon's
`src/components/scene2d.ms` (`Anim`) and `src/components/scene3d/animation.ms` (`ObjectAnimation`,
`MeshFrameAnimation`) play Void's own frame data. The person decided on 2026-10-31 that this engine
replaces their clocks and hands motion to each platform's engine where one exists (§Decided).
Paths below without a repo name are Neon's unless they name a Pulse module.

## What it has to be

These are the person's requirements (2026-10-08 to 2026-10-15). Each one rules a design out.

1. **Universal.** One core describes values that change over time. It knows nothing about View,
   Solid, Void or the GPU. Neon uses it, and Void uses it standalone without Neon. A program with
   no renderer runs it on a manual clock. This rules out a core built on signals or on a host.
2. **Editable.** An animation is data that an editor (Lightcube, a Figma-like tool) drags, scrubs,
   saves and reopens. Code is one way to create and drive that data, not the place where it lives.
   The editor and the app play the same document. This rules out a chain of function calls as the
   stored form.
3. **Composable.** Clips nest inside clips, each placed at an offset with its own rate. One clip is
   reused many times without being cloned, and each instance maps its target slots to its own
   targets.
4. **Stateful playback, as a browser user expects.** A player has a playhead: play, pause, seek,
   reverse, rate, cancel, finish and retarget. Players of one document are independent, so pausing
   instance A leaves B and the asset alone.
5. **Strong in the browser, JS and WASM alike.** The browser renderer (JS, DOM) hands an
   animation to the browser engine through WAAPI when the browser can express it, and runs the
   evaluator for the rest. Void in the browser (WASM, canvas) always runs the evaluator, because
   CSS cannot reach a node inside a canvas.
6. **Interactive motion.** A spring takes over from a gesture with the gesture's position and
   velocity, and it can be retargeted mid-flight.
7. **One behaviour contract on every backend, not identical frames.** The browser interpolates on
   its own, so a frame may differ. What the app relies on (§Contract) must not differ. A track a
   backend cannot run is refused, never run with another meaning.
8. **Checked early.** Metaprogramming types the bindings, validates a document before it plays,
   and lowers it to a backend's plan. An editor-made document passes the same validation as a
   coded one, and authoring never requires a macro DSL.
9. **No threads in author code.** The app author writes a document, `useMotion` or
   `value.animate(…)` and never names a thread, an engine or a platform. Each adapter hands a
   track to the platform's own animation engine wherever one can run it, so a busy app thread
   does not stall that motion; callbacks stay on the app's thread, and the same document gives
   the same result everywhere (2026-10-31).

## Shape

| part | holds | depends on |
|---|---|---|
| Document | clips, tracks, keyframes, curves, placements, target slots; versioned | MetaScript data types only |
| Evaluator | the value at a time: interpolation, easing, spring | the document |
| Player | clock, playhead, playback state, bindings | the evaluator, or a backend that executes |
| Bindings | a slot and property written to a DOM style, a Neon value or a Void scene property | its consumer |
| Editor | timeline, curve handles, preview, save and undo | document and player; outside the core |

A document holds no live node, closure or callback: only slots and properties a file can store.
A player binds them to real objects. A spring that does not change target can be baked to
keyframes for preview and export. A spring a gesture keeps retargeting cannot, and the two are
never treated as one.

## Which reference owns which concern

| concern | reference | taken | not taken |
|---|---|---|---|
| authoring data | Theatre.js | property tracks, keyframes, curves, one data for editor and runtime | its project and editor structure |
| composition, playback | GSAP | nested timelines, position parameter, labels, repeat, reverse, time scale; play, pause, seek | a global timeline; runtime objects as the saved form |
| browser execution | Anime.js, WAAPI | choosing between browser-run and self-computed per animation | a promise that every animation lowers to CSS |
| interactive motion | Reanimated | timing and spring, gesture-driven values, cancel and retarget | worklets, a second JS runtime, a required `Animated.View` |
| clock and controller | Flutter | clock separate from controller; an explicit lifecycle | Widget, State and TickerProvider |
| interactive authoring, later | Rive | states and transitions bound to app data | `.riv`, artboards, its renderer |
| asset interchange | Lottie | versioned assets, markers | its whole graphics schema |
| reactive integration | Solid 2.0 (`~/projects/solid-next`) | ownership and cleanup on the Neon side | making the core depend on signals |

The rows were chosen from documentation on 2026-10-11 and traced in source on 2026-10-29.
Sources: `~/projects/refs-animation/` (tarballs; `COMMITS` there): Theatre `6ea82b93`, GSAP
`13e2b790`, anime.js `01b81be1`, Reanimated `bd4d3fcf`; Flutter `~/projects/flutter` `f1019913`.

| part | our file | followed |
|---|---|---|
| keyframe data | `document.ms` | Theatre `core/src/types/public.ts:496-506` (`BasicKeyframe`: handles `[leftX, leftY, rightX, rightY]`, `connectedRight`) |
| sampling | `evaluate.ms` `sampleTrack` | Theatre `core/src/sequences/interpolationTripleAtPosition.ts:98-197` |
| colour | `evaluate.ms` `interpolate` | Theatre `core/src/propTypes/index.ts:508-526`, `utils/src/color.ts:80-150` (Oklab) |
| clock split | `clock.ms` | Flutter `scheduler/ticker.dart:24,291,313` |
| deadline request | `clock.ms` `requestAt`, optional | Android `Choreographer.postFrameCallbackDelayed` (API only, source not read); Neon `src/animation/frame.ms` `requestFrameAt`. A clock without it is woken every frame, so a sleeping adapter stays correct on it |
| frame subscription | `clock.ms` `subscribe`, optional | Motion `motion-dom/src/frameloop/render-step.ts:38-45` (a `keepAlive` process re-queued in a Set after every frame, no allocation), `animation/drivers/frame.ts:6-17` (one callback per animation, the frame's timestamp passed in), at `6390e6d2`. A clock without it is asked for a new request each frame, so an adapter stays correct on it |
| playback | `player.ms` | GSAP `gsap-core.js` `class Animation` :1148-1470 |
| cancel, revert | `player.ms` | anime `timer/timer.js`, `animation/animation.js`; `onInterrupt` GSAP `_interrupt` :646-650 |
| composition | `compose.ms` | GSAP `_parentToChildTotalTime` :245, `_addToTimeline` :287, `Timeline.render` :1537-1669, `_parsePosition` :390-412 |
| stagger | `compose.ms` `stagger` | anime `utils/stagger.js` |
| spring | `spring.ms` | Reanimated `animation/spring/springUtils.ts:162-395`, `springConfigs.ts:6-95`; Flutter `physics/spring_simulation.dart` (overdamped) |
| decay | `decay.ms` | Flutter `physics/friction_simulation.dart`; Reanimated `decay/rubberBandDecay.ts:7-46` |
| scroll friction | `friction.ms` | Flutter `physics/friction_simulation.dart:35-165` (with `constantDeceleration`) |
| scroll release | `scrollSimulation.ms` | Flutter `widgets/scroll_simulation.dart:18-132,164-266` (Bouncing, Clamping), `physics/spring_simulation.dart:270-280` (ScrollSpringSimulation, on `spring.ms` `solveSpring`), `widgets/scroll_physics.dart:411,444,724-775,911-914` (springs, `toleranceFor`) |
| animated value | `value.ms` | Reanimated `valueSetter.ts:10-76`, `timing.ts:90-158`, `spring.ts:146-196`, `sequence.ts`, `delay.ts`, `repeat.ts` |
| reduced motion | `policy.ms` | Reanimated `animation/utilCommon.ts:113-132,460-478` |
| browser execution | `waapi.ms` | anime `waapi/waapi.js:127-162,231-235,396-505`, `waapi/composition.js:36` |
| Neon ownership | `neon.ms` | Neon's SR-3 (`docs/REFERENCE.md`) over Solid 2.0 `signals.ts:92-101` |
| derived values | Pulse `derived.ms` | React Native `693e9628e8c` `Libraries/Animated/nodes/AnimatedInterpolation.js:43-151,270-322`, `AnimatedAddition.js:42-44` (and subtraction, multiplication), `AnimatedDivision.js:46-60`, `AnimatedModulo.js:36-40`, `AnimatedDiffClamp.js:39,53-59` |
| composites | Pulse `composite.ms` | React Native `AnimatedImplementation.js` `sequenceImpl` :305-361, `parallelImpl` :368-434, `delayImpl` :436-444, `staggerImpl` :446-455, `loopImpl` :463-517 |
| 2D value | Pulse `valueXY.ms` | React Native `nodes/AnimatedValueXY.js:80-185`, `maybeVectorAnim` :106-126 |
| event mapping | Pulse `event.ms` | React Native `AnimatedEvent.js:218-257` |
| scroll time source | Pulse `scroll.ms`, `player.ms` | CSS Scroll-driven Animations 1 (editor's draft read 2026-11-01): progress §2.1, `ScrollTimeline` §2.2.2, named ranges §3.1, view progress §3.2, `ViewTimeline` §3.3.2, insets §3.4.3, finite timelines §4.1; delays as proportions, Web Animations 2 §2.3 |

Nothing traced so far needed a **NEW MECHANISM**: every part is a port of one of these.

### Where we depart from a reference, and why

- **Decay is a pure function of elapsed time.** Reanimated's rigid decay multiplies the
  already-decayed velocity by `exp(total elapsed)` each frame (`decay/rigidDecay.ts:15-19`), so
  the result depends on the frame rate. That breaks "the same result on every backend", so decay
  follows Flutter's friction simulation.
- **A true overdamped spring.** Reanimated uses the critical solution for every ratio ≥ 1
  (`spring.ts:115-130`); `spring.ms` uses Flutter's overdamped solution above 1. A duration
  spring searches its stiffness on that solution, with the ratio a clamp lifted it to, and its
  upper bracket scaled by the fast-to-slow mode ratio squared, so it rests at 1.5 × its duration
  like Reanimated's (`springUtils.ts:267-293` searches on the critical envelope it runs).
- **Velocity crosses sequence, delay and repeat.** Reanimated hands 0 out of a wrapper; a spring
  after a wrapped spring then jumps. Criterion 6 asks for continuous retargeting.
- **A composed step starts at the end the step before it computed, not at the frame that sees
  it** (the person, 2026-11-06). Reanimated starts the next step at the frame's `now`
  (`sequence.ts:122`, `delay.ts:50-56`, `repeat.ts:82-87`) and React Native starts the next
  animation from the end callback (`AnimatedImplementation.js:326,332,482`), so a 110 ms then a
  100 ms timing ends at 212 ms on a 4 ms clock and at 233 ms at 30 Hz. Pulse places segments at
  absolute times, as Flutter's `Interval` and `TweenSequence` (`curves.dart:158`,
  `tween_sequence.dart:56-91`), GSAP's position parameter (`_parsePosition` :390-412) and Motion's
  sequences (`src/animation/sequence/create.ts`, not read locally) do: a timing ends at its start
  plus its duration, a decay at its end time, a spring at the first instant its energy test passes
  (bisected; the energy only falls), and the next step of a sequence, delay or repeat starts there
  and is sampled at the frame's time in the same frame; a delay reads the run it interrupted at
  its own end. An animation started from a value's natural end callback on the same clock starts
  at that end, which carries `composite.ms`'s sequence, stagger and loop and an app's own
  chaining; one that interrupts a running value, a retarget, starts at now. An endless repeat or
  loop whose iteration takes no time is refused.
- **Refusals instead of warnings or silent defaults.** An invalid spring config, an empty
  `sequence()`, an unknown label, an unreadable or percent position, and a placement that ends
  after its parent's duration all throw `motion: …`. The references warn, snap, or substitute 0.
- **Three composites refuse or reset where React Native goes on** (`693e9628e8c`). `divide` by a
  zero divisor throws `motion: divide by zero`, where `AnimatedDivision.js:46-60` logs once and
  returns 0, a value the author never wrote. `parallel` clears each child's ended flag when it
  starts, where `parallelImpl` clears it only in `reset` (`AnimatedImplementation.js:374-418`), so a
  second `start` without `reset` still stops every running child together. An endless `loop`
  whose iteration ends inside its own `start` throws, where `loopImpl` recurses until the stack
  overflows (`:463-487`).
- **The root clip's duration is authoritative.** GSAP grows a timeline to fit its children
  (`totalDuration` :1929); Theatre stores the length (`Sequence.ts:188-211`). The editor and the
  runtime read one stored number.
- **Contention is decided by position, not history.** GSAP's backward render pass can show a
  later child's first value inside a gap (:1669). `compose.ms` takes the forward reading, so a
  backward scrub shows what a forward one shows: among writers covering a time the later start
  wins; else the writer that ended last holds.
- **Reduced motion is an explicit `MotionPolicy`.** Reanimated's System mode reads a process
  global (`ReducedMotion.ts:12-14`); Neon and a standalone Void scene in one process need their
  own.
- **Contention between writers is anime's composition, with no hidden writer.** `target.ms`:
  writers that carry one `MotionTarget` replace (default, `core/globals.js:54`), blend
  (`composition.js:221-259`, `additive.js:53-73`) or ignore each other (`none`). A blended writer
  adds a delta onto a base that jumps to the newest end, as anime's lookup tween does
  (`composition.js:240-256`, summed at `additive.js:59-72`), with no division. Three departures:
  a Replace writer and a Blend writer on one target stop each other instead of both writing with
  the blend applied last (`engine.js:92`), which shows the same value; a blended player keeps
  its own document keyframes, adding their motion relative to its end (value − end) plus the
  join offset (base − its start) faded linearly over its remaining playhead time, where anime
  drops an explicit `from`, because a document's keyframes are data the editor owns and may
  return to their start (a round trip, an odd yoyo), where a ratio of values has no meaning; for
  one linear segment this equals anime; and a cancelled or disposed blended writer folds its
  current delta into the base, where anime removes it (`composition.js:280-290`), because cancel
  holds the current value (§Contract); a revert drops it. Not ported: anime's
  absolute-timeline truncation (`render.js:197-205`), so seeking a replaced player backwards does
  not replay the part it wrote before the takeover.
- **A colour output range mixes in Oklab.** React Native interpolates each RGBA channel of a
  colour string (`AnimatedInterpolation.js:204-266`); Pulse's `interpolateColor` takes the same
  segment, easing and extrapolation for a progress, then mixes `MotionColor`s through the
  evaluator's Oklab `interpolate`, so a derived colour and a keyframed one agree. Identity
  extrapolation is refused for colours, where the reference would write the input into every
  channel, and strings with units (`"45deg"`) are not parsed: the consumer formats a number.
- **`dispose` follows Flutter** (`animation_controller.dart:902-920`): it ends the running
  animation with `finished = false`, notifies no listener, and refuses every later call.
- **The interrupting call supersedes a run its interruption started.** Reanimated calls the old
  animation's `callback(false)` before it installs the new one (`valueSetter.ts:13-15,67`), so an
  animation that callback starts is overwritten yet keeps writing and calls back `true`. An
  `animate`, `set` or `cancel` on a Pulse value interrupts until no run is left: it wins, and
  every run it supersedes ends once with `finished = false` and writes no later frame.

## Where it runs

| consumer | clock | execution | value reaches |
|---|---|---|---|
| browser renderer, JS | the browser's animation clock or rAF | WAAPI when expressible, evaluator otherwise | DOM style |
| Void in the browser, WASM | `VoidClock`, ticked from Void's loop | evaluator | Void scene properties, no CSS. `examples/motionVoid/headless.ms` built with `--os=emcc -d:webgl2` (emsdk loaded) prints the same frames under node as natively (2026-10-29, yoga `6a1cc06`) |
| Void native, standalone | Void `src/motion/clock.ms` `VoidClock`, ticked by the program's frame closure beside `Scene2D.tick(dt)` | evaluator | `VoidBindings`: 2D node and 3D object properties, no Neon |
| Neon on Void | the Void area clock (`src/render/voidClock.ms`) | evaluator, no second scheduler | Neon → scene |
| Neon native hosts | the host's display frame (`src/animation/frame.ms`) | the platform compositor through Neon's layer engine (Core Animation, DirectComposition) when a track is handable, evaluator otherwise | native view layers, or view properties |
| tests, headless | manual clock | evaluator | values or mock bindings |
| Lightcube preview | the editor drives the player | the preview's backend | the same document the app ships |

The table above is what runs today. A Neon player or element-bound value whose every track is
handed to the platform engine asks its clock for no frame between marks (the start, each iteration's
end, the end): it sleeps through `Clock.requestAt` and catches up when it is read or controlled
(Neon `src/motion/wake.ms`). An evaluated track, an `onUpdate` or a subscriber keeps a frame per tick,
and so does a clock without `requestAt`. Neon's `useAnimatedValue` on an element subscribes only while
its accessor or its `MotionSignals` mirror is read in a tracking scope, and a handed player keeps a
frame per tick and writes its mirror while that mirror is read; each leaves when the last such
reader does (Solid 2.0 `getObserver` and a signal's `unobserved`), as RN's native-driven
`AnimatedValue` asks the native side for values only while it has a listener
(`Libraries/Animated/nodes/AnimatedValue.js` `addListener`, `removeListener`).

The target (2026-10-31, checked against sources the same day): three layers. The author writes a
document and calls the sugar (`useMotion`, `useAnimatedValue`) or the engine directly, and never
names a thread. The engine is the core: pure data and pure functions of time. Each adapter sorts a
track into one of three ranks: handed to a platform engine that runs it without app code per
frame, run by the evaluator on the app's thread, or refused at construction. Callbacks,
`subscribe` and contention stay on the app's thread on every platform, so no author code meets a
thread.

| platform | handed to the platform, no app code per frame | the rest | handed over as |
|---|---|---|---|
| browser | WAAPI, for the properties the compositor runs: `opacity`, `transform`, `translate`, `rotate`, `scale`, `filter` (Firefox: not `filter`) with `replace` composite and no `endDelay` (Chromium `compositor_animations.cc:388-405,810`), and `backgroundColor`, which Chromium composites through a native paint worklet (`:378-400`); released Safari also needs cubic-bezier or keyword easing (WebKit bug 312407). A property that changes layout or paints on the main thread (`width`, `left`, `borderRadius`, `color`, `borderColor`) is not handed, as Motion hands none (`motion-dom/src/animation/waapi/utils/accelerated-values.ts` at `6390e6d2`): handed it still runs on the main thread and survives no block | evaluator per frame | merged keyframes per CSS property (X and Y as one `translate`, as motion groups one `transform`); stagger as `delay`; spring as a sampled `linear()` (Chrome 113, Firefox 112, Safari 17.2), as motion does (`linear.ts:3-15`); a colour as keyframes sampled from Pulse's own Oklab mix (Neon REFERENCE SF-10); decay stays on the evaluator, as motion keeps inertia in JS |
| macOS, iOS (Neon on AppKit, UIKit) | Core Animation, run by the render server outside the app's main thread (WWDC 2014 sessions 236 and 419) | evaluator on the main thread | sampled `CAKeyframeAnimation` or `CASpringAnimation` on `transform`, `opacity`, `backgroundColor`, `cornerRadius`; the final value written to the model at hand-over and on cancel; on macOS the centred matrix `updateLayer` applies (`platform/macos/bridge.m:80-98`) |
| Windows | DirectComposition, run by DWM on its own thread (Microsoft DirectComposition docs) | evaluator on the UI thread | `IDCompositionAnimation` cubic segments, a spring sampled, on the visual's offset, opacity, transform (`platform/windows/dcompComposition.cpp:139-156`) |
| Android | none through a public API: `ViewPropertyAnimator` runs on the UI thread (`ViewPropertyAnimator.java:858`); its `ViewPropertyAnimatorRT` field was declared and read but never assigned in AOSP 5.0.0_r1 to 9.0.0_r1 and is gone from 10.0.0_r1 on; `RenderNodeAnimator` is `@hide` (`graphics/java/android/graphics/animation/RenderNodeAnimator.java:35`) | evaluator on the UI thread | |
| Void, native and WASM | none: Void draws on the app's thread (`CADisplayLink`, rAF, Choreographer) | evaluator inside Void's frame, beside the scene | bindings as data (node, property) |
| terminal | none | evaluator on the terminal runtime's frame (Neon `src/platform/terminal/run.ms` `runTerminal`: at most one write per 16 ms, none while idle) | |
| SSR | static `@keyframes` | none | for motion in the first paint |

A player's time can come from a scroll position instead of a clock (`MotionOptions.source`,
Pulse `scroll.ms`). The host reports raw geometry through `ScrollSource` (offset, scroll range,
scrollport size per axis) and, for a view timeline, `ViewSubject` (the subject's start and size in
the scroller's content); Pulse computes the progress, so every platform shares one formula.

| platform | scroll and view time sources |
|---|---|
| browser | Neon's `BrowserMotionPlayer` hands its WAAPI tracks to `ScrollTimeline` / `ViewTimeline` (Neon `616bd632`) with the same axis, range and inset, `fill: "both"`, and a numeric duration and delay that Chrome converts to proportions (`duration: "auto"` with a ms delay throws NotSupportedError); while the timeline is inactive the last value is written inline, because Chrome drops the effect. Where the classes are absent, or the source is not a real element, the whole player runs on the evaluator. Compositor eligibility follows the property rules above (not traced in browser source for scroll timelines) |
| every other platform | the evaluator reads the host's offsets once per frame of the player's clock and seeks the playhead; Neon's native layer player runs its tracks on the evaluator on a scroll source (Neon `fa55838d`), since Core Animation and DirectComposition take no scroll position |

A retarget samples position and velocity from the core's closed form, cancels what the platform is
running and hands over the new motion, as motion's `NativeAnimationExtended.ts:119-145` does, so
seek, cancel and contention keep one meaning. A property that changes layout (`width`, `left`)
runs on the app's thread on every platform.

A colour handed to WAAPI as its authored keyframes was rejected: the browser mixes them in sRGB,
23-31/255 off Pulse's Oklab mix, so a retarget jumped. `oklab()` keyframes were rejected too:
Firefox mixes them in sRGB, and Chrome and WebKit premultiply alpha where Pulse (like Motion) mixes it
straight, 30/255 off on a translucent pair. Keyframes sampled from Pulse's mix stay within 1/255 in all
three (Neon `bench/motion/colors.mjs`, Chrome 158, Playwright Firefox 1543, WebKit 26.6, 2026-12-02).

### Under a controlled clock

An agent, a test or the editor's timeline may run an app on a clock it steps instead of the wall
(alloium `docs/TIME-MACHINE.md`, "Time, execution and effects are separate contracts"). Pulse
needs no change for it: every player and value already takes its `Clock`. The open part is the
compositor, which keeps its own time. Built in Neon (main `4f8924d7`, 2026-11-27) for the one
installed frame clock: each handed track reports one route (Neon `src/motion/route.ms`), not yet per
session (that waits on the runtime's session object, compiler brief
`2026-11-14-design-session-controlled-clock-and-settle.md`).

| route | engine | how it follows the session's clock |
|---|---|---|
| engine-following | Core Animation | the layer engine's `hold` installs each handed animation held at its local time (`speed = 0`, `timeOffset`, `beginTime = 0`), as Exact holds a managed animation (`host/apple/Sources/ExactKit/SvgScene.swift:185-192`), not an ancestor layer, so unmanaged native motion keeps the wall; proven by Neon's macOS conformance and the iOS simulator (`examples/layerMotion/conformance.ms`, `tests/ios/conformance.sh`), not yet proven per session (layers attached later, other windows) |
| engine-following | WAAPI | pause, then `currentTime` = clock - start, as Exact does (`host/web-js/agent.js:303-311` at `23b69617`), scroll-driven animations excluded (`:297-298`) |
| evaluator | DirectComposition | no clock control and no readback (Neon `src/platform/windows/bridge.cpp` `niLayerPresented`), so the track runs on the evaluator while the clock is controlled, or is refused by name |
| not participating | unmanaged native motion | a `UIView.animate` or a native module's animation runs on the wall and is reported, never claimed as stepped |

Exact draws the same managed-versus-unmanaged line: it holds its own lowered Core Animation at
`speed = 0` (`host/apple/Sources/ExactKit/SvgScene.swift:86,189`) and waits a bounded wall time
for unmanaged motion, reporting `motion` when it is still running
(`IOS/AgentMotionIOS.swift:52-60,189-192`, `Agent.swift:951-958`). A session's settle condition
counts each running player or value with its finite end time, or as endless (a loop, a repeat),
since an infinite animation never settles (Exact `motion/src/engine.rs:803-842`). The end comes
from the engine's own run, `AnimatedValue.endTime()` and `MotionPlayer.endTime()`, as Exact keeps
`end_time()` on its transition (`motion/src/transition.rs:463-475`); Neon's `motionSettle()` only
reads it.

The clock's owner decides whether it is controlled, as in Exact (`host/web-js/agent.js:297-311`,
`SvgScene.swift:91`): in Neon a frame driver whose `wakeAt` is not `wallClockWake` owns its time.
A driver change re-plans every live handed track at once, because a sleeping track would never
notice it, as Exact reinstalls when the clock changes (`SvgScene.swift:96-99`). Rejected, with the
fact that killed each:
- holding an ancestor layer (`speed = 0` on the window root, as the old conformance harness did):
  it also freezes unmanaged native motion, a cursor blink or a spinner;
- a time offset per player so motion time stays continuous across a clock swap: each track would
  then have its own basis while the engine is held at one time, so the held picture disagrees with
  the evaluator. Exact keeps one basis: the stepped clock continues from the runner's time on
  takeover and a sample is never earlier than the last (`runner/src/runner/advance.rs:94-110`). A
  controlled clock that starts earlier holds motion at its last time until it passes it;
- estimating a value's end in Neon from its spec: it duplicated Pulse's run and drifted from it on
  reverse repeats, springs inside sequences and chained starts.

Void off the app's thread is not in the target. It needs a thread pinned to one OS thread for the
GPU device, which ULTRALOCK does not have (M1, V2); WASM has no threads in MetaScript's emcc
runtime, and browser threads need COOP/COEP. Bevy samples animation on the app side and renders an
extracted copy (`pipelined_rendering.rs:70-71`), which is the reference to follow if Void ever
renders on its own thread.

3D asset playback stays a sampler below the core. A glTF clip holds vec3 and quaternion channels
with Hermite tangents, slerp and morph weight arrays on shared time arrays (`gltfCurve.ms`,
`gltfPose.ms`), which a scalar `MotionTrack` cannot carry, and skinning (`skinPose.ms`) reads joint
matrices rather than animating. The core drives such a sampler by time, speed, loop and crossfade
weight, as Godot keeps typed 3D transform tracks beside property tracks
(`doc/classes/Animation.xml:31,702-714`).

### Measured, 2026-12-02

Each number is a real run on the named host; trees: Neon main `ecb0f02b` (tree `b530973b5c`), Pulse
`e17c207` (tree `e54bf2152f`). Hosts were loaded by other sessions, so a ratio inside one call is the
claim and an absolute ms is only its order.

- **Conformance against the golden, by real reads:** macOS Core Animation 37/37 (Engine 22) and the
  release program 458/0 (`examples/macosNative/ionRelease.ms`); iOS simulator 37/37 and release
  458/0 (`examples/layerMotion/iosApp.sh`); Chrome 37/37 (Engine 30); Windows on d87's console 36/36
  from screen pixels (`examples/windowsNative/ionConformance.ms`; DirectComposition gives no value
  back and promises no present time, so engine-route cases rest on `tests/platform/windowsLayerCurve.test.ms`
  and live pixels); Android emulator and a Seeker phone at 120 Hz 37/37 (`tests/android/conformance.sh`);
  terminal 37/37 (`tests/platform/terminalConformance.test.ms`). Scroll and view cases are refused
  by name where the adapter has no scroll source.
- **A handed track while the app thread is blocked 300 ms:** keeps moving on macOS and the iOS
  simulator (presentation layer), Windows (pixel brightened 20 of 20.5 wanted, 10/10 runs, an
  evaluator control frozen 3/3) and Chrome (compositor tracks 18/18 distinct frames, evaluator 1-3).
- **Browser main thread at 1000 elements, ms per second (Chrome 158 headless, `bench/motion/browser.mjs`):**
  handed translate 4.5, opacity 4.3, backgroundColor 4.8, against 263, 233, 341 on the evaluator;
  width and left cost the same handed or not, which is why they are not handed. The evaluator's
  script is 1.0-1.3x Motion 14.14.0's JS loop on translate and 1.2-2.1x on width, after one frame
  subscription per player (`clock.ms` `subscribe`) and the element resolved on mount.
- **Evaluator, C release on rtx, ns per track-frame (`bench/evaluator.ms`):** linear 14-18, bezier
  87-95, colour 265-307, spring 91-111 (one sample per frame, as Reanimated `springUtils.ts:335-368`);
  a retarget storm is linear in values (N=1000: 4439 -> 334 ns); JS allocates 138-687 bytes per
  track-frame.
- **Android, Seeker, Release build, UI ms per frame (`bench/motion/android`, 5 interleaved rounds,
  2026-12-04):** the evaluator at 1/100/500/1000 views costs 1.74/4.61/5.57/10.99 ms against
  `ObjectAnimator`'s 1.30/2.33/4.40/8.07, and draws 117/118/106/28 fps where `ObjectAnimator` draws
  118/117/108/28 (Neon `37503893`: a slot's styles are found by name; before it each view's frame
  scanned every slot, 159 ms at 1000 views). Frames come from the Java Choreographer (Neon `67201e1b`),
  so N=1 draws at the 120 Hz panel rate where it drew 60 before.
- **Android, Seeker, an animated style writes only its animated keys (same bench, 5 rounds each,
  one msc `e55a47351bb0`, 2026-12-09):** UI ms per frame at 1/100/500/1000 views goes from
  1.77/4.74/5.72/11.26 (Neon tree `94dd502ffbe4`) to 1.78/3.06/3.38/6.97 (Neon `693b781a`, tree
  `c39ae660fddc`), against `ObjectAnimator`'s 1.40/2.44/4.36/8.17 in the second run; at 500 views
  the frames over 16.7 ms fall from 100% to 29.9% and the median frame from 23.60 to 14.26 ms.
  Before, each frame rebuilt the view's whole `Style` and re-applied it; now the style is applied
  once and one effect per animated key writes that key (`followClaim` in Neon
  `src/render/bind.ms`), on a host with a per-key channel. The gap left at 1 and 100 views is not
  profiled.
- **Terminal (`tests/terminal/bench.ms`, rtx, `--release`, 2026-12-03):** 100 animated lines cost
  0.065 ms of a 16 ms frame; 1000 lines cost 0.83 ms (paint 0.27, screen diff 0.21) and run at the
  62.5 fps cap, once the interval is measured from present start, as herdr (Neon `df5154d2`; 47 fps
  before, when paint and write were added to each 16 ms).

## Contract

What an app relies on, the same on every backend:

- **time:** units, delay, duration, repeat, direction, rate;
- **seek:** the value at a chosen time, and whether a scrub fires events;
- **time source:** a clock (`Time`), a scroller's progress (`Scroll { axis }`, offset over
  scroll range, scroll-animations §2.1), or a subject's progress through its scroller
  (`View { axis, range, inset }` with `cover`, `contain`, `entry`, `exit` as §3.1 places their
  0% and 100%, insets shrinking the visibility range as §3.4.3). Progress × (delay + total
  duration) − delay is the playhead, because Web Animations 2 §2.3 turns delays into proportions
  of the timeline; it moves through the seek path with events, so `start`, `complete` and
  `reverseComplete` fire as for a scrub. An inactive timeline (no scroll range, or a view range of
  zero length: §2.2.2, §3.2, §3.3.2) holds the last value. Progress is clamped to 0..1, so the
  endpoints hold outside the range as a time player holds after its end (CSS's default
  `animation-fill-mode: none` would drop the effect there; the browser hand-over passes
  `fill: both`). Refused at construction with `motion: …`: an endless repeat, whose duration on a
  finite timeline is zero (§4.1); and a rate other than 1 or `reverse()`, because the scroll
  position sets the playhead and scroll-animations defines no playback rate over it;
- **cancel and finish:** cancel holds the current value, finish goes to the directional endpoint
  (the prototype's choice); restoring a baseline is a separate decision. Finish on an endless
  repeat played forwards is refused with `motion: …`, as WAAPI's `finish()` throws
  `InvalidStateError` on an infinite end;
- **events:** a player calls `onStart`, `onUpdate`, `onRepeat`, `onComplete`,
  `onReverseComplete` and `onInterrupt`. `onInterrupt` has GSAP's meaning (`_interrupt`
  :646-650, `kill` :2584, :2632): `cancel`, `revert`, or losing every target to a replacing
  writer stops a player short of its end, including one that never rendered, because a GSAP tween
  is parented from creation with progress 0. A pause, a seek, a second cancel and a cancel after
  completion fire nothing; `dispose` drops every callback without calling one. An animated value
  reports the same stop as `onEnd(false)`;
- **retarget:** starts from the current state; a spring keeps its velocity when it points toward
  the new target and drops it to 0 when it points away, as Reanimated's spring `onStart` clips it
  (`spring.ts:189-197`);
- **contention:** two writers of one property are replace, blend or an error, never an implicit
  "last write wins";
- **lifecycle:** what a player and its callbacks do when a target unmounts or is disposed;
- **reduced motion:** one policy with one meaning everywhere; under it `loop` runs one iteration
  and ends finished, as Reanimated's `withRepeat` does (`repeat.ts:69-72`);
- **capability:** when a backend falls back to the evaluator, and what it refuses. In the
  browser (`waapi.ms` `BrowserMotionPlayer`) a track goes to WAAPI only when its property is in
  the CSS table, it is the property's only writer, its placement starts at 0, its keyframes lie
  inside the clip and there is no repeat delay; every other track runs on the evaluator in the
  same player, and a track with neither path is refused at construction. WAAPI interpolates
  colour in sRGB where the evaluator uses Oklab, so a colour frame may differ; transforms use the
  individual `translate`, `rotate` and `scale` properties, not anime's `var()` transform
  (`waapi.js:196-216`), so the element keeps its own `transform`. Each element and CSS property
  has one `MotionTarget`; a newer writer commits and cancels the older browser animation there,
  as anime's `addWAAPIAnimation` removes the previous one (`waapi/composition.js:26-80`). A
  player that blends runs its tracks on the evaluator, because the blend is computed by the
  target, not by WAAPI's `composite: add`.

Seeking a keyframe clip and seeking a simulation with interaction history are not the same. A
timeline the editor scrubs must be reproducible, while a live gesture keeps its own state.

### The conformance suite every adapter passes

The contract above is executable: `src/conformanceCases.ms` holds one case per item (players,
values, a script of control calls at times, checkpoints that read presented values and events),
`src/conformance.ms` the runner and the `ConformanceAdapter` an adapter implements, and
`src/conformanceGolden.ms` the expected trace, written by Pulse's headless binding
(`src/headless.ms`, a `ManualClock` stepped in 4 ms frames) through `msc run tests/writeGolden.ms`.
A change to the engine's meaning shows as a diff of that file, reviewed like code. Every adapter
(Neon's signals and WAAPI, Core Animation, DirectComposition, Void) runs
`runConformance(adapter, conformanceCases(), CONFORMANCE_GOLDEN)` in its own tests; a case passes
within its tolerance (0.01 for keyframes and timing, 0.5 where a platform samples a spring), with
the same events at the same checkpoint.

An adapter answers each case with `support`: `Engine` (handed to the platform engine), `Evaluator`
(run by Pulse on the app's thread) or `Refused`. Engine and Evaluator are held to the same golden;
a platform may only move a case between them, as WAAPI runs `decay` and a blending player on the
evaluator. `Refused` passes only when building the case throws `motion: …`, the rule of criterion 7
for a track a backend cannot run; a case that runs with another meaning fails, whatever it declared.
An adapter that can count the platform-engine animations it holds sets the optional
`engineAnimations`, read at every checkpoint: an `Engine` case where none was live, or an
`Evaluator` case where one was, fails.

Colour is held to Oklab. `derived.color` reads a derived colour (`interpolateColor`) whose
midpoints lie far outside the tolerance of an sRGB mix, so an engine that interpolates colour in
sRGB, as WAAPI does, marks that case and every colour track `Evaluator` and leaves them to Pulse;
it never declares `Engine` for them. Events stay strict: an end callback is due at the checkpoint
where the golden has it, with no frame of grace for an engine that reports completion late,
because a callback starts the next animation of a composite sequence or `loop`, so a late one
shifts everything after it by a frame per link, which no fixed tolerance bounds. An adapter
fires callbacks from the app-thread clock at the end time the core computes, not from the
engine's completion notice.

Scroll is driven through the adapter's optional `scroll` (`ConformanceScroll`: `place` the
scroller and subject geometry, `scrollTo` an offset); a case with `scroll` geometry
(`scroll.progress`, `scroll.delay`, `scroll.reverseEvents`, `scroll.inactive`, `view.cover`,
`view.entry`) reads after the next frame. An adapter without `scroll` has those cases counted
`Refused`, whatever its `support` answers, and building them throws `motion: conformance: …`, so
an adapter written before scroll sources keeps passing.

## Milestones

| | what | proof |
|---|---|---|
| A | settle semantics: document and player, ownership, cancel, seek, retarget; trace the references | app and editor examples that tell the options apart |
| B | minimal core: numeric keyframes, curves, bindings, manual clock | runs with no renderer; seek, repeat, cancel pinned |
| C | two real consumers: browser JS and Void, native and WASM | one document, one behaviour suite |
| D | composition and browser delegation: nested clips, WAAPI | mixed execution still pauses, seeks and cancels right |
| E | interactive motion: spring, gesture, retarget, Neon reactivity | interrupts, disposal and ownership right |
| F | editor proof in Lightcube: edit, save, reopen | round-trip loses no structure; playback uses the same document |
| G | a Neon app in the browser plays through WAAPI: `useMotion` and `useAnimatedValue` bind DOM elements, merged keyframes per CSS property, stagger as `delay`, spring as `linear()` (Pulse `progress.ms` `sampleSpring` and `cssLinear`), no JS master tick when every track is handed over; fix found on 2026-10-31: `commitStyles` swallows its error (`waapi.ms:362`) | Chrome shows no per-frame style write from JS for a handed-over track |
| H | done 2026-11-01 (Void `2e9bf349`): Void bindings are data (node or object, property enum) in Void `src/motion/bindings.ms`; the three rotation axes of an object share one quaternion write; Void imports Pulse through `build.ms` deps; the conformance suite passes on Void's evaluator, native and WASM | Void standalone imports Pulse without Neon |
| I | one system for UI motion: derived values (interpolate, arithmetic, `diffClamp`), gesture and scroll events, 2D values, `parallel` and `loop`; `Presence` and `LayoutAnimation` (native and browser) rebuilt on the core; every consumer of `src/animation/` moved (navigation, drawer, header, collapsible, pageView, examples, tests), then `src/animation/` deleted except `frame.ms`; Void's sprite `Anim` clock and `ObjectAnimation`/`MeshFrameAnimation` clocks replaced by the core, which drives Void's glTF and mesh-frame samplers by time and weight | every former consumer runs on the core; a skinned glTF driven by the core matches today's `Clip` crossfade; cost per joint measured against `syncPose` |
| J | platform engines: Core Animation on macOS and iOS, DirectComposition on Windows, for `transform` and `opacity` | motion stays smooth while the app thread is blocked on purpose |
| later | Rive-style state machine, interchange | only when a workflow needs it |

F belongs to Lightcube and is built there, not in Neon. G to J run in that order (2026-10-31).
I's engine part stands in Pulse (2026-11-01): derived values (`interpolate`, arithmetic,
`diffClamp`), event mapping, the 2D value and `parallel`, `staggered` and `loop` over animated
values; moving the consumers and deleting `src/animation/` remain.

## Prototype, 2026-10-12

The person asked for a trial that role-plays each user of the design. The sources are kept
outside Git at `~/metascript/.scratch/animation-prototype-20261012/`, a machine-local copy of
the ignored `probe/` in `neon-wt-rn-components` at `cc5d1764`, built with msc `ea7ae4d17`. The
manifest is `animationDesignEvidence.json`. The run reported 54/54 cases green on C, JS and
Chrome, with a C/JS/WASM smoke of the standalone core. That count comes from the session that
ran it. Its logs were in `/tmp` and are gone, so nothing has been rerun.

| file | shows |
|---|---|
| `animationDesign.ms` | `MotionDocument`, `MotionClip`, `MotionTrack`, `MotionPlacement`, `MotionSlotMapping`, `MotionPlayer` |
| `animationDesign.test.ms` | play, pause, seek, reverse, cancel with no renderer; reuse with independent players; editor save, load and scrub; composition; refusal of cycles and bad keyframes |
| `animationEditor.test.ms` | an editor user scrubs, moves a keyframe, saves, reloads and undoes through real controls |
| `animationSpring.ms` | `MotionSpring`: an analytic spring, gesture release keeping velocity |
| `animationNeon.ms` | `runMotion`: Neon ownership stops the shared clock; players share a frame, not a playhead |
| `animationVoid.ms` | a standalone Void scene plays a document without Neon |
| `animationWaapi.ms`, `animationBrowser.test.ms` | `BrowserOpacityPlayer`: WAAPI playback with no per-frame JS writes, cancel, disposal, refusal of unsupported tracks |

What it found:

- **Two instances of one clip collided on their target slots.** It surfaced when the prototype
  played a library author. The fix is a slot mapping per placement (`MotionPlacement.slots`),
  kept in the document so the editor can still edit it and the author never clones a clip.
- **An editor recompile published a transient zero before the requested playhead.** The test
  "editor recompilation does not publish…" pins it.
- **Not production:** bindings are written by hand; two players writing one property are refused
  rather than resolved; the clock must be restarted after it stops; WAAPI is proven for `opacity`
  only.

## Not taken

- **One library ported whole.** No single engine covers editor data, composition, browser
  delegation and interactive motion. Each concern takes its own reference.
- **Reanimated's worklets and runtimes.** They exist to cross JS runtimes. MetaScript compiles to
  C and has no such boundary.
- **A required `Animated.View`.** The prototype binds a document to an ordinary `View` style.
- **Lowering arbitrary callbacks to CSS.** `style={() => ({ opacity: f(x.get()) })}` cannot be
  translated. Only a declared binding (target property plus animation) can go to WAAPI.
- **Mandatory CSS `@keyframes`.** WAAPI is the browser path. Exporting static CSS is optional.
- **A WASM↔CSS adapter for Void.** Void in the browser draws to a canvas, and CSS never reaches it.
- **One global scheduler shared by every consumer.** The semantics and algorithms are shared.
  Each consumer keeps the lifecycle that fits it, and no animation is ticked twice.

## Decided

The person, 2026-10-30 and 2026-10-31:

- **One system.** RN's `Animated` in `src/animation/` and the animation clocks of Void (sprite
  `Anim`, `ObjectAnimation`, `MeshFrameAnimation`) go once the core covers their consumers
  (milestone I), with no compatibility surface over the core. Void's glTF and mesh-frame samplers
  stay, driven by the core (§Where it runs). This answers the VISION question "one animation model
  for both worlds" (`docs/VISION.md`).
- **A standalone engine.** The core is not driven by Neon's effects or syntax; `useMotion` and
  `useAnimatedValue` are sugar for Neon. The engine's single-value API stays
  `value.animate(spring(…))`, with `value.set(v)` meaning an immediate value.
- **The three layers and criterion 9** above, built in the order G to J.
- **The engine is its own repo, Pulse** (2026-11-01, MIT): it belongs to neither Neon nor Void.
  Consumers name it in `build.ms` `deps` as `"pulse": "file:../pulse"`.

## Open

- **Void off the app's thread.** Left out of the target (§Where it runs) until the compiler has a
  thread pinned to one OS thread.

The discussion is in a pi session:
`~/.pi/agent/sessions/--Users-le-metascript-neon-wt-rn-components--/2026-10-08T14-31-21-954Z_01a11bed-0a61-73fa-bdc0-7cd6357809ac.jsonl`.
The requirements date from 2026-10-08 15:23 to 17:51 UTC, the design from 2026-10-11 12:41,
and the prototype report from 2026-10-12 17:06.
