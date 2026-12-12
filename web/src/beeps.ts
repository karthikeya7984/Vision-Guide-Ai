/**
 * Short tones for danger warnings. Left is one low tone. Right is two high
 * tones. The tones make the side clear before the words start.
 */

export type BeepSide = 'left' | 'right';

type AudioWindow = Window & {
  webkitAudioContext?: typeof AudioContext;
};

let audioContext: AudioContext | null = null;

function context(): AudioContext | null {
  const Builder = window.AudioContext ?? (window as AudioWindow).webkitAudioContext;
  if (!Builder) return null;
  if (!audioContext) audioContext = new Builder();
  return audioContext;
}

/** Call from a tap or a key press, so the browser allows sound later. */
export function unlockAudio(): void {
  const audio = context();
  if (audio && audio.state === 'suspended') void audio.resume();
}

function tone(audio: AudioContext, frequency: number, start: number, length: number): void {
  const oscillator = audio.createOscillator();
  const gain = audio.createGain();

  oscillator.type = 'sine';
  oscillator.frequency.value = frequency;
  gain.gain.setValueAtTime(0, start);
  gain.gain.linearRampToValueAtTime(0.18, start + 0.01);
  gain.gain.linearRampToValueAtTime(0, start + length);

  oscillator.connect(gain).connect(audio.destination);
  oscillator.start(start);
  oscillator.stop(start + length + 0.02);
}

/** One low tone for left, two high tones for right. */
export function beep(side: BeepSide): void {
  const audio = context();
  if (!audio) return;
  if (audio.state === 'suspended') void audio.resume();

  const now = audio.currentTime + 0.02;
  if (side === 'left') {
    tone(audio, 620, now, 0.12);
    return;
  }
  tone(audio, 980, now, 0.07);
  tone(audio, 980, now + 0.14, 0.07);
}

/** The side to beep for a clock hour. 12 is straight ahead, so no beep. */
export function sideForClock(clock: number): BeepSide | null {
  if (clock >= 9 && clock <= 11) return 'left';
  if (clock >= 1 && clock <= 3) return 'right';
  return null;
}
