// Synchronous hooks keep ordering explicit. The kernel has no game or platform dependencies.
export type Hooks<Events> = {
  on<K extends keyof Events>(event: K, handle: (payload: Events[K]) => void): void
}

export type Plugin<Events> = {
  readonly id: string
  install(hooks: Hooks<Events>): void | (() => void)
}

export type Kernel<Events> = {
  emit<K extends keyof Events>(event: K, payload: Events[K]): void
  dispose(): void
}

export function createKernel<Events>(
  plugins: readonly Plugin<Events>[],
  report?: (id: string, error: unknown) => void,
): Kernel<Events> {
  const ids = new Set<string>()
  for (const { id } of plugins) {
    if (!id.trim() || ids.has(id)) throw new Error('Invalid or duplicate plugin ID ' + id)
    ids.add(id)
  }

  // Each subscription is tied to one installation. A failed extension can be
  // detached without interrupting the next handler or the render loop.
  type Subscription = { active: boolean; close?: () => void; id: string }
  const installed: Subscription[] = []
  const listeners: { [K in keyof Events]?: ((data: Events[K]) => void)[] } = Object.create(null)
  let closed = false
  function stop(entry: Subscription) {
    if (!entry.active) return
    entry.active = false
    entry.close?.()
  }
  function dispose() {
    if (closed) return
    closed = true
    const errors: unknown[] = []
    for (const entry of installed.reverse()) {
      try {
        stop(entry)
      } catch (error) {
        errors.push(error)
      }
    }
    installed.length = 0
    for (const key of Reflect.ownKeys(listeners)) Reflect.deleteProperty(listeners, key)
    if (errors.length) throw new AggregateError(errors, 'Plugin cleanup failed')
  }

  for (const plugin of plugins) {
    const entry: Subscription = { id: plugin.id, active: true }
    installed.push(entry)
    let installing = true
    const on: Hooks<Events>['on'] = (event, handle) => {
      if (!installing) throw new Error('Hooks must be registered during install')
      const handlers = (listeners[event] ??= [])
      handlers.push((value) => {
        if (!entry.active) return
        try {
          handle(value)
        } catch (error) {
          if (!report) throw error
          try {
            stop(entry)
          } catch (cleanup) {
            report(entry.id, cleanup)
          }
          report(entry.id, error)
        }
      })
    }
    try {
      entry.close = plugin.install({ on }) ?? undefined
    } catch (error) {
      entry.active = false
      if (report) report(entry.id, error)
      else {
        dispose()
        throw error
      }
    } finally {
      installing = false
    }
  }

  return {
    emit(event, value) {
      if (closed) return
      const handlers = listeners[event]
      if (handlers) for (const handle of handlers) handle(value)
    },
    dispose,
  }
}
