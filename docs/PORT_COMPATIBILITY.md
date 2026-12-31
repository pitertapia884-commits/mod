# Browser-port compatibility notes

Research snapshot checked: 2026-12-31.

Target: https://tboi.online/ and its public source repository, [chiikabu/the-browsing-of-isaac](https://github.com/chiikabu/the-browsing-of-isaac).

## APIs confirmed in the inspected source

- `scripts/recomp/rgon/rgon.lua` implements `EntityPickup:GetCollectibleCycle()`. It reads the per-pickup cycle count and IDs from the pickup structure.
- `scripts/recomp/rgon/api_hooks.lua` includes the pickup hooks:
  - `MC_PRE_PICKUP_UPDATE`
  - `MC_PRE_PICKUP_RENDER`
  - `MC_POST_PICKUP_COLLISION`
  - `MC_PRE_PICKUP_RENDER` and `MC_PRE_PICKUP_COLLISION`
- `MC_POST_UPDATE` is used by the port's own REPENTOGON lab scripts and callback layer.
- The same source snapshot does **not** implement `EntityPickup:RemoveCollectibleCycle()`. The only code-search hit is its name in the REPENTOGON API-name list, not an implementation.
- The port's `IsBlind()` implementation reads sprite layer 1 and its spritesheet path. This supports using that same layer for collectible artwork.
- The base Isaac API documents writable `Entity.SubType`, `Sprite:GetLayer`, `Sprite:ReplaceSpritesheet`, `Sprite:LoadGraphics`, and `ItemConfigItem.GfxFileName`.

## Why this implementation does not use RemoveCollectibleCycle

The newer Workshop slowdown uses `GetCollectibleCycle()` and `RemoveCollectibleCycle()` to take over the cycle. The second method is absent from the inspected browser-port source.

This mod instead snapshots the list returned by `GetCollectibleCycle()` once (prepending the currently displayed subtype if it is not in that list), tracks a 150-update timer, and after normal entity updates:
1. Sets the pedestal's real `SubType` to the selected item.
2. Replaces only the collectible icon sheet on sprite layer 1 when necessary.
3. Re-applies the same subtype in `MC_PRE_PICKUP_RENDER` (including during pause) and `MC_PRE_PICKUP_COLLISION` immediately before the normal pickup handler.
4. Advances the timer only in `MC_POST_UPDATE`, which the Isaac Lua API documents as 30 times per second and not called during pause.

It does not use `Morph()`, spawn phantom pickups, reroll the pool, or rewrite price/seed/options fields.

## Important limits

This method is based on the exposed API and inspected callback order, but it has not yet been verified inside a live tboi.online run. A direct property assignment may not refresh every visual or shop-price side effect on every game build. The ZIP must be tested in the browser before calling the mod release-ready.

The controller only activates while a player in the run owns Glitched Crown. The hidden-item guard leaves the question-mark spritesheet alone so Curse of the Blind is not bypassed. The cycle controller accepts the number of cycle entries returned by the game instead of assuming exactly five, because some builds/mod combinations have reported a different list length.

## Reference API documentation

- [REPENTOGON EntityPickup](https://repentogon.com/EntityPickup.html): `GetCollectibleCycle()` and `RemoveCollectibleCycle()`.
- [Isaac Entity](https://wofsauge.github.io/IsaacDocs/rep/Entity.html): `SubType`.
- [Isaac Sprite](https://wofsauge.github.io/IsaacDocs/rep/Sprite.html): `GetLayer()`, `ReplaceSpritesheet()`, and `LoadGraphics()`.
- [ItemConfigItem](https://wofsauge.github.io/IsaacDocs/rep/ItemConfig_Item.html): `GfxFileName`.
- [ModCallbacks](https://wofsauge.github.io/IsaacDocs/rep/enums/ModCallbacks.html): pickup collision callbacks.
