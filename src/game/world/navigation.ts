import { ASPECT, distance } from './geometry.ts'
import type { Building, Point } from '../model.ts'
import { blocked } from './terrain.ts'
import { footprint, WORLD } from '../content/index.ts'

// The grid is for route finding only. Orders, construction, destinations and
// movement retain their exact ground coordinates, including between cells.
const step = 32
const row = step * ASPECT
const cols = Math.ceil(WORLD.width / step)
const rows = Math.ceil(WORLD.height / row)
const cells = cols * rows
const centers = Array.from({ length: cells }, (_, i) => ({
  x: ((i % cols) + 0.5) * step,
  y: (Math.floor(i / cols) + 0.5) * row,
}))
const terrain = new Map<number, Uint8Array>()
const directions = [-1, 1, -cols, cols, -cols - 1, -cols + 1, cols - 1, cols + 1]
export const UNIT_RADIUS = 28
export const TANK_RADIUS = 40

function occupancy(radius: number, obstacles: Building[]) {
  // Additional clearance allows a straight step between adjacent cell centers.
  // Every final segment is also checked against the actual collision shapes.
  const padding = radius + 5
  if (!terrain.has(radius)) {
    terrain.set(
      radius,
      Uint8Array.from(centers, (p) => (blocked(p, padding) ? 0 : 1)),
    )
  }
  const open = terrain.get(radius)!.slice()
  for (const b of obstacles) {
    const r = footprint(b.kind) + padding
    const x0 = Math.max(0, Math.floor((b.x - r) / step))
    const x1 = Math.min(cols - 1, Math.floor((b.x + r) / step))
    const y0 = Math.max(0, Math.floor((b.y - r * ASPECT) / row))
    const y1 = Math.min(rows - 1, Math.floor((b.y + r * ASPECT) / row))
    for (let y = y0; y <= y1; y++) {
      for (let x = x0; x <= x1; x++) {
        const i = x + y * cols
        if (distance(centers[i], b) < r) open[i] = 0
      }
    }
  }
  return open
}

// Reverse Dijkstra lets all incoming fronts and moving vehicles share a single
// search to HQ. Integer bucket priorities give diagonals a cost of 14 vs 10.
function flow(open: Uint8Array, end: number) {
  const next = new Int32Array(cells).fill(-1)
  const costs = new Int32Array(cells).fill(0x7fffffff)
  const queue: number[][] = [[end]]
  next[end] = end
  costs[end] = 0
  for (let cost = 0; cost < queue.length; cost++) {
    const batch = queue[cost]
    if (!batch) continue
    for (const i of batch) {
      if (costs[i] !== cost) continue
      for (const delta of directions) {
        const j = i + delta
        if (!open[j]) continue
        // Border cells are impassable because of the unit radius. Never cut
        // diagonally between two occupied cells, even at a convex corner.
        const diagonal = Math.abs(delta) !== 1 && Math.abs(delta) !== cols
        const price = cost + (diagonal ? 14 : 10)
        if (costs[j] <= price) continue
        if (diagonal) {
          const vertical = Math.sign(delta) * cols
          if (!open[i + vertical] || !open[j - vertical]) continue
        }
        next[j] = i
        costs[j] = price
        ;(queue[price] ??= []).push(j)
      }
    }
  }
  return next
}

export class Navigation {
  private goal: Point
  private radius: number
  private obstacles: Building[]
  private next: Int32Array | undefined

  constructor(buildings: (Building | null)[], goal: Point, radius = UNIT_RADIUS) {
    this.goal = { x: goal.x, y: goal.y }
    this.radius = radius
    this.obstacles = buildings.filter((b): b is Building => b !== null)
  }

  private clear(p: Point, margin = 0) {
    const clearance = this.radius + margin
    return (
      !blocked(p, clearance) && !this.obstacles.some((b) => distance(p, b) < footprint(b.kind) + clearance)
    )
  }

  private visible(a: Point, b: Point, margin = 0.5) {
    // Leave half a pixel of clearance so the chord between two samples
    // cannot graze the inside of a boulder or building on a tangent.
    const count = Math.ceil(distance(a, b) / 8)
    for (let i = 1; i < count; i++) {
      const t = i / count
      if (!this.clear({ x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t }, margin)) return false
    }
    return true
  }

  // A saved route may start midway through a previously smoothed segment.
  // Check the actual footprint without adding the smoothing margin again.
  canFollow(from: Point, path: Point[]) {
    if (!this.clear(from)) return false
    for (const p of path) {
      if (!this.clear(p) || !this.visible(from, p, 0)) return false
      from = p
    }
    return from.x === this.goal.x && from.y === this.goal.y
  }

  // Find a nearby reachable cell with a clear connection to an exact position.
  // A unit adjacent to a wall can be closer to a blocked cell than an open one.
  private anchor(p: Point, available: (i: number) => boolean) {
    const cx = Math.floor(p.x / step)
    const cy = Math.floor(p.y / row)
    let best = -1
    let shortest = Infinity
    for (let y = Math.max(0, cy - 2); y <= Math.min(rows - 1, cy + 2); y++) {
      for (let x = Math.max(0, cx - 2); x <= Math.min(cols - 1, cx + 2); x++) {
        const i = x + y * cols
        if (!available(i)) continue
        const d = distance(p, centers[i])
        if (d >= shortest || !this.visible(p, centers[i])) continue
        best = i
        shortest = d
      }
    }
    return best
  }

  route(from: Point): Point[] | null {
    if (!this.clear(from) || !this.clear(this.goal)) return null
    if (this.visible(from, this.goal)) return [this.goal]
    if (!this.next) {
      const open = occupancy(this.radius, this.obstacles)
      const end = this.anchor(this.goal, (i) => open[i] === 1)
      if (end === -1) return null
      this.next = flow(open, end)
    }
    const next = this.next
    let cell = this.anchor(from, (i) => next[i] !== -1)
    if (cell === -1) return null
    const raw: Point[] = []
    while (cell !== next[cell]) {
      raw.push(centers[cell])
      cell = next[cell]
    }
    raw.push(centers[cell], this.goal)

    // String-pull the stair-step route into long, unobstructed runs. Exponential
    // probes avoid checking every increasingly long segment through open ground.
    const path: Point[] = []
    for (let start = 0; start < raw.length;) {
      if (!this.visible(from, raw[start])) return null
      let furthest = start
      let limit = raw.length
      for (let gap = 1; start + gap < raw.length; gap *= 2) {
        if (!this.visible(from, raw[start + gap])) {
          limit = start + gap
          break
        }
        furthest = start + gap
      }
      while (limit - furthest > 1) {
        const mid = Math.floor((limit + furthest) / 2)
        if (this.visible(from, raw[mid])) furthest = mid
        else limit = mid
      }
      from = raw[furthest]
      path.push(from)
      start = furthest + 1
    }
    return path
  }
}
