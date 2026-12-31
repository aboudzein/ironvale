import type { Camera } from '../render/index.ts'
import type { Session } from '../session.ts'
import type { createCommands } from '../ui/commands.ts'
import type { createDialogs } from '../ui/dialogs.ts'
import { types } from '../ui/catalog.ts'
import { get } from '../ui/dom.ts'

export function bindShortcuts(
  session: Session,
  camera: Camera,
  commands: ReturnType<typeof createCommands>,
  dialogs: ReturnType<typeof createDialogs>,
  signal: AbortSignal,
) {
  const { host } = session
  function setSpeed(speed: number) {
    session.speed = speed
    get('speed').querySelector('b')!.textContent = speed + '×'
  }
  function cycle() {
    setSpeed((session.speed % 3) + 1)
    host.emit('cue', 'select')
  }
  const buttons: Record<string, () => void> = {
    speed: cycle,
    pause: () => dialogs.open('pause'),
    help: dialogs.manual,
    reset: () => camera.reset(),
    zoomIn: () => camera.scale(1.25),
    zoomOut: () => camera.scale(0.8),
    primary: commands.command,
  }
  for (const [id, handler] of Object.entries(buttons))
    get(id).addEventListener('click', handler, { signal })
  get('game').addEventListener('pointerdown', () => host.emit('gesture', undefined), {
    capture: true,
    signal,
  })
  document.addEventListener(
    'visibilitychange',
    () => {
      if (document.hidden && session.game.phase === 'combat' && !dialogs.paused()) dialogs.open('pause')
    },
    { signal },
  )
  window.addEventListener(
    'keydown',
    (e) => {
      if (e.metaKey || e.altKey || e.ctrlKey || e.repeat) return
      host.emit('gesture', undefined)
      const key = e.key.toLowerCase()
      if (dialogs.paused()) return dialogs.key(e)
      if (key === ' ') {
        e.preventDefault()
        commands.command()
      } else if (key === 'escape' && !get('selection').hidden) commands.cancel()
      else if (key === 'p' || key === 'escape') dialogs.open('pause')
      else if (key === 'f') cycle()
      else if (key === '?' || key === 'h') dialogs.manual()
      else if (/^[1-5]$/.test(key)) commands.choose(types[Number(key) - 1])
      else if (key === '+' || key === '=') camera.scale(1.25)
      else if (key === '-') camera.scale(0.8)
      else if (key === '0' || key === 'home') camera.reset()
      else if (key === 't') commands.selectTank(true)
      else host.emit('shortcut', key)
    },
    { signal },
  )
  return setSpeed
}
