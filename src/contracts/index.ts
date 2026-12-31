import type { Kernel, Plugin } from '../kernel/index.ts'
import type { Game, GameEvent, Mission, Point } from '../game/index.ts'

// Plugins receive only the operations needed for a map overlay.
export type Viewport = {
  readonly hud: number
  bounds(): { left: number; top: number; right: number; bottom: number }
  screen(point: Point): Point
  reveal(point: Point): void
}

export type Mount = {
  toolbar: HTMLElement
  overlay: HTMLElement
  camera: Viewport
  icon(name: 'audio' | 'mute' | 'go' | 'enemy' | 'shield'): string
}

export type GameHooks = {
  mount: Mount
  restore: { game: Game | null }
  checkpoint: Game
  gameEvents: readonly GameEvent[]
  overview: Readonly<Mission>
  gesture: undefined
  cue: 'select' | 'error'
  suspend: boolean
  shortcut: string
  help: string[]
}

export type GamePlugin = Plugin<GameHooks>
export type GameHost = Pick<Kernel<GameHooks>, 'emit'>
