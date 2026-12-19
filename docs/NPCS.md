# Trading folk and the busier summit (NPC update)

New people who trade with you, more stalls in towns, a market on the Mother Tree's summit with
its own travel beacon, and traders down in the Rootwell. Every trader opens the same panel
(`TradePanel`): rows of what you give on the left (green when you carry enough, red when not),
what you get on the right, and a Trade button. What you can make right now is listed first.

## The traders (`Exchanges.NPCS`)

| Who | Where | Trades |
| --- | --- | --- |
| Hunter Vael | the capital's market, the summit | Six bounties that change every hour (UTC). Combinations of hides, bones, essences, boss essences, pet feasts and raid materials for Dots, boss essences, a G6/G7 weapon, Hoard Keys, a pet egg, a legendary (8 of one boss essence) and now and then a divine piece. |
| Butcher Grete | every town's market, the summit | 8 lesser essences of any family for 180 Dots; 4 hides and 2 bones for 6 beast essence. |
| The Distiller | the Rootwell | 12 lesser essences for 1 boss essence of the same family (which boss turns with the hour). |
| Keymaster Odila | the Rootwell | A Hoard Key for 2,400 Dots, three for 6,400, one for 4 of the hour's boss essence, or for 24 lesser essence, 2 ancient fragments and 300 Dots. |
| Old Hesk | the Rootwell | Raid materials three for one into the next place's (silk to wood to steel to bone dust to shards), or two of any for 140 Dots. |

The Hunter's board is rolled from the hour by both the game server and the client (the
account service's clock on clients), so every server shows the same six. A trade sent in the
last seconds of an hour still goes through. `TradeServer` checks that you stand by that kind
of trader (`NpcPlaces.near`: the summit, the Rootwell or a town stall), that you carry everything
(lent items and infused gear don't count), that you can afford the Dots and that the backpack has
room. Dots go through `EconomyServer.spend` and `award`.

## Places (`NpcPlaces`)

- **The summit**: seven market stalls on the side away from the temple, facing the tree: the
  Hunter, the Butcher, the Pet Store, the Wizard, the Alchemist, Curios of the Void and the Silver
  Spire. **The Mother Tree beacon** stands beside them (`IslandWorld.beacon_spots` appends it to the
  baked ones), so you can travel there from the map like to any beacon.
- **The Rootwell** (the deep): the Keymaster, the Distiller and Old Hesk stand round the hub,
  between its arms, inside the ring of furniture.
- **Towns**: the capital's market adds the Hunter and the Butcher; every town adds the Butcher
  (`VillageFeature.MARKET_SHOPS`; a stall is left out where the plaza has no room).

Clients build the summit and Rootwell folk once you come within 320 m of the mountain's middle
(`NpcPlaces.Builder`). The keepers are `ShopKeeper`s: a Shops id opens the shop panel, an
Exchanges id the trade panel.

## Pets

The Pet Store also sells Pet Treats (190 Dots) and Pet Feasts (1,450 Dots), dearer than cooking
them, so cooking stays worth it (account service `SHOPS.pets` and `SHOP_FIXED`; needs the account
service deployed). Pet food shows its feed power: "Feed power: 15 bites (150 pet XP)".

## Checks

`godot --headless --path . res://tools/npcs/check_npcs.tscn` (every row's items exist, six
bounties that change by the hour, the places resolve, feed power shown).
