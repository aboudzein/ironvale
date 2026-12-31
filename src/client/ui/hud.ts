import { COST, MAX_HP, WAVES, stats, type Game, type BuildKind } from '../../game/index.ts'
import { FRAMES, VEHICLES, type Art } from '../render/index.ts'
import type { View } from '../view.ts'
import { get, number } from './dom.ts'
import { types, names, descriptions, describe } from './catalog.ts'
import { icon } from './icons.ts'

const fmt = new Intl.NumberFormat('en-US')
export function createHud(
  art: Art,
  view: View,
  actions: { choose(kind: BuildKind): void; toggleTank(): void },
) {
  const root = get('game')
  const tooltip = get('tooltip')
  const primary = get<HTMLButtonElement>('primary')
  const cards: HTMLButtonElement[] = []
  get('cards').replaceChildren()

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
    button.onclick = () => actions.choose(kind)
    button.onpointerenter = (e) => {
      if (e.pointerType === 'touch' || view.selected !== -1 || view.targeting) return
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
  const tankButton = document.createElement('button')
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
  tankButton.onclick = actions.toggleTank
  get('cards').append(tankButton)

  return function refresh(game: Game) {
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
    tankButton.querySelector('.price')!.innerHTML =
      icon('target') + (view.tankSelected ? 'Ready' : 'Select')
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
}
