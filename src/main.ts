import valleyUrl from '../assets/river-pass.webp'
import structuresUrl from '../assets/buildings.webp'
import columnUrl from '../assets/convoy.webp'
import { MAX_HP, SITES, WAVES, WORLD } from './types.ts'
import type { Art, BuildKind, GameEvent, Kind, Point, View } from './types.ts'
import { COST, Game, refund, stats, upgradeCost } from './simulation.ts'
import { Battlefield } from './battlefield.ts'
import { Soundscape } from './audio.ts'
import { Camera } from './camera.ts'
import { FRAMES } from './sprites.ts'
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
  hq: 'Upgrade to expand build territory, increase power and generate more credits.',
  cannon: 'Rapid single-target fire. Cover a bend to keep vehicles in range longer.',
  missile: 'Long-range rockets deal splash damage to clustered armor.',
  tesla: 'Chain lightning hits up to three vehicles and slows their advance.',
  power: 'Increases grid capacity. Build one or upgrade an existing plant to power more defenses.',
  refinery: 'Generates credits at the end of each wave. Build early to fund later upgrades.',
}
const fmt = new Intl.NumberFormat('en-US')
const number = (n: number) => String(n).padStart(2, '0')
const view: View = {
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
  view.selected = -1
  view.placing = null
  view.targeting = false
  selection.hidden = true
  tooltip.hidden = true
  field.style.cursor = 'default'
}

function describe(kind: Kind, level: number, preview: boolean) {
  const s = stats(kind, level)
  const power = s.power < 0 ? '+' + -s.power + ' power' : s.power + ' power used'
  if (s.damage) return s.damage + ' damage  ·  ' + s.range + ' range  ·  ' + power
  if (kind === 'hq' && preview) return 'Unlock 3 sites  ·  +20 power  ·  +20 credits per wave'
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
  if (targeting) contents = icon('target') + '<b>Airstrike</b> Choose a target on the road'
  else if (placing)
    contents =
      '<div class="info"><b>' +
      names[placing] +
      ' · Select a + site</b><small>' +
      describe(placing, 1, false) +
      '</small></div>'
  else if (b) {
    const next = b.level < 3
    const info = '<b>' + names[b.kind] + ' <span class="level"> · LV ' + b.level + '</span></b>'
    const detail =
      '<small>' +
      describe(b.kind, b.level, false) +
      '</small>' +
      (next
        ? '<small>Next  ·  ' + describe(b.kind, b.level + 1, true) + '</small>'
        : '<small>Maximum level</small>')
    contents = '<div class="info">' + info + detail + '</div>'
    if (next)
      contents +=
        '<button class="yellow" id="upgrade">Upgrade ' + icon('credits') + upgradeCost(b) + '</button>'
    if (b.kind !== 'hq')
      contents += '<button class="steel" id="sell">Sell ' + icon('credits') + refund(b) + '</button>'
  } else if (selected >= 0) contents = icon('tools') + '<b>Site selected</b> Choose a structure below'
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
          ? 'Command center upgraded · 3 new sites unlocked'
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

function build(site: number, kind: BuildKind) {
  const error = game.build(site, kind)
  if (error) return notify(error, true)
  get('toast').hidden = true
  cancel()
}

function choose(kind: BuildKind) {
  tooltip.hidden = true
  if (view.selected >= 0 && !game.buildings[view.selected]) return build(view.selected, kind)
  if (view.placing === kind) return cancel()
  const reason =
    game.credits < COST[kind]
      ? 'Insufficient credits'
      : game.used + stats(kind, 1).power > game.capacity
        ? 'Add power capacity first'
        : ''
  if (reason) return notify(reason, true)
  if (!SITES.some((_, i) => !game.canBuild(i, kind))) {
    return notify(
      game.buildings[0]!.level < 3
        ? 'No suitable sites · Upgrade the command center'
        : 'No suitable sites · Sell a structure to make room',
      true,
    )
  }
  clearSelection()
  view.placing = kind
  audio.play('select')
  showSelection()
  refresh()
}

function fieldTap(p: Point) {
  if (view.targeting) {
    const error = game.strike(p)
    if (error) return notify(error, true)
    return cancel()
  }
  const i = camera.hitTest(game, p)
  if (i < 0 || view.selected === i) return cancel()
  if (view.placing && !game.buildings[i]) return build(i, view.placing)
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
    '<div class="tag">River Pass &nbsp; / &nbsp; Wave ' +
    number(game.wave) +
    '</div><h2 id="heading">' +
    text +
    '</h2>'
  const resume = btn('resume', 'Resume', true)
  if (mode === 'pause') {
    dialog.innerHTML =
      header('Game paused') +
      '<p>Defend the command center for all 12 waves. Upgrade the command center to open more building sites.</p>' +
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
      '<p><b>Hold the pass</b><br>Keep the red convoy out of your command center for 12 waves. Each scout costs 1 HP, a tank 2, and siege armor 5.</p>' +
      '<p><b>Build your line</b><br>Choose a card and a + site in either order. Cannons fire rapidly, missiles splash groups, and Tesla coils slow up to three vehicles.</p>' +
      '<p><b>Grow your base</b><br>Refineries pay after each wave. Power plants increase capacity. Select a building to upgrade or sell it. Upgrading headquarters opens three more sites.</p>' +
      '<p><b>Command combat</b><br>Start a wave, then use Airstrike and select a target once per wave. Drag to pan. Use the minimap to focus or the wheel to zoom.</p>' +
      '<p>1–5 &nbsp; Build &nbsp; · &nbsp; Space &nbsp; Wave / strike &nbsp; · &nbsp; F &nbsp; Speed<br>P &nbsp; Pause &nbsp; · &nbsp; M &nbsp; Sound &nbsp; · &nbsp; Esc &nbsp; Cancel</p>' +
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
      header(mode === 'victory' ? 'Pass secured' : 'Base overrun') +
      '<p>' +
      game.kills +
      ' vehicles destroyed &nbsp; · &nbsp; ' +
      game.hp +
      ' / 20 HP remaining</p>' +
      '<p>' +
      (mode === 'victory'
        ? 'All 12 convoys have been stopped. River Pass is secure.'
        : 'The command center has fallen. Cover both bends and upgrade your power grid before the heavy armor arrives.') +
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
  root.addEventListener('contextmenu', (e) => {
    e.preventDefault()
    if (!popup) cancel()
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
    else if (key === '0') camera.reset()
  })

  let down: { x: number; y: number; dragged: boolean; id: number } | null = null
  field.onpointerdown = (e) => {
    if (e.button !== 0 || !e.isPrimary) return
    down = { x: e.clientX, y: e.clientY, dragged: false, id: e.pointerId }
    field.setPointerCapture(e.pointerId)
  }
  field.onpointermove = (e) => {
    if (down && e.pointerId === down.id) {
      const dx = e.clientX - down.x,
        dy = e.clientY - down.y
      if (!down.dragged && Math.hypot(dx, dy) < 5) return
      camera.pan(dx, dy)
      down = { x: e.clientX, y: e.clientY, dragged: true, id: e.pointerId }
      field.style.cursor = 'grabbing'
      view.hover = -1
      return
    }
    view.pointer = camera.at(e)
    view.hover = camera.hitTest(game, view.pointer)
    field.style.cursor = view.targeting ? 'crosshair' : view.hover !== -1 ? 'pointer' : 'default'
  }
  field.onpointerup = (e) => {
    if (e.pointerId !== down?.id) return
    if (!down.dragged && !popup) fieldTap(camera.at(e))
    field.style.cursor = view.targeting ? 'crosshair' : 'default'
    down = null
  }
  field.onpointercancel = () => {
    down = null
  }
  field.onpointerleave = () => {
    view.hover = -1
    view.pointer = null
  }
  field.onwheel = (e) => {
    e.preventDefault()
    camera.scale(Math.exp(-e.deltaY * 0.0015), camera.at(e))
    view.pointer = camera.at(e)
    view.hover = camera.hitTest(game, view.pointer)
  }
  const focusMap = (e: PointerEvent) => {
    const r = mini.getBoundingClientRect()
    if (camera.zoom === 1 && !root.classList.contains('compact')) camera.scale(1.6)
    camera.focus({
      x: ((e.clientX - r.left) * WORLD.width) / r.width,
      y: ((e.clientY - r.top) * WORLD.height) / r.height,
    })
  }
  mini.onpointerdown = (e) => {
    mini.setPointerCapture(e.pointerId)
    focusMap(e)
  }
  mini.onpointermove = (e) => {
    if (mini.hasPointerCapture(e.pointerId)) focusMap(e)
  }
}

let lastTime = 0
let lastMap = 0
function frame(now: number) {
  const dt = Math.min(0.1, (now - lastTime) / 1000)
  lastTime = now
  view.dt = popup ? 0 : dt * (game.phase === 'combat' ? speed : 1)
  view.time += view.dt
  game.update(view.dt)
  const events = game.events.splice(0)
  if (events.length) eventFeedback(events)
  camera.apply(ctx)
  scene.draw(ctx, game, view, events)
  if (now - lastMap > 60) {
    camera.map(mapCtx, game, view.selected)
    lastMap = now
  }
  requestAnimationFrame(frame)
}

async function boot() {
  const [valley, structures, column] = await Promise.all([valleyUrl, structuresUrl, columnUrl].map(load))
  art = { valley, structures, column }
  scene = new Battlefield(art)
  camera = new Camera(root, field, valley)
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
