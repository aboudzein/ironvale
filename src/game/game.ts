import type {
  Attacker,
  Building,
  BuildKind,
  GameEvent,
  Kind,
  Missile,
  Mission,
  Phase,
  Point,
  Tank,
} from './model.ts'
import { distance, inside, point } from './world/geometry.ts'
import { blocked, oreBonus } from './world/terrain.ts'
import {
  COST,
  FRONTS,
  START,
  SUPPLIES,
  TANK_START,
  INITIAL_BUILDINGS,
  waves,
  WAVES,
  footprint,
  MAX_HP,
  PREP_DELAY,
  refund,
  stats,
  STRIKE_RADIUS,
  TICK,
  upgradeCost,
} from './content/index.ts'
import { Navigation, TANK_RADIUS, UNIT_RADIUS } from './world/navigation.ts'
import { march, moveTank, rerouteAttackers } from './systems/movement.ts'
import { deploy, entranceFor } from './systems/waves.ts'
import { fireDefenses, fireTank, impacts, resolveDamage } from './systems/combat.ts'

function structure(kind: Kind, p: Point): Building {
  return { ...point(p), kind, level: 1, spent: COST[kind], cooldown: 0 }
}

export class Game implements Mission {
  phase: Phase = 'prep'
  wave = 1
  hp = MAX_HP
  credits = 850
  kills = 0
  strikeReady = false
  buildings: (Building | null)[] = []
  enemies: Attacker[] = []
  events: GameEvent[] = []
  tank: Tank = { ...TANK_START, angle: 2.5, moving: false }
  claimed: number[] = []
  destination: Point | null = null
  total = 0
  remaining = 0
  private tankPath: Point[] = []
  private tankReload = 0
  private launches: Point[][] = []
  private deployed = 0
  private nextId = 1
  private spawnDelay = 0
  private bank = 0
  private missiles: Missile[] = []

  constructor() {
    this.buildings = INITIAL_BUILDINGS.map((kind, i) => structure(kind, START[i]))
    if (!this.reroute(this.buildings)) throw new Error('No route to headquarters')
    this.stage()
  }

  private get finished() {
    return this.phase === 'lost' || this.phase === 'won'
  }

  get fronts() {
    return waves[this.wave - 1].entrances.map((i) => FRONTS[i])
  }

  get used() {
    return this.buildings.reduce((n, b) => n + (b ? Math.max(0, stats(b.kind, b.level).power) : 0), 0)
  }

  get capacity() {
    return this.buildings.reduce((n, b) => n + (b ? Math.max(0, -stats(b.kind, b.level).power) : 0), 0)
  }

  get income() {
    return this.buildings.reduce(
      (n, b) => (b ? n + stats(b.kind, b.level).income + (b.kind === 'refinery' ? oreBonus(b) : 0) : n),
      0,
    )
  }

  private reroute(buildings: (Building | null)[]) {
    const launches = rerouteAttackers(buildings, this.enemies)
    if (!launches) return false
    this.launches = launches
    if (this.destination) {
      const newPath = new Navigation(buildings, this.destination, TANK_RADIUS).route(this.tank)
      this.tankPath = newPath ?? []
      this.tank.moving = !!newPath
      if (!newPath) this.destination = null
    }
    return true
  }

  order(at: Point) {
    if (this.finished) return 'Mission complete'
    if (!inside(at)) return 'Outside battlefield'
    const path = new Navigation(this.buildings, at, TANK_RADIUS).route(this.tank)
    if (!path) return 'Tank cannot reach that position'
    this.tankPath = path
    this.destination = point(at)
    this.tank.moving = true
    return null
  }

  canBuild(at: Point, kind: BuildKind) {
    if (this.finished) return 'Mission complete'
    if (!Object.hasOwn(COST, kind) || !(COST[kind] > 0)) return 'Invalid construction'
    const r = footprint(kind)
    if (!inside(at) || blocked(at, r)) return 'Terrain obstructed'
    if (FRONTS.some((p) => distance(p, at) < r + 100)) return 'Enemy staging area'
    if (SUPPLIES.some((p, i) => !this.claimed.includes(i) && distance(p, at) < r + TANK_RADIUS)) {
      return 'Collect the supplies first'
    }
    if (this.buildings.some((b) => b && distance(at, b) < r + footprint(b.kind) + 8)) return 'Site occupied'
    if (
      distance(this.tank, at) < r + TANK_RADIUS ||
      this.enemies.some((e) => distance(e, at) < r + UNIT_RADIUS)
    ) {
      return 'Vehicle in the way'
    }
    if (this.credits < COST[kind]) return 'Insufficient credits'
    if (this.used + stats(kind, 1).power > this.capacity) return 'Insufficient power'
    return null
  }

  build(at: Point, kind: BuildKind) {
    const error = this.canBuild(at, kind)
    if (error) return error
    const buildings = this.buildings.slice()
    const vacant = buildings.indexOf(null)
    const site = vacant < 0 ? buildings.length : vacant
    buildings[site] = structure(kind, at)
    if (!this.reroute(buildings)) return 'Keep a route to headquarters open'
    this.buildings = buildings
    this.credits -= COST[kind]
    this.events.push({ type: 'build', at: point(at), site, kind })
    return null
  }

  canUpgrade(site: number) {
    if (this.finished) return 'Mission complete'
    const b = this.buildings[site]
    if (!b) return 'No structure'
    if (b.level >= 3) return 'Maximum level'
    if (this.credits < upgradeCost(b)) return 'Insufficient credits'
    const extra = stats(b.kind, b.level + 1).power - stats(b.kind, b.level).power
    if (this.used + extra > this.capacity) return 'Insufficient power'
    return null
  }

  upgrade(site: number) {
    const error = this.canUpgrade(site)
    if (error) return error
    const b = this.buildings[site]!
    const cost = upgradeCost(b)
    this.credits -= cost
    b.spent += cost
    b.level++
    this.events.push({ type: 'upgrade', at: point(b), site, kind: b.kind })
    return null
  }

  canSell(site: number) {
    if (this.finished) return 'Mission complete'
    const b = this.buildings[site]
    if (!b) return 'No structure'
    if (b.kind === 'hq') return 'Command center required'
    if (this.used - stats(b.kind, b.level).power > this.capacity) return 'Power plant required'
    return null
  }

  sell(site: number) {
    const error = this.canSell(site)
    if (error) return error
    const b = this.buildings[site]!
    this.credits += refund(b)
    this.buildings[site] = null
    this.reroute(this.buildings)
    this.events.push({ type: 'sell', at: point(b), site, kind: b.kind })
    return null
  }

  private stage() {
    this.phase = 'prep'
    this.strikeReady = false
    this.total = this.remaining = waves[this.wave - 1].column.length
    this.bank = this.deployed = this.tankReload = 0
    this.spawnDelay = PREP_DELAY
    this.missiles = []
    for (const b of this.buildings) if (b) b.cooldown = 0
    const lanes = waves[this.wave - 1].entrances.length
    const count = Math.max(3, lanes)
    for (let i = 0; i < count; i++) this.deploy(115 + Math.floor((count - 1 - i) / lanes) * 106)
  }

  private deploy(progress: number) {
    this.enemies.push(deploy(this.wave, this.deployed++, this.nextId++, this.launches, progress))
  }

  start() {
    if (this.phase !== 'prep') return
    this.phase = 'combat'
    this.strikeReady = true
    this.events.push({ type: 'wave' })
  }

  strike(at: Point) {
    if (this.phase !== 'combat' || !this.strikeReady) return 'Airstrike unavailable'
    if (!inside(at)) return 'Invalid target'
    this.strikeReady = false
    this.events.push({ type: 'strike', at: point(at) })
    for (const e of this.enemies) {
      if (distance(e, at) <= STRIKE_RADIUS) e.hp -= 220 + 55 * this.wave
    }
    this.resolve()
    return null
  }

  update(dtSeconds: number) {
    if (this.finished || !Number.isFinite(dtSeconds) || dtSeconds <= 0) return
    if (this.phase === 'prep' && !this.tank.moving) return
    this.bank += dtSeconds
    while (this.bank + 1e-10 >= TICK && !this.finished) {
      this.bank -= TICK
      if (this.tank.moving) moveTank(this, this.tankPath)
      if (this.phase === 'combat') this.step()
      else if (!this.tank.moving) this.bank = 0
    }
  }

  private step() {
    march(this.enemies)
    this.spawnDelay -= TICK
    if (this.deployed < this.total && this.spawnDelay <= 0) {
      const from = FRONTS[entranceFor(this.wave, this.deployed)]
      if (!this.enemies.some((e) => distance(e, from) < 105)) {
        this.deploy(0)
        this.spawnDelay = 0.48
      }
    }

    this.missiles = impacts(this.missiles, this.enemies)
    this.tankReload = fireTank(this, this.tankReload)
    fireDefenses(this, this.missiles)
    this.resolve()
  }

  private resolve() {
    resolveDamage(this)
    if (this.hp === 0) {
      this.phase = 'lost'
      this.strikeReady = false
      this.events.push({ type: 'defeat' })
    } else if (this.remaining === 0) {
      this.credits += this.income
      if (this.wave === WAVES) {
        this.phase = 'won'
        this.strikeReady = false
        this.events.push({ type: 'victory' })
      } else {
        this.wave++
        this.events.push({ type: 'clear' })
        this.stage()
      }
    }
  }
}
