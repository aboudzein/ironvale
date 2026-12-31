import type { GameHost } from '../contracts/index.ts'
import { Game } from '../game/index.ts'
import { createView } from './view.ts'

// One session survives mission restarts. Controllers always read its current game.
export function createSession(host: GameHost) {
  const request: { game: Game | null } = { game: null }
  host.emit('restore', request)
  return { game: request.game ?? new Game(), view: createView(), speed: 1, host }
}

export type Session = ReturnType<typeof createSession>
