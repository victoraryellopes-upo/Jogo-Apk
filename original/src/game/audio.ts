// Áudio 100% sintetizado (WebAudio): motor, buzina, tiros, sirene, chuva, ambiente e forró.
export class Audio {
  ctx: AudioContext | null = null;
  private master!: GainNode;
  private engine!: OscillatorNode;
  private engineGain!: GainNode;
  private siren!: OscillatorNode;
  private sirenGain!: GainNode;
  private rainGain!: GainNode;
  private ambGain!: GainNode;
  private noise!: AudioBuffer;
  private next = 0;
  private step = 0;
  muted = false;

  start() {
    if (this.ctx) {
      this.ctx.resume();
      return;
    }
    const c = (this.ctx = new AudioContext());
    this.master = c.createGain();
    this.master.gain.value = this.muted ? 0 : 0.6;
    this.master.connect(c.destination);
    this.noise = c.createBuffer(1, c.sampleRate, c.sampleRate);
    const d = this.noise.getChannelData(0);
    for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    const osc = (type: OscillatorType, filter: number) => {
      const o = c.createOscillator(), g = c.createGain(), f = c.createBiquadFilter();
      o.type = type;
      f.type = "lowpass";
      f.frequency.value = filter;
      g.gain.value = 0;
      o.connect(f).connect(g).connect(this.master);
      o.start();
      return [o, g] as const;
    };
    [this.engine, this.engineGain] = osc("sawtooth", 420);
    [this.siren, this.sirenGain] = osc("square", 1800);
    const loop = (freq: number, type: BiquadFilterType) => {
      const s = c.createBufferSource(), f = c.createBiquadFilter(), g = c.createGain();
      s.buffer = this.noise;
      s.loop = true;
      f.type = type;
      f.frequency.value = freq;
      g.gain.value = 0;
      s.connect(f).connect(g).connect(this.master);
      s.start();
      return g;
    };
    this.rainGain = loop(2500, "highpass");
    this.ambGain = loop(300, "lowpass");
  }
  setMuted(m: boolean) {
    this.muted = m;
    if (this.ctx) this.master.gain.value = m ? 0 : 0.6;
  }
  suspend() {
    this.ctx?.suspend();
  }
  private tone(f: number, dur: number, vol: number, type: OscillatorType = "square", slide = 0, when = 0) {
    const c = this.ctx;
    if (!c) return;
    const t = when || c.currentTime;
    const o = c.createOscillator(), g = c.createGain();
    o.type = type;
    o.frequency.setValueAtTime(f, t);
    if (slide) o.frequency.exponentialRampToValueAtTime(slide, t + dur);
    g.gain.setValueAtTime(vol, t);
    g.gain.exponentialRampToValueAtTime(0.001, t + dur);
    o.connect(g).connect(this.master);
    o.start(t);
    o.stop(t + dur);
  }
  private burst(f: number, dur: number, vol: number, when = 0) {
    const c = this.ctx;
    if (!c) return;
    const t = when || c.currentTime;
    const s = c.createBufferSource(), g = c.createGain(), fl = c.createBiquadFilter();
    s.buffer = this.noise;
    fl.type = "lowpass";
    fl.frequency.value = f;
    g.gain.setValueAtTime(vol, t);
    g.gain.exponentialRampToValueAtTime(0.001, t + dur);
    s.connect(fl).connect(g).connect(this.master);
    s.start(t, Math.random() * 0.5);
    s.stop(t + dur);
  }
  shot() {
    this.burst(3500, 0.18, 0.6);
    this.tone(180, 0.1, 0.3, "square", 50);
  }
  punch() {
    this.burst(600, 0.12, 0.7);
  }
  crash(v = 1) {
    this.burst(1200, 0.35, Math.min(0.8, v));
  }
  horn(far = 1) {
    this.tone(410, 0.35, 0.12 * far);
    this.tone(515, 0.35, 0.1 * far);
  }
  coin() {
    this.tone(880, 0.12, 0.15, "triangle");
    this.tone(1320, 0.25, 0.15, "triangle", 0, (this.ctx?.currentTime || 0) + 0.1);
  }

  /** Chamado a cada quadro. */
  frame(o: { rpm: number | null; siren: number; rain: number; music: number; night: boolean; t: number }) {
    const c = this.ctx;
    if (!c) return;
    const now = c.currentTime;
    this.engineGain.gain.setTargetAtTime(o.rpm === null ? 0 : 0.07 + o.rpm * 0.07, now, 0.08);
    if (o.rpm !== null) this.engine.frequency.setTargetAtTime(45 + o.rpm * 150, now, 0.05);
    this.sirenGain.gain.setTargetAtTime(o.siren * 0.06, now, 0.1);
    this.siren.frequency.setTargetAtTime(Math.floor(o.t * 1.7) % 2 ? 960 : 700, now, 0.03);
    this.rainGain.gain.setTargetAtTime(o.rain * 0.18, now, 0.5);
    this.ambGain.gain.setTargetAtTime(0.09, now, 1);
    if (!o.night && Math.random() < 0.004) this.tone(2400 + Math.random() * 900, 0.09, 0.03, "sine", 3600);
    if (o.night && Math.random() < 0.05) this.tone(4200, 0.03, 0.012, "sine");
    // baião/forró: zabumba, triângulo e sanfona
    if (this.next < now) this.next = now + 0.05;
    while (this.next < now + 0.2) {
      const i = this.step++ % 32, v = o.music;
      if (v > 0.02) {
        if (i % 8 === 0 || i % 8 === 3) this.tone(95, 0.22, 0.35 * v, "sine", 55, this.next);
        if (i % 8 === 6) this.burst(900, 0.07, 0.2 * v, this.next);
        this.burst(9000, i % 4 === 2 ? 0.12 : 0.03, 0.05 * v, this.next);
        const mel = [392, 0, 440, 494, 0, 494, 440, 0, 523, 0, 494, 440, 0, 392, 440, 0, 370, 0, 440, 523, 0, 523, 494, 0, 440, 0, 392, 370, 0, 392, 0, 0][i];
        if (mel) {
          this.tone(mel, 0.19, 0.05 * v, "sawtooth", 0, this.next);
          this.tone(mel * 1.005, 0.19, 0.04 * v, "square", 0, this.next);
        }
      }
      this.next += 0.135;
    }
  }
}
