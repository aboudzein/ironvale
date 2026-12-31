import { WORLD, type Point } from '../../game/index.ts'
import { bloom, lamp, tau, type Bounds, type Ctx } from './drawing.ts'

// A repeatable hash gives particles independent trajectories with no mutable
// random stream shared with the simulation.
export function noise(seed: number) {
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

// Red signal flares at enemy assembly points, visible when scouting ahead.
export function flare(c: Ctx, p: Point, t: number) {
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

export function burst(c: Ctx, pos: Point, age: number, seed: number, size: number) {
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
