/**
 * Small wrappers for the browser speech features. Chrome and Edge on Android
 * support both. Other browsers may not, so every caller checks for null.
 */

export type RecognitionResultLike = {
  results: ArrayLike<ArrayLike<{ transcript: string }>>;
  resultIndex: number;
};

export type RecognitionLike = {
  lang: string;
  continuous: boolean;
  interimResults: boolean;
  start: () => void;
  stop: () => void;
  abort: () => void;
  onresult: ((event: RecognitionResultLike) => void) | null;
  onerror: ((event: { error?: string }) => void) | null;
  onend: (() => void) | null;
};

type SpeechWindow = Window & {
  SpeechRecognition?: new () => RecognitionLike;
  webkitSpeechRecognition?: new () => RecognitionLike;
};

/** A phone speech recogniser, or null when the browser has none. */
export function createRecognition(): RecognitionLike | null {
  const speechWindow = window as SpeechWindow;
  const Builder = speechWindow.SpeechRecognition ?? speechWindow.webkitSpeechRecognition;
  if (!Builder) return null;

  const recognition = new Builder();
  recognition.lang = 'en-US';
  recognition.continuous = true;
  recognition.interimResults = false;
  return recognition;
}

export function canSpeak(): boolean {
  return 'speechSynthesis' in window;
}

/** Read a sentence aloud. A new call stops the previous sentence. */
export function speak(text: string, options: { interrupt?: boolean } = {}): boolean {
  if (!canSpeak() || !text.trim()) return false;
  if (options.interrupt === false) {
    window.speechSynthesis.speak(new SpeechSynthesisUtterance(text));
    return true;
  }
  window.speechSynthesis.cancel();
  window.speechSynthesis.speak(new SpeechSynthesisUtterance(text));
  return true;
}

export function stopSpeaking(): void {
  window.speechSynthesis?.cancel();
}
