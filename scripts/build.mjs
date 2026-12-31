import { mkdir, writeFile } from 'node:fs/promises'
import { bundle } from './bundle.mjs'

const core = process.argv.includes('--core')
const { page } = await bundle(core)
const output = core ? 'dist/ironvale-core.html' : 'dist/ironvale.html'
await mkdir('dist', { recursive: true })
await writeFile(output, page)
console.log('Ready to play offline in ' + output)
