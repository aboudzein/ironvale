import type { GamePlugin } from '../../contracts/index.ts'
import { decodeCheckpoint, encodeCheckpoint, SCENARIO } from '../../game/index.ts'

// Leave the original River Pass slot intact. Its fixed plots do not map to Twin Lakes.
const saveSlot = 'ironvale.' + SCENARIO.id + '.v1'

export const checkpoints: GamePlugin = {
  id: 'checkpoints',
  install({ on }) {
    on('restore', (request) => {
      try {
        const data = localStorage.getItem(saveSlot)
        if (data !== null) request.game = decodeCheckpoint(data)
      } catch {
        // Storage may be disabled for file URLs or sandboxed frames.
      }
    })
    on('checkpoint', (game) => {
      try {
        if (game.phase === 'prep') localStorage.setItem(saveSlot, encodeCheckpoint(game))
        if (game.phase === 'won' || game.phase === 'lost') localStorage.removeItem(saveSlot)
      } catch {
        // A full or unavailable store must never interrupt play.
      }
    })
  },
}
