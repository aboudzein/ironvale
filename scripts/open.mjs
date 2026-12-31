import { spawn } from 'node:child_process'
import { resolve } from 'node:path'

const file = resolve('dist/ironvale.html')
const [command, ...args] =
  process.platform === 'darwin'
    ? ['open', file]
    : process.platform === 'win32'
      ? ['explorer.exe', file]
      : ['xdg-open', file]
const child = spawn(command, args, { stdio: 'ignore', detached: true })
child.on('error', () => console.log('Open this file in a browser:', file))
child.unref()
