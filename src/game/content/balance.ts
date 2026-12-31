import type { Building, Kind, Stats } from '../model.ts'

export const MAX_HP = 20
export const STRIKE_RADIUS = 160
export const MISSILE_FLIGHT = 0.32
export const TANK_WIDTH = 102
export const TANK_RANGE = 300
export const TANK_SPEED = 230
export const TICK = 1 / 60
export const PREP_DELAY = 0.45

export function footprint(kind: Kind) {
  return { hq: 117, cannon: 58, missile: 59, tesla: 53, power: 68, refinery: 77 }[kind]
}

export const COST: Record<Kind, number> = {
  hq: 0,
  cannon: 150,
  missile: 275,
  tesla: 350,
  power: 200,
  refinery: 250,
}

export const base: Record<Kind, Stats> = {
  hq: { damage: 0, range: 0, interval: 0, power: -40, income: 60 },
  cannon: { damage: 18, range: 300, interval: 0.39, power: 10, income: 0 },
  missile: { damage: 76, range: 430, interval: 1.8, power: 20, income: 0 },
  tesla: { damage: 54, range: 300, interval: 1.28, power: 30, income: 0 },
  power: { damage: 0, range: 0, interval: 0, power: -60, income: 0 },
  refinery: { damage: 0, range: 0, interval: 0, power: 10, income: 90 },
}

export function stats(kind: Kind, level: number): Stats {
  const values = { ...base[kind] }
  const upgrades = level - 1
  if (values.damage) {
    values.damage = Math.round(values.damage * [1, 1.7, 2.65][upgrades])
    values.range += 20 * upgrades
  }
  if (kind === 'hq') {
    values.power -= 20 * upgrades
    values.income += 20 * upgrades
  } else if (kind === 'power') {
    values.power -= 45 * upgrades
  } else {
    values.power += 5 * upgrades
    if (kind === 'refinery') values.income += 65 * upgrades
  }
  return values
}

export function upgradeCost(b: Building): number {
  if (b.level >= 3) return 0
  if (b.kind === 'hq') return b.level === 1 ? 375 : 550
  return Math.round(COST[b.kind] * (b.level === 1 ? 0.8 : 1.2))
}

export function refund(b: Building): number {
  return Math.floor(b.spent * 0.75)
}

export const vehicles = {
  scout: { armor: 1, speed: 113, damage: 1, bounty: 9, spacing: 63 },
  tank: { armor: 1.9, speed: 96, damage: 2, bounty: 16, spacing: 73 },
  siege: { armor: 4.8, speed: 79, damage: 5, bounty: 30, spacing: 86 },
}
