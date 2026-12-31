import { ASPECT, MISSILE_FLIGHT, SITES, STRIKE_RADIUS, type GameEvent, type Point } from './types.ts'
import { WIDTH } from './sprites.ts'

// All distances are map pixels and all times are seconds. Using the rendering
// clock for particle ages keeps the scene still when the player pauses.
type Ctx = CanvasRenderingContext2D
const tau = 2 * Math.PI
const sprites = new Map<string, HTMLCanvasElement>()

// Pool the soft sprites. A late-game firefight draws hundreds of these.
export function bloom(c: Ctx, x: number, y: number, rx: number, ry: number, color: string, opacity: number) {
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

// Bright patches of white water above and below the bridge.
const rapids = [[245, 88], [222, 123], [189, 210], [209, 268], [180, 495],
  [149, 534], [170, 584], [177, 623], [142, 688], [146, 742], [169, 811], [126, 883]]

export function atmosphere(c: Ctx, t: number) {
  c.save()
  c.globalCompositeOperation = 'lighter'
  for (const [x, y] of rapids) {
    for (let i = 0; i < 8; i++) {
      const a = (t * (0.48 + noise(x + i) * 0.72) + noise(y + i)) % 1
      const intensity = Math.sin(a * Math.PI) ** 4
      const px = x + (noise(i * x + y) - 0.5) * 81 - 10 * a
      const py = y - 13 + a * 30 + (noise(y * i) - 0.5) * 26
      bloom(c, px, py, 2 + 7 * intensity, 1.7, '#c9f9ff', intensity * 0.6)
      if (i % 3 === 0) bloom(c, px, py, 1.5, 4 + intensity * 3, '#e9ffff', intensity * 0.52)
    }
  }
  c.restore()
}

export function motes(c: Ctx, t: number) {
  for (let i = 1; i < 48; i++) {
    const p = (t * 0.12 + noise(i * 4)) % 1
    const x = noise(i) * 1672 + 78 * p
    const y = 35 + noise(i * 3) * 790 - p * 51 + 12 * Math.sin(t * 1.8 + i)
    bloom(c, x, y, 2.1, 2.1, '#fff6bc', Math.sin(p * Math.PI) * 0.85)
  }
}

export function arc(c: Ctx, from: Point, to: Point, seed: number, power = 1) {
  const dx = to.x - from.x, dy = to.y - from.y
  const n = Math.max(4, Math.ceil(Math.hypot(dx, dy) / 10))
  const jitter = Math.min(17, n * 1.8) * power
  c.save()
  c.lineCap = c.lineJoin = 'round'
  c.beginPath()
  c.moveTo(from.x, from.y)
  for (let i = 1; i < n; i++) {
    const x = from.x + dx * i / n + jitter * (noise(i + seed) - 0.5)
    const y = from.y + dy * i / n + jitter * (noise(i + 43 + seed) - 0.5)
    c.lineTo(x, y)
  }
  c.lineTo(to.x, to.y)
  for (const [color, width] of [['#169cff66', 11], ['#2cdeffac', 5], ['#ebffff', 2.3]] as const) {
    c.lineWidth = width * power
    c.strokeStyle = color
    c.stroke()
  }
  c.restore()
}

type Effect = { event: GameEvent; born: number; seed: number; life: number }

function burst(c: Ctx, pos: Point, age: number, seed: number, size: number) {
  if (age < 0 || age > 1) return
  const { x, y } = pos
  // A bright flash, an expanding ring of dust, then drifting smoke.
  const flash = (1 - Math.min(1, age * 3)) ** 2
  bloom(c, x, y, size * 2.5, size * 1.7, '#ff6b0b', flash * 0.76)
  for (let i = 0; i < 12; i++) {
    const angle = i * 2.4 + seed
    const dx = Math.sin(angle) * size, dy = Math.cos(angle) * size * 0.64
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
    const px = x + age * vx, py = y + vy * age + size * 6 * age * age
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
  const site = SITES[e.site], width = WIDTH[e.kind]
  const first = e.targets[0]
  if (!first) return
  const sign = first.x > site.x ? 1 : -1
  const dest = { x: first.x, y: first.y - 14 }
  if (e.kind === 'tesla') {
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
    const dx = dest.x - from.x, dy = dest.y - from.y
    for (let i = 0; i <= 17; i++) {
      const t = progress * i / 17
      const x = from.x + dx * t, y = from.y + dy * t - Math.sin(Math.PI * t) * 57
      bloom(c, x, y, 10, 9, '#e7e2d7', (1 - age) * (0.18 + i / 27))
      if (i === 17 && progress < 1) lamp(c, x, y, 22, '#ff9f25')
    }
    if (progress === 1) burst(c, dest, (age - 0.5) * 2, seed, 22)
  }
}

function construction(c: Ctx, e: Extract<GameEvent, {site: number; type: 'sell' | 'build' | 'upgrade'}>, p: number) {
  const site = SITES[e.site], w = WIDTH[e.kind]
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
      if (!('at' in e || 'site' in e)) continue
      if (e.type === 'destroy' || e.type === 'strike') {
        this.scorch.push({ at: e.at, born: time, size: e.type === 'strike' ? 110 : 38 })
      }
      const life = e.type === 'shot' ? (e.kind === 'cannon' ? 0.13 : e.kind === 'tesla' ? 0.23 : 2 * MISSILE_FLIGHT)
        : e.type === 'strike' ? 1.1 : e.type === 'destroy' || e.type === 'breach' ? 0.86 : 0.58
      this.active.push({ event: e, born: time, life, seed: ++this.sequence })
    }
    this.active = this.active.filter(fx => time - fx.born < fx.life)
    this.scorch = this.scorch.filter(fx => time - fx.born < 7)
  }

  ground(c: Ctx, time: number) {
    for (const { at, born, size } of this.scorch) {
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

  draw(c: Ctx, time: number) {
    for (const {event: e, born, life, seed} of this.active) {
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
        case 'sell': case 'upgrade': case 'build':
          construction(c, e, p)
      }
    }
    for (const {event: e, born, life} of this.active) {
      if (e.type === 'destroy') label(c, e.at, '+' + e.amount, '#ffdd61', (time - born) / life)
      if (e.type === 'breach') label(c, e.at, '−' + e.amount, '#ff8970', (time - born) / life)
    }
  }
}
