import { ASPECT, ORE, ORE_RANGE, footprint, oreBonus, type Kind, type Point } from '../../game/index.ts'
import { FRAMES, WIDTH, type Art } from './sprites.ts'
import { lamp, tau, type Bounds, type Ctx } from './drawing.ts'

const overlay = {
  tower: ['#3fb8ff29', '#aeebff'],
  unit: ['#3fb8ff0b', '#b4eafa9c'],
  valid: ['#36fd8c27', '#9bffc0'],
  invalid: ['#f42f3334', '#ff8b78'],
  strike: ['#ec451c39', '#ffbc69'],
}

export function disk(c: Ctx, p: Point, radius: number, t: number, mode: keyof typeof overlay) {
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

export function reticle(c: Ctx, p: Point) {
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

export function miningZones(c: Ctx, bounds: Bounds, pointer: Point | null, t: number) {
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
export function destination(c: Ctx, tank: Point, goal: Point, time: number, selected: boolean) {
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

export function ghost(c: Ctx, art: Art, p: Point, kind: Kind, valid: boolean) {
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
