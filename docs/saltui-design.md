# SaltUI-inspired design

MusicTag Studio's UI follows the visual language of
[Moriafly/SaltUI](https://github.com/Moriafly/SaltUI), a Compose Multiplatform
toolkit for the Salt Player ecosystem (Apache-2.0). This is a Flutter
translation of its tokens and component geometry, not a code port; no Compose
or Kotlin UI code is linked into the application.

## Tokens

| Token | Light | Dark |
| --- | --- | --- |
| Highlight | `#0470E6` | `#0088FF` |
| Canvas | `#F3F3F3` | `#202020` |
| Surface | `#FFFFFF` | `#2A2A2A` |
| Primary text | `#1E1715` | `#EBEEF1` |
| Secondary text | `#8C8C8C` | `#AEB5BD` |
| Hairline | `#E3E3E3` | `#3A3A3A` |

Geometry follows SaltUI's desktop shapes: 4/6/10 dp radii, 14 sp body text,
12 sp captions, 24 sp section titles, 32 dp list rows and capsule primary
buttons.

## Components

- `SaltPanel` — the shared white surface with a hairline border and a soft
  shadow. Used for the menu/toolbar, editor, table, status bar, sidebar and
  inspector.
- `SaltSectionLabel` — 12 sp secondary section headings.
- Theme-level components — capsule `FilledButton`, `OutlinedButton` and
  `TextButton`; compact menus, dialogs and inputs; branded blue focus rings.

## Workspace layout

- Menu bar + toolbar in one surface.
- Permanent left tag form (396 px) with artwork and grouped fields.
- Dense, sortable, configurable table with 34 px rows.
- Filter and status bars pinned at the bottom.
- The first track is selected automatically after opening a folder, matching
  the reference editor's immediate-edit workflow.

## Verification

- `flutter analyze` clean.
- `flutter test` 47 passed.
- Windows release built and launched.
- Real Flutter render captured at
  `docs/screenshots/windows-saltui.png`.

## Notes

- SaltUI's desktop tray uses `subBackground` at 3% white in dark mode; the app
  uses the same low-contrast surface hierarchy.
- Windows Impeller does not support Flutter's compressed screenshots; the
  checked-in capture was produced through the inspector screenshot RPC.
