import { config } from '../config.js';
import { AppError } from '../errors.js';

export type SearchResult = {
  title: string;
  link: string;
  source: string;
  snippet: string;
};

/**
 * Words of four letters or more, used to check that a result has some link to
 * the query. This is a simple check, not proof.
 */
function significantWords(text: string): string[] {
  return text
    .toLowerCase()
    .split(/[^a-z0-9]+/)
    .filter((word) => word.length >= 4);
}

export function isSearchConfigured(): boolean {
  return Boolean(config.search.apiKey && config.search.engineId);
}

/** Ask Google Programmable Search for pages about one query. */
export async function webSearch(query: string, limit = 4): Promise<SearchResult[]> {
  if (!isSearchConfigured()) {
    throw new AppError(
      503,
      'SEARCH_NOT_CONFIGURED',
      'Web search is off. Set GOOGLE_SEARCH_API_KEY and GOOGLE_SEARCH_CX on the server.',
    );
  }

  const url = new URL('https://www.googleapis.com/customsearch/v1');
  url.searchParams.set('key', config.search.apiKey ?? '');
  url.searchParams.set('cx', config.search.engineId ?? '');
  url.searchParams.set('q', query);
  url.searchParams.set('num', String(Math.min(10, Math.max(1, limit))));

  const response = await fetch(url, { signal: AbortSignal.timeout(15_000) });
  if (!response.ok) {
    const body = await response.text();
    throw new AppError(
      502,
      'SEARCH_FAILED',
      `The search service returned ${response.status}. ${body.slice(0, 200)}`,
    );
  }

  const payload = (await response.json()) as {
    items?: Array<{ title?: string; link?: string; snippet?: string; displayLink?: string }>;
  };

  return (payload.items ?? [])
    .filter((item) => item.title && item.link)
    .map((item) => ({
      title: item.title ?? '',
      link: item.link ?? '',
      source: item.displayLink ?? '',
      snippet: item.snippet ?? '',
    }));
}

/**
 * Keep only results that share a word with the query. Results with no shared
 * word are dropped, so a wrong search word cannot bring unrelated facts.
 */
export function verifyResults(query: string, results: SearchResult[]): SearchResult[] {
  const words = significantWords(query);
  if (words.length === 0) return [];

  return results.filter((result) => {
    const text = `${result.title} ${result.snippet} ${result.source}`.toLowerCase();
    return words.some((word) => text.includes(word));
  });
}
