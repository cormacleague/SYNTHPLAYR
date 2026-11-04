# 0.6 — playback stability, turns foundation and dice chooser

This is a tested intermediate milestone of the larger generative-composition brief, not completion of the full plan.

## Architecture

Note scheduling now uses a dedicated DispatchSourceTimer queue at a 4 ms polling interval. Engine state is protected by a recursive lock; public voice lists are snapshots. The preview core serializes control-side configuration and notes while retaining its non-blocking audio-render snapshot. This keeps ordinary UI rendering and animation out of the note scheduler. Heavy CPU load can still introduce timing jitter: this is not a hard real-time system.

Wave and ring telemetry is observed by the small views that display it rather than invalidating the entire session UI on every frame. Continuous control updates and Waves run at 20 Hz on the control/UI thread. Main-thread stalls can delay those controls and cross-track triggers, but notes and note-offs continue on the scheduler. No UI animation consumes musical randomness.

Tempo changes preserve each voice's fractional distance to its next step. Key, scale, range, ring, density and gate changes affect upcoming steps; held notes keep their original release deadline. An empty new pitch pool produces rests. Instrument changes take effect on the next internal note. Routing/channel/profile changes remain disabled during playback pending a safe per-track migration system.

## Turns

One global turn equals the selected master track's ring steps divided by its step subdivision, measured in quarter-note beats. The fallback master is the first enabled track. The clock runs on the note scheduler and integrates tempo changes monotonically. Changing the master ring's length takes effect after completing the current turn.

Expand `turns` to select the master and add events. Every/offset use completed-turn numbers: every 4 with offset 0 fires at 4, 8, 12; offset 2 fires at 2, 6, 10. An offset greater than the interval delays the first eligible event until that offset. Turn zero never fires.

Supported actions: rotate rhythm by one step, roll a motif, set hit chance, set global randomness, select a scale, and shift all wave phases. Targeted actions can affect one synth or all unlocked synths. Motif rolls also respect Freeze. Global actions affect the global state independently of track locks. Chance uses a separate stream seeded from the session seed.

Events are evaluated in displayed order, with later conflicting values winning. They are applied on the next 20 Hz control poll and affect subsequent notes. A long sleep/stall processes only the last 256 completed turns to avoid an unbounded catch-up freeze. Do not rely on replaying every event across laptop sleep. Capture/Return includes the master and events. Stop halts the clock; Play starts a new performance at turn zero.

This foundation does not yet include chord advancement, polyhedral per-face event mappings, arrangements, independent local turns, transition curves, disk persistence or a general action graph.

## Dice UI

The current die is clickable. Its popup offers faceted d4, d6, d8, d10, d12 and d20 illustrations; the arrows cycle the same choices. This replaces the arbitrary D2–D20 selector. Musical dice behavior otherwise remains the 0.5 behavior. Explicit custom per-face mappings and weighted coin chains are a later milestone.

## Validation

Automated tests deliberately block the main thread and verify note onsets continue, check live pitch/tempo updates and Stop, verify monotonic turn counts through tempo and master-length changes, test deterministic event ordering/no duplicate execution, and check Capture/Return. Existing note safety, seeded generators, Waves, MIDI encodings and offline audio checks also run.

Physical hardware and Intel execution still require testing; the app is compiled for both architectures. Timing checks are functional scheduling tests, not a guarantee of worst-case MIDI latency.
