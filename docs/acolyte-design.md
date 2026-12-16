# Veliron's Outpost: the acolyte line (design)

Status: **built** (decisions in §9 confirmed with the user). Tested by tests/military_bot.gd.
Scope: a recruitable unit, the **Acolyte**, with holy damage, three specialisations (the
**Inquisitor**, the **High Priest** and the **Death Priest**), unlocked at a site, the **Ruined chapel**.
Numbers live in `data/military/` (`acolyte.tres`, `inquisitor.tres`, `high_priest.tres`,
`death_priest.tres`),
`data/enemies/<id>.tres` (`resist`), `data/unlock_sites/chapel.tres` and `data/attacks/`, never here. General unit rules (levels,
HP, downing, barracks, specialising): docs/military-design.md.

## 1. Summary

- **Acolyte:** a ranged unit for towers and barracks, a thin golden beam from above that lands
  instantly as **holy** damage. It is meant as the answer to the undead (skeleton, necromancer,
  vampire) that other damage handles badly, not as a better archer: HP like the archer's,
  damage a little lower, and a much shorter field range, so on a sortie it must stand close to
  what it fights. On a tower it uses the tower's range like everyone.
- **Look:** robed, hands folded in prayer, with a soft pulsing light behind it everywhere it is
  shown; it raises its arms and the light flares when it casts. The look is what tells the
  player "this one is holy" at a glance.
- **Unlock:** the **Ruined chapel**, an unlock site like the stone circle and the mage's tower,
  so the acolyte is a find on the map, not a purchase.
- **Specialisations** from level 3:
  - **Inquisitor:** holy melee that hunts witches first, then the unholy. Barracks or training
    grounds only, never towers (a melee unit on a tower would have nothing to do).
  - **High Priest:** support. An aura makes everyone around it hit harder, slows necromancers'
    raising and speeds up reviving on benches. A weak counter-strike is all the melee it has.
  - **Death Priest:** the line's dark mirror. A ray that stays on one enemy and grows, against
    everything that is *not* unholy: a boss killer that swarms and the undead leave helpless.

## 2. Tech tree

```
Acolyte ────────────┬──────►  Inquisitor   (holy melee, hunts witches and the unholy; barracks only)
  (ranged, holy)    ├──────►  High Priest  (aura: allies deal more damage; necromancers raise slower)
                    └──────►  Death Priest (one growing ray of death damage; can't hurt the unholy)
```

## 3. Holy damage factors (`resist.holy` in `data/enemies/`)

The factors are data on each enemy, not here. The reasoning:

- The unholy (skeleton, ghoul, necromancer, vampire) take more holy damage, the necromancer and
  vampire most: they are the enemies the line exists for. The goblin-like kinds (goblin, orc,
  thief, gargoyle) take a little less, so an acolyte is not simply the best unit against a
  plain wave. Animals and the rest are neutral.
- Anything a necromancer raises takes an extra multiplier on top of its kind's (`raised_holy`):
  holy power undoes what the necromancer did.
- **Unholy:** the flag `"unholy": true` marks the kinds the Inquisitor hunts. Everything a
  necromancer raises counts as unholy too. The Inquisitor's targeting and the Death Priest's
  tithe (§8) use the flag; a future undead kind needs it set and `death` at 0 in its `resist`
  (military_bot checks that the two agree).
- **"Not unholy" has no name of its own.** It isn't "living": slimes, gargoyles and the Dread
  Legion are not unholy, whatever the story says about their lives.

## 4. Acolyte

- **Stats** are the archer's shape with damage a little lower, so level 3 acolyte vs archer is a
  trade: holy damage and the aura-friendly line vs raw DPS.
- **The beam** (`data/attacks/holy_beam.tres`: no projectile, a `burst`): the hit lands at once, the
  effect only dresses it (golden beam from high above, flash on the ground). It is replicated
  like every burst.
- **Light and prayer:** the spec's `"glow"` puts the light behind the figure wherever it is
  shown (tower, field, bench, training grounds); `"cast_art"` is the raised-arms frame shown
  for a moment at each attack.

## 5. Inquisitor

- **Attack:** "smite", a melee strike with holy damage and a flash of holy light on the target.
  Level 1 is at least as strong as a level 3 acolyte, level 10 above the acolyte's: the
  specialisation rules, docs/military-design.md §3.
- **Fighting:** on a barracks sortie it fights like the shield bearer: closes in and strikes.
  Like every ground melee unit it can't go for flyers; it only counter-strikes them.
- **Choosing a target (`"hunt"` in its spec):** each enemy within the barracks' reach gets an
  **effective distance**: real distance minus a bonus; the lowest wins. Witches get the biggest
  bonus (they hurt from afar and are frail: kill them first), the unholy a smaller one, all
  others none. Each bonus applies only within a cap, beyond which the enemy counts like any
  other, so the Inquisitor doesn't run across the field after a far-off witch.
  Example of the effect: a witch somewhat farther away beats a nearer goblin; a witch beyond
  the cap counts at its real distance, like a goblin.
- **Leaving a fight:** it breaks off its current fight (any target, also a prioritised one)
  only when another enemy is at least `hunt_switch` better in effective distance. That stops
  it flip-flopping between two enemies.
- **Posts:** no towers. An acolyte that turns into an Inquisitor on a tower (or on its way to
  one) leaves it and walks back into the reserve (`Army.upgrade` withdraws it instead of
  refusing the upgrade). In barracks or on the training grounds it stays.

## 6. High Priest

- **Role:** `"support"`, no attack of its own. When an enemy hits it in melee and its blow is
  ready, it strikes back once. Only its HP counts for the specialisation rules.
- **The aura** (`aura`: a fraction of damage added):
  - **Applies to every blow:** the hero's sword and elementals' blows take it too, not only units' attacks (`Combat.attack`).
  - **Where it works:** on a tower always, as far as the tower reaches (so tower upgrades widen
    it); in barracks within its own range, from the yard's middle while it sits on its bench
    and from where it stands on a sortie; not on the training grounds and not while walking.
    A witch's spell doesn't stop it (bewitching only stops attacks and summons).
  - **Who gets it:** every allied unit of any village but a Death Priest (§8): soldiers in the field, tower units (their
    attacks), the hero and summons. Barracks and a priest's tower are where the player puts
    their damage dealers, so the aura rewards clustering around it.
  - **No stacking:** each unit takes the strongest aura it stands in. It changes neither range
    nor heals, only damage dealt.
  - **The halo:** a buffed unit shows a tiny, still holy circle over its head so the player can
    see who is covered.
  - **Reviving** (`revive`, `Combat.revive_rate`): units downed on a bench of a barracks within
    an aura (the nearest point of its yard in reach) return faster; the strongest counts, any
    village's barracks; a Death Priest gains nothing (§8). They come back as always, on their bench with full HP. A downed sitter's
    clock is golden with a pale rim while an aura speeds it up.
  - **Necromancers:** raising takes longer (`necro_slow`) when the necromancer or the corpse is
    inside an aura. The spell still works: it slows, never shuts the necromancer off.
  - **Invisible enemies:** a ghost (docs/enemies-design.md §10.13) inside an aura
    (`Combat.in_holy_aura`, on a tower, a bench or a sortie) is revealed: solid and targetable.
    Detection is the priest's second answer to the undead, next to holy damage.

## 7. Ruined chapel (unlock site)

- **Data:** `data/unlock_sites/chapel.tres` (wave, distance, visit time, what it unlocks);
  the acolyte is `locked` (`data/military/acolyte.tres`). It sits farther out than the other sites and awakens later,
  because the acolyte is a late counter to late enemies.
- **Look** (art `chapel_ruin` / `chapel_awake`): a small stone chapel with a broken roof, a bell
  in a little open bell-cote, ivy and rubble. Awake, a shaft of golden light falls through the
  broken roof and motes drift up.
- Everything else works as for the other sites: rumour, found message, Explore mode goes there
  first, unlocked for every village, a library entry under Places.

## 8. Death Priest

- **Role:** ranged, towers and barracks, one enemy at a time. Every other attacker does the same
  damage all the time; he starts as the weakest of them and becomes the strongest if the enemy
  stays. So he wants bosses, slow enemies and anything held at a gate or by soldiers, and he is
  a poor answer to a wave of small ones.
- **The Death Ray** (`DeathRayBehavior`, numbers in `DeathPriestData`): a steady beam that hits
  every `tick_time`. While it stays on the same enemy (**the focus**) it climbs one step every
  `step_time`, up to a cap. The climb is a curve (`ray_curve`) between the pure square and the
  straight line, so the late steps bring the most. It was set against the crossbowman, the
  hardest hitter: he starts far below it, passes its damage per second about midway and ends
  well above it. In *total* damage he should only break even about when a walking enemy leaves
  the range of a fully upgraded wall tower, so he wins on whatever is slower or held up.
- **Damage** is *death*, a category of its own: all the unholy take none, everyone else takes it
  in full. Because it is an ordinary immunity, the usual rule keeps him and his barracks from
  going for what he can't hurt (docs/enemies-design.md §3). A necromancer isn't held by him
  either: he is no threat to it (`MilitaryUnit.can_hurt`).
- **The focus never moves to a better target.** It ends when the enemy dies, leaves his range,
  dives or fades, or loses its mount (else the rider would burn at the mount's full ray), when a
  witch bewitches him, or when an octopus's arm grabs him (he turns on the arm). Every end costs
  the same: all steps, then his cooldown. One rule, so the player can predict it.
- **Better targeting:** strongest first (current HP, the same rule as the crossbowman's). Since
  the focus holds, it only matters when he picks.
- **Attack speed** (war cry, Faster attacks, the Old kings' banner, hunger, a siren) changes only
  his cooldown, neither the ray nor its climb. *More damage* raises the ray.
- **The tithe:** on the last part of the steps (`tithe_steps`) a share of the HP the ray really
  takes goes to the unholy around its *target*, split evenly. A healthy one's part is lost, and
  none goes over its max. Raised enemies are fed too and so last longer. It is the price of the
  strong end of the ray: the player has to think about what stands beside the target.
- **His own healing:** hurt, he gets back a small share of the HP the ray takes (`self_heal`),
  at every step. It is capped per second (`self_heal_cap`): uncapped, the top of the ray would
  heal him faster than anything could hurt him on a sortie.
- **No blessing** (`MilitaryData.blessable`): allied holy sources don't work on him. A High
  Priest's aura gives him no damage, no faster reviving and no shield from a siren's song, and
  he shows no halo. Healing mages and war cries do work. Beside the theme, it stops the two
  priests from being the one obvious pair.
- **On a sortie** he walks until an enemy is in his own range, then stands and holds the ray
  (`MilitaryBehavior.is_focused`); he doesn't chase, and being hit doesn't break the ray.
- **Look:** a tattered black robe, a deep hood over a bone-pale face with ember eyes, a bone staff
  with a red stone, a dark red glow. The ray (`DeathRay`) is constant, dark red in black, and
  gets thicker and brighter with each step, so the climb can be read; it is red because the
  necromancer's beam is green. Small red bubbles drift from the target to those the tithe
  feeds, with no line between them; a faded ghost is fed too, but without
  bubbles, which would give it away.
- **Co-op:** the host sends the target, the strength and the fed ones with the tower's or
  soldier's state (`net_state`); a client draws its own ray from them with the same code, so
  every player sees the same beam at every step, and the owner's panel counts the steps. A player
  sees it while their village watches both ends (docs/multiplayer-design.md §6). The focus isn't
  saved.

## 9. Decisions (confirmed)

1. Unlock site: the Ruined chapel, far out and late.
2. Animation and look: prayer posture, glow, beam from above, raised arms when casting.
3. Holy factors by kind (§3).
4. Inquisitor: bonuses for witches and the unholy with caps, and a switch margin.
5. High Priest: the aura works in barracks too, on the bench and on a sortie; it boosts summons
   too; units downed on a bench in it revive faster (no stacking).
6. The Inquisitor may stand on the training grounds.
7. Every military unit can go in barracks (already the case).
8. Death Priest (§8): no unlock of its own beyond the acolyte's level and the usual branch price;
   in the campaign wherever an acolyte can specialise.
9. The specialisation rule takes his damage per second averaged over one full climb, so his weak
   start is allowed (docs/military-design.md §3).
