import type { GameHost } from '../../contracts/index.ts'

export const get = <T extends HTMLElement = HTMLElement>(id: string) => document.getElementById(id) as T

export const number = (n: number) => String(n).padStart(2, '0')
export type Notify = ReturnType<typeof createNotifier>
export function createNotifier(host: GameHost, signal: AbortSignal) {
  let toastTimer = 0
  signal.addEventListener('abort', () => clearTimeout(toastTimer), { once: true })
  return function notify(message: string, error = false, duration = 2450) {
    const toast = get('toast')
    toast.textContent = message
    toast.classList.toggle('error', error)
    if (error) host.emit('cue', 'error')
    toast.hidden = false
    clearTimeout(toastTimer)
    toastTimer = window.setTimeout(() => {
      toast.hidden = true
    }, duration)
  }
}
