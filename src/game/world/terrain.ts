import { CAMPS, edges, GROVES, ORE, ORE_BONUS, ORE_RANGE, ROCKS, WORLD } from '../content/index.ts'
import type { Point } from '../model.ts'
import { ASPECT } from './geometry.ts'

export function oreBonus(p: Point) {
  return ORE.some((o) => Math.hypot(p.x - o.x, (p.y - o.y) / ASPECT) <= ORE_RANGE) ? ORE_BONUS : 0
}

type Shape = { x: number; y: number; rx: number; ry: number }
const shapes: Shape[] = edges.map(([x, y, w, h]) => ({ x: x * 2.5, y: y * 2.5, rx: w * 2.5, ry: h * 2.5 }))
for (const [x, y, r] of [...GROVES, ...ROCKS]) shapes.push({ x, y, rx: r, ry: r * ASPECT })
for (const p of ORE) shapes.push({ ...p, rx: 62, ry: 45 })
for (const p of CAMPS) shapes.push({ ...p, rx: 49, ry: 35 })

// Bucket the static terrain, including padding for the largest structure.
// Both the pathfinder and the live building preview query this geometry.
const size = 256
const cols = Math.ceil(WORLD.width / size)
const buckets = Array.from({ length: cols * Math.ceil(WORLD.height / size) }, (_, index) => {
  const x = ((index % cols) + 0.5) * size,
    y = (Math.floor(index / cols) + 0.5) * size
  return shapes.filter(
    (s) => Math.abs(x - s.x) <= s.rx + 128 + size / 2 && Math.abs(y - s.y) <= s.ry + 128 + size / 2,
  )
})
export function blocked(p: Point, radius: number) {
  if (
    !Number.isFinite(p.x + p.y) ||
    p.x < radius + 24 ||
    p.y < radius * ASPECT + 24 ||
    p.x > WORLD.width - radius - 24 ||
    p.y > WORLD.height - radius * ASPECT - 24
  )
    return true
  const near = buckets[Math.floor(p.x / size) + cols * Math.floor(p.y / size)]
  for (const s of near) {
    const dx = (p.x - s.x) / (s.rx + radius)
    const dy = (p.y - s.y) / (s.ry + radius * ASPECT)
    if (dx * dx + dy * dy < 1) return true
  }
  return false
}
