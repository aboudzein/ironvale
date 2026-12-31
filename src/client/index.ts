import './ui/styles/base.css'
import './ui/styles/header.css'
import './ui/styles/hud.css'
import './ui/styles/dialogs.css'
import './ui/styles/responsive.css'
import type { GameHost } from '../contracts/index.ts'
import { Game, SCENARIO, WAVES } from '../game/index.ts'
import { loadArt } from './assets.ts'
import { createSession } from './session.ts'
import { bindMovement } from './input/movement.ts'
import { bindShortcuts } from './input/shortcuts.ts'
import { Battlefield, Camera, drawSupplies, supplyAt } from './render/index.ts'
import { createCommands } from './ui/commands.ts'
import { createDialogs } from './ui/dialogs.ts'
import { createNotifier, get, number } from './ui/dom.ts'
import { feedback } from './ui/feedback.ts'
import { icon, type Icon } from './ui/icons.ts'

export async function mountGame(host: GameHost) {
  document.title = 'Ironvale • ' + SCENARIO.title
  get('mission').textContent = SCENARIO.title
  get('wave-total').textContent = '/ ' + WAVES
  get('loading').textContent = 'DEPLOYING TO ' + SCENARIO.title.toUpperCase()
  const { art, scenery } = await loadArt()
  const root = get('game')
  const field = get<HTMLCanvasElement>('field')
  const mini = get<HTMLCanvasElement>('mini')
  const ctx = field.getContext('2d', { alpha: false })!
  const mapCtx = mini.getContext('2d')!
  const session = createSession(host)
  const { view } = session
  const camera = new Camera(root, field, art.valley)
  const lifetime = new AbortController()
  const { signal } = lifetime
  const notify = createNotifier(host, signal)
  for (const el of root.querySelectorAll<HTMLElement>('[data-icon]'))
    el.innerHTML = icon(el.dataset.icon as Icon)
  let scene = new Battlefield(art)
  const commands = createCommands(session, camera, art, notify)
  const dialogs = createDialogs(session, () => {
    session.game = new Game()
    scene = new Battlefield(art)
    camera.reset()
    host.emit('checkpoint', session.game)
    setSpeed(1)
    commands.cancel()
  })
  const setSpeed = bindShortcuts(session, camera, commands, dialogs, signal)
  const movement = bindMovement(
    field,
    mini,
    camera,
    {
      paused: dialogs.paused,
      tap: commands.fieldTap,
      alternate: commands.alternate,
    },
    signal,
  )
  host.emit('mount', { toolbar: get('toolbar'), overlay: get('overlay'), camera, icon })
  commands.refresh()
  get('loading').hidden = true
  if (session.game.wave > 1) notify('Checkpoint restored · Wave ' + number(session.game.wave))

  let lastTime = 0,
    lastMap = 0
  function frame(now: number) {
    const { game } = session
    const dt = Math.min(0.1, (now - lastTime) / 1000)
    lastTime = now
    view.dt = dialogs.paused() ? 0 : dt * (game.phase === 'combat' ? session.speed : 1)
    view.time += view.dt
    const moving = game.tank.moving
    game.update(view.dt)
    if (moving && !game.tank.moving) host.emit('checkpoint', game)
    const p = (view.pointer = movement(dt))
    view.hover = p && !view.placing && !view.targeting ? camera.hitTest(game, p) : -1
    view.validPlacement = !!(p && view.placing && !game.canBuild(p, view.placing))
    if (p) {
      const cursor = view.placing
        ? view.validPlacement
          ? 'crosshair'
          : 'not-allowed'
        : view.targeting
          ? 'crosshair'
          : view.hover !== -1 || camera.tankHit(game, p) || supplyAt(p, game)
            ? 'pointer'
            : view.tankSelected
              ? 'crosshair'
              : 'grab'
      if (field.style.cursor !== cursor) field.style.cursor = cursor
    }
    const events = game.events.splice(0)
    if (events.length) feedback(session, commands, dialogs, notify, events)
    camera.apply(ctx)
    scene.draw(ctx, game, view, events)
    drawSupplies(ctx, scenery, game, view.time)
    if (now - lastMap > 33) {
      host.emit('overview', game)
      camera.map(mapCtx, game, view.selected)
      lastMap = now
    }
    frameId = requestAnimationFrame(frame)
  }
  let frameId = requestAnimationFrame(frame)
  return () => {
    cancelAnimationFrame(frameId)
    lifetime.abort()
    camera.dispose()
    for (const id of ['selection', 'cards', 'dialog']) get(id).replaceChildren()
  }
}
