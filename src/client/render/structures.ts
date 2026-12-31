import { MAX_HP, type Building, type Kind, type Point } from '../../game/index.ts'
import { FRAMES, WIDTH, type Art } from './sprites.ts'
import { bloom, lamp, polygon, tau, type Ctx } from './drawing.ts'
import { arc, plume } from './particles.ts'
import type { Shadows } from './shadows.ts'

const levels = ['#fff', '#fff', '#aaecff', '#ffd75a']

export function hqHealth(c: Ctx, p: Point, hp: number) {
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

export function rank(c: Ctx, p: Point, level: number, w: number) {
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

export function structure(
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
