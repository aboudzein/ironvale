import {
  ASPECT,
  MISSILE_FLIGHT,
  STRIKE_RADIUS,
  TANK_WIDTH,
  WORLD,
  type GameEvent,
  type Point,
} from './types.ts'
import { WIDTH } from './sprites.ts'

// All distances are map pixels and all times are seconds. Using the rendering
// clock for particle ages keeps the scene still when the player pauses.
type Ctx = CanvasRenderingContext2D
const tau = 2 * Math.PI
const sprites = new Map<string, HTMLCanvasElement>()

// Camera transforms include the device pixel ratio. Invert the scale and
// translation once each frame so all culling happens in world coordinates.
export class Bounds {
  left: number
  right: number
  top: number
  bottom: number

  constructor(c: Ctx) {
    const { a, d, e, f } = c.getTransform()
    this.left = Math.max(0, Math.floor(-e / a) - 1)
    this.top = Math.max(0, Math.floor(-f / d) - 1)
    this.right = Math.min(WORLD.width, Math.ceil((c.canvas.width - e) / a) + 1)
    this.bottom = Math.min(WORLD.height, Math.ceil((c.canvas.height - f) / d) + 1)
  }

  visible(p: Point, radius: number) {
    return (
      p.x + radius >= this.left &&
      p.x - radius <= this.right &&
      p.y + radius >= this.top &&
      p.y - radius <= this.bottom
    )
  }
}

// Pool the soft sprites. A late-game firefight draws hundreds of these.
export function bloom(
  c: Ctx,
  x: number,
  y: number,
  rx: number,
  ry: number,
  color: string,
  opacity: number,
) {
  if (opacity <= 0 || rx <= 0 || ry <= 0) return
  let sprite = sprites.get(color)
  if (!sprite) {
    sprite = document.createElement('canvas')
    sprite.width = sprite.height = 96
    const brush = sprite.getContext('2d')!
    const gradient = brush.createRadialGradient(48, 48, 0, 48, 48, 48)
    gradient.addColorStop(0, color)
    gradient.addColorStop(0.4, color + 'b0')
    gradient.addColorStop(1, color + '00')
    brush.fillStyle = gradient
    brush.fillRect(0, 0, 96, 96)
    sprites.set(color, sprite)
  }
  const alpha = c.globalAlpha
  c.globalAlpha *= Math.min(opacity, 1)
  c.drawImage(sprite, x - rx, y - ry, rx * 2, ry * 2)
  c.globalAlpha = alpha
}

export function lamp(c: Ctx, x: number, y: number, radius: number, color: string) {
  bloom(c, x, y, radius, radius, color, 0.72)
  bloom(c, x, y, radius * 0.38, radius * 0.35, '#fffde5', 0.95)
}

// A repeatable hash gives particles independent trajectories with no mutable
// random stream shared with the simulation.
function noise(seed: number) {
  const a = Math.sin(seed * 31.273 + 921.123) * 47861.171
  return a - Math.floor(a)
}

export function plume(c: Ctx, x: number, y: number, size: number, t: number, steam: boolean) {
  const color = steam ? '#f3faff' : '#423835'
  for (let i = 0; i < 11; i++) {
    const p = (t * (steam ? 0.32 : 0.27) + i / 11) % 1
    const rx = (0.05 + 0.16 * p) * size
    const drift = p * (0.17 * p + 0.1 * Math.sin(t * 1.4 + p + x))
    const a = x + size * (drift + (noise(i) - 0.5) * 0.12 * (p + 0.25))
    const b = y - p * size * (0.5 + noise(i + 15) * 0.19)
    bloom(c, a, b, rx, rx * 1.15, color, (1 - p) * (steam ? 0.39 : 0.42))
  }
}

const dust = Array.from({ length: 220 }, (_, i) => ({
  x: noise(i) * WORLD.width,
  y: noise(3 * i) * WORLD.height,
  phase: noise(4 * i),
}))

export function motes(c: Ctx, t: number, bounds: Bounds) {
  for (const mote of dust) {
    if (!bounds.visible(mote, 80)) continue
    const p = (t * 0.12 + mote.phase) % 1
    const x = mote.x + 78 * p
    const y = mote.y - p * 51 + 12 * Math.sin(t * 1.8 + mote.phase * tau)
    bloom(c, x, y, 2.1, 2.1, '#fff6bc', Math.sin(p * Math.PI) * 0.85)
  }
}

export function arc(c: Ctx, from: Point, to: Point, seed: number, power = 1) {
  const dx = to.x - from.x,
    dy = to.y - from.y
  const n = Math.max(4, Math.ceil(Math.hypot(dx, dy) / 10))
  const jitter = Math.min(17, n * 1.8) * power
  c.save()
  c.lineCap = c.lineJoin = 'round'
  c.beginPath()
  c.moveTo(from.x, from.y)
  for (let i = 1; i < n; i++) {
    const x = from.x + (dx * i) / n + jitter * (noise(i + seed) - 0.5)
    const y = from.y + (dy * i) / n + jitter * (noise(i + 43 + seed) - 0.5)
    c.lineTo(x, y)
  }
  c.lineTo(to.x, to.y)
  for (const [color, width] of [
    ['#169cff66', 11],
    ['#2cdeffac', 5],
    ['#ebffff', 2.3],
  ] as const) {
    c.lineWidth = width * power
    c.strokeStyle = color
    c.stroke()
  }
  c.restore()
}

type Effect = { event: Extract<GameEvent, { at: Point }>; born: number; seed: number; life: number }

function burst(c: Ctx, pos: Point, age: number, seed: number, size: number) {
  if (age < 0 || age > 1) return
  const { x, y } = pos
  // A bright flash, an expanding ring of dust, then drifting smoke.
  const flash = (1 - Math.min(1, age * 3)) ** 2
  bloom(c, x, y, size * 2.5, size * 1.7, '#ff6b0b', flash * 0.76)
  for (let i = 0; i < 12; i++) {
    const angle = i * 2.4 + seed
    const dx = Math.sin(angle) * size,
      dy = Math.cos(angle) * size * 0.64
    const px = x + dx * Math.sqrt(age) + size * age * 0.4
    const py = y + dy * Math.sqrt(age) - size * age * (1.3 + noise(seed + i))
    const r = size * (0.16 + age * 0.7 + noise(seed + 56 + i) * 0.19)
    bloom(c, px, py, r * 1.2, r, i % 3 ? '#413532' : '#211e1b', (1 - age) ** 1.5)
    if (age < 0.42) {
      const heat = (1 - age / 0.42) ** 1.8
      bloom(c, px, py, r * 1.2, r, '#ff6611', heat)
      bloom(c, px, py + r * 0.2, r * 0.68, r * 0.54, '#ffdb67', heat * 1.8)
    }
  }
  bloom(c, x, y - size * age, size, size, '#fffbd7', flash * 2.4)
  if (age > 0.66) return
  c.save()
  c.globalAlpha *= Math.min(1, (0.66 - age) * 3)
  for (let i = 0; i < 14; i++) {
    const direction = noise(seed + i) * tau
    const velocity = (3 + noise(seed + 25 + i) * 3) * size
    const vx = velocity * Math.cos(direction)
    const vy = velocity * (0.78 * Math.sin(direction) - 0.7)
    const px = x + age * vx,
      py = y + vy * age + size * 6 * age * age
    c.beginPath()
    c.moveTo(px, py)
    c.lineTo(px - vx * 0.04, py - (vy + size * 12 * age) * 0.04)
    c.lineWidth = 1.2 + (i % 3) * 0.6
    c.strokeStyle = i % 3 === 0 ? '#ff9129' : '#ffed8e'
    c.stroke()
  }
  c.restore()
}

function label(c: Ctx, p: Point, text: string, color: string, age: number) {
  c.save()
  c.globalAlpha *= Math.min(1, (1 - age) * 3)
  c.font = '700 21px Condensed, sans-serif'
  c.textAlign = 'center'
  c.lineWidth = 4
  c.strokeStyle = '#101820b0'
  c.lineJoin = 'round'
  c.fillStyle = color
  c.strokeText(text, p.x, p.y - 44 - age * 49)
  c.fillText(text, p.x, p.y - 44 - age * 49)
  c.restore()
}

function weapon(c: Ctx, e: Extract<GameEvent, { type: 'shot' }>, age: number, seed: number) {
  const site = e.at,
    width = WIDTH[e.kind]
  const first = e.targets[0]
  if (!first) return
  const sign = first.x > site.x ? 1 : -1
  const dest = { x: first.x, y: first.y - 14 }
  if (e.site < 0) {
    const dx = first.x - site.x,
      dy = first.y - site.y
    const offset = Math.min(0.7, (TANK_WIDTH * 0.46) / Math.max(1, Math.hypot(dx, dy)))
    const x = site.x + dx * offset,
      y = site.y - 26 + dy * offset
    const t = Math.min(1, age * 2.4)
    const px = x + (dest.x - x) * t,
      py = y + (dest.y - y) * t
    if (age < 0.36) lamp(c, x, y, 37 * (1 - age / 0.36), '#ffa834')
    if (t < 1) {
      c.save()
      c.beginPath()
      c.moveTo(x, y)
      c.lineTo(px, py)
      c.lineWidth = 3
      c.strokeStyle = '#ffcc66b3'
      c.stroke()
      lamp(c, px, py, 15, '#ff8a18')
      c.restore()
    } else burst(c, dest, (age * 2.4 - 1) / 1.4, seed, 20)
  } else if (e.kind === 'tesla') {
    let from = { x: site.x, y: site.y - 0.86 * width }
    c.save()
    c.globalAlpha = Math.min(1, (1 - age) * 1.8)
    for (const p of e.targets) {
      const to = { x: p.x, y: p.y - 14 }
      arc(c, from, to, seed + Math.floor(age * 5) * 713)
      lamp(c, to.x, to.y, 28, '#38dfff')
      from = to
    }
    c.restore()
  } else if (e.kind === 'cannon') {
    const x = site.x + sign * (seed % 2 ? 0.47 : 0.388) * width
    const y = site.y + (seed % 2 ? -4 : 4)
    c.save()
    c.globalAlpha = 1 - age
    lamp(c, x, y, 23 * (1 - age), '#ff9f21')
    c.beginPath()
    c.moveTo(x + (dest.x - x) * age, y + (dest.y - y) * age)
    c.lineTo(dest.x, dest.y)
    c.strokeStyle = '#ff832d99'
    c.lineWidth = 5
    c.stroke()
    c.strokeStyle = '#fff39c'
    c.lineWidth = 2
    c.stroke()
    lamp(c, dest.x, dest.y, 18, '#ffac26')
    c.restore()
  } else {
    const from = { x: site.x + 0.2 * width * sign, y: site.y - width * 0.31 }
    // The first half of the missile effect tracks the flight. The second
    // half shows the impact at the same world point as the simulation.
    const progress = Math.min(1, age * 2)
    const dx = dest.x - from.x,
      dy = dest.y - from.y
    for (let i = 0; i <= 17; i++) {
      const t = (progress * i) / 17
      const x = from.x + dx * t,
        y = from.y + dy * t - Math.sin(Math.PI * t) * 57
      bloom(c, x, y, 10, 9, '#e7e2d7', (1 - age) * (0.18 + i / 27))
      if (i === 17 && progress < 1) lamp(c, x, y, 22, '#ff9f25')
    }
    if (progress === 1) burst(c, dest, (age - 0.5) * 2, seed, 22)
  }
}

function construction(
  c: Ctx,
  e: Extract<GameEvent, { site: number; type: 'sell' | 'build' | 'upgrade' }>,
  p: number,
) {
  const site = e.at,
    w = WIDTH[e.kind]
  c.save()
  c.globalAlpha *= 1 - p
  const r = (0.42 + 0.34 * p) * w
  c.beginPath()
  c.ellipse(site.x, site.y, r, r * 0.54, 0, 0, tau)
  c.strokeStyle = e.type === 'sell' ? '#ffcf4a' : '#8cffff'
  c.lineWidth = 3
  c.stroke()
  for (let i = 0; i < 15; i++) {
    const x = site.x + Math.cos(2.4 * i) * r * 0.86
    const y = site.y + Math.sin(2.4 * i) * r * 0.41
    bloom(c, x, y - p * 14, 18 + p * 22, 11 + p * 22, '#d5ae78', 0.75)
    if (e.type === 'sell') continue
    const h = p * (0.36 + noise(i) * 0.72) * w
    c.beginPath()
    c.moveTo(x, y - h)
    c.lineTo(x, y - h - 7)
    c.lineWidth = 2
    c.stroke()
  }
  c.restore()
}

export class Effects {
  private active: Effect[] = []
  private scorch: { at: Point; born: number; size: number }[] = []
  private sequence = 0
  update(events: GameEvent[], time: number) {
    for (const e of events) {
      if (!('at' in e) || e.type === 'pickup') continue
      if (e.type === 'destroy' || e.type === 'strike') {
        this.scorch.push({ at: e.at, born: time, size: e.type === 'strike' ? 110 : 38 })
      }
      const life =
        e.type === 'shot'
          ? e.site < 0
            ? 0.32
            : e.kind === 'cannon'
              ? 0.13
              : e.kind === 'tesla'
                ? 0.23
                : 2 * MISSILE_FLIGHT
          : e.type === 'strike'
            ? 1.1
            : e.type === 'destroy' || e.type === 'breach'
              ? 0.86
              : 0.58
      this.active.push({ event: e, born: time, life, seed: ++this.sequence })
    }
    this.active = this.active.filter((fx) => time - fx.born < fx.life)
    this.scorch = this.scorch.filter((fx) => time - fx.born < 7)
  }

  ground(c: Ctx, time: number, bounds: Bounds) {
    for (const { at, born, size } of this.scorch) {
      if (!bounds.visible(at, size)) continue
      const fade = 1 - (time - born) / 7
      bloom(c, at.x, at.y, size, size * 0.62, '#34241c', fade * 0.76)
      for (let i = 0; i < 8; i++) {
        const x = at.x + size * 0.49 * Math.cos(i * 2.4)
        const y = at.y + size * 0.27 * Math.sin(i * 2.4)
        const r = size * (0.13 + 0.17 * noise(i + at.x))
        bloom(c, x, y, r, r * 0.75, '#281b14', fade * 0.55)
      }
    }
  }

  draw(c: Ctx, time: number, bounds: Bounds) {
    for (const { event: e, born, life, seed } of this.active) {
      if (!bounds.visible(e.at, e.type === 'shot' ? 720 : 300)) continue
      const p = (time - born) / life
      switch (e.type) {
        case 'shot':
          weapon(c, e, p, seed)
          break
        case 'destroy':
        case 'breach':
          burst(c, e.at, p, seed, e.type === 'destroy' ? 31 : 45)
          break
        case 'strike':
          if (p < 0.42) {
            c.save()
            c.globalAlpha = (1 - p / 0.42) ** 2
            c.beginPath()
            c.ellipse(e.at.x, e.at.y, STRIKE_RADIUS, STRIKE_RADIUS * ASPECT, 0, 0, tau)
            c.fillStyle = '#ff9734aa'
            c.fill()
            c.strokeStyle = '#fff5d1'
            c.lineWidth = 6
            c.stroke()
            c.restore()
          }
          for (let i = 0; i < 8; i++) {
            const x = e.at.x + Math.cos(i * 2.4) * 17 * i
            const y = e.at.y + Math.sin(i * 2.4) * 13 * i
            burst(c, { x, y }, (p - i * 0.027) * 1.26, seed + i, 43)
          }
          break
        case 'sell':
        case 'upgrade':
        case 'build':
          construction(c, e, p)
      }
    }
    for (const { event: e, born, life } of this.active) {
      if (!bounds.visible(e.at, 125)) continue
      if (e.type === 'destroy') label(c, e.at, '+' + e.amount, '#ffdd61', (time - born) / life)
      if (e.type === 'breach') label(c, e.at, '−' + e.amount, '#ff8970', (time - born) / life)
    }
  }
}
