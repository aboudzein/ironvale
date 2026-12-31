import type { GameEvent } from '../../game/index.ts'
import type { Session } from '../session.ts'
import type { createCommands } from './commands.ts'
import type { createDialogs } from './dialogs.ts'
import { number, type Notify } from './dom.ts'

export function feedback(
  session: Session,
  commands: ReturnType<typeof createCommands>,
  dialogs: ReturnType<typeof createDialogs>,
  notify: Notify,
  events: GameEvent[],
) {
  const { host, game } = session
  host.emit('gameEvents', events)
  let dirty = false
  for (const e of events) {
    if (e.type === 'shot') continue
    dirty = true
    if (e.type === 'pickup') notify('Supplies recovered · +' + e.amount + ' credits')
    else if (e.type === 'clear') {
      commands.clearSelection()
      notify('Wave ' + number(game.wave - 1) + ' cleared   ·   +' + game.income + ' credits', false, 3400)
    } else if (e.type === 'breach') notify('Command center hit   ·   −' + e.amount + ' HP', true)
    else if (e.type === 'victory' || e.type === 'defeat') dialogs.open(e.type)
  }
  if (dirty) {
    host.emit('checkpoint', game)
    commands.refresh()
  }
}
