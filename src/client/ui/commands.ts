import {
  COST,
  ORE_BONUS,
  stats,
  oreBonus,
  refund,
  upgradeCost,
  type Point,
  type BuildKind,
} from '../../game/index.ts'
import { supplyAt, type Camera, type Art } from '../render/index.ts'
import type { Session } from '../session.ts'
import { get, type Notify } from './dom.ts'
import { names, describe } from './catalog.ts'
import { icon } from './icons.ts'
import { createHud } from './hud.ts'

export function createCommands(session: Session, camera: Camera, art: Art, notify: Notify) {
  const { host, view } = session
  const field = get('field')
  const selection = get('selection')
  const tooltip = get('tooltip')
  const updateHud = createHud(art, view, {
    choose,
    toggleTank: () => (view.tankSelected ? cancel() : selectTank(true)),
  })
  const refresh = () => updateHud(session.game)
  function clearSelection() {
    view.tankSelected = false
    view.selected = -1
    view.placing = null
    view.targeting = false
    selection.hidden = true
    tooltip.hidden = true
    field.style.cursor = 'default'
  }

  function showSelection() {
    const { game } = session
    const { selected, placing, targeting } = view
    const b = game.buildings[selected]
    const close =
      '<button class="close" id="cancel" title="Cancel (Esc)" aria-label="Cancel">' +
      icon('close') +
      '</button>'
    let contents = ''
    if (view.tankSelected)
      contents =
        icon('target') +
        '<div class="info"><b>Vanguard · LV ' +
        game.buildings[0]!.level +
        '</b><small>Right-click to move · On touchscreens, tap a destination</small></div>'
    else if (targeting) contents = icon('target') + '<b>Airstrike</b> Select a target'
    else if (placing)
      contents =
        '<div class="info"><b>' +
        names[placing] +
        ' · Place on clear ground</b><small>' +
        describe(placing, 1, false) +
        (placing === 'refinery' ? '  ·  +' + ORE_BONUS + ' near gold ore' : '') +
        '</small></div>'
    else if (b) {
      const next = b.level < 3
      const info = '<b>' + names[b.kind] + ' <span class="level"> · LV ' + b.level + '</span></b>'
      const detail =
        '<small>' +
        describe(b.kind, b.level, false, b) +
        '</small>' +
        (next
          ? '<small>Next  ·  ' + describe(b.kind, b.level + 1, true, b) + '</small>'
          : '<small>Maximum level</small>')
      contents = '<div class="info">' + info + detail + '</div>'
      if (next)
        contents +=
          '<button class="yellow" id="upgrade">Upgrade ' + icon('credits') + upgradeCost(b) + '</button>'
      if (b.kind !== 'hq')
        contents += '<button class="steel" id="sell">Sell ' + icon('credits') + refund(b) + '</button>'
    }
    selection.classList.toggle('instruction', !b)
    selection.hidden = !contents
    selection.innerHTML = contents ? contents + close : ''
    if (!contents) return
    get('cancel').onclick = cancel
    if (get('upgrade'))
      get('upgrade').onclick = () => {
        const error = game.upgrade(selected)
        if (error) return notify(error, true)
        notify(
          b?.kind === 'hq'
            ? 'Headquarters upgraded · Vanguard damage increased'
            : names[b!.kind] + ' upgraded to level ' + b!.level,
        )
        host.emit('checkpoint', game)
        showSelection()
        refresh()
      }
    if (get('sell'))
      get('sell').onclick = () => {
        const error = game.sell(selected)
        if (error) return notify(error, true)
        host.emit('checkpoint', game)
        notify(names[b!.kind] + ' sold · +' + refund(b!) + ' credits')
        cancel()
      }
  }

  function cancel() {
    clearSelection()
    refresh()
  }

  function selectTank(focus = false) {
    const { game } = session
    clearSelection()
    view.tankSelected = true
    if (focus) camera.reveal(game.tank)
    host.emit('cue', 'select')
    showSelection()
    refresh()
  }

  function sendTank(p: Point) {
    const { game } = session
    const cache = supplyAt(p, game)
    const error = game.order(cache ?? p)
    if (error) return notify(error, true)
    host.emit('cue', 'select')
    host.emit('checkpoint', game)
  }

  function choose(kind: BuildKind) {
    const { game } = session
    tooltip.hidden = true

    if (view.placing === kind) return cancel()
    const reason =
      game.credits < COST[kind]
        ? 'Insufficient credits'
        : game.used + stats(kind, 1).power > game.capacity
          ? 'Add power capacity first'
          : ''
    if (reason) return notify(reason, true)
    clearSelection()
    view.placing = kind
    host.emit('cue', 'select')
    showSelection()
    refresh()
  }

  function fieldTap(p: Point, repeat: boolean, pointerType: string) {
    const { game } = session
    if (view.targeting) {
      const error = game.strike(p)
      if (error) return notify(error, true)
      return cancel()
    }
    if (view.placing) {
      const kind = view.placing
      const error = game.build(p, kind)
      if (error) return notify(error, true)
      get('toast').hidden = true
      if (kind === 'refinery' && oreBonus(p))
        notify('Ore connected · +' + ORE_BONUS + ' bonus credits per wave')
      host.emit('checkpoint', game)
      if (!repeat || game.credits < COST[kind] || game.used + stats(kind, 1).power > game.capacity) cancel()
      else refresh()
      return
    }
    if (camera.tankHit(game, p)) return view.tankSelected ? cancel() : selectTank()
    const i = camera.hitTest(game, p)
    if (i < 0) {
      const direct = pointerType === 'touch' || pointerType === 'pen'
      if (direct && (view.tankSelected || supplyAt(p, game))) return sendTank(p)
      return cancel()
    }
    if (i === view.selected) return cancel()
    clearSelection()
    view.selected = i
    host.emit('cue', 'select')
    showSelection()
    refresh()
  }

  function command() {
    const { game } = session
    if (game.phase === 'prep') {
      host.emit('checkpoint', game)
      clearSelection()
      game.start()
      get('toast').hidden = true
    } else if (game.strikeReady) {
      const armed = !view.targeting
      clearSelection()
      view.targeting = armed
      field.style.cursor = armed ? 'crosshair' : 'default'
      host.emit('cue', 'select')
      showSelection()
    }
    refresh()
  }

  return {
    choose,
    selectTank,
    command,
    fieldTap,
    clearSelection,
    cancel,
    refresh,
    alternate(p: Point) {
      if (view.placing || view.targeting) return cancel()
      sendTank(p)
    },
  }
}
