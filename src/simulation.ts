import { ASPECT, MAX_HP, MISSILE_FLIGHT, ROAD, SITES, STRIKE_RADIUS, WAVES, WORLD } from './types.ts'
import type { Building, BuildKind, Enemy, GameEvent, Kind, Mission, Phase, Point, Stats, Vehicle } from './types.ts'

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
].map(line => line.replaceAll(' ', ''))

export const COST: Record<Kind, number> = {
  hq: 0, cannon: 150, missile: 275, tesla: 350, power: 200, refinery: 250,
}

const base: Record<Kind, Stats> = {
  hq:       { damage: 0, range: 0, interval: 0, power: -40, income: 60 },
  cannon:   { damage: 18, range: 250, interval: 0.39, power: 10, income: 0 },
  missile:  { damage: 76, range: 390, interval: 1.8, power: 20, income: 0 },
  tesla:    { damage: 54, range: 232, interval: 1.28, power: 30, income: 0 },
  power:    { damage: 0, range: 0, interval: 0, power: -60, income: 0 },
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
  tank:  { armor: 1.9, speed: 96, damage: 2, bounty: 16, spacing: 73 },
  siege: { armor: 4.8, speed: 79, damage: 5, bounty: 30, spacing: 86 },
}

const waveHealth = [100, 123, 175, 225, 275, 320, 365, 417, 468, 514, 564, 606]
const tick = 1 / 60
const point = ({ x, y }: Point): Point => ({ x, y })

// Vertical distances on the ground plane appear shorter in the isometric view.
function distance(a: Point, b: Point): number {
  return Math.hypot(a.x - b.x, (a.y - b.y) / ASPECT)
}

let length = 0
const road = ROAD.slice(1).map((to, i) => {
  const from = ROAD[i]
  const start = length
  const size = distance(from, to)
  const x = to.x - from.x
  const y = to.y - from.y
  length += size
  return { start, end: length, from, x, y, size, angle: Math.atan2(y, x) }
})

function position(enemy: Enemy) {
  const segment = road.find(s => enemy.distance <= s.end) ?? road[road.length - 1]
  const t = (enemy.distance - segment.start) / segment.size
  enemy.x = segment.from.x + t * segment.x
  enemy.y = segment.from.y + t * segment.y
  enemy.angle = segment.angle
}

const roadDistance = SITES.map(site => Math.min(...road.map(s => {
  // Closest point on this segment, after undoing the perspective projection.
  const dot = (site.x - s.from.x) * s.x + (site.y - s.from.y) * s.y / (ASPECT * ASPECT)
  const t = Math.min(1, Math.max(0, dot / (s.size * s.size)))
  return distance(site, { x: s.from.x + s.x * t, y: s.from.y + s.y * t })
})))

function structure(kind: Kind): Building {
  return { kind, level: 1, spent: COST[kind], cooldown: 0 }
}

export class Game implements Mission {
  phase: Phase = 'prep'
  wave = 1
  hp = MAX_HP
  credits = 850
  kills = 0
  strikeReady = false
  buildings: (Building | null)[] = SITES.map(() => null)
  enemies: Enemy[] = []
  events: GameEvent[] = []
  total = 0
  remaining = 0
  private deployed = 0
  private nextId = 1
  private bank = 0
  private missiles: { at: Point, damage: number, flight: number, target: number }[] = []

  constructor() {
    const initial: Kind[] = ['hq', 'cannon', 'tesla', 'power', 'refinery']
    initial.forEach((kind, i) => { this.buildings[i] = structure(kind) })
    this.stage()
  }

  private get finished() { return this.phase === 'lost' || this.phase === 'won' }

  get used() {
    return this.buildings.reduce((n, b) => n + (b ? Math.max(0, stats(b.kind, b.level).power) : 0), 0)
  }

  get capacity() {
    return this.buildings.reduce((n, b) => n + (b ? Math.max(0, -stats(b.kind, b.level).power) : 0), 0)
  }

  get income() {
    return this.buildings.reduce((n, b) => n + (b ? stats(b.kind, b.level).income : 0), 0)
  }

  canBuild(site: number, kind: BuildKind) {
    if (this.finished) return 'Mission complete'
    if (!SITES[site] || !Object.hasOwn(COST, kind) || !(COST[kind] > 0)) return 'Invalid construction'
    if (SITES[site].level > this.buildings[0]!.level) return 'Upgrade command center first'
    if (this.buildings[site]) return 'Site occupied'
    const values = stats(kind, 1)
    if (values.range && values.range < roadDistance[site]) return 'Road out of range'
    if (this.credits < COST[kind]) return 'Insufficient credits'
    if (this.used + values.power > this.capacity) return 'Insufficient power'
    return null
  }

  build(site: number, kind: BuildKind) {
    const error = this.canBuild(site, kind)
    if (error) return error
    this.credits -= COST[kind]
    this.buildings[site] = structure(kind)
    this.events.push({ type: 'build', site, kind })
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
    this.events.push({ type: 'upgrade', site, kind: b.kind })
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
    this.events.push({ type: 'sell', site, kind: b.kind })
    return null
  }

  private stage() {
    this.phase = 'prep'
    this.strikeReady = false
    this.total = this.remaining = formations[this.wave - 1].length
    this.bank = this.deployed = 0
    this.missiles = []
    for (const b of this.buildings) if (b) b.cooldown = 0
    for (const offset of [370, 265, 160]) this.deploy(offset)
  }

  private deploy(progress: number) {
    const unit = formations[this.wave - 1][this.deployed++]
    const kind: Vehicle = unit === 'S' ? 'scout' : unit === 'T' ? 'tank' : 'siege'
    const { armor, speed, damage, bounty } = vehicles[kind]
    const hp = Math.round(waveHealth[this.wave - 1] * armor)
    const e = { id: this.nextId++, kind, x: 0, y: 0, distance: progress, hp, maxHp: hp,
      angle: 0, slow: 0, speed, damage, bounty }
    position(e)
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
    if (!(at.x >= 0 && at.x <= WORLD.width && at.y >= 0 && at.y <= WORLD.height)) return 'Invalid target'
    this.strikeReady = false
    this.events.push({ type: 'strike', at: point(at) })
    for (const e of this.enemies) {
      if (distance(e, at) <= STRIKE_RADIUS) e.hp -= 220 + 55 * this.wave
    }
    this.resolve()
    return null
  }

  // Fractional seconds are saved, so speed controls and frame rate cannot
  // change the number of attacks or the movement between two attacks.
  update(dtSeconds: number) {
    if (this.phase !== 'combat' || !Number.isFinite(dtSeconds) || dtSeconds <= 0) return
    this.bank += dtSeconds
    while (this.bank + 1e-10 >= tick && this.phase === 'combat') {
      this.bank -= tick
      this.step()
    }
  }

  private step() {
    // Traffic queues behind heavy or slowed vehicles. Marching order is also
    // targeting priority, so a defense always attacks the closest breakthrough.
    let front: Enemy | undefined
    for (const e of this.enemies) {
      const next = e.distance + tick * e.speed * (e.slow > 0 ? 0.6 : 1)
      e.slow = Math.max(0, e.slow - tick)
      const gap = front ? (vehicles[e.kind].spacing + vehicles[front.kind].spacing) / 2 : 0
      e.distance = front ? Math.min(next, front.distance - gap) : next
      position(e)
      front = e
    }
    if (this.deployed < this.total && (!front || front.distance >= 105)) this.deploy(0)

    // Impact is resolved in world space, even if the original target died or
    // the battery was sold in the meantime.
    this.missiles = this.missiles.filter(m => {
      m.flight -= tick
      if (m.flight > 0) return true
      for (const e of this.enemies) {
        if (distance(m.at, e) <= 125) {
          e.hp -= e.id === m.target ? m.damage : Math.round(m.damage * 0.7)
        }
      }
      return false
    })

    this.buildings.forEach((b, site) => {
      if (!b || !base[b.kind].damage) return
      b.cooldown = Math.max(0, b.cooldown - tick)
      if (b.cooldown > 1e-10) return
      const spec = stats(b.kind, b.level)
      const first = this.enemies.find(e =>
        e.hp > 0 && e.distance < length && distance(SITES[site], e) <= spec.range)
      if (!first) return
      b.cooldown = spec.interval
      const targets = [point(first)]
      if (b.kind === 'missile') {
        this.missiles.push({ at: point(first), damage: spec.damage, target: first.id, flight: MISSILE_FLIGHT })
      } else first.hp -= spec.damage
      if (b.kind === 'tesla') {
        first.slow = 0.85
        let last = first
        for (const fraction of [0.7, 0.5]) {
          const chain = this.enemies.find(e =>
            e.hp > 0 && e.distance < last.distance && distance(last, e) <= 150)
          if (!chain) break
          chain.hp -= Math.round(spec.damage * fraction)
          chain.slow = 0.85
          targets.push(point(chain))
          last = chain
        }
      }
      this.events.push({ type: 'shot', site, kind: b.kind, targets })
    })
    this.resolve()
  }

  private resolve() {
    this.enemies = this.enemies.filter(e => {
      if (e.distance >= length) {
        this.hp = Math.max(0, this.hp - e.damage)
        this.events.push({ type: 'breach', at: point(e), amount: e.damage })
      } else if (e.hp <= 0) {
        this.kills++
        this.credits += e.bounty
        this.events.push({ type: 'destroy', at: point(e), amount: e.bounty })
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
