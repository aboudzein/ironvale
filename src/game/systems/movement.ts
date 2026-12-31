import type { Attacker, Building, Mission, Point } from '../model.ts'
import { distance, heading, pathLength, point } from '../world/geometry.ts'
import { FRONTS, SUPPLIES, SUPPLY_VALUE, TANK_SPEED, TICK, vehicles } from '../content/index.ts'
import { Navigation } from '../world/navigation.ts'

// Consume distance along a smoothed route, keeping fractional strides on turns.
// No tile snapping is involved, even for the last few pixels of an order.
export function advance(unit: Point & { angle: number }, path: Point[], amount: number) {
  while (path.length && amount > 0) {
    const end = path[0]
    const d = distance(unit, end)
    if (d > 0) unit.angle = heading(unit, end)
    if (amount < d) {
      unit.x += ((end.x - unit.x) * amount) / d
      unit.y += ((end.y - unit.y) * amount) / d
      break
    }
    unit.x = end.x
    unit.y = end.y
    path.shift()
    amount -= d
  }
}

// An entire replacement route set must exist before changing any live paths.
// Inactive entrances must also stay connected to headquarters.
export function rerouteAttackers(buildings: (Building | null)[], enemies: Attacker[]) {
  const nav = new Navigation(buildings.slice(1), buildings[0]!)
  const routes: Point[][] = []
  for (const from of [...FRONTS, ...enemies]) {
    const path = nav.route(from)
    if (!path) return null
    routes.push(path)
  }
  enemies.forEach((e, i) => {
    e.path = routes[FRONTS.length + i]
    e.distance = pathLength(e, e.path)
  })
  return routes.slice(0, FRONTS.length)
}

export function moveTank(game: Mission, path: Point[]) {
  advance(game.tank, path, TANK_SPEED * TICK)
  SUPPLIES.forEach((p, i) => {
    if (game.claimed.includes(i) || distance(game.tank, p) > 60) return
    game.claimed.push(i)
    game.credits += SUPPLY_VALUE
    game.events.push({ type: 'pickup', at: point(p), amount: SUPPLY_VALUE })
  })
  if (!path.length) {
    game.destination = null
    game.tank.moving = false
  }
}

export function march(enemies: Attacker[]) {
  // The unit with the shortest route left has priority at a merge. It can
  // always make progress, so a waiting column can never deadlock the wave.
  enemies.sort((a, b) => a.distance - b.distance || a.id - b.id)
  for (let i = 0; i < enemies.length; i++) {
    const e = enemies[i]
    let stride = TICK * e.speed * (e.slow > 0 ? 0.6 : 1)
    e.slow = Math.max(0, e.slow - TICK)
    for (let j = 0; j < i; j++) {
      const ahead = enemies[j]
      const spacing = (vehicles[e.kind].spacing + vehicles[ahead.kind].spacing) / 2
      const gap = distance(e, ahead)
      if (gap < spacing + stride) {
        stride = Math.max(0, gap - spacing)
      }
    }
    advance(e, e.path, stride)
    e.distance -= stride
  }
}
