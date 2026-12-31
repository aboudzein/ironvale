// World positions are pixels on the original terrain, with y increasing down.
export type Point = { x: number; y: number }
export type Kind = 'cannon' | 'missile' | 'tesla' | 'power' | 'refinery' | 'hq'
export type BuildKind = Exclude<Kind, 'hq'>
export type Vehicle = 'scout' | 'tank' | 'siege'
export type Phase = 'prep' | 'combat' | 'won' | 'lost'
export const WAVES = 12
export const MAX_HP = 20
export const ASPECT = 0.72 // range disk vertical scale, also applies to splash and airstrikes
export const STRIKE_RADIUS = 160
export const MISSILE_FLIGHT = 0.32
export const WORLD = { width: 1672, height: 941 }
export const ROAD: Point[] = [
  [-70, 356], [10, 362], [165, 371], [311, 381], [374, 392], [410, 405],
  [430, 424], [444, 452], [454, 495], [472, 529], [501, 552], [545, 570],
  [604, 578], [663, 574], [716, 562], [757, 544], [804, 514], [845, 477],
  [910, 411], [955, 371], [997, 342], [1056, 316], [1111, 302], [1164, 294],
  [1212, 295], [1257, 301], [1301, 314], [1341, 333], [1378, 359], [1403, 390],
  [1432, 432], [1462, 469], [1491, 494]
].map(([x,y]) => ({x,y}))
// Sites are indexed by their position in this array. (x,y) is the ground contact center.
export const SITES = [
  [1491, 494, 1], [605, 424, 1], [1010, 490, 1], [1320, 225, 1], [1228, 572, 1],
  [493, 316, 1], [790, 363, 1], [815, 629, 1], [1056, 226, 1], [1222, 415, 1],
  [666, 245, 1], [1376, 610, 2], [1084, 645, 2], [462, 617, 2],
  [926, 288, 3], [643, 665, 3], [1506, 330, 3]
].map(([x,y,level]) => ({x,y,level}))
export type Building = { kind: Kind; level: number; cooldown: number; spent: number }
export type Enemy = Point & {
  id: number; kind: Vehicle; hp: number; maxHp: number; distance: number
  angle: number; slow: number; speed: number; bounty: number; damage: number
}
export type GameEvent =
  | { type: 'build' | 'sell' | 'upgrade'; site: number; kind: Kind }
  | { type: 'shot'; site: number; kind: Kind; targets: Point[] }
  | { type: 'destroy' | 'breach'; at: Point; amount: number }
  | { type: 'strike'; at: Point }
  | { type: 'wave' | 'clear' | 'victory' | 'defeat' }
export type Stats = { damage: number; range: number; interval: number; power: number; income: number }
export type Mission = {
  phase: Phase; wave: number; hp: number; credits: number; kills: number
  buildings: (Building | null)[]; enemies: Enemy[]; events: GameEvent[]
  strikeReady: boolean; total: number; remaining: number
}
export type Art = { valley: HTMLImageElement; structures: HTMLImageElement; column: HTMLImageElement }
export type View = {
  hover: number; selected: number; placing: BuildKind | null; targeting: boolean
  pointer: Point | null; time: number; dt: number
}
