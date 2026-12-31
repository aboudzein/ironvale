import type { Attacker, Point } from '../model.ts'
import { FRONTS, vehicles, waves } from '../content/index.ts'
import { heading, pathLength } from '../world/geometry.ts'
import { advance } from './movement.ts'

// Telegraph each front first, then send short columns down each approach.
export function entranceFor(waveNumber: number, deployed: number) {
  const list = waves[waveNumber - 1].entrances
  const batch = deployed < list.length ? deployed : Math.floor((deployed - list.length) / 3)
  return list[batch % list.length]
}

export function deploy(
  waveNumber: number,
  deployed: number,
  id: number,
  launches: Point[][],
  progress: number,
): Attacker {
  const wave = waves[waveNumber - 1]
  const entrance = entranceFor(waveNumber, deployed)
  const kind = wave.column[deployed]
  const { armor, speed, damage, bounty } = vehicles[kind]
  const hp = Math.round(wave.health * armor)
  const path = launches[entrance].slice()
  const origin = FRONTS[entrance]
  const enemy = {
    ...origin,
    id,
    kind,
    path,
    hp,
    maxHp: hp,
    angle: heading(origin, path[0]),
    distance: pathLength(origin, path) - progress,
    slow: 0,
    speed,
    damage,
    bounty,
  }
  advance(enemy, path, progress)
  return enemy
}
