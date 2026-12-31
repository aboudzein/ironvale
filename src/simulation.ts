import { MAX_HP, MISSILE_FLIGHT, STRIKE_RADIUS, TANK_RANGE, WAVES, WORLD } from './types.ts'
import type {
  Building,
  BuildKind,
  Enemy,
  GameEvent,
  Kind,
  Mission,
  Phase,
  Point,
  Stats,
  Tank,
  Vehicle,
} from './types.ts'
import {
  blocked,
  footprint,
  FRONTS,
  oreBonus,
  START,
  SUPPLIES,
  SUPPLY_VALUE,
  TANK_START,
} from './terrain.ts'
import { distance, Navigation, pathLength, TANK_RADIUS, UNIT_RADIUS } from './navigation.ts'

// Formations are in marching order. Short groups make the timing of each
// breakthrough legible, including the escort in front of the final siege line.
// S = scout, T = battle tank, H = heavy siege tank.
const formations = [
  'SSS SSS SSS',
  'SSS TSST SSS',
  'TSS TSS TSS TS',
  'SSS HTS STS TSS',
  'TTS SST TTS SST SS',
  'STH TTH STS TTH SS',
  'TTS STT SST HTT SSS',
  'HTS STH HTS STT HTS S',
  'TTS HTT SSS TTH TTS SSS',
  'HST TTH SST TTH SHT TTS S',
  'THT SSS HTT THT SSS HTT SS',
  'HTT HSS HTT HSS HTT HSS HTT S',
].map((line) => line.replaceAll(' ', ''))

export const COST: Record<Kind, number> = {
  hq: 0,
  cannon: 150,
  missile: 275,
  tesla: 350,
  power: 200,
  refinery: 250,
}

const base: Record<Kind, Stats> = {
  hq: { damage: 0, range: 0, interval: 0, power: -40, income: 60 },
  cannon: { damage: 18, range: 300, interval: 0.39, power: 10, income: 0 },
  missile: { damage: 76, range: 430, interval: 1.8, power: 20, income: 0 },
  tesla: { damage: 54, range: 300, interval: 1.28, power: 30, income: 0 },
  power: { damage: 0, range: 0, interval: 0, power: -60, income: 0 },
  refinery: { damage: 0, range: 0, interval: 0, power: 10, income: 90 },
}

export function stats(kind: Kind, level: number): Stats {
  const values = { ...base[kind] }
  const upgrades = level - 1
  if (values.damage) {
    values.damage = Math.round(values.damage * [1, 1.7, 2.65][upgrades])
    values.range += 20 * upgrades
  }
  if (kind === 'hq') {
    values.power -= 20 * upgrades
    values.income += 20 * upgrades
  } else if (kind === 'power') {
    values.power -= 45 * upgrades
  } else {
    values.power += 5 * upgrades
    if (kind === 'refinery') values.income += 65 * upgrades
  }
  return values
}

export function upgradeCost(b: Building): number {
  if (b.level >= 3) return 0
  if (b.kind === 'hq') return b.level === 1 ? 375 : 550
  return Math.round(COST[b.kind] * (b.level === 1 ? 0.8 : 1.2))
}

export function refund(b: Building): number {
  return Math.floor(b.spent * 0.75)
}

const vehicles = {
  scout: { armor: 1, speed: 113, damage: 1, bounty: 9, spacing: 63 },
  tank: { armor: 1.9, speed: 96, damage: 2, bounty: 16, spacing: 73 },
  siege: { armor: 4.8, speed: 79, damage: 5, bounty: 30, spacing: 86 },
}

const waveHealth = [80, 95, 120, 145, 174, 195, 215, 235, 258, 282, 305, 330]
// W, NW, N, NE, E, SE, S, SW. Each wave has a different set of approaches.
const approaches = [
  [0],
  [1],
  [7],
  [4],
  [0, 4],
  [2, 6],
  [3, 5],
  [1, 7],
  [0, 3, 6],
  [1, 4, 7],
  [2, 5, 0],
  [0, 2, 4, 6],
]
const tick = 1 / 60
const point = ({ x, y }: Point): Point => ({ x, y })
const inside = (p: Point) => p.x >= 0 && p.x <= WORLD.width && p.y >= 0 && p.y <= WORLD.height
const heading = (a: Point, b: Point) => Math.atan2(b.y - a.y, b.x - a.x)
type Attacker = Enemy & { path: Point[] }

function structure(kind: Kind, p: Point): Building {
  return { ...point(p), kind, level: 1, spent: COST[kind], cooldown: 0 }
}

// Consume distance along a smoothed route, keeping fractional strides on turns.
// No tile snapping is involved, even for the last few pixels of an order.
function advance(unit: Point & { angle: number }, path: Point[], amount: number) {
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
  private missiles: { at: Point; damage: number; flight: number; target: number }[] = []

  constructor() {
    const initial: Kind[] = ['hq', 'cannon', 'tesla', 'power', 'refinery']
    this.buildings = initial.map((kind, i) => structure(kind, START[i]))
    if (!this.reroute(this.buildings)) throw new Error('No route to headquarters')
    this.stage()
  }

  private get finished() {
    return this.phase === 'lost' || this.phase === 'won'
  }

  get fronts() {
    return approaches[this.wave - 1].map((i) => FRONTS[i])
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

  // Plan the full change before spending credits. Connecting every entrance,
  // including inactive ones, prevents an impenetrable wall around the base.
  private reroute(buildings: (Building | null)[]) {
    const nav = new Navigation(buildings.slice(1), buildings[0]!)
    const routes: Point[][] = []
    for (const from of [...FRONTS, ...this.enemies]) {
      const path = nav.route(from)
      if (!path) return false
      routes.push(path)
    }
    this.launches = routes.slice(0, FRONTS.length)
    this.enemies.forEach((e, i) => {
      e.path = routes[FRONTS.length + i]
      e.distance = pathLength(e, e.path)
    })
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
    this.total = this.remaining = formations[this.wave - 1].length
    this.bank = this.deployed = this.tankReload = 0
    this.spawnDelay = 0.45
    this.missiles = []
    for (const b of this.buildings) if (b) b.cooldown = 0
    const lanes = approaches[this.wave - 1].length
    const count = Math.max(3, lanes)
    for (let i = 0; i < count; i++) this.deploy(115 + Math.floor((count - 1 - i) / lanes) * 106)
  }

  private get entrance() {
    const list = approaches[this.wave - 1]
    // Telegraph each front first, then send short columns down each approach.
    const batch =
      this.deployed < list.length ? this.deployed : Math.floor((this.deployed - list.length) / 3)
    return list[batch % list.length]
  }

  private deploy(progress: number) {
    const entrance = this.entrance
    const unit = formations[this.wave - 1][this.deployed++]
    const kind: Vehicle = unit === 'S' ? 'scout' : unit === 'T' ? 'tank' : 'siege'
    const { armor, speed, damage, bounty } = vehicles[kind]
    const hp = Math.round(waveHealth[this.wave - 1] * armor)
    const path = this.launches[entrance].slice()
    const origin = FRONTS[entrance]
    const e = {
      ...origin,
      id: this.nextId++,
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
    advance(e, path, progress)
    this.enemies.push(e)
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
    while (this.bank + 1e-10 >= tick && !this.finished) {
      this.bank -= tick
      if (this.tank.moving) {
        advance(this.tank, this.tankPath, 230 * tick)
        SUPPLIES.forEach((p, i) => {
          if (this.claimed.includes(i) || distance(this.tank, p) > 60) return
          this.claimed.push(i)
          this.credits += SUPPLY_VALUE
          this.events.push({ type: 'pickup', at: point(p), amount: SUPPLY_VALUE })
        })
        if (!this.tankPath.length) {
          this.destination = null
          this.tank.moving = false
        }
      }
      if (this.phase === 'combat') this.step()
      else if (!this.tank.moving) this.bank = 0
    }
  }

  private march() {
    // The unit with the shortest route left has priority at a merge. It can
    // always make progress, so a waiting column can never deadlock the wave.
    this.enemies.sort((a, b) => a.distance - b.distance || a.id - b.id)
    for (let i = 0; i < this.enemies.length; i++) {
      const e = this.enemies[i]
      let stride = tick * e.speed * (e.slow > 0 ? 0.6 : 1)
      e.slow = Math.max(0, e.slow - tick)
      for (let j = 0; j < i; j++) {
        const ahead = this.enemies[j]
        const spacing = (vehicles[e.kind].spacing + vehicles[ahead.kind].spacing) / 2
        const gap = distance(e, ahead)
        if (gap < spacing + stride) {
          stride = Math.max(0, gap - spacing)
        }
      }
      advance(e, e.path, stride)
      e.distance -= stride
    }
    this.spawnDelay -= tick
    if (this.deployed < this.total && this.spawnDelay <= 0) {
      const from = FRONTS[this.entrance]
      if (!this.enemies.some((e) => distance(e, from) < 105)) {
        this.deploy(0)
        this.spawnDelay = 0.48
      }
    }
  }

  private step() {
    this.march()
    // Impact is resolved in world space, even if the original target died or
    // the battery was sold in the meantime.
    this.missiles = this.missiles.filter((m) => {
      m.flight -= tick
      if (m.flight > 0) return true
      for (const e of this.enemies) {
        if (distance(m.at, e) <= 125) {
          e.hp -= e.id === m.target ? m.damage : Math.round(m.damage * 0.7)
        }
      }
      return false
    })

    this.tankReload -= tick
    if (this.tankReload <= 0) {
      const target = this.enemies.find((e) => e.hp > 0 && distance(this.tank, e) <= TANK_RANGE)
      if (target) {
        const level = this.buildings[0]!.level
        target.hp -= 30 + (level - 1) * 15
        this.tankReload = 0.8
        if (!this.tank.moving) this.tank.angle = heading(this.tank, target)
        this.events.push({
          type: 'shot',
          at: point(this.tank),
          site: -1,
          kind: 'cannon',
          targets: [point(target)],
        })
      }
    }

    this.buildings.forEach((b, site) => {
      if (!b || !base[b.kind].damage) return
      b.cooldown = Math.max(0, b.cooldown - tick)
      if (b.cooldown > 1e-10) return
      const spec = stats(b.kind, b.level)
      const first = this.enemies.find((e) => e.hp > 0 && distance(b, e) <= spec.range)
      if (!first) return
      b.cooldown = spec.interval
      const targets = [point(first)]
      if (b.kind === 'missile') {
        this.missiles.push({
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
          const chain = this.enemies.find(
            (e) => e.hp > 0 && e.distance > last.distance && distance(last, e) <= 150,
          )
          if (!chain) break
          chain.hp -= Math.round(spec.damage * fraction)
          chain.slow = 0.85
          targets.push(point(chain))
          last = chain
        }
      }
      this.events.push({ type: 'shot', at: point(b), site, kind: b.kind, targets })
    })
    this.resolve()
  }

  private resolve() {
    this.enemies = this.enemies.filter((e) => {
      if (e.hp <= 0) {
        this.kills++
        this.credits += e.bounty
        this.events.push({ type: 'destroy', at: point(e), amount: e.bounty })
      } else if (distance(e, this.buildings[0]!) <= footprint('hq')) {
        this.hp = Math.max(0, this.hp - e.damage)
        this.events.push({ type: 'breach', at: point(e), amount: e.damage })
      } else return true
      this.remaining--
      return false
    })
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
