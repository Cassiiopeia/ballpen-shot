# Remaining long files (#450)

Measured on `main` after PR #451 and #453 (lines per file under `lib/`, limit for review is 300, hard limit 500).
No file is over 500 lines. These 21 files are over 300 and stay as they are for now, because each is one class with one job and a split would need a design decision, not a mechanical move.

| Lines | File | Why it stays |
|---|---|---|
| 489 | `features/editor/application/editor_notifier.dart` | One Riverpod notifier, one editor state machine; splitting state transitions across files hides the order of changes |
| 467 | `features/auto_track/application/auto_track_service.dart` | One analysis pipeline in order (stages call each other); a split needs a stage interface first |
| 413 | `features/home/presentation/pages/home_page.dart` | Screen with its private helper widgets; moving them out only shifts lines and needs layout re-check on device |
| 411 | `features/editor/presentation/widgets/editor_canvas_gesture_layer.dart` | Gesture arena handling for one layer; pieces share private state |
| 401 | `features/auto_track/domain/rest_ball_event_finder.dart` | Numeric algorithm tuned on field videos (value types already moved out in #453); behavior must stay bit-identical |
| 393 | `features/analysis_queue/application/analysis_queue_notifier.dart` | One queue state machine |
| 389 | `features/auto_track/application/auto_track_notifier.dart` | One notifier; `_start` is long but ordered steps share local state |
| 381 | `features/auto_track/application/flight_landing_stage.dart` | One pipeline stage |
| 373 | `features/trajectory/domain/ball_flight.dart` | Core domain model with saved-format compatibility (old files must still load) |
| 369 | `features/editor/presentation/pages/editor_page.dart` | Screen composition |
| 340 | `features/auto_track/data/sequential_decoder_swing_source.dart` | One frame source with native-channel limits (#375) |
| 336 | `features/auto_track/domain/ball_flight_chain_extender.dart` | Numeric algorithm tuned on field videos |
| 324 | `features/auto_track/domain/flight_beam_linker.dart` | Private `_Beam` / `_Chain` / `FlightBeamTracker` could move out, but they would have to become public names; not worth the API surface |
| 318 | `features/library/presentation/widgets/shot_library_view.dart` | One list view |
| 317 | `features/editor/presentation/widgets/editor_export_sheet.dart` | One sheet; candidate for a later split |
| 316 | `features/auto_track/domain/flight_dot_scanner.dart` | Numeric algorithm tuned on field videos |
| 310 | `features/trajectory/presentation/trajectory_painter.dart` | One painter; draw order matters |
| 308 | `features/home/application/background_analysis_coordinator.dart` | One coordinator |
| 305 | `features/auto_track/application/flight_gap_bridge_stage.dart` | One pipeline stage |
| 304 | `features/auto_track/data/pro_video_editor_swing_source.dart` | One frame source |
| 301 | `features/editor/application/video_export_plan.dart` | One plan builder (`OverlayFrameSlot` already moved out in #453) |

Reasons are from each file's role and the architecture notes, not from a line-by-line review of every file.

Done in #450: `installFieldFeedback` 156 > 71 lines (#451), value types moved out of five large files with re-exports, no caller changes (#453).
Verification: `flutter analyze` no issues, `flutter test` 136 passed 2 skipped, CI green on both PRs, and the home and settings screens look identical before and after in a web build at phone width.
Not done: functions over 60 lines in screens (`build` methods) and the files above; take one at a time when a feature already touches it.
