import type { GamePlugin } from '../../contracts/index.ts'
import { Soundscape } from './soundscape.ts'

export const audio: GamePlugin = {
  id: 'audio',
  install({ on }) {
    const sound = new Soundscape()
    let muted = false
    let button: HTMLButtonElement | undefined
    let drawButton: (() => void) | undefined

    function toggle() {
      muted = !muted
      sound.setMuted(muted)
      drawButton?.()
    }

    function unmount() {
      if (!button) return
      button.removeEventListener('click', toggle)
      button.remove()
      button = undefined
      drawButton = undefined
    }

    on('mount', ({ toolbar, icon }) => {
      unmount()
      const control = toolbar.ownerDocument.createElement('button')
      button = control
      control.id = 'sound'
      control.type = 'button'
      drawButton = () => {
        control.title = muted ? 'Enable sound' : 'Mute sound'
        control.setAttribute('aria-label', control.title)
        control.innerHTML = icon(muted ? 'mute' : 'audio')
      }
      drawButton()
      control.addEventListener('click', toggle)
      toolbar.insertBefore(control, toolbar.lastElementChild)
    })
    on('help', (tips) => {
      tips.push('Press M to mute or enable sound.')
    })
    on('shortcut', (key) => {
      if (key === 'm') toggle()
    })
    on('gesture', () => sound.unlock())
    on('cue', (cue) => sound.play(cue))
    on('suspend', (paused) => sound.suspend(paused))
    on('gameEvents', (events) => {
      for (const e of events) {
        if (e.type === 'shot') {
          if (e.kind === 'cannon' || e.kind === 'missile' || e.kind === 'tesla') sound.play(e.kind)
        } else {
          sound.play(e.type === 'pickup' ? 'sell' : e.type)
        }
      }
    })

    return () => {
      unmount()
      sound.dispose()
    }
  },
}
