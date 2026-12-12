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

export type SpeechPriority = 'danger' | 'answer';

type QueueItem = { text: string; priority: SpeechPriority };

/**
 * A small speech queue for guide mode. Danger warnings speak before answers.
 * A danger warning stops a running answer, and that answer speaks again after
 * the warning, so the user hears the end of the summary.
 */
export class SpeechQueue {
  private dangers: QueueItem[] = [];
  private answers: QueueItem[] = [];
  private current: { item: QueueItem; token: number } | null = null;
  private token = 0;

  /** Add a sentence. Returns false when the browser cannot speak. */
  say(text: string, priority: SpeechPriority = 'answer'): boolean {
    const trimmed = text.trim();
    if (!trimmed || !canSpeak()) return false;

    const item: QueueItem = { text: trimmed, priority };

    if (priority === 'danger') {
      // The newest danger matters most, so drop older waiting warnings.
      this.dangers = [item];
      this.interruptCurrent();
      this.drain();
      return true;
    }

    this.answers.push(item);
    this.drain();
    return true;
  }

  /** Stop the current sentence and empty the queue. */
  clear(): void {
    this.dangers = [];
    this.answers = [];
    this.cancelCurrent();
  }

  /** Drop waiting answers, but let a running sentence finish. */
  dropAnswers(): void {
    this.answers = [];
  }

  private interruptCurrent(): void {
    if (!this.current) return;
    if (this.current.item.priority === 'answer') {
      // Keep the answer at the front, so it speaks after the danger.
      this.answers.unshift(this.current.item);
    }
    this.cancelCurrent();
  }

  private cancelCurrent(): void {
    if (!this.current) return;
    // The new token makes the old onend and onerror events do nothing.
    this.token += 1;
    this.current = null;
    window.speechSynthesis.cancel();
  }

  private drain(): void {
    if (this.current || !canSpeak()) return;

    const item = this.dangers.shift() ?? this.answers.shift();
    if (!item) return;

    const token = (this.token += 1);
    this.current = { item, token };

    const utterance = new SpeechSynthesisUtterance(item.text);
    utterance.onend = () => this.finish(token);
    utterance.onerror = () => this.finish(token);
    window.speechSynthesis.speak(utterance);
  }

  private finish(token: number): void {
    if (this.current?.token !== token) return;
    this.current = null;
    this.drain();
  }
}
