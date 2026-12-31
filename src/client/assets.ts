import valleyUrl from '../../native/assets/frontier.webp'
import sceneryUrl from '../../native/assets/scenery.webp'
import structuresUrl from '../../native/assets/buildings.webp'
import columnUrl from '../../native/assets/convoy.webp'
import { landscape, factionAtlas, type Art } from './render/index.ts'

async function load(url: string) {
  const image = new Image()
  image.src = url
  await image.decode()
  return image
}

export async function loadArt(): Promise<{ art: Art; scenery: HTMLImageElement }> {
  const [plate, structures, column, scenery] = await Promise.all(
    [valleyUrl, structuresUrl, columnUrl, sceneryUrl].map(load),
  )
  const valley = landscape(plate, scenery)
  return { art: { valley, structures, column, friendly: factionAtlas(column) }, scenery }
}
