import {
  COST,
  MAX_HP,
  PREP_DELAY,
  TICK,
  vehicles,
  FRONTS,
  START,
  SUPPLIES,
  waves,
  WAVES,
} from './content/index.ts'
import { Game } from './game.ts'
import { inside, pathLength } from './world/geometry.ts'
import type { Attacker, Building, Point } from './model.ts'
import { Navigation, TANK_RADIUS } from './world/navigation.ts'

// Twin Lakes v1 stores the fields of a preparation-phase Game. Keep pending
// orders, paths and the fractional tick, but never replay presentation events.
export function encodeCheckpoint(game: Game): string {
  return JSON.stringify({ ...game, events: [] })
}

function record(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function integer(value: unknown, lo = 0, hi = Number.MAX_SAFE_INTEGER): value is number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value >= lo && value <= hi
}

function position(value: unknown): value is Point & Record<string, unknown> {
  return (
    record(value) &&
    typeof value.x === 'number' &&
    typeof value.y === 'number' &&
    inside({
      x: value.x,
      y: value.y,
    })
  )
}

function path(value: unknown): value is Point[] {
  return Array.isArray(value) && value.length > 0 && value.every(position)
}

function building(value: unknown, site: number): value is Building | null {
  if (value === null) return site !== 0
  if (!position(value)) return false
  if (site === 0 && (value.x !== START[0].x || value.y !== START[0].y)) return false
  return (
    typeof value.kind === 'string' &&
    Object.hasOwn(COST, value.kind) &&
    (value.kind === 'hq') === (site === 0) &&
    integer(value.level, 1, 3) &&
    value.cooldown === 0 &&
    integer(value.spent)
  )
}

function enemy(value: unknown): value is Attacker {
  if (!position(value) || !path(value.path)) return false
  if (typeof value.kind !== 'string' || !Object.hasOwn(vehicles, value.kind)) return false
  return (
    integer(value.id, 1) &&
    integer(value.hp, 1) &&
    value.hp === value.maxHp &&
    Number.isFinite(value.angle) &&
    value.slow === 0 &&
    integer(value.speed, 1) &&
    integer(value.damage, 1) &&
    integer(value.bounty) &&
    typeof value.distance === 'number' &&
    Math.abs(value.distance - pathLength(value, value.path)) < 1e-6
  )
}

function validRoutes(save: Record<string, unknown>, buildings: (Building | null)[], enemies: Attacker[]) {
  const { tank, tankPath, destination, launches } = save
  if (!position(tank) || !Number.isFinite(tank.angle) || !Array.isArray(tankPath)) return false
  if (tank.moving === true) {
    if (!position(destination) || !path(tankPath)) return false
    if (!new Navigation(buildings, destination, TANK_RADIUS).canFollow(tank, tankPath)) return false
  } else if (
    tank.moving !== false ||
    destination !== null ||
    tankPath.length !== 0 ||
    !new Navigation(buildings, tank, TANK_RADIUS).canFollow(tank, [])
  )
    return false

  if (!Array.isArray(launches) || launches.length !== FRONTS.length) return false
  const nav = new Navigation(buildings.slice(1), START[0])
  return (
    launches.every((route, i) => path(route) && nav.canFollow(FRONTS[i], route)) &&
    enemies.every((e) => nav.canFollow(e, e.path))
  )
}

function valid(save: Record<string, unknown>) {
  if (save.phase !== 'prep' || !integer(save.wave, 1, WAVES) || !integer(save.hp, 1, MAX_HP)) return false
  const wave = waves[save.wave - 1]
  const { buildings, enemies, claimed, nextId } = save
  if (!Array.isArray(buildings) || !buildings.length || !buildings.every(building)) return false
  if (
    !Array.isArray(enemies) ||
    enemies.length !== Math.max(3, wave.entrances.length) ||
    !enemies.every(enemy) ||
    !integer(nextId, 1) ||
    !enemies.every((e, i) => e.id === nextId - enemies.length + i && e.kind === wave.column[i])
  )
    return false
  if (
    !Array.isArray(claimed) ||
    new Set(claimed).size !== claimed.length ||
    !claimed.every((i) => integer(i, 0, SUPPLIES.length - 1))
  )
    return false
  return (
    save.total === wave.column.length &&
    save.remaining === save.total &&
    save.deployed === enemies.length &&
    save.strikeReady === false &&
    save.tankReload === 0 &&
    typeof save.bank === 'number' &&
    save.bank >= -1e-10 &&
    save.bank < TICK &&
    save.spawnDelay === PREP_DELAY &&
    integer(save.credits) &&
    integer(save.kills) &&
    Array.isArray(save.events) &&
    Array.isArray(save.missiles) &&
    !save.missiles.length &&
    validRoutes(save, buildings, enemies)
  )
}

export function decodeCheckpoint(data: string): Game | null {
  let saved: unknown
  try {
    saved = JSON.parse(data)
  } catch {
    return null
  }
  if (!record(saved) || !valid(saved)) return null
  const game = new Game()
  // Only copy known data fields. Extra JSON keys cannot replace methods or
  // change the prototype, and a partial save cannot inherit fresh defaults.
  for (const field of Object.keys(game)) {
    if (!Object.hasOwn(saved, field)) return null
    if (field !== 'events') Reflect.set(game, field, saved[field])
  }
  return game.used <= game.capacity ? game : null
}
