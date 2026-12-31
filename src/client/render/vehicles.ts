import { ASPECT, TANK_WIDTH, type Enemy, type Point, type Tank } from '../../game/index.ts'
import { VEHICLES, type Art } from './sprites.ts'
import { bloom, lamp, tau, type Bounds, type Ctx } from './drawing.ts'
import { plume } from './particles.ts'
import { orient, type Shadows } from './shadows.ts'

const vehicleWidth = { scout: 65, tank: 81, siege: 98 }

// Interpolate around the shortest arc, including when crossing ±π. The
// simulation remains authoritative for position, speed, and shot timing.
export class Heading {
  private facing = new WeakMap<Point, number>()
  turn(unit: Enemy | Tank, dt: number) {
    const old = this.facing.get(unit) ?? unit.angle
    const delta = unit.angle - old
    const angle = old + Math.atan2(Math.sin(delta), Math.cos(delta)) * (1 - Math.exp(-dt * 19))
    this.facing.set(unit, angle)
    return angle
  }
}

export function lifeBar(c: Ctx, e: Enemy) {
  const w = vehicleWidth[e.kind]
  const x = e.x - w * 0.3,
    y = e.y - w * (0.58 + 0.16 * Math.abs(Math.sin(e.angle))) - 9
  c.fillStyle = '#190e10ec'
  c.fillRect(x - 1.7, y - 1.7, w * 0.6 + 3.4, 7.3)
  c.fillStyle = e.slow > 0 ? '#61ebff' : '#ff5844'
  c.fillRect(x, y, (w * 0.6 * e.hp) / e.maxHp, 4)
}

export class Treads {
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

export function unitRing(c: Ctx, tank: Point, selected: boolean, time: number) {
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

export function vehicle(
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
