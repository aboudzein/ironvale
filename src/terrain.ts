import { ASPECT, WORLD, type Kind, type Point } from './types.ts'

const points = (pairs: number[][]): Point[] => pairs.map(([x, y]) => ({ x, y }))
export const START = points([
  [1920, 1280],
  [1600, 1210],
  [1800, 1440],
  [2110, 1160],
  [2190, 1370],
])
// Gates, clockwise from the western meadow. These are spawn locations, not routes.
export const FRONTS = points([
  [495, 1350],
  [585, 839],
  [1760, 460],
  [3020, 552],
  [3265, 1280],
  [3020, 2050],
  [2260, 2125],
  [1090, 1755],
])
export const TANK_START: Point = { x: 1690, y: 1320 }
export const ORE = points([
  [2450, 1375],
  [1190, 1050],
  [2480, 1800],
  [1440, 1900],
  [2920, 842],
  [1635, 650],
])
export const SUPPLIES = points([
  [1395, 1435],
  [2380, 995],
  [910, 1180],
  [2020, 680],
  [2890, 1560],
  [1880, 1960],
])
export const SUPPLY_VALUE = 100
export function footprint(kind: Kind) {
  return { hq: 117, cannon: 58, missile: 59, tesla: 53, power: 68, refinery: 77 }[kind]
}
export const ORE_RANGE = 225
export function oreBonus(p: Point) {
  return ORE.some((o) => Math.hypot(p.x - o.x, (p.y - o.y) / ASPECT) <= ORE_RANGE) ? 55 : 0
}

// Each group forms a navigable landmark whose visible props and collision use
// the same footprint. The rest of the valley is continuously buildable.
export const GROVES = [
  [1395, 958, 126],
  [1820, 844, 74],
  [2180, 865, 102],
  [2650, 1160, 146],
  [2580, 1610, 76],
  [2170, 1660, 118],
  [1490, 1678, 103],
  [1120, 1450, 79],
  [847, 903, 123],
  [1004, 1514, 85],
  [1290, 631, 89],
  [2020, 450, 105],
  [2690, 698, 113],
  [3080, 1025, 124],
  [3160, 1550, 92],
  [2990, 1830, 137],
  [2564, 2075, 96],
  [1640, 2065, 121],
  [1245, 1875, 67],
  [726, 1106, 76],
]
export const ROCKS = [
  [1330, 1160, 56],
  [1635, 918, 48],
  [2280, 926, 41],
  [2510, 1145, 46],
  [1950, 1590, 60],
  [1550, 1610, 42],
  [900, 1430, 75],
  [1490, 730, 69],
  [2152, 745, 58],
  [2700, 1460, 73],
  [2660, 1770, 69],
  [1840, 1770, 51],
  [1144, 810, 51],
  [3250, 900, 49],
  [2090, 1880, 69],
  [2780, 930, 48],
]
export const CAMPS = points([
  [1188, 1220],
  [2364, 1560],
  [2770, 1950],
  [882, 1035],
  [2000, 847],
])

// Ellipses in the source painting's 1536 × 1024 coordinates trace cliffs,
// shoreline and tree lines. Size them in world coordinates just once.
const edges = [
  [71, 89, 268, 119],
  [187, 137, 136, 70],
  [334, 125, 141, 50],
  [433, 44, 158, 86],
  [567, 36, 205, 79],
  [764, 17, 110, 50],
  [922, 17, 98, 39],
  [1105, 7, 210, 60],
  [1220, 64, 70, 72],
  [1454, 29, 142, 88],
  [1502, 166, 103, 94],
  [1343, 212, 72, 33],
  [1444, 286, 47, 35],
  [1332, 327, 40, 22],
  [1404, 371, 34, 24],
  [1504, 502, 88, 156],
  [1419, 598, 120, 70],
  [1373, 555, 63, 36],
  [1299, 451, 83, 34],
  [1246, 617, 33, 15],
  [1514, 749, 93, 143],
  [1343, 737, 51, 24],
  [1437, 894, 163, 94],
  [1502, 1004, 285, 84],
  [1170, 899, 54, 31],
  [1060, 990, 178, 60],
  [807, 978, 234, 96],
  [790, 836, 55, 23],
  [549, 1016, 220, 63],
  [437, 806, 55, 45],
  [420, 757, 65, 32],
  [549, 872, 39, 63],
  [355, 998, 220, 64],
  [145, 899, 332, 112],
  [96, 800, 245, 114],
  [118, 710, 127, 59],
  [285, 830, 104, 72],
  [73, 977, 141, 85],
  [42, 620, 60, 87],
  [115, 556, 44, 19],
  [317, 659, 62, 43],
  [70, 450, 92, 70],
  [188, 461, 65, 36],
  [77, 350, 60, 43],
  [19, 227, 127, 147],
  [150, 187, 114, 51],
  [302, 275, 40, 22],
  [387, 271, 52, 37],
  [405, 318, 24, 14],
  [921, 138, 85, 32],
  [1030, 176, 72, 36],
  [982, 85, 56, 31],
]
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
