# Frosted-glass design system

MusicTag Studio uses a "liquid glass" workspace rather than stock Material 3
cards. Material widgets still provide behavior, semantics and accessibility;
the visual layer lives in `apps/flutter_app/lib/app/glass.dart` and
`apps/flutter_app/lib/app/theme.dart`.

## Layers

1. **Ambient background** (`GlassBackdrop`)
   - Three-stop gradient (light: lavender -> blush -> sky; dark: navy -> violet).
   - Three large, low-opacity radial blobs, each wrapped in an `ImageFiltered`
     blur. They are static, so this costs one offscreen layer per blob and no
     per-frame shader work.
2. **Glass panels** (`GlassPanel`)
   - Translucent fill, a white hairline stroke, a soft inner top-left highlight
     and a long, low-opacity shadow.
   - Used for the workspace menu/toolbar, editor column, table, status bar,
     desktop sidebar and inspector.
3. **Type and controls**
   - Material text theme with a violet seed; translucent inputs and menus from
     `AppTheme`.
   - Rounded 22-28 px corners, but tighter than a stock Material dashboard so
     dense table work stays efficient.

## Why backend blur is opt-in

The original `GlassPanel` used a real `BackdropFilter` on every panel. On
Windows, Flutter's Impeller backend rendered the entire client area white at
runtime whenever offscreen MSAA was unavailable (see
[flutter/flutter#192918](https://github.com/flutter/flutter/issues/192918)).
The widget tree was alive and the window was visible, but the GPU surface was
blank.

`GLASS_BLUR` therefore defaults to `false`:

```powershell
# Default: layered gradients, reliable on every backend
flutter build windows --release

# Optional: live backdrop blur (macOS/mobile and future Impeller builds)
flutter build windows --release --dart-define=GLASS_BLUR=true
```

With the flag off, `GlassPanel` still paints its translucent gradient, border,
highlight and shadow directly. The screenshot in
`docs/screenshots/windows-glass.png` is a real `PrintWindow` capture of the
release exe with the default build.

## Guardrails

- Minimum contrast: body text uses `onSurface`, secondary text
  `onSurfaceVariant`; no text is painted directly on a raw gradient without a
  panel.
- Tests run with the default (no backend blur) configuration, so CI does not
  depend on a particular GPU path.
- New surfaces should reuse `GlassBackdrop` + `GlassPanel` instead of adding
  opaque `Container(color: surface)` layers.

## Known limitations

- Windows release uses the gradient fallback rather than true backdrop blur.
- Light theme is intentionally airy; the dark theme has the stronger glass
  contrast.
- Dialog surfaces use the translucent `DialogTheme`; they do not yet embed the
  full panel border/highlight treatment.
