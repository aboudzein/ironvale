import type { Enemy, Mission, Missile } from '../model.ts'
import { distance, heading, point } from '../world/geometry.ts'
import { base, footprint, MISSILE_FLIGHT, stats, TANK_RANGE, TICK } from '../content/index.ts'

export function impacts(missiles: Missile[], enemies: Enemy[]) {
  // Impact is resolved in world space, even if the original target died or
  // the battery was sold in the meantime.
  return missiles.filter((m) => {
    m.flight -= TICK
    if (m.flight > 0) return true
    for (const e of enemies) {
      if (distance(m.at, e) <= 125) {
        e.hp -= e.id === m.target ? m.damage : Math.round(m.damage * 0.7)
      }
    }
    return false
  })
}

export function fireTank(game: Mission, reload: number) {
  reload -= TICK
  if (reload <= 0) {
    const target = game.enemies.find((e) => e.hp > 0 && distance(game.tank, e) <= TANK_RANGE)
    if (target) {
      const level = game.buildings[0]!.level
      target.hp -= 30 + (level - 1) * 15
      reload = 0.8
      if (!game.tank.moving) game.tank.angle = heading(game.tank, target)
      game.events.push({
        type: 'shot',
        at: point(game.tank),
        site: -1,
        kind: 'cannon',
        targets: [point(target)],
      })
    }
  }
  return reload
}

export function fireDefenses(game: Mission, missiles: Missile[]) {
  game.buildings.forEach((b, site) => {
    if (!b || !base[b.kind].damage) return
    b.cooldown = Math.max(0, b.cooldown - TICK)
    if (b.cooldown > 1e-10) return
    const spec = stats(b.kind, b.level)
    const first = game.enemies.find((e) => e.hp > 0 && distance(b, e) <= spec.range)
    if (!first) return
    b.cooldown = spec.interval
    const targets = [point(first)]
    if (b.kind === 'missile') {
      missiles.push({
        at: point(first),
        damage: spec.damage,
        target: first.id,
        flight: MISSILE_FLIGHT,
      })
    } else first.hp -= spec.damage
    if (b.kind === 'tesla') {
      first.slow = 0.85
      let last = first
      for (const fraction of [0.7, 0.5]) {
        const chain = game.enemies.find(
          (e) => e.hp > 0 && e.distance > last.distance && distance(last, e) <= 150,
        )
        if (!chain) break
        chain.hp -= Math.round(spec.damage * fraction)
        chain.slow = 0.85
        targets.push(point(chain))
        last = chain
      }
    }
    game.events.push({ type: 'shot', at: point(b), site, kind: b.kind, targets })
  })
}

export function resolveDamage(game: Mission) {
  game.enemies = game.enemies.filter((e) => {
    if (e.hp <= 0) {
      game.kills++
      game.credits += e.bounty
      game.events.push({ type: 'destroy', at: point(e), amount: e.bounty })
    } else if (distance(e, game.buildings[0]!) <= footprint('hq')) {
      game.hp = Math.max(0, game.hp - e.damage)
      game.events.push({ type: 'breach', at: point(e), amount: e.damage })
    } else return true
    game.remaining--
    return false
  })
}
