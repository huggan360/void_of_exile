# Moderation: suspensions, live edits, gifts, reports, alerts and the chat log

The website's admin panel (void_of_exile_account `site/`, `/admin`, developer accounts only) talks to the
account service (`server/admin_store.py`). Game servers take part through the heartbeat they already send
every few seconds (`NetServer._heartbeat`, `ModerationServer`):

| Heartbeat | Carries |
| --- | --- |
| out: `chat` | say, tell and party lines since the last beat (`SocialServer` calls `moderation.log_chat`) |
| out: `done` | `[{id, ok, result}]` for commands carried out |
| in: `commands` | `kick` (a suspension or a developer's disconnect), `slot` (put an item in a gear, quick or backpack slot, only if it still holds what the developer saw), `dots`, `message` |
| in: `gifts` | `{account id: [gift]}` for the accounts playing here |

## Players

- **Suspended** accounts can't log in (game, launcher or website). The account service's message says until
  when, why, and to contact the developers. A suspension disconnects the player at once (`kick` command);
  `Main` sends a player refused mid-game back to the menu with the reason (`_return_offline`).
- **Gifts** pop up (`GiftDialog`) when they arrive or at the next login; Claim puts the items in the backpack
  and the Dots on the account in one save (`/server/gift/claim`, all or nothing), Later keeps it.
- **Reports**: `/report [name]` in chat or **Report a Player** in the Esc menu opens `ReportDialog` (who, one
  of seven categories, what happened). `ModerationServer.report` sends it to `/server/report`, which keeps the
  last day's chat of both players with it.
- Developer messages show as a toast and a chat line.

- **Alerts** the developers post on the website (`/admin/notices`, account service `notice_store.py`) show as
  cards at the top right of the HUD, left of the gear column (`GameAlerts`, asks `GET /public/notices?for=game`
  once a minute through `Account.api`). Blue (information) and yellow (warning) close with the x, remembered
  in `user://notices.cfg` by id and edit; red (critical) stays until the developers end it. News posts only show
  in the launcher. Look: `tools/dev/alerts_preview.tscn -- --out=<png>`.

Edits on characters playing on player-run servers (Singleplayer, hosted) are refused; they apply when the
player is offline. The Chambers are only edited while the account is offline.

Client events (`Net.c_social`): `["gift", gift]`, `["gift_done", id, ok, text]`, `["report_done", ok, text]`,
`["dev_message", from, text]`. Actions: `report` `[name, category, reason]`, `gift` `[gift id]`.

## Test

`~/tmp/voidweb/moderation_test.sh` (local account service on :18095, a dedicated server, p2 playing with
`--moderation-test=<dir>` on a private virtual display, p3 as developer): gift claim, report, chat log, live
slot edit, suspension. Stills of both dialogs land in the output dir.
