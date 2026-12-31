import valleyUrl from '../assets/frontier.webp'
import sceneryUrl from '../assets/scenery.webp'
import { landscape, factionAtlas, drawSupplies, supplyAt } from './landscape.ts'
import { oreBonus } from './terrain.ts'
import { bindMovement } from './controls.ts'
import { Signals } from './signals.ts'
import structuresUrl from '../assets/buildings.webp'
import columnUrl from '../assets/convoy.webp'
import { MAX_HP, WAVES } from './types.ts'
import type { Art, BuildKind, GameEvent, Kind, Point, View } from './types.ts'
import { COST, Game, refund, stats, upgradeCost } from './simulation.ts'
import { Battlefield } from './battlefield.ts'
import { Soundscape } from './audio.ts'
import { Camera } from './camera.ts'
import { FRAMES, VEHICLES } from './sprites.ts'
import { icon, type Icon } from './icons.ts'
import { checkpoint, restore } from './storage.ts'

const get = <T extends HTMLElement = HTMLElement>(id: string) => document.getElementById(id) as T
const root = get('game')
const field = get<HTMLCanvasElement>('field')
const mini = get<HTMLCanvasElement>('mini')
const ctx = field.getContext('2d', { alpha: false })!
const mapCtx = mini.getContext('2d')!
const audio = new Soundscape()
const types: BuildKind[] = ['cannon', 'missile', 'tesla', 'power', 'refinery']
const names: Record<Kind, string> = {
  hq: 'Command Center',
  cannon: 'Cannon',
  missile: 'Missile Pod',
  tesla: 'Tesla Coil',
  power: 'Power Plant',
  refinery: 'Refinery',
}
const descriptions: Record<Kind, string> = {
  hq: 'Upgrade to improve the Vanguard tank, grid capacity and income.',
  cannon: 'Rapid single-target fire. Protect a flank or guard a narrow gap.',
  missile: 'Long-range rockets deal splash damage to clustered armor.',
  tesla: 'Chain lightning hits up to three vehicles and slows their advance.',
  power: 'Increases grid capacity. Build one or upgrade an existing plant to power more defenses.',
  refinery: 'Build in a gold ore zone for an extra 55 credits every wave.',
}
const fmt = new Intl.NumberFormat('en-US')
const number = (n: number) => String(n).padStart(2, '0')
const view: View = {
  tankSelected: false,
  validPlacement: false,
  hover: -1,
  selected: -1,
  placing: null,
  targeting: false,
  pointer: null,
  time: 0,
  dt: 0,
}
const selection = get('selection')
const tooltip = get('tooltip')
const primary = get<HTMLButtonElement>('primary')
const scrim = get('scrim')
const dialog = get('dialog')
const cards: HTMLButtonElement[] = []
let game = restore()
let art: Art
let camera: Camera
let scene: Battlefield
let scenery: HTMLImageElement
let signals: Signals
let movement: ReturnType<typeof bindMovement>
let tankButton: HTMLButtonElement
let speed = 1
let muted = false
let popup = ''
let toastTimer = 0
let fromPause = false

async function load(url: string) {
  const image = new Image()
  image.src = url
  await image.decode()
  return image
}

function notify(message: string, error = false, duration = 2450) {
  const toast = get('toast')
  toast.textContent = message
  toast.classList.toggle('error', error)
  if (error) audio.play('error')
  toast.hidden = false
  clearTimeout(toastTimer)
  toastTimer = window.setTimeout(() => {
    toast.hidden = true
  }, duration)
}

function clearSelection() {
  view.tankSelected = false
  view.selected = -1
  view.placing = null
  view.targeting = false
  selection.hidden = true
  tooltip.hidden = true
  field.style.cursor = 'default'
}

function describe(kind: Kind, level: number, preview: boolean, at?: Point) {
  const s = stats(kind, level)
  if (kind === 'refinery' && at) s.income += oreBonus(at)
  const power = s.power < 0 ? '+' + -s.power + ' power' : s.power + ' power used'
  if (s.damage) return s.damage + ' damage  ·  ' + s.range + ' range  ·  ' + power
  if (kind === 'hq' && preview) return '+15 tank damage  ·  +20 power  ·  +20 credits per wave'
  return power + (s.income ? '  ·  +' + s.income + ' credits per wave' : '')
}

function showSelection() {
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
      '</b><small>Tap terrain to move or a supply crate to collect it</small></div>'
  else if (targeting) contents = icon('target') + '<b>Airstrike</b> Select a target'
  else if (placing)
    contents =
      '<div class="info"><b>' +
      names[placing] +
      ' · Place on clear ground</b><small>' +
      describe(placing, 1, false) +
      (placing === 'refinery' ? '  ·  +55 near gold ore' : '') +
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
      showSelection()
      refresh()
    }
  if (get('sell'))
    get('sell').onclick = () => {
      const error = game.sell(selected)
      if (error) return notify(error, true)
      notify(names[b!.kind] + ' sold · +' + refund(b!) + ' credits')
      cancel()
    }
}

function cancel() {
  clearSelection()
  refresh()
}

function selectTank(focus = false) {
  clearSelection()
  view.tankSelected = true
  if (focus) camera.reveal(game.tank)
  audio.play('select')
  showSelection()
  refresh()
}

function sendTank(p: Point) {
  const cache = supplyAt(p, game)
  const error = game.order(cache ?? p)
  if (error) return notify(error, true)
  audio.play('select')
  checkpoint(game)
}

function choose(kind: BuildKind) {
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
  audio.play('select')
  showSelection()
  refresh()
}

function fieldTap(p: Point, repeat: boolean) {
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
    if (kind === 'refinery' && oreBonus(p)) notify('Ore connected · +55 bonus credits per wave')
    checkpoint(game)
    if (!repeat || game.credits < COST[kind] || game.used + stats(kind, 1).power > game.capacity) cancel()
    else refresh()
    return
  }
  if (camera.tankHit(game, p)) return view.tankSelected ? cancel() : selectTank()
  const i = camera.hitTest(game, p)
  if (i < 0) {
    if (view.tankSelected || supplyAt(p, game)) return sendTank(p)
    return cancel()
  }
  if (i === view.selected) return cancel()
  clearSelection()
  view.selected = i
  audio.play('select')
  showSelection()
  refresh()
}

function createCards() {
  types.forEach((kind, i) => {
    const button = document.createElement('button')
    button.className = 'card'
    button.innerHTML =
      '<kbd>' +
      (i + 1) +
      '</kbd><canvas width="240" height="182"></canvas><b>' +
      names[kind] +
      '</b><span class="price">' +
      icon('credits') +
      COST[kind] +
      '</span>'
    button.setAttribute('aria-label', names[kind] + ', ' + COST[kind] + ' credits')
    button.onclick = () => choose(kind)
    button.onpointerenter = (e) => {
      if (e.pointerType === 'touch' || game.buildings[view.selected] || view.targeting) return
      const rect = button.getBoundingClientRect()
      tooltip.style.left = rect.left + rect.width / 2 - root.getBoundingClientRect().left + 'px'
      tooltip.innerHTML =
        '<b>' +
        names[kind] +
        '</b><p>' +
        descriptions[kind] +
        '</p><small>' +
        describe(kind, 1, false) +
        '</small>'
      tooltip.hidden = false
    }
    button.onpointerleave = () => {
      tooltip.hidden = true
    }
    cards.push(button)
    get('cards').append(button)
    const c = button.querySelector('canvas')!.getContext('2d')!
    const rect = FRAMES[kind]
    const size = Math.min(208 / rect[2], 174 / rect[3])
    const w = rect[2] * size,
      h = rect[3] * size
    c.imageSmoothingQuality = 'high'
    c.drawImage(art.structures, ...rect, (240 - w) / 2, 179 - h, w, h)
  })
  tankButton = document.createElement('button')
  tankButton.id = 'tank'
  tankButton.className = 'card'
  tankButton.setAttribute('aria-label', 'Select Vanguard tank (T)')
  tankButton.innerHTML =
    '<kbd>T</kbd><canvas width="240" height="182"></canvas><b>Vanguard</b><span class="price">' +
    icon('target') +
    'Select</span>'
  const tc = tankButton.querySelector('canvas')!.getContext('2d')!
  tc.translate(240, 0)
  tc.scale(-1, 1)
  tc.imageSmoothingQuality = 'high'
  tc.drawImage(art.friendly, ...VEHICLES.tank[1], 13, 17, 214, 164)
  tankButton.onclick = () => (view.tankSelected ? cancel() : selectTank(true))
  get('cards').append(tankButton)
}

function refresh() {
  const { hp, credits, wave, remaining, phase, strikeReady } = game
  const prep = phase === 'prep'
  const used = game.used,
    capacity = game.capacity
  get('credits').textContent = fmt.format(credits)
  get('income').textContent = '+' + game.income + '/wave'
  get('power').innerHTML = used + ' <span>/ ' + capacity + '</span>'
  get('hp').innerHTML =
    (hp <= MAX_HP / 3 ? '<span class="low">' + hp + '</span>' : hp) + ' <span>/ ' + MAX_HP + '</span>'
  cards.forEach((card, i) => {
    const kind = types[i]
    card.classList.toggle('unaffordable', credits < COST[kind] || used + stats(kind, 1).power > capacity)
    card.classList.toggle('chosen', view.placing === kind)
    card.setAttribute('aria-pressed', String(view.placing === kind))
  })
  tankButton.classList.toggle('chosen', view.tankSelected)
  tankButton.setAttribute('aria-pressed', String(view.tankSelected))
  tankButton.querySelector('.price')!.innerHTML = icon('target') + (view.tankSelected ? 'Ready' : 'Select')
  get('current').textContent = number(wave)
  get('pips').innerHTML = Array.from(
    { length: WAVES },
    (_, i) => '<span class="' + (i < wave - 1 ? 'done' : i === wave - 1 ? 'on' : '') + '"></span>',
  ).join('')
  get('intel').innerHTML =
    (prep
      ? '<span class="ready"><i></i>Preparing</span>'
      : '<span class="combat"><i></i>In combat</span>') +
    '<span>' +
    icon('enemy') +
    remaining +
    (remaining === 1 ? ' hostile' : ' hostiles') +
    '</span>'
  primary.disabled = !prep && !strikeReady
  primary.innerHTML = prep
    ? 'Start Wave ' + icon('go')
    : !strikeReady
      ? 'Strike used'
      : view.targeting
        ? 'Cancel ' + icon('close')
        : 'Airstrike ' + icon('target')
  primary.title = prep ? 'Start wave (Space)' : 'One airstrike per wave (Space)'
}

function command() {
  if (game.phase === 'prep') {
    checkpoint(game)
    clearSelection()
    game.start()
    get('toast').hidden = true
  } else if (game.strikeReady) {
    const armed = !view.targeting
    clearSelection()
    view.targeting = armed
    field.style.cursor = armed ? 'crosshair' : 'default'
    audio.play('select')
    showSelection()
  }
  refresh()
}

function eventFeedback(events: GameEvent[]) {
  let dirty = false
  for (const e of events) {
    if (e.type === 'shot') {
      if (e.kind === 'tesla' || e.kind === 'cannon' || e.kind === 'missile') audio.play(e.kind)
      continue
    }
    if (e.type === 'pickup') {
      audio.play('sell')
      notify('Supplies recovered · +' + e.amount + ' credits')
      dirty = true
      continue
    }
    audio.play(e.type)
    dirty = true
    if (e.type === 'clear') {
      clearSelection()
      notify('Wave ' + number(game.wave - 1) + ' cleared   ·   +' + game.income + ' credits', false, 3400)
    } else if (e.type === 'breach') notify('Command center hit   ·   −' + e.amount + ' HP', true)
    else if (e.type === 'victory' || e.type === 'defeat') modal(e.type)
  }
  if (dirty) {
    checkpoint(game)
    refresh()
  }
}

function modal(mode: string) {
  popup = mode
  scrim.hidden = !mode
  tooltip.hidden = true
  get('toast').hidden = true
  audio.suspend(!!mode && mode !== 'victory' && mode !== 'defeat')
  if (!mode) {
    root.focus({ preventScroll: true })
    return
  }
  const btn = (id: string, label: string, gold = false) =>
    '<button id="' + id + '" class="' + (gold ? 'yellow' : 'steel') + '">' + label + '</button>'
  const header = (text: string) =>
    '<div class="tag">Twin Lakes &nbsp; / &nbsp; Wave ' +
    number(game.wave) +
    '</div><h2 id="heading">' +
    text +
    '</h2>'
  const resume = btn('resume', 'Resume', true)
  if (mode === 'pause') {
    dialog.innerHTML =
      header('Game paused') +
      '<p>Defend the command center for all 12 waves. Scout the valley with your tank and build defenses on any clear ground.</p>' +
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
      '<p><b>Explore Twin Lakes</b><br>Drag the terrain or use WASD and the arrow keys. Pinch or scroll to zoom. Tap the minimap or a red threat marker to move the camera. Home returns to base.</p>' +
      '<p><b>Command your tank</b><br>Select Vanguard, then tap open ground. On desktop you can also right-click to move it. The tank fires automatically. Take it to green supply crates for 100 credits each.</p>' +
      '<p><b>Build anywhere clear</b><br>Pick a card, then place it on open ground. Hold Shift to repeat. Enemies route around structures. Keep a path to HQ from every side.</p>' +
      '<p><b>Grow your economy</b><br>Place a refinery near gold ore for 55 extra credits per wave. Power plants support more weapons. Select a building to sell or upgrade it. HQ upgrades strengthen Vanguard.</p>' +
      '<p><b>Survive 12 waves</b><br>Watch the minimap for new attacks. Launch one targeted airstrike per wave. Scouts cost 1 HP, tanks 2 and heavy armor 5.</p>' +
      '<p>1–5 &nbsp; Build &nbsp; · &nbsp; T &nbsp; Tank &nbsp; · &nbsp; Space &nbsp; Wave / strike<br>F &nbsp; Speed &nbsp; · &nbsp; P &nbsp; Pause &nbsp; · &nbsp; M &nbsp; Sound &nbsp; · &nbsp; Esc &nbsp; Cancel</p>' +
      btn('resume', fromPause ? 'Back' : 'Return to battle', true)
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
      ' / 20 HP remaining</p>' +
      '<p>' +
      (mode === 'victory'
        ? 'All 12 convoys have been stopped. Twin Lakes is secure.'
        : 'The command center has fallen. Watch the red approaches on the minimap and place overlapping defenses around headquarters.') +
      '</p>' +
      btn('newGame', 'Play again', true)
  }
  if (get('resume')) get('resume').onclick = back
  if (get('newGame'))
    get('newGame').onclick = () => {
      game = new Game()
      scene = new Battlefield(art)
      camera.reset()
      checkpoint(game)
      setSpeed(1)
      cancel()
      modal('')
    }
  dialog.querySelector('button')?.focus({ preventScroll: true })
}

function back() {
  if (popup === 'restart' || (popup === 'help' && fromPause)) modal('pause')
  else if (popup === 'pause' || popup === 'help') modal('')
}
function setSpeed(value: number) {
  speed = value
  get('speed').querySelector('b')!.textContent = value + '×'
}
function toggleSound() {
  muted = !muted
  audio.setMuted(muted)
  get('sound').innerHTML = icon(muted ? 'mute' : 'audio')
  get('sound').setAttribute('aria-label', muted ? 'Enable sound' : 'Mute sound')
}

function controls() {
  const allIcons = document.querySelectorAll<HTMLElement>('[data-icon]')
  for (const el of allIcons) el.innerHTML = icon(el.dataset.icon as Icon)
  createCards()
  const cycle = () => {
    setSpeed((speed % 3) + 1)
    audio.play('select')
  }
  const manual = () => {
    fromPause = false
    modal('help')
  }
  get('speed').onclick = cycle
  get('sound').onclick = toggleSound
  get('pause').onclick = () => modal('pause')
  get('help').onclick = manual
  get('reset').onclick = () => camera.reset()
  get('zoomIn').onclick = () => camera.scale(1.25)
  get('zoomOut').onclick = () => camera.scale(0.8)
  primary.onclick = command
  root.addEventListener('pointerdown', () => audio.unlock(), true)
  movement = bindMovement(field, mini, camera, {
    paused: () => !!popup,
    tap: fieldTap,
    alternate(p) {
      if (view.placing || view.targeting) return cancel()
      sendTank(p)
    },
  })
  document.addEventListener('visibilitychange', () => {
    if (document.hidden && game.phase === 'combat' && !popup) modal('pause')
  })
  window.addEventListener('keydown', (e) => {
    if (e.metaKey || e.altKey || e.ctrlKey || e.repeat) return
    audio.unlock()
    const key = e.key.toLowerCase()
    if (popup) {
      if (key === 'escape' || key === 'p') back()
      if (key === 'tab') {
        const buttons = [...dialog.querySelectorAll('button')]
        const index = buttons.findIndex((b) => b === document.activeElement)
        buttons[(index + (e.shiftKey ? -1 : 1) + buttons.length) % buttons.length].focus()
        e.preventDefault()
      }
      return
    }
    if (key === ' ') {
      e.preventDefault()
      command()
    } else if (key === 'escape' && !selection.hidden) cancel()
    else if (key === 'p' || key === 'escape') modal('pause')
    else if (key === 'm') toggleSound()
    else if (key === 'f') cycle()
    else if (key === '?' || key === 'h') manual()
    else if (/^[1-5]$/.test(key)) choose(types[Number(key) - 1])
    else if (key === '+' || key === '=') camera.scale(1.25)
    else if (key === '-') camera.scale(0.8)
    else if (key === '0' || key === 'home') camera.reset()
    else if (key === 't') selectTank(true)
  })
}

let lastTime = 0
let lastMap = 0
function frame(now: number) {
  const dt = Math.min(0.1, (now - lastTime) / 1000)
  lastTime = now
  view.dt = popup ? 0 : dt * (game.phase === 'combat' ? speed : 1)
  view.time += view.dt
  const moving = game.tank.moving
  game.update(view.dt)
  if (moving && !game.tank.moving) checkpoint(game)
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
  if (events.length) eventFeedback(events)
  camera.apply(ctx)
  scene.draw(ctx, game, view, events)
  drawSupplies(ctx, scenery, game, view.time)
  if (now - lastMap > 33) {
    signals.draw(game)
    camera.map(mapCtx, game, view.selected)
    lastMap = now
  }
  requestAnimationFrame(frame)
}

async function boot() {
  const [plate, structures, column, props] = await Promise.all(
    [valleyUrl, structuresUrl, columnUrl, sceneryUrl].map(load),
  )
  scenery = props
  const valley = landscape(plate, props)
  art = { valley, structures, column, friendly: factionAtlas(column) }
  scene = new Battlefield(art)
  camera = new Camera(root, field, valley)
  signals = new Signals(get('signals'), camera)
  controls()
  refresh()
  get('loading').hidden = true
  if (game.wave > 1) notify('Checkpoint restored · Wave ' + number(game.wave))
  requestAnimationFrame(frame)
}

boot().catch((error) => {
  get('loading').textContent = 'Could not initialize the battlefield. Reopen Ironvale to retry.'
  console.error(error)
})
