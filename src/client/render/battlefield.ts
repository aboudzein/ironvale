import {
  STRIKE_RADIUS,
  TANK_RANGE,
  stats,
  type Building,
  type Enemy,
  type GameEvent,
  type Mission,
  type Tank,
} from '../../game/index.ts'
import type { View } from '../view.ts'
import { WIDTH, type Art } from './sprites.ts'
import { Bounds, type Ctx } from './drawing.ts'
import { Effects } from './effects.ts'
import { flare, motes } from './particles.ts'
import { Shadows } from './shadows.ts'
import { Heading, Treads, lifeBar, unitRing, vehicle } from './vehicles.ts'
import { hqHealth, rank, structure } from './structures.ts'
import { destination, disk, ghost, miningZones, reticle } from './overlays.ts'

type Actor =
  { y: number; site: number; building: Building } | { y: number; enemy: Enemy } | { y: number; tank: Tank }

export class Battlefield {
  private art: Art
  private shadows = new Shadows()
  private effects = new Effects()
  private treads = new Treads()
  private heading = new Heading()
  private facingRight = new WeakSet<Building>()
  private lastShot = -Infinity

  constructor(art: Art) {
    this.art = art
  }

  draw(c: Ctx, game: Mission, view: View, events: GameEvent[]) {
    const { time, selected, hover, placing, targeting, pointer, tankSelected, validPlacement } = view
    const { tank, buildings, enemies } = game
    const active = game.phase === 'combat'
    const bounds = new Bounds(c)
    this.effects.update(events, time)
    for (const e of events) {
      if (e.type !== 'shot') continue
      if (e.site < 0) this.lastShot = time
      else {
        const b = buildings[e.site]
        if (!b || (e.kind !== 'cannon' && e.kind !== 'missile')) continue
        if (e.targets[0]?.x > e.at.x) this.facingRight.add(b)
        else this.facingRight.delete(b)
      }
    }

    c.save()
    // Only sample the visible region of the large static terrain canvas.
    const { left, top } = bounds
    const w = bounds.right - left,
      h = bounds.bottom - top
    if (w > 0 && h > 0) c.drawImage(this.art.valley, left, top, w, h, left, top, w, h)
    this.effects.ground(c, time, bounds)
    this.treads.draw(c, tank, time, bounds)
    if (game.phase === 'prep') {
      for (const front of game.fronts) if (bounds.visible(front, 150)) flare(c, front, time)
    }

    const focus = selected < 0 ? hover : selected
    if (placing === 'refinery') miningZones(c, bounds, pointer, time)
    if (placing && pointer) {
      disk(c, pointer, stats(placing, 1).range, time, validPlacement ? 'valid' : 'invalid')
    } else if (!targeting && !placing) {
      if (tankSelected) disk(c, tank, TANK_RANGE, time, 'unit')
      else if (focus >= 0) {
        const b = buildings[focus]
        if (b) disk(c, b, stats(b.kind, b.level).range, time, 'tower')
      }
    }
    if (game.destination) destination(c, tank, game.destination, time, tankSelected)

    const actors: Actor[] = []
    buildings.forEach((building, site) => {
      if (building && bounds.visible(building, 260)) actors.push({ y: building.y, building, site })
    })
    for (const enemy of enemies) {
      if (bounds.visible(enemy, 130)) actors.push({ y: enemy.y, enemy })
    }
    if (bounds.visible(tank, 150)) actors.push({ y: tank.y, tank })
    actors.sort((a, b) => a.y - b.y)
    for (const a of actors) {
      if ('tank' in a) {
        unitRing(c, tank, tankSelected, time)
        const kick = 4 * Math.max(0, 1 - (time - this.lastShot) / 0.15) ** 2
        vehicle(c, this.art, this.shadows, tank, this.heading.turn(tank, view.dt), tank.moving, time, kick)
      } else if ('enemy' in a) {
        vehicle(c, this.art, this.shadows, a.enemy, this.heading.turn(a.enemy, view.dt), active, time, 0)
      } else {
        const { site, building } = a
        structure(
          c,
          this.art,
          this.shadows,
          building,
          time,
          this.facingRight.has(building),
          !targeting && !placing && focus === site,
        )
        rank(c, building, building.level, WIDTH[building.kind])
      }
    }
    motes(c, time, bounds)
    for (const a of actors) if ('enemy' in a) lifeBar(c, a.enemy)
    const hq = buildings[0]
    if (hq && bounds.visible(hq, 240)) hqHealth(c, hq, game.hp)
    this.effects.draw(c, time, bounds)
    if (targeting && pointer) {
      disk(c, pointer, STRIKE_RADIUS, time, 'strike')
      reticle(c, pointer)
    } else if (placing && pointer) {
      ghost(c, this.art, pointer, placing, validPlacement)
    }
    c.restore()
  }
}
