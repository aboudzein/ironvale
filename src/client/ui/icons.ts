const paths = {
  credits:
    '<g stroke="none"><path fill="#ffe28b" d="M8 2h8l3 7H5zM3 11h8l1 9H0zm10 0h8l3 9H12z"/><path fill="#efac2b" d="m8 4 7-.1L14 8H6zm-4 9h6l-1 5H2zm10 0h6l-1 5h-6z"/><path fill="#b87712" d="M15 4l-1 4h4zm-5 9-1 5h2zm10 0-1 5h3z"/></g>',
  power: '<path fill="currentColor" stroke="none" d="M12.2 1H21l-7 9h6L5 24l4.4-11H3z"/>',
  shield:
    '<path fill="currentColor" stroke="none" fill-rule="evenodd" d="M12 1 2 5v6q0 7 10 12 10-5 10-12V5zm0 3.2L5 7v4q0 5 7 9 7-4 7-9V7zM11 7h2v3h3v2h-3v3h-2v-3H8v-2h3z"/>',
  speed: '<path fill="currentColor" stroke="none" d="M2 5v14l10-7zm10 0v14l10-7z"/>',
  audio:
    '<path fill="currentColor" stroke="none" d="M2 8h4l6-5v18l-6-5H2z"/><path d="M15.5 8a6 6 0 0 1 0 8M19 5a10 10 0 0 1 0 14"/>',
  mute: '<path fill="currentColor" stroke="none" d="M2 8h4l6-5v18l-6-5H2z"/><path d="m16 9 6 6m0-6-6 6"/>',
  pause: '<path fill="currentColor" stroke="none" d="M5 4h5v16H5zm9 0h5v16h-5z"/>',
  map: '<path d="m2 5 7-3 6 3 7-3v17l-7 3-6-3-7 3zM9 2v17m6-14v17"/>',
  focus: '<path d="M8 3H3v5m18 0V3h-5M3 16v5h5m8 0h5v-5"/><circle cx="12" cy="12" r="4"/>',
  plus: '<path d="M4 12h16M12 4v16"/>',
  minus: '<path d="M4 12h16"/>',
  close: '<path d="m5 5 14 14M19 5 5 19"/>',
  tools:
    '<path fill="currentColor" stroke="none" d="m2 19 10-10A6 6 0 0 1 19 2l-4 4 3 3 4-4a6 6 0 0 1-7 7L5 22q-3 0-3-3M1 3l2-2 5 3v2l2 2-2 2-2-2H4zm11 13 4-4 6 7-3 3z"/>',
  help: '<circle cx="12" cy="12" r="10"/><path d="M9 9a3.1 3.1 0 1 1 5 2.5c-1.3.9-2 1.2-2 2.5m0 3.2v.2"/>',
  wave: '<path fill="currentColor" stroke="none" d="M1 4 12 9l11-5v5l-11 5L1 9zm0 8 11 5 11-5v5l-11 5-11-5z"/>',
  go: '<path fill="currentColor" stroke="none" d="M1 4h6l6 8-6 8H1l6-8zm10 0h6l6 8-6 8h-6l6-8z"/>',
  target:
    '<circle cx="12" cy="12" r="8"/><path d="M12 1v6m0 10v6M1 12h6m10 0h6"/><circle cx="12" cy="12" r="1"/>',
  upgrade: '<path stroke-width="3" d="m4 12 8-8 8 8m-16 8 8-8 8 8"/>',
  enemy:
    '<path fill="currentColor" stroke="none" d="M1 14h22v3l-3 3H4l-3-3zm3-5h3l2-4h7l2 3h5v2h-6v2H4z"/>',
}
export type Icon = keyof typeof paths
export function icon(name: Icon) {
  return `<svg aria-hidden="true" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${paths[name]}</svg>`
}
