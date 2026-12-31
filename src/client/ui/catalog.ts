import { stats, ORE_BONUS, oreBonus, type Kind, type BuildKind, type Point } from '../../game/index.ts'
export const types: BuildKind[] = ['cannon', 'missile', 'tesla', 'power', 'refinery']
export const names: Record<Kind, string> = {
  hq: 'Command Center',
  cannon: 'Cannon',
  missile: 'Missile Pod',
  tesla: 'Tesla Coil',
  power: 'Power Plant',
  refinery: 'Refinery',
}
export const descriptions: Record<Kind, string> = {
  hq: 'Upgrade to improve the Vanguard tank, grid capacity and income.',
  cannon: 'Rapid single-target fire. Protect a flank or guard a narrow gap.',
  missile: 'Long-range rockets deal splash damage to clustered armor.',
  tesla: 'Chain lightning hits up to three vehicles and slows their advance.',
  power: 'Increases grid capacity. Build one or upgrade an existing plant to power more defenses.',
  refinery: 'Build in a gold ore zone for an extra ' + ORE_BONUS + ' credits every wave.',
}
export function describe(kind: Kind, level: number, preview: boolean, at?: Point) {
  const s = stats(kind, level)
  if (kind === 'refinery' && at) s.income += oreBonus(at)
  const power = s.power < 0 ? '+' + -s.power + ' power' : s.power + ' power used'
  if (s.damage) return s.damage + ' damage  ·  ' + s.range + ' range  ·  ' + power
  if (kind === 'hq' && preview) return '+15 tank damage  ·  +20 power  ·  +20 credits per wave'
  return power + (s.income ? '  ·  +' + s.income + ' credits per wave' : '')
}
