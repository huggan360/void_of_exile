# Tactical interface

The interface uses borderless graphite glass (`#34393b`) at a shared 0.68 surface
opacity, a slightly lighter control face, lime (`#c6f566`), off-white text and
muted secondary text. All translucent cards/buttons have strong screen blur.
Coral health, yellow magic and gold/violet Legacy Points retain their own
meaning. Item grades and character artwork keep their established identities.

Rajdhani Medium is the body face, Rajdhani SemiBold adds emphasis, and Barlow
Condensed Bold Italic supplies angular headings. Their OFL licenses are in
`fonts/`. Original inspiration was the rhythm and lime/charcoal palette of
[Rob Run](https://robrun.com/en) and the user's desktop character-screen reference.
No website artwork or proprietary fonts were copied.

`UIStyle` draws shared panels, buttons, fields, slots, tabs, toggles, sliders,
scrollbars and progress bars using geometry. Gray cards and buttons have zero
border width. Hover, keyboard focus and selection fill the entire action in
lime, with dark readable text and a short animated shear. Shared horizontal
button rows keep the same tilted silhouette in every state, including disabled
buttons. Angled and straight buttons share the same 5 px corner radius. Title
navigation highlights only the hovered/focused action, with no default green
Singleplayer action. Account and character selectors stay rectangular, lighten
on hover and show a green outline while pressed/open. Hit targets and font sizes
remain stable.

The title keeps its left navigation and right live character roster. Its
simplified silver/lime V/tree emblem has no subtitle. U and options use a quiet
abstract background of three broad white, gray and green fields, without a tree
painting or surface texture. Scoped backbuffer copies let glass sample the
actual current background instead of a previous screen.

The account switcher shows its level badge and username in the angular button
font, with no account-level/switch-account subtitle. The title footer displays
`Net.VERSION` and the actual build revision. Source runs include a dev suffix;
the export plugin embeds `build_info.json` so exported games retain their build
identity without needing Git installed. Modified checkouts are marked as such.

Account XP and the character level medallion use authored silver root/crystal
art with lime crystals and filaments around live progress and numbers. Health/magic rails share a rounded fill
silhouette, have no enclosing frame and use the original voxel heart/star icons. Boss
health uses the same rail shader with live phases/objectives and a frameless
model portrait. Ability buttons beside these bars stay rectangular in every
state. The minimap has a narrow gray rim with the shared surface opacity and
strong screen blur, slightly wider than the earlier hairline edge.
Legacy Points use a dedicated scalable gold/violet symbol.

The crystal blessing menu uses a stationary, resolution-independent glass orb
with a faceted lime core and silver cradle (`shaders/blessing_orb.gdshader`).
It replaces the enlarged pixel crystal, floating motion and pulsing orbit.
Sacrifice/Receive modifiers sit on rounded graphite glass with clear signed
values; the refresh countdown sits beneath the orb. Current blessing modifiers
wrap instead of overflowing. Claim, replace, remove and shrine interactions
retain their existing behavior.

Dots use a matching scalable, gold-rimmed green gemstone token rather than an
8 x 8 blob. The HUD uses the same 28 px angular numerals, 34 px artwork and
icon-first layout as Legacy Points. The shared price display applies that font
and icon-first order to shops, forge values, fleet purchases and pet menus;
sale prices retain their green emphasis. Existing gain flights use the new art.

Account-level diamonds have rounded corners and full lime fills for unlocked
levels, gray fills for locked levels, and clear angular numerals. The account
selector uses the same unlocked lime badge. The embedded full map forwards
wheel and rebound zoom actions through the HUD's modal input path, so opening
the map with M does not swallow zoom input.

The social hub has persistent Friends, Requests and Party navigation. Friend
filtering is local and case-insensitive, online friends sort first, and global
player lookup runs only on explicit submission. Polling preserves text focus,
drafts and scrolling; stale lookup responses cannot replace a newer query.
Actions expose disabled reasons, leader permissions and confirmation for removal,
leaving and leadership transfer. The existing account/server APIs remain authoritative.

Party invitations also appear as Join/Decline cards in the top-left toast stack.
Account and same-server invitations are deduplicated by inviter. Accepted,
withdrawn and expired invitations disappear as their source state updates.
Pending actions disable duplicate clicks and failed joins remain retryable.
Ordinary toast bursts never evict invitation cards or pinned notices.

Four original UI cues are generated by `tools/build_tactical_ui_sounds.py`.
They use the existing UI bus and honor the UI-sounds preference, volume controls
and cooldowns. Hover cues also apply to keyboard focus. No external sound samples
are needed for these four cues.

See `PORTAL_TRANSITIONS.md` for the simplified loading flow. The original bow,
wand and trident loops are preserved.

## Review

`tools/review_tactical_ui.tscn` renders the real title, five settings tabs,
character creation, HUD, dossier, Legacy tree, shop, conversation and loader.
It uses an in-memory roster and should run with an isolated data directory:

```sh
XDG_DATA_HOME=/tmp/void-ui-review /path/to/godot --path . \
  res://tools/review_tactical_ui.tscn -- --out=/tmp/void-ui-shots
```

Optional `--size=1280,720 --scale=large` exercises a smaller desktop window.
Functional checks are `test_options.tscn`, `test_account_ui.tscn`,
`test_hud_skin.tscn`, `test_dialogue_ui.tscn`, `test_social_panel.tscn`, and `test_portal_transition.tscn`
in `tools/`. Run them with isolated `XDG_DATA_HOME` as well.

The social test uses an in-memory service and captured party actions. Add
`-- --preview=/tmp/social-shots` with a renderer to capture the three hub pages.

Background generation prompts are in `assets/ui/tactical/PROVENANCE.md`.
The current simplified silver/lime emblem/icon and green XP-art prompts are in
`assets/ui/tactical/LIME_ASSETS.md`. Project and Windows export settings use
`void_lime_icon`; prior branding variants and prompts are retained in
`assets/ui/tactical/REFINEMENT_ASSETS.md`.

## Validation of this remake

The six UI/transition fixtures above pass 242 checks in total. The social checks
cover focus preservation, stale search responses, invitation permissions,
confirmation behavior, whisper routing, toast deduplication, join/decline and
expiry. Renderer reviews include 1600 x 900 and 1280 x 720 with large UI scaling,
plus the real in-world inventory and stats panels. The review scene exits without
script or renderer errors.

Broader integration fixtures also ran. The audio fixture loads all four new cues
and passes UI mute/routing checks, but reports four shield-audio assertions. The
forge/drag/seating fixture passes its drag/forge assertions and reports one throne
robe-height assertion. Those combat/pose assertions are outside this UI change.
The options headless fixture also emits resource-cleanup diagnostics at shutdown
despite passing its functional checks.
