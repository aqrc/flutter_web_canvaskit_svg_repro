# Uncaught `CanvasKitError` from `useHtmlRenderObject()` on Flutter web / CanvasKit when WebGL surface creation fails

> Minimal reproducible example. `flutter run -d chrome` (or any browser), tap
> **Open Intro** — the first `SvgPicture` build crashes its subtree with
> `CanvasKitError: Failed to create CPU-based surface: ...`.

## Summary

`vector_graphics`' `useHtmlRenderObject()` probes renderer capabilities with
`picture.toImageSync(1, 1)` and catches `UnsupportedError`, `StateError`, and
`NoSuchMethodError`. When WebGL surface creation fails and the engine's
CPU-surface fallback (`Surface._makeSoftwareCanvasSurface`) also fails, the
engine throws `CanvasKitError` — which is none of the caught types, so it
escapes and crashes the `VectorGraphic` widget build. Because
`_cachedUseHtmlRenderObject` is only cached on success, every subsequent SVG
build repeats the crash.

In production ([details below](#production-telemetry)) this happens
organically on Safari/WebKit. This MRE simulates the same engine state
deterministically so it reproduces in any browser — see
[Simulation fidelity](#simulation-fidelity).

## Steps to reproduce

1. `flutter pub get`
2. `flutter run -d chrome` (any browser/mode works; the trigger is simulated
   in [`web/index.html`](web/index.html))
3. On the Splash screen tap **Open Intro**.

The Splash screen (PNG background) renders normally — the display surface is
unaffected. The crash happens when the Intro screen builds its first
`SvgPicture`.

## Expected behavior

Same as the `StateError` / `NoSuchMethodError` cases fixed in 1.2.1
(https://github.com/flutter/packages/pull/11685): the probe treats the failure
as "raster path unavailable" and falls back to the HTML compatibility render
object.

## Actual behavior

The Intro screen's SVG subtree is replaced by the error widget; the console
shows the exception repeating on every rebuild:

```
══╡ EXCEPTION CAUGHT BY WIDGETS LIBRARY ╞═══════════════════════════════════════════════════════════
The following CanvasKitError was thrown building VectorGraphic(dirty, dependencies: [Directionality,
_LocalizationsScope-[GlobalKey#ddb88]], state: _VectorGraphicWidgetState#8d3d3):
Failed to create CPU-based surface: Canvas with id [object OffscreenCanvas] was not found.

The relevant error-causing widget was:
  VectorGraphic
  VectorGraphic:file:///.../vector_graphics-1.2.2/lib/src/vector_graphics.dart:76:24

When the exception was thrown, this was the stack:
lib/_engine/engine/canvaskit/surface.dart 474:7                  [_makeSoftwareCanvasSurface]
lib/_engine/engine/canvaskit/surface.dart 448:16                 [_createNewSurface]
lib/_engine/engine/canvaskit/surface.dart 278:23                 createOrUpdateSurface
lib/_engine/engine/canvaskit/picture.dart 94:40                  toImageSync
package:vector_graphics/src/render_object_selection.dart 28:20   useHtmlRenderObject
package:vector_graphics/src/vector_graphics.dart 458:40          get _webRenderObject
package:vector_graphics/src/vector_graphics.dart 487:11          build
...
════════════════════════════════════════════════════════════════════════════════════════════════════
Another exception was thrown: CanvasKitError: Failed to create CPU-based surface: Canvas with id [object OffscreenCanvas] was not found.
Another exception was thrown: CanvasKitError: Failed to create CPU-based surface: Canvas with id [object OffscreenCanvas] was not found.
```

(In this MRE run in Chrome the engine uses an `OffscreenCanvas`, hence
`[object OffscreenCanvas]`; on production Safari the same code path reports
`[object HTMLCanvasElement]`.)

## Simulation fidelity

The production trigger — WebGL surface creation failing at the moment the
probe runs, on Safari — is environmental and cannot be reproduced on demand.
The script in [`web/index.html`](web/index.html) recreates the exact engine
state observed in production telemetry, with both branches verified against
the engine source (`lib/_engine/engine/canvaskit/surface.dart`, Flutter
3.38.5):

1. **WebGL surface creation fails for the picture-rasterization surface
   only.** `MakeOnScreenGLSurface` returns `null` for the 1×1 probe surface;
   the display surface keeps working. This matches production sessions, where
   the app had rendered and navigated several routes before the crash, and
   enters the engine fallback via `_createNewSurface`'s
   `'Failed to initialize WebGL surface'` branch (one of its three
   WebGL-failure triggers; telemetry cannot distinguish which one fires in
   production).
2. **The CPU fallback also fails.** `MakeSWCanvasSurface` /
   `MakeOffscreenSWCanvasSurface` throw
   `"Canvas with id <canvas> was not found"` — verbatim what CanvasKit's
   `MakeSWCanvasSurface` throws on production Safari when its
   `instanceof HTMLCanvasElement` check fails for the engine's own canvas
   element (which nevertheless stringifies as `[object HTMLCanvasElement]`).

The engine then wraps the failure into
`CanvasKitError('Failed to create CPU-based surface: ...')` in
`_makeSoftwareCanvasSurface` and it propagates into `vector_graphics`
unmodified — from `toImageSync` onward, everything is the real engine and the
real package code.

## Production telemetry

Since 2026-04-20: **~1,130 events, ~110 users**, essentially all on
Safari/WebKit (Mobile Safari 16.6–26.5, Mobile Safari WKWebView, desktop
Safari; a single Firefox event out of >1,000). Flutter web app (CanvasKit
renderer, dart2js release build) embedded in an iframe on a partner page.
Production stack (release build, Sentry):

```
CanvasKitError: Failed to create CPU-based surface: Canvas with id [object HTMLCanvasElement] was not found.

org-dartlang-sdk:///lib/_engine/engine/canvaskit/surface.dart:474  Surface._makeSoftwareCanvasSurface
org-dartlang-sdk:///lib/_engine/engine/canvaskit/surface.dart:278  Surface.createOrUpdateSurface
org-dartlang-sdk:///lib/_engine/engine/canvaskit/picture.dart:94   CkPicture.toImageSync
vector_graphics-1.1.19/lib/src/render_object_selection.dart:28     useHtmlRenderObject
vector_graphics-1.1.19/lib/src/vector_graphics.dart:464            _VectorGraphicWidgetState.build
```

## Suggested fix

Mirror https://github.com/flutter/packages/pull/11685. `CanvasKitError` is
declared in `dart:_engine` and cannot be imported by package code, but its
`toString()` is the string literal `'CanvasKitError: $message'`, which
survives dart2js minification:

```dart
} on Error catch (error) {
  // `CanvasKitError` lives in `dart:_engine` and cannot be imported here.
  // Thrown on Safari when WebGL surface creation fails and the engine's
  // CPU-surface fallback also fails.
  if (!error.toString().startsWith('CanvasKitError:')) {
    rethrow;
  }
  _cachedUseHtmlRenderObject = true;
}
```

## Environment

- Flutter 3.38.5 (stable, f6ff1529fd) • Dart 3.10.4
- vector_graphics 1.2.2 (latest; also observed on 1.1.19 in production) via
  flutter_svg 2.2.3
- Reproduces in any browser with the simulation; occurs organically on
  Safari/WebKit in production
