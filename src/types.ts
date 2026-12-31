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
export const WORLD = { width: 3840, height: 2560 }
export const TANK_WIDTH = 102
export const TANK_RANGE = 300
export type Tank = Point & { angle: number; moving: boolean }
export type Building = Point & { kind: Kind; level: number; cooldown: number; spent: number }
export type Enemy = Point & {
  id: number
  kind: Vehicle
  hp: number
  maxHp: number
  distance: number
  angle: number
  slow: number
  speed: number
  bounty: number
  damage: number
}
export type GameEvent =
  | { type: 'build' | 'sell' | 'upgrade'; site: number; at: Point; kind: Kind }
  | { type: 'shot'; site: number; at: Point; kind: Kind; targets: Point[] }
  | { type: 'destroy' | 'breach' | 'pickup'; at: Point; amount: number }
  | { type: 'strike'; at: Point }
  | { type: 'wave' | 'clear' | 'victory' | 'defeat' }
export type Stats = { damage: number; range: number; interval: number; power: number; income: number }
export type Mission = {
  claimed: number[]
  tank: Tank
  destination: Point | null
  fronts: Point[]
  phase: Phase
  wave: number
  hp: number
  credits: number
  kills: number
  buildings: (Building | null)[]
  enemies: Enemy[]
  events: GameEvent[]
  strikeReady: boolean
  total: number
  remaining: number
}
export type Art = {
  valley: HTMLCanvasElement
  friendly: HTMLCanvasElement
  structures: HTMLImageElement
  column: HTMLImageElement
}
export type View = {
  tankSelected: boolean
  validPlacement: boolean
  hover: number
  selected: number
  placing: BuildKind | null
  targeting: boolean
  pointer: Point | null
  time: number
  dt: number
}
