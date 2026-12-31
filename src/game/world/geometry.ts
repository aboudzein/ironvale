import { WORLD } from '../content/index.ts'
import type { Point } from '../model.ts'

export const ASPECT = 0.72

export const point = ({ x, y }: Point): Point => ({ x, y })
export const inside = (p: Point) => p.x >= 0 && p.x <= WORLD.width && p.y >= 0 && p.y <= WORLD.height
export const heading = (a: Point, b: Point) => Math.atan2(b.y - a.y, b.x - a.x)

// Distances are measured on the ground plane, undoing the vertical projection.
export function distance(a: Point, b: Point) {
  return Math.hypot(a.x - b.x, (a.y - b.y) / ASPECT)
}

export function pathLength(from: Point, path: Point[]) {
  let length = 0
  for (const to of path) {
    length += distance(from, to)
    from = to
  }
  return length
}
