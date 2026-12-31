import type { Kind, Point, Vehicle } from '../model.ts'

export const SCENARIO = { id: 'twin-lakes', title: 'Twin Lakes' } as const
export const WORLD = { width: 3840, height: 2560 }
export const INITIAL_BUILDINGS: Kind[] = ['hq', 'cannon', 'tesla', 'power', 'refinery']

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
export const ORE_RANGE = 225
export const ORE_BONUS = 55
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
export const edges = [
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

const unitKinds: Record<string, Vehicle> = { S: 'scout', T: 'tank', H: 'siege' }

function wave(health: number, entrances: number[], formation: string) {
  const column = Array.from(formation.replaceAll(' ', ''), (code) => unitKinds[code])
  return { health, entrances, column }
}

// Entrances run clockwise from west. Each formation is in deployment order.
export const waves = [
  wave(80, [0], 'SSS SSS SSS'),
  wave(95, [1], 'SSS TSST SSS'),
  wave(120, [7], 'TSS TSS TSS TS'),
  wave(145, [4], 'SSS HTS STS TSS'),
  wave(174, [0, 4], 'TTS SST TTS SST SS'),
  wave(195, [2, 6], 'STH TTH STS TTH SS'),
  wave(215, [3, 5], 'TTS STT SST HTT SSS'),
  wave(235, [1, 7], 'HTS STH HTS STT HTS S'),
  wave(258, [0, 3, 6], 'TTS HTT SSS TTH TTS SSS'),
  wave(282, [1, 4, 7], 'HST TTH SST TTH SHT TTS S'),
  wave(305, [2, 5, 0], 'THT SSS HTT THT SSS HTT SS'),
  wave(330, [0, 2, 4, 6], 'HTT HSS HTT HSS HTT HSS HTT S'),
]
export const WAVES = waves.length
