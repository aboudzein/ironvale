import { mountGame } from '../client/index.ts'
import type { GameHooks, GamePlugin } from '../contracts/index.ts'
import { createKernel } from '../kernel/index.ts'

export async function start(plugins: readonly GamePlugin[]) {
  const kernel = createKernel<GameHooks>(plugins, (id, error) =>
    console.error('Plugin disabled', id, error),
  )
  try {
    const unmount = await mountGame(kernel)
    // A page in the back-forward cache will resume with the same session.
    window.addEventListener('pagehide', (event) => {
      if (event.persisted) return
      unmount()
      kernel.dispose()
    })
  } catch (error) {
    kernel.dispose()
    document.getElementById('loading')!.textContent =
      'Could not initialize the battlefield. Reopen Ironvale to retry.'
    console.error(error)
  }
}
