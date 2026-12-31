import { Game } from './simulation.ts'
import { SITES, WAVES, MAX_HP } from './types.ts'

const saveSlot = 'ironvale.river-pass.v1'

// Save only during preparation. A refresh during combat replays the wave
// from its original economy without duplicating kills or strike charges.
export function checkpoint(game: Game) {
  try {
    if (game.phase === 'prep') localStorage.setItem(saveSlot, JSON.stringify({ ...game, events: [] }))
    if (game.phase === 'won' || game.phase === 'lost') localStorage.removeItem(saveSlot)
  } catch {
    /* Offline file URLs and sandboxed iframes may disable storage. */
  }
}

export function restore() {
  try {
    const saved = JSON.parse(localStorage.getItem(saveSlot) || 'null')
    if (
      saved?.phase === 'prep' &&
      saved.buildings?.length === SITES.length &&
      saved.buildings[0]?.kind === 'hq' &&
      saved.enemies?.length === 3 &&
      saved.wave >= 1 &&
      saved.wave <= WAVES &&
      saved.hp > 0 &&
      saved.hp <= MAX_HP
    ) {
      const restored = new Game()
      for (const field of Object.keys(restored)) {
        if (!Object.hasOwn(saved, field)) return new Game()
        Reflect.set(restored, field, saved[field])
      }
      return restored
    }
  } catch {
    /* Start a new mission if storage is unavailable. */
  }
  return new Game()
}
