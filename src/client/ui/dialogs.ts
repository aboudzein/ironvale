import { SCENARIO, WAVES, MAX_HP, ORE_BONUS, SUPPLY_VALUE } from '../../game/index.ts'
import type { Session } from '../session.ts'
import { get, number } from './dom.ts'

type Mode = '' | 'pause' | 'help' | 'restart' | 'victory' | 'defeat'
export function createDialogs(session: Session, restart: () => void) {
  const scrim = get('scrim'),
    dialog = get('dialog'),
    tooltip = get('tooltip'),
    root = get('game')
  let popup: Mode = ''
  let fromPause = false
  function modal(mode: Mode) {
    const { game } = session
    popup = mode
    scrim.hidden = !mode
    tooltip.hidden = true
    get('toast').hidden = true
    session.host.emit('suspend', !!mode && mode !== 'victory' && mode !== 'defeat')
    if (!mode) {
      root.focus({ preventScroll: true })
      return
    }
    const btn = (id: string, label: string, gold = false) =>
      '<button id="' + id + '" class="' + (gold ? 'yellow' : 'steel') + '">' + label + '</button>'
    const header = (text: string) =>
      '<div class="tag">' +
      SCENARIO.title +
      ' &nbsp; / &nbsp; Wave ' +
      number(game.wave) +
      '</div><h2 id="heading">' +
      text +
      '</h2>'
    const resume = btn('resume', 'Resume', true)
    if (mode === 'pause') {
      dialog.innerHTML =
        header('Game paused') +
        '<p>Defend the command center for all ' +
        WAVES +
        ' waves. Scout the valley with your tank and build defenses on any clear ground.</p>' +
        resume +
        '<div class="actions">' +
        btn('openGuide', 'Field manual') +
        btn('restart', 'Restart mission') +
        '</div>'
      get('openGuide').onclick = () => {
        fromPause = true
        modal('help')
      }
      get('restart').onclick = () => modal('restart')
    } else if (mode === 'help') {
      dialog.innerHTML =
        header('Field manual') +
        '<p><b>Explore ' +
        SCENARIO.title +
        '</b><br>Drag the terrain or use WASD and the arrow keys. Pinch or scroll to zoom. Tap the minimap to move the camera. Home returns to base.</p>' +
        '<p><b>Command your tank</b><br>Select Vanguard, then right-click to move. Left-click empty ground to deselect. On touchscreens, tap to move. The tank fires automatically. Take it to green supply crates for ' +
        SUPPLY_VALUE +
        ' credits each.</p>' +
        '<p><b>Build anywhere clear</b><br>Pick a card, then place it on open ground. Hold Shift to repeat. Enemies route around structures. Keep a path to HQ from every side.</p>' +
        '<p><b>Grow your economy</b><br>Place a refinery near gold ore for ' +
        ORE_BONUS +
        ' extra credits per wave. Power plants support more weapons. Select a building to sell or upgrade it. HQ upgrades strengthen Vanguard.</p>' +
        '<p><b>Survive ' +
        WAVES +
        ' waves</b><br>Watch the minimap for new attacks. Launch one targeted airstrike per wave. Scouts cost 1 HP, tanks 2 and heavy armor 5.</p>' +
        '<p>1–5 &nbsp; Build &nbsp; · &nbsp; T &nbsp; Tank &nbsp; · &nbsp; Space &nbsp; Wave / strike<br>F &nbsp; Speed &nbsp; · &nbsp; P &nbsp; Pause &nbsp; · &nbsp; Esc &nbsp; Cancel</p>' +
        btn('resume', fromPause ? 'Back' : 'Return to battle', true)
      const tips: string[] = []
      session.host.emit('help', tips)
      if (tips.length) {
        const additional = document.createElement('p')
        additional.textContent = tips.join(' ')
        get('resume').before(additional)
      }
    } else if (mode === 'restart') {
      dialog.innerHTML =
        header('Restart mission?') +
        '<p>You will lose this base and return to the first wave.</p>' +
        '<div class="actions">' +
        btn('resume', 'Cancel') +
        btn('newGame', 'Restart', true) +
        '</div>'
    } else {
      dialog.innerHTML =
        header(mode === 'victory' ? 'Valley secured' : 'Base overrun') +
        '<p>' +
        game.kills +
        ' vehicles destroyed &nbsp; · &nbsp; ' +
        game.hp +
        ' / ' +
        MAX_HP +
        ' HP remaining</p>' +
        '<p>' +
        (mode === 'victory'
          ? 'All ' + WAVES + ' convoys have been stopped. ' + SCENARIO.title + ' is secure.'
          : 'The command center has fallen. Watch the red approaches on the minimap and place overlapping defenses around headquarters.') +
        '</p>' +
        btn('newGame', 'Play again', true)
    }
    if (get('resume')) get('resume').onclick = back
    if (get('newGame'))
      get('newGame').onclick = () => {
        restart()
        modal('')
      }
    dialog.querySelector('button')?.focus({ preventScroll: true })
  }

  function back() {
    if (popup === 'restart' || (popup === 'help' && fromPause)) modal('pause')
    else if (popup === 'pause' || popup === 'help') modal('')
  }

  return {
    open: modal,
    paused: () => !!popup,
    manual() {
      fromPause = false
      modal('help')
    },
    key(event: KeyboardEvent) {
      const key = event.key.toLowerCase()
      if (key === 'escape' || key === 'p') back()
      if (key === 'tab') {
        const buttons = [...dialog.querySelectorAll('button')]
        const index = buttons.findIndex((b) => b === document.activeElement)
        buttons[(index + (event.shiftKey ? -1 : 1) + buttons.length) % buttons.length].focus()
        event.preventDefault()
      }
    },
  }
}
