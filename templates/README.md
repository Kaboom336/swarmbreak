# Template kits for sale

Two products built from Swarm Break's kit modules (`../kit/src`), packaged to sell.

| Product | Contents | Price |
| --- | --- | --- |
| Wave Survival Starter Kit | Full playable wave game: waves, bosses, saving, shop + Robux, daily rewards, HUD, one Config file | $12.99 Creator Store, $14.99 Payhip |
| Safe Player Data + Daily Rewards | Two server modules, example setup, claim button | $4.99 |

Build everything (checks, models, place, zips, thumbnails): `./build.sh dist`

## Where to sell (researched 2026-12-10)

| Store | Fee | Payout | Notes |
| --- | --- | --- | --- |
| **Roblox Creator Store** (paid Models) | None from Roblox. Only taxes and card processing | Monthly to your bank via Stripe, after a 30-day hold | Models $2.99-$49.99. Needs 18+ (or parent), ID verification, 2-Step Verification, Stripe. Biggest audience: every dev searching the Toolbox. Bans obfuscation, `require(assetId)`, `loadstring`. **Start here.** |
| **Payhip** | 5% + Stripe/PayPal (~2.9% + 30¢) | Straight to your Stripe/PayPal | Free plan. Other sellers list Roblox templates here for $6-$199. Good for the .rbxl and for a link in your TikTok bio and Discord |
| BuiltByBit | 9.9% | PayPal or bank in ~3 days | Must disclose AI use, and **significant AI-generated content in files is banned**. These kits were built with heavy AI help, so skip for now |
| Gumroad | 10% + 50¢ + processing (30% via Discover) | Weekly | Costs more than Payhip for the same thing |

Price check: a wave shooter template on Payhip sells for $5.99, a "Lucky Block Wave Survival"
.rbxl for $29.99, a tsunami survival sim for $39.99. Single daily reward systems go for $1 and up.
$12.99 undercuts the bigger kits while the shop has no ratings.

Sources: [Sell on the Creator Store](https://create.roblox.com/docs/production/sell-on-creator-store),
[Creator Store](https://create.roblox.com/docs/production/publishing/creator-store),
[BuiltByBit on Roblox](https://builtbybit.com/threads/roblox-is-here.718686/),
[BuiltByBit AI disclosure](https://builtbybit.com/threads/ai-content-disclosure-improved-buyer-protection-platform-fee-correction.740329/),
[Payhip pricing](https://checkoutpage.com/blog/payhip-pricing),
[Gumroad fees](https://checkoutpage.com/blog/gumroad-fees),
[Payhip wave template](https://payhip.com/b/9Lxag), [Lucky Block Wave Survival](https://payhip.com/b/frVs1),
[Tsunami sim](https://payhip.com/b/zRiJF).

## Launch checklist (Zion)

1. **Test in Studio (30 min).** Open `WaveSurvivalKit.rbxl`, press Play: wave 1 starts, kills pay
   coins, the Shop buys the Speed Coil, Daily claims. Then open an empty Baseplate, right-click
   Workspace > Insert from File > `WaveSurvivalKit.rbxm`, press Play: same result. Then the same
   for `SafeDataDailyRewards.rbxm` using its README. Tell Claude about any red error in Output.
2. **Capture media** with `listings/shot-list.md`.
3. **Creator Store seller setup:** Roblox ID verification, 2-Step Verification, then the seller
   onboarding (Stripe) from Creator Hub.
4. **Upload each model:** in Studio, insert the .rbxm, right-click the model > Save to Roblox.
   Then Creator Dashboard > Development Items > Models > the model > Configure: paste the
   name and description from `listings/`, add thumbnails, turn on Distribute on Creator Store,
   set the price.
5. **Payhip:** free account, connect Stripe or PayPal, add a digital product, upload the zip,
   paste the copy.
6. **Promote:** post the 30s video on TikTok with the Payhip link in bio, and in Roblox dev
   Discords' showcase/marketplace channels (read each server's rules first).

## Next product

The monetization upgrade module (smart coin-pack prompt, starter pack, onboarding) being built on
branch `monetization-kit` would make a strong third product or a "Pro" bundle with the wave kit.
