import { Game, COST } from './simulation.ts'
import { WAVES, MAX_HP, WORLD, type Point } from './types.ts'

// River Pass checkpoints use fixed plot indices. Keep that original save
// intact rather than projecting old structures onto unrelated terrain.
const saveSlot = 'ironvale.twin-lakes.v1'
export function checkpoint(game: Game) {
  try {
    if (game.phase === 'prep') localStorage.setItem(saveSlot, JSON.stringify({ ...game, events: [] }))
    if (game.phase === 'won' || game.phase === 'lost') localStorage.removeItem(saveSlot)
  } catch {
    /* Offline file URLs and sandboxed iframes may disable storage. */
  }
}

const validPoint = (p: Point) =>
  p &&
  Number.isFinite(p.x) &&
  Number.isFinite(p.y) &&
  p.x >= 0 &&
  p.x <= WORLD.width &&
  p.y >= 0 &&
  p.y <= WORLD.height

export function restore() {
  const game = new Game()
  try {
    const saved = JSON.parse(localStorage.getItem(saveSlot) || 'null') as Game | null
    if (
      saved?.phase === 'prep' &&
      Number.isInteger(saved.wave) &&
      saved.wave >= 1 &&
      saved.wave <= WAVES &&
      saved.hp > 0 &&
      saved.hp <= MAX_HP &&
      Number.isFinite(saved.credits) &&
      saved.credits >= 0 &&
      saved.buildings[0]?.kind === 'hq' &&
      saved.buildings.every(
        (b) => !b || (validPoint(b) && Object.hasOwn(COST, b.kind) && [1, 2, 3].includes(b.level)),
      ) &&
      saved.enemies.every((e) => validPoint(e) && e.path.every(validPoint)) &&
      validPoint(saved.tank) &&
      Array.isArray(saved.claimed) &&
      Object.keys(game).every((field) => Object.hasOwn(saved, field))
    ) {
      for (const field of Object.keys(game)) Reflect.set(game, field, Reflect.get(saved, field))
      game.events = []
    }
  } catch {
    /* A malformed or unavailable checkpoint should never prevent play. */
  }
  return game
}
