import { icon } from './icons.ts'
import type { Camera } from './camera.ts'
import type { Mission, Point } from './types.ts'

// Keep the most advanced threat in each offscreen direction. The indicators
// are also camera shortcuts, so a player can check the flank and jump home.
export class Signals {
  private markers: { button: HTMLButtonElement; target: Point }[] = []
  private camera: Camera
  constructor(element: HTMLElement, camera: Camera) {
    this.camera = camera
    for (let i = 0; i < 5; i++) {
      const button = document.createElement('button')
      button.hidden = true
      button.className = 'signal' + (i ? '' : ' home')
      button.title = i ? 'Focus approaching armor' : 'Return to headquarters (Home)'
      button.setAttribute('aria-label', button.title)
      button.innerHTML = '<span>' + icon('go') + '</span>' + icon(i ? 'enemy' : 'shield')
      const marker = { button, target: { x: 0, y: 0 } }
      button.onclick = () => camera.reveal(marker.target)
      this.markers.push(marker)
      element.append(button)
    }
  }

  draw(game: Mission) {
    const camera = this.camera
    const { left, top, right, bottom } = camera.bounds()
    const cx = (left + right) / 2,
      cy = (top + bottom) / 2
    const u = Math.min(1.3, Math.max(0.8, camera.hud))
    const used: Point[] = []
    const place = (p: Point, i: number) => {
      const at = camera.screen(p),
        dx = at.x - cx,
        dy = at.y - cy
      if (at.x > left + 4 && at.x < right - 4 && at.y > top + 4 && at.y < bottom - 4) return false
      const scale = Math.min(
        (cx - 46 * u) / Math.max(1, Math.abs(dx)),
        (cy - top - 40 * u) / Math.max(1, Math.abs(dy)),
      )
      const x = cx + dx * scale,
        y = cy + dy * scale
      if (used.some((q) => Math.hypot(q.x - x, q.y - y) < 68 * u)) return false
      used.push({ x, y })
      const marker = this.markers[i]
      marker.target = p
      const b = marker.button
      b.style.transform = 'translate(' + x + 'px,' + y + 'px) scale(' + u + ')'
      b.style.setProperty('--angle', Math.atan2(dy, dx) + 'rad')
      b.hidden = false
      return true
    }
    if (!place(game.buildings[0]!, 0)) this.markers[0].button.hidden = true
    let next = 1
    for (const unit of game.enemies) {
      if (place(unit, next)) next++
      if (next === this.markers.length) break
    }
    for (; next < this.markers.length; next++) this.markers[next].button.hidden = true
  }
}
