// World positions are pixels on the original terrain, with y increasing down.
export type Point = { x: number; y: number }
export type Kind = 'cannon' | 'missile' | 'tesla' | 'power' | 'refinery' | 'hq'
export type BuildKind = Exclude<Kind, 'hq'>
export type Vehicle = 'scout' | 'tank' | 'siege'
export type Phase = 'prep' | 'combat' | 'won' | 'lost'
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

// Simulation-only state. Clients can read Enemy without depending on its route.
export type Attacker = Enemy & { path: Point[] }
export type Missile = { at: Point; damage: number; flight: number; target: number }
