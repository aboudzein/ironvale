import {
  ASPECT,
  MISSILE_FLIGHT,
  STRIKE_RADIUS,
  TANK_WIDTH,
  type GameEvent,
  type Point,
} from '../../game/index.ts'
import { WIDTH } from './sprites.ts'
import { bloom, lamp, tau, type Bounds, type Ctx } from './drawing.ts'
import { arc, burst, noise } from './particles.ts'

// All distances are map pixels and all times are seconds. Using the rendering
// clock for particle ages keeps the scene still when the player pauses.
type Effect = { event: Extract<GameEvent, { at: Point }>; born: number; seed: number; life: number }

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
