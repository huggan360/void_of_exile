# Project style

Do not use middle-dot separators (U+00B7) or round-bullet glyphs (U+2022) in this project. The user explicitly forbids them. Use spacing, plain wording, or hyphens instead, including in UI labels, tooltips, previews, and documentation.

The interface uses borderless graphite glass with the same surface opacity and strong blur across cards and buttons. Hovered, focused and selected buttons use a full lime fill, with angled action/tab shapes. No gray card/button outlines and no subtitle under the game title. U/settings use a restrained abstract background with three white, gray and green fields, without a tree painting or texture. Use UIStyle, Rajdhani body text and Barlow Condensed Bold Italic headings. Legacy Points keep their own gold/violet artwork rather than inheriting lime. Keep item/character artwork faithful to the voxel game. Branding uses a simplified silver/lime V/tree emblem; silver XP root artwork keeps its detail with lime accents instead of purple. Do not reintroduce stone/ivy button textures or Bree Serif UI.

Angled and straight buttons share the same corner radius. Shared horizontal action rows remain angled in every state. Account and character selector cards are exceptions: keep them rectangular, use subtle gray hover fills and a lime outline while pressed/open. Singleplayer has no default highlight. The account switcher uses the angular button font and no account-level/switch-account subtitle. The title footer shows the game version and actual build ID.

Mana remains yellow and resource bars use the original voxel heart/star icons. Ability buttons beside HP/MP stay rectangular in every state. Account-level badges are rounded diamonds, lime when unlocked and gray when locked; the account selector uses the unlocked lime badge. The minimap rim is a narrow gray glass band with the shared surface opacity and blur.

Dots use the same angular typography and icon-first layout as Legacy Points. Use the scalable faceted green token in `assets/ui/tactical/dots.svg` for the HUD, prices and gain flights, including shops, forge, fleet and pet menus; do not restore the 8 x 8 blob.

The blessing menu uses a stationary shader-drawn glass orb with a lime crystal and silver cradle. Keep its modifier cards simple and readable; do not restore the magnified pixel crystal, floating motion or pulsing orbit.

# Releases

Never publish, tag or deploy unless asked. When asked, follow `docs/RELEASING.md`: prod is built from committed `main` with `tools/release/publish.sh`.
