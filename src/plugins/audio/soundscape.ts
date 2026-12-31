export type SoundCue =
  | 'select'
  | 'build'
  | 'upgrade'
  | 'sell'
  | 'error'
  | 'wave'
  | 'cannon'
  | 'missile'
  | 'tesla'
  | 'destroy'
  | 'breach'
  | 'strike'
  | 'clear'
  | 'victory'
  | 'defeat'

// Real audio seconds, independent of simulation speed. Volleys share one report.
const spacing: Partial<Record<SoundCue, number>> = {
  cannon: 0.085,
  missile: 0.16,
  tesla: 0.13,
  destroy: 0.11,
  breach: 0.3,
  error: 0.18,
}

function createBus() {
  const ctx = new AudioContext({ latencyHint: 'interactive' })
  const compressor = ctx.createDynamicsCompressor()
  compressor.threshold.value = -15
  compressor.knee.value = 9
  compressor.ratio.value = 5
  compressor.attack.value = 0.003
  compressor.release.value = 0.14
  const master = ctx.createGain()
  master.gain.value = 0
  compressor.connect(master).connect(ctx.destination)

  // Each burst reads a different part of a shared white noise buffer.
  const noise = ctx.createBuffer(1, ctx.sampleRate * 2, ctx.sampleRate)
  const samples = noise.getChannelData(0)
  for (let i = 0; i < samples.length; i++) samples[i] = Math.random() * 2 - 1
  return { ctx, compressor, master, noise, voices: new Set<AudioScheduledSourceNode>() }
}

export class Soundscape {
  private bus?: ReturnType<typeof createBus>
  private muted = false
  private paused = false
  private last: Partial<Record<SoundCue, number>> = {}
  private sleep?: ReturnType<typeof setTimeout>

  /** Call in a pointer or keyboard gesture. Audio is optional in restricted browsers. */
  unlock() {
    if (this.bus && this.bus.ctx.state === 'running') return
    if (typeof AudioContext === 'undefined') return
    try {
      this.bus ??= createBus()
      this.sync()
    } catch {
      // The platform may deny creation of an audio context.
    }
  }

  setMuted(muted: boolean) {
    this.muted = muted
    this.sync()
  }

  suspend(paused: boolean) {
    this.paused = paused
    this.sync()
  }

  dispose() {
    clearTimeout(this.sleep)
    if (!this.bus) return
    const { ctx, master, voices } = this.bus
    this.bus = undefined
    for (const voice of voices) {
      voice.onended = null
      voice.stop()
      voice.disconnect()
    }
    voices.clear()
    master.disconnect()
    void ctx.close().catch(() => {})
  }

  private sync() {
    if (!this.bus) return
    const { ctx, master, voices } = this.bus
    const silent = this.muted || this.paused
    clearTimeout(this.sleep)
    master.gain.setTargetAtTime(silent ? 0 : 0.48, ctx.currentTime, 0.005)
    if (silent) {
      // Fade before sleeping. Discard delayed impacts so they don't replay on resume.
      for (const voice of voices) voice.stop(ctx.currentTime + 0.035)
      this.last = {}
      this.sleep = setTimeout(() => {
        void ctx.suspend().catch(() => {})
      }, 65)
    } else {
      void ctx.resume().catch(() => {})
    }
  }

  play(cue: SoundCue) {
    if (!this.bus || this.muted || this.paused) return
    const { ctx, compressor, noise, voices } = this.bus
    const now = ctx.currentTime
    if (now - (this.last[cue] ?? -Infinity) < (spacing[cue] ?? 0.045)) return
    this.last[cue] = now

    // Schedule all components on the audio clock, including the mechanical tail.
    function voice(
      source: AudioScheduledSourceNode,
      output: AudioNode,
      delay: number,
      duration: number,
      volume: number,
      attack: number,
    ) {
      const start = now + delay
      const gain = ctx.createGain()
      gain.gain.setValueAtTime(0, start)
      gain.gain.linearRampToValueAtTime(volume, start + attack)
      gain.gain.setValueAtTime(volume, start + attack + duration * 0.08)
      gain.gain.exponentialRampToValueAtTime(0.0001, start + duration)
      gain.gain.linearRampToValueAtTime(0, start + duration + 0.004)
      output.connect(gain).connect(compressor)
      voices.add(source)
      source.onended = () => {
        voices.delete(source)
        source.disconnect()
        gain.disconnect()
      }
      if (source instanceof AudioBufferSourceNode) source.start(start, Math.random() * 0.5)
      else source.start(start)
      source.stop(start + duration + 0.005)
    }

    function tone(
      delay: number,
      from: number,
      to: number,
      duration: number,
      volume: number,
      shape: OscillatorType = 'sine',
      attack = 0.003,
    ) {
      const osc = ctx.createOscillator()
      osc.type = shape
      osc.frequency.setValueAtTime(from, now + delay)
      osc.frequency.exponentialRampToValueAtTime(to, now + delay + duration * 0.55)
      voice(osc, osc, delay, duration, volume, attack)
    }

    function burst(
      delay: number,
      from: number,
      to: number,
      duration: number,
      volume: number,
      attack = 0.002,
    ) {
      const source = ctx.createBufferSource()
      source.buffer = noise
      const filter = ctx.createBiquadFilter()
      filter.type = 'bandpass'
      filter.Q.value = 0.8
      filter.frequency.setValueAtTime(from, now + delay)
      filter.frequency.exponentialRampToValueAtTime(to, now + delay + duration * 0.65)
      source.connect(filter)
      voice(source, filter, delay, duration, volume, attack)
    }

    function latch(delay: number, gain = 1) {
      burst(delay, 4200, 1100, 0.055, 0.35 * gain)
      tone(delay, 830, 370, 0.064, 0.12 * gain, 'triangle')
      tone(delay + 0.016, 260, 110, 0.085, 0.17 * gain)
    }
    function explosion(delay: number, gain: number) {
      burst(delay, 2600, 210, 0.25, 0.65 * gain)
      tone(delay, 128, 33, 0.44, 0.48 * gain, 'triangle')
      burst(delay + 0.012, 420, 64, 0.85, 1.65 * gain, 0.014)
      burst(delay + 0.085, 1800, 490, 0.5, 0.3 * gain)
    }

    const pitch = 0.92 + Math.random() * 0.16
    switch (cue) {
      case 'select':
        latch(0)
        break
      case 'build':
        burst(0, 700, 3500, 0.39, 0.46, 0.06)
        tone(0, 82, 230, 0.34, 0.17, 'triangle', 0.03)
        latch(0.18, 1.3)
        tone(0.19, 142, 57, 0.32, 0.35)
        break
      case 'upgrade':
      case 'sell':
        latch(0)
        if (cue === 'upgrade') tone(0.04, 290, 1120, 0.44, 0.14, 'triangle', 0.08)
        else tone(0.04, 770, 235, 0.31, 0.13, 'triangle')
        burst(0.05, 1450, 3900, 0.35, 0.13, 0.04)
        break
      case 'error':
        for (const delay of [0, 0.105]) tone(delay, 204, 158, 0.119, 0.09, 'square')
        break
      case 'wave':
        burst(0, 3100, 1000, 0.23, 0.26)
        for (const delay of [0.035, 0.29]) tone(delay, 495, 830, 0.36, 0.14, 'triangle', 0.052)
        break
      case 'cannon':
        burst(0, 2800 * pitch, 380, 0.133, 0.44)
        tone(0, 152 * pitch, 48, 0.26, 0.33, 'triangle')
        burst(0.006, 490, 130, 0.3, 0.68)
        latch(0.062, 0.38)
        break
      case 'missile':
        tone(0, 145, 64, 0.26, 0.31)
        burst(0, 620 * pitch, 3400, 0.48, 0.6, 0.055)
        burst(0.09, 1700, 230, 0.67, 0.44, 0.034)
        break
      case 'tesla':
        tone(0, 1390 * pitch, 125, 0.24, 0.085, 'sawtooth')
        for (const delay of [0, 0.032, 0.082]) burst(delay, 5600, 940, 0.092, 0.33)
        break
      case 'destroy':
        explosion(0, 0.73 * pitch)
        break
      case 'breach':
        explosion(0, 0.85)
        for (const delay of [0.04, 0.28]) tone(delay, 510, 310, 0.29, 0.12, 'square', 0.017)
        break
      case 'strike':
        burst(0, 3700, 210, 0.28, 0.68, 0.055)
        explosion(0.085, 1.15)
        explosion(0.226, 0.81)
        explosion(0.357, 0.57)
        break
      case 'clear':
      case 'victory':
        latch(0)
        tone(0.04, 530, 1040, 0.33, 0.125, 'sine', 0.04)
        if (cue === 'victory') {
          burst(0.12, 420, 4800, 1.17, 0.46, 0.23)
          tone(0.3, 154, 48, 0.84, 0.4)
          latch(0.32, 1.3)
        }
        break
      case 'defeat':
        explosion(0, 1.05)
        tone(0.16, 314, 48, 1.42, 0.21, 'triangle', 0.08)
        burst(0.22, 2800, 135, 1.32, 0.38, 0.19)
        break
    }
  }
}
