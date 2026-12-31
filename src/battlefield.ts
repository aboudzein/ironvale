import {
  ASPECT,
  MAX_HP,
  STRIKE_RADIUS,
  TANK_RANGE,
  TANK_WIDTH,
  type Art,
  type Building,
  type Enemy,
  type GameEvent,
  type Kind,
  type Mission,
  type Point,
  type Tank,
  type View,
} from './types.ts'
import { FRAMES, VEHICLES, WIDTH, type Rect } from './sprites.ts'
import { Bounds, Effects, arc, bloom, lamp, motes, plume } from './effects.ts'
import { stats } from './simulation.ts'
import { ORE, ORE_RANGE, footprint, oreBonus } from './terrain.ts'

type Ctx = CanvasRenderingContext2D
const tau = Math.PI * 2
const vehicleWidth = { scout: 65, tank: 81, siege: 98 }
const levels = ['#fff', '#fff', '#aaecff', '#ffd75a']

function polygon(c: Ctx, ...points: number[]) {
  c.beginPath()
  c.moveTo(points[0], points[1])
  for (let i = 2; i < points.length; i += 2) c.lineTo(points[i], points[i + 1])
  c.closePath()
}

const overlay = {
  tower: ['#3fb8ff29', '#aeebff'],
  unit: ['#3fb8ff0b', '#b4eafa9c'],
  valid: ['#36fd8c27', '#9bffc0'],
  invalid: ['#f42f3334', '#ff8b78'],
  strike: ['#ec451c39', '#ffbc69'],
}

function disk(c: Ctx, p: Point, radius: number, t: number, mode: keyof typeof overlay) {
  if (!radius) return
  c.save()
  c.translate(p.x, p.y)
  c.scale(1, ASPECT)
  c.beginPath()
  c.arc(0, 0, radius, 0, tau)
  c.fillStyle = overlay[mode][0]
  c.fill()
  c.strokeStyle = mode === 'unit' ? '#10242e33' : '#10242e73'
  c.lineWidth = mode === 'unit' ? 3 : 5
  c.stroke()
  c.lineWidth = mode === 'unit' ? 1.7 : 2.3
  c.strokeStyle = overlay[mode][1]
  c.setLineDash([11, 6])
  c.lineDashOffset = -t * 14
  c.stroke()
  c.restore()
}

function reticle(c: Ctx, p: Point) {
  c.save()
  c.translate(p.x, p.y)
  c.beginPath()
  c.arc(0, 0, 18, 0, tau)
  for (let i = 0; i < 4; i++) {
    c.rotate(tau / 4)
    c.moveTo(11, 0)
    c.lineTo(28, 0)
  }
  c.lineWidth = 5
  c.strokeStyle = '#301905a0'
  c.stroke()
  c.lineWidth = 2.4
  c.strokeStyle = '#fff4c8'
  c.stroke()
  c.fillStyle = '#ff6037'
  c.fillRect(-3, -3, 6, 6)
  c.restore()
}

function miningZones(c: Ctx, bounds: Bounds, pointer: Point | null, t: number) {
  const hasOre = pointer && oreBonus(pointer) > 0
  c.save()
  for (const ore of ORE) {
    if (!bounds.visible(ore, ORE_RANGE)) continue
    const linked = hasOre && Math.hypot(pointer.x - ore.x, (pointer.y - ore.y) / ASPECT) <= ORE_RANGE
    c.beginPath()
    c.ellipse(ore.x, ore.y, ORE_RANGE, ORE_RANGE * ASPECT, 0, 0, tau)
    c.fillStyle = linked ? '#ffbe1832' : '#fbbc1517'
    c.fill()
    c.setLineDash([11, 6])
    c.lineDashOffset = -t * 13
    c.lineWidth = linked ? 3.5 : 2.4
    c.strokeStyle = linked ? '#ffed83' : '#ffd85fac'
    c.stroke()
    if (linked) {
      c.beginPath()
      c.moveTo(ore.x, ore.y)
      c.lineTo(pointer.x, pointer.y)
      c.stroke()
      lamp(c, ore.x, ore.y - 12, 24, '#ffe039')
    }
  }
  c.restore()
}

// Keep the order visible while the tank moves. The line is only displayed
// for the selected unit, so it never suggests a prescribed route.
function destination(c: Ctx, tank: Point, goal: Point, time: number, selected: boolean) {
  c.save()
  c.lineCap = 'round'
  if (selected) {
    c.beginPath()
    c.moveTo(tank.x, tank.y)
    c.lineTo(goal.x, goal.y)
    c.lineWidth = 2.5
    c.setLineDash([4, 9])
    c.lineDashOffset = -time * 24
    c.strokeStyle = '#d8ffebb8'
    c.stroke()
    c.setLineDash([])
  }
  c.translate(goal.x, goal.y)
  c.scale(1, ASPECT)
  const r = 21 + Math.sin(time * 5) * 2
  c.beginPath()
  for (let i = 0; i < 4; i++) {
    c.rotate(tau / 4)
    c.moveTo(r, -7)
    c.lineTo(r - 7, 0)
    c.lineTo(r, 7)
  }
  c.lineWidth = 5
  c.strokeStyle = '#0a2d25ca'
  c.stroke()
  c.lineWidth = 2.6
  c.strokeStyle = '#aeffcd'
  c.stroke()
  lamp(c, 0, 0, 11, '#6fff8e')
  c.restore()
}

// Red signal flares at enemy assembly points, visible when scouting ahead.
function flare(c: Ctx, p: Point, t: number) {
  const pulse = Math.sin(t * 7 + p.x)
  bloom(c, p.x, p.y, 41, 18, '#b82911', 0.48)
  for (let i = 0; i < 13; i++) {
    const a = (t * 0.44 + i / 13) % 1
    const dx = a * (22 + 12 * Math.sin(t + 8 * a))
    const r = 7 + 30 * a
    bloom(c, p.x + dx, p.y - a * 106, r, r * 1.36, '#d0361c', (1 - a) * 0.56)
  }
  lamp(c, p.x, p.y - 2, 17 + 5 * pulse, '#ff572a')
}

function hqHealth(c: Ctx, p: Point, hp: number) {
  c.save()
  c.translate(p.x, p.y - WIDTH.hq * 0.8)
  c.lineJoin = 'round'
  polygon(c, -58, -7, 61, -7, 57, 7, -58, 7)
  c.fillStyle = '#09141ef2'
  c.fill()
  c.strokeStyle = '#aec3ca'
  c.lineWidth = 1.25
  c.stroke()
  c.fillStyle = hp > MAX_HP / 2 ? '#6bec8c' : hp > MAX_HP / 4 ? '#ffbc51' : '#ff6257'
  for (let i = 0; i < hp; i++) c.fillRect(-44 + i * 5, -3.5, 4.4, 7)
  c.translate(-57, 0)
  polygon(c, -15, -12, 0, -17, 15, -12, 13, 8, 0, 18, -13, 8)
  c.lineWidth = 5
  c.strokeStyle = '#101821'
  c.stroke()
  c.lineWidth = 2
  c.strokeStyle = '#e5f6ff'
  c.stroke()
  c.fillStyle = '#1657bd'
  c.fill()
  polygon(c, -13, -11, 0, -15, 0, 16, -11, 7)
  c.fillStyle = '#287dea'
  c.fill()
  c.beginPath()
  for (let i = 0; i < 10; i++) {
    const r = i % 2 ? 4.3 : 10
    c.lineTo(Math.sin((i * tau) / 10) * r, -Math.cos((i * tau) / 10) * r - 1)
  }
  c.fillStyle = 'white'
  c.fill()
  c.restore()
}

function rank(c: Ctx, p: Point, level: number, w: number) {
  if (level < 2) return
  c.save()
  c.translate(p.x + 0.3 * w, p.y + 0.095 * w)
  polygon(c, -12, -12, 12, -12, 12, 8, 0, 16, -12, 8)
  c.fillStyle = '#111c2cee'
  c.fill()
  c.lineWidth = 1.5
  c.strokeStyle = levels[level]
  c.stroke()
  c.fillStyle = levels[level]
  for (let i = 0; i < level; i++) {
    polygon(c, -7, -4, 0, -8, 7, -4, 7, 0, 0, -4, -7, 0)
    c.fill()
    c.translate(0, 6)
  }
  c.restore()
}

// Interpolate around the shortest arc, including when crossing ±π. The
// simulation remains authoritative for position, speed, and shot timing.
class Heading {
  private facing = new WeakMap<Point, number>()
  turn(unit: Enemy | Tank, dt: number) {
    const old = this.facing.get(unit) ?? unit.angle
    const delta = unit.angle - old
    const angle = old + Math.atan2(Math.sin(delta), Math.cos(delta)) * (1 - Math.exp(-dt * 19))
    this.facing.set(unit, angle)
    return angle
  }
}

function lifeBar(c: Ctx, e: Enemy) {
  const w = vehicleWidth[e.kind]
  const x = e.x - w * 0.3,
    y = e.y - w * (0.58 + 0.16 * Math.abs(Math.sin(e.angle))) - 9
  c.fillStyle = '#190e10ec'
  c.fillRect(x - 1.7, y - 1.7, w * 0.6 + 3.4, 7.3)
  c.fillStyle = e.slow > 0 ? '#61ebff' : '#ff5844'
  c.fillRect(x, y, (w * 0.6 * e.hp) / e.maxHp, 4)
}

// Reuse an alpha mask for each silhouette. Its skewed ground projection
// follows the unit so a vehicle's cast shadow turns at road bends too.
class Shadows {
  cache = new Map<Rect, HTMLCanvasElement>()
  private soil = foundation()
  draw(
    c: Ctx,
    image: CanvasImageSource,
    frame: Rect,
    width: number,
    height: number,
    moving: boolean,
    flip: boolean,
    rotation = 0,
  ) {
    let mask = this.cache.get(frame)
    if (!mask) {
      mask = document.createElement('canvas')
      mask.width = mask.height = 160
      const ctx = mask.getContext('2d')!
      ctx.drawImage(image, ...frame, 0, 0, 160, 160)
      ctx.globalCompositeOperation = 'source-in'
      ctx.fillStyle = '#171921'
      ctx.fillRect(0, 0, 160, 160)
      this.cache.set(frame, mask)
    }
    if (!moving) c.drawImage(this.soil, -width * 0.75, -width * 0.35, width * 1.5, width * 0.75)
    bloom(c, width * 0.03, 2, width * 0.61, height * 0.31, '#181312', 0.86)
    bloom(c, width * 0.16, height * 0.09, width * 0.56, height * 0.25, '#171921', 0.53)
    // Keep the base in contact with the terrain on the sunlit side too.
    c.save()
    c.globalAlpha *= 0.47
    orient(c, height, flip, rotation)
    c.drawImage(mask, -width * 0.507, -height * 0.8 + 2, width * 1.014, height * 1.003)
    c.restore()
    c.save()
    c.transform(1, 0.065, -0.58, -0.33, 0, 4)
    orient(c, height, flip, rotation)
    c.globalAlpha *= moving ? 0.43 : 0.4
    c.drawImage(mask, -width / 2, -height * 0.8, width, height)
    c.restore()
  }
}

// The sprite and both shadow projections must use the same heading. Rotate
// around the body so a turn never swings the unit off its logical position.
function orient(c: Ctx, height: number, flip: boolean, rotation: number) {
  if (flip) c.scale(-1, 1)
  if (rotation) {
    c.translate(0, -height * 0.28)
    c.rotate(rotation)
    c.translate(0, height * 0.28)
  }
}

// Wheel traffic and construction wear through the grass at the foot of a
// building. Bake that scattering of dirt and crushed stone just once.
function foundation() {
  const stamp = document.createElement('canvas')
  stamp.width = 320
  stamp.height = 160
  const c = stamp.getContext('2d')!
  let seed = 1281
  const random = () => (seed = (16807 * seed) % 2147483647) / 2147483647
  bloom(c, 160, 80, 153, 76, '#936337', 0.91)
  for (let i = 0; i < 2100; i++) {
    const a = random() * tau
    const r = 58 + (random() + random()) * 41 + 6 * Math.sin(a * 11)
    const x = 160 + Math.cos(a) * r,
      y = 80 + Math.sin(a) * 0.5 * r
    const size = 1 + random() ** 5 * 4.6
    c.fillStyle = i % 3 ? '#53351c50' : '#eed4ad70'
    c.fillRect(x, y, size, size * 0.7)
    if (size > 5) {
      c.fillStyle = '#442e235c'
      c.fillRect(x + 2, y + 2, size, 2.4)
      c.fillStyle = '#d9c5aab8'
      c.fillRect(x, y, size * 0.9, 2)
    }
  }
  return stamp
}

class Treads {
  private marks: (Point & { angle: number; born: number })[] = []

  draw(c: Ctx, tank: Tank, time: number, bounds: Bounds) {
    const previous = this.marks.at(-1)
    if (tank.moving && (!previous || Math.hypot(tank.x - previous.x, tank.y - previous.y) >= 7)) {
      this.marks.push({ x: tank.x, y: tank.y, angle: tank.angle, born: time })
    }
    while (this.marks.length && time - this.marks[0].born >= 4) this.marks.shift()
    if (!this.marks.length) return
    c.save()
    c.fillStyle = '#28180b'
    for (const mark of this.marks) {
      if (!bounds.visible(mark, 36)) continue
      c.save()
      c.translate(mark.x, mark.y)
      c.scale(1, ASPECT)
      c.rotate(Math.atan2(Math.sin(mark.angle) / ASPECT, Math.cos(mark.angle)))
      c.globalAlpha = 0.28 * (1 - (time - mark.born) / 4)
      c.fillRect(-2.8, -24, 5.6, 10)
      c.fillRect(-2.8, 14, 5.6, 10)
      c.restore()
    }
    c.restore()
  }
}

function unitRing(c: Ctx, tank: Point, selected: boolean, time: number) {
  c.save()
  c.translate(tank.x, tank.y)
  c.scale(1, 0.55)
  const radius = TANK_WIDTH * 0.64
  bloom(c, 0, 2, radius * 1.18, radius, '#44bcff', 0.36 + 0.1 * Math.sin(time * 3))
  if (selected) {
    c.beginPath()
    c.arc(0, 0, radius, 0, tau)
    c.lineWidth = 6.5
    c.strokeStyle = '#07273cbd'
    c.stroke()
    c.lineWidth = 3.5
    c.strokeStyle = '#7ffaff'
    c.stroke()
    for (let i = 0; i < 4; i++) {
      c.rotate(tau / 4)
      c.beginPath()
      c.arc(0, 0, radius + 6, -0.2, 0.2)
      c.strokeStyle = '#f3ffff'
      c.lineWidth = 3.5
      c.stroke()
    }
  }
  c.restore()
}

function vehicle(
  c: Ctx,
  art: Art,
  shadow: Shadows,
  unit: Enemy | Tank,
  angle: number,
  moving: boolean,
  t: number,
  recoil: number,
) {
  const enemy = 'kind' in unit ? unit : null
  const w = enemy ? vehicleWidth[enemy.kind] : TANK_WIDTH
  const source = enemy ? art.column : art.friendly
  // Choose a view using the vertical component, then mirror around the
  // north/south axis. A westbound column always stays right-side up.
  const dx = Math.cos(angle),
    dy = Math.sin(angle)
  const tilt = Math.asin(dy)
  const frame = tilt > 0.34 ? 1 : tilt < -0.34 ? 2 : 0
  const rect = VEHICLES[enemy?.kind ?? 'tank'][frame],
    h = (rect[3] * w) / rect[2]
  const pitch = frame === 1 ? 0.64 : frame === 2 ? -0.64 : 0
  const rotation = (tilt - pitch) * 0.59
  c.save()
  c.translate(unit.x - dx * recoil, unit.y - dy * recoil)
  if (moving) {
    for (let i = 0; i < 5; i++) {
      const a = (t * 1.6 + i / 5) % 1
      const offset = w * (0.27 + a * 0.68)
      const spread = 10 * Math.sin(i * 2.4)
      bloom(
        c,
        -dx * offset + dy * spread,
        -dy * offset - dx * spread,
        13 + a * 11,
        7 + a * 10,
        '#e9c89b',
        0.43 * (1 - a),
      )
    }
  }
  shadow.draw(c, source, rect, w, h, true, dx < 0, rotation)
  if (enemy && enemy.slow > 0) bloom(c, 0, -5, w * 0.7, h * 0.68, '#2edaff', 0.8)
  c.save()
  orient(c, h, dx < 0, rotation)
  const bob = moving ? Math.sin(t * 29 + (enemy?.id ?? 0)) * 0.73 : 0
  c.imageSmoothingQuality = 'medium'
  c.drawImage(source, ...rect, -w / 2, bob - h * 0.8, w, h)
  if (enemy?.kind === 'scout' && frame === 0) lamp(c, w * 0.446, bob - h * 0.26, 6, '#ffd67a')
  c.restore()
  if (enemy && enemy.hp < enemy.maxHp * 0.4) plume(c, -dx * w * 0.2, -h * 0.43, 54, t + enemy.id, false)
  c.restore()
}

function pennant(c: Ctx, origin: Point, width: number, t: number) {
  c.save()
  c.translate(origin.x, origin.y)
  const low = Math.sin(t * 3.6),
    high = Math.sin(t * 6.3 + 0.8)
  const fold = (u: number) => 0.047 * width * Math.sin(u * 6 - t * 3.6) * u
  const top = (a: number) => fold(a) - a * width * (0.13 + 0.03 * low)
  const bottom = (a: number) => top(a) + width * (0.49 + a * 0.025 * high)
  for (let i = 0; i < 12; i++) {
    const u = i / 12,
      v = (i + 1) / 12
    const l = u * width,
      r = v * width + 0.6
    polygon(c, l, top(u), r, top(v), r, bottom(v), l, bottom(u))
    c.fillStyle = 'hsl(219 86% ' + (37 + 8 * Math.cos(u * 6 - t * 3.6)) + '%)'
    c.fill()
  }
  c.scale(width, width)
  c.translate(0.44, 0.18 + fold(0.44) / width)
  c.fillStyle = '#e7f4ff'
  polygon(
    c,
    -0.09,
    -0.09,
    -0.04,
    -0.1,
    -0.04,
    -0.04,
    0.04,
    -0.05,
    0.04,
    -0.11,
    0.09,
    -0.12,
    0.09,
    0.025,
    0,
    0.13,
    -0.09,
    0.05,
  )
  c.fill()
  c.restore()
}

// Lamp and stack locations are in original atlas coordinates, so they
// follow the source artwork exactly at every zoom level.
function details(c: Ctx, kind: Kind, width: number, height: number, t: number) {
  const f = FRAMES[kind],
    scale = width / f[2]
  const x = (u: number) => (u - f[0]) * scale - width / 2
  const y = (v: number) => (v - f[1]) * scale - height * 0.8
  const pulse = (Math.sin(t * 2.4) + 1) / 2
  if (kind === 'power') {
    for (const [u, v] of [
      [153, 583],
      [357, 555],
    ]) {
      plume(c, x(u), y(v), width * 0.9, t + u, true)
      bloom(c, x(u), y(v), 24, 15, '#35efff', 0.24 + pulse * 0.34)
      bloom(c, x(u), y(v), 12, 5, '#d9ffff', 0.55)
    }
  } else if (kind === 'refinery') {
    plume(c, x(862), y(515), width, t, false)
    plume(c, x(930), y(543), width * 0.7, t + 9, false)
    bloom(c, x(742), y(876), 35, 33, '#ff831b', 0.2 + pulse * 0.23)
    lamp(c, x(750), y(868), 12 + pulse * 5, '#ffa116')
  } else if (kind === 'tesla') {
    bloom(c, 0, y(630), width * 0.54, width * 0.62, '#26e6ff', 0.14 + 0.13 * pulse)
    for (const v of [610, 655, 696]) {
      const a = t * 3.2 + v * 0.1
      lamp(c, 16 * Math.cos(a), y(v) - 3 * Math.cos(a) ** 2, 7 + 4 * pulse, '#43eaff')
    }
    if (t % 2.5 < 0.16) {
      arc(c, { x: -13, y: y(587) }, { x: 13, y: y(638) }, Math.floor(t * 27), 0.47)
      arc(c, { x: 13, y: y(638) }, { x: -14, y: y(686) }, Math.floor(t * 24), 0.39)
    }
  } else if (kind === 'hq') {
    pennant(c, { x: x(140), y: y(51) }, width * 0.135, t)
    lamp(c, x(274), y(16), 3 + 12 * pulse ** 5, '#ff631a')
    lamp(c, x(136), y(44), 4 + 8 * pulse ** 5, '#ff7f15')
    for (const u of [132, 257]) lamp(c, x(u), y(347), 6 + 3 * pulse, '#ff9218')
    bloom(c, x(256), y(146), 19, 6, '#52eaff', 0.19 + pulse * 0.22)
  } else if (kind === 'cannon') {
    lamp(c, x(933), y(50), 3 + 7 * pulse ** 5, '#ff7017')
  } else if (kind === 'missile') {
    lamp(c, x(1159), y(312), 4 + 4 * pulse, '#ff8e1d')
  }
}

function structure(
  c: Ctx,
  art: Art,
  shadows: Shadows,
  p: Building,
  t: number,
  flip: boolean,
  active: boolean,
) {
  const { kind } = p
  const frame = FRAMES[kind],
    w = WIDTH[kind],
    h = (frame[3] * w) / frame[2]
  c.save()
  c.translate(p.x, p.y)
  if (active) {
    c.beginPath()
    c.ellipse(0, 0, w * 0.62, w * 0.33, 0, 0, tau)
    c.fillStyle = '#ffda522a'
    c.fill()
    c.lineWidth = 5
    c.strokeStyle = '#41301c88'
    c.stroke()
    c.strokeStyle = '#ffe174'
    c.lineWidth = 2.5
    c.stroke()
  }
  shadows.draw(c, art.structures, frame, w, h, false, flip)
  if (flip) c.scale(-1, 1)
  c.drawImage(art.structures, ...frame, -w / 2, -h * 0.8, w, h)
  details(c, kind, w, h, t)
  c.restore()
}

function ghost(c: Ctx, art: Art, p: Point, kind: Kind, valid: boolean) {
  const w = WIDTH[kind],
    frame = FRAMES[kind],
    h = (frame[3] * w) / frame[2]
  const radius = footprint(kind)
  const accent = valid ? overlay.valid[1] : overlay.invalid[1]
  c.save()
  c.translate(p.x, p.y)
  c.beginPath()
  c.ellipse(0, 0, radius, radius * ASPECT, 0, 0, tau)
  c.fillStyle = valid ? '#18c16f66' : '#f32c2c66'
  c.fill()
  c.strokeStyle = '#16291dbf'
  c.lineWidth = 6
  c.stroke()
  c.lineWidth = 3
  c.strokeStyle = accent
  c.stroke()
  c.globalAlpha = valid ? 0.8 : 0.5
  c.drawImage(art.structures, ...frame, -w / 2, -h * 0.8, w, h)
  // Shape as well as color distinguishes an obstructed location.
  if (!valid) {
    c.globalAlpha = 1
    c.beginPath()
    c.arc(0, -25, 16, 0, tau)
    c.fillStyle = '#8e2119f0'
    c.fill()
    c.strokeStyle = '#fff4ec'
    c.lineWidth = 2
    c.stroke()
    c.beginPath()
    c.moveTo(-6, -31)
    c.lineTo(6, -19)
    c.moveTo(-6, -19)
    c.lineTo(6, -31)
    c.lineWidth = 3.5
    c.stroke()
  }
  c.restore()
}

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
