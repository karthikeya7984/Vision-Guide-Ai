import { config } from '../config.js';
import { AppError } from '../errors.js';
import type { SearchResult } from './web-search.js';

const DEFAULT_PROMPT =
  'Describe this scene for a blind person in two short sentences. Name the main ' +
  'objects, their rough position (left, centre, right) and anything that blocks ' +
  'the path. Do not guess distances.';

export function isVlmConfigured(): boolean {
  const { provider, apiKey } = config.vlm;
  if (provider === 'none') return false;
  return Boolean(apiKey);
}

export function vlmProviderName(): string | null {
  return isVlmConfigured() ? config.vlm.provider : null;
}

function timeoutSignal(): AbortSignal {
  return AbortSignal.timeout(30_000);
}

async function describeWithOpenAi(
  image: Buffer,
  contentType: string,
  prompt: string,
): Promise<string> {
  const baseUrl = config.vlm.baseUrl ?? 'https://api.openai.com/v1';
  const model = config.vlm.model ?? 'gpt-4o-mini';
  const dataUrl = `data:${contentType};base64,${image.toString('base64')}`;

  const response = await fetch(`${baseUrl.replace(/\/$/, '')}/chat/completions`, {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      authorization: `Bearer ${config.vlm.apiKey}`,
    },
    body: JSON.stringify({
      model,
      max_tokens: 220,
      messages: [
        {
          role: 'user',
          content: [
            { type: 'text', text: prompt },
            { type: 'image_url', image_url: { url: dataUrl } },
          ],
        },
      ],
    }),
    signal: timeoutSignal(),
  });

  if (!response.ok) {
    const body = await response.text();
    throw new AppError(
      502,
      'VLM_FAILED',
      `The scene provider returned ${response.status}. ${body.slice(0, 200)}`,
    );
  }

  const payload = (await response.json()) as {
    choices?: Array<{ message?: { content?: unknown } }>;
  };
  const text = payload.choices?.[0]?.message?.content;
  if (typeof text !== 'string' || !text.trim()) {
    throw new AppError(502, 'VLM_EMPTY', 'The scene provider returned no text.');
  }
  return text.trim();
}

async function describeWithGemini(
  image: Buffer,
  contentType: string,
  prompt: string,
): Promise<string> {
  const model = config.vlm.model ?? 'gemini-2.5-flash';
  const baseUrl =
    config.vlm.baseUrl ?? 'https://generativelanguage.googleapis.com/v1beta';

  const response = await fetch(
    `${baseUrl.replace(/\/$/, '')}/models/${model}:generateContent?key=${config.vlm.apiKey}`,
    {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify({
        contents: [
          {
            parts: [
              { text: prompt },
              {
                inline_data: {
                  mime_type: contentType,
                  data: image.toString('base64'),
                },
              },
            ],
          },
        ],
        generationConfig: { maxOutputTokens: 220 },
      }),
      signal: timeoutSignal(),
    },
  );

  if (!response.ok) {
    const body = await response.text();
    throw new AppError(
      502,
      'VLM_FAILED',
      `The scene provider returned ${response.status}. ${body.slice(0, 200)}`,
    );
  }

  const payload = (await response.json()) as {
    candidates?: Array<{ content?: { parts?: Array<{ text?: unknown }> } }>;
  };
  const parts = payload.candidates?.[0]?.content?.parts ?? [];
  const text = parts
    .map((part) => (typeof part.text === 'string' ? part.text : ''))
    .join('')
    .trim();

  if (!text) {
    throw new AppError(502, 'VLM_EMPTY', 'The scene provider returned no text.');
  }
  return text;
}

/** Ask the configured provider for a short text answer. */
async function requestText(prompt: string, maxTokens: number): Promise<string> {
  if (!isVlmConfigured()) {
    throw new AppError(
      503,
      'VLM_NOT_CONFIGURED',
      'Cloud AI is off. Set VLM_PROVIDER and VLM_API_KEY on the server.',
    );
  }

  if (config.vlm.provider === 'gemini') {
    const model = config.vlm.model ?? 'gemini-2.5-flash';
    const baseUrl =
      config.vlm.baseUrl ?? 'https://generativelanguage.googleapis.com/v1beta';
    const response = await fetch(
      `${baseUrl.replace(/\/$/, '')}/models/${model}:generateContent?key=${config.vlm.apiKey}`,
      {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          contents: [{ parts: [{ text: prompt }] }],
          generationConfig: { maxOutputTokens: maxTokens },
        }),
        signal: timeoutSignal(),
      },
    );
    if (!response.ok) {
      throw new AppError(502, 'VLM_FAILED', `The AI provider returned ${response.status}.`);
    }
    const payload = (await response.json()) as {
      candidates?: Array<{ content?: { parts?: Array<{ text?: unknown }> } }>;
    };
    return (payload.candidates?.[0]?.content?.parts ?? [])
      .map((part) => (typeof part.text === 'string' ? part.text : ''))
      .join('')
      .trim();
  }

  if (config.vlm.provider === 'openai') {
    const baseUrl = config.vlm.baseUrl ?? 'https://api.openai.com/v1';
    const model = config.vlm.model ?? 'gpt-4o-mini';
    const response = await fetch(`${baseUrl.replace(/\/$/, '')}/chat/completions`, {
      method: 'POST',
      headers: {
        'content-type': 'application/json',
        authorization: `Bearer ${config.vlm.apiKey}`,
      },
      body: JSON.stringify({
        model,
        max_tokens: maxTokens,
        messages: [{ role: 'user', content: prompt }],
      }),
      signal: timeoutSignal(),
    });
    if (!response.ok) {
      throw new AppError(502, 'VLM_FAILED', `The AI provider returned ${response.status}.`);
    }
    const payload = (await response.json()) as {
      choices?: Array<{ message?: { content?: unknown } }>;
    };
    const text = payload.choices?.[0]?.message?.content;
    return typeof text === 'string' ? text.trim() : '';
  }

  throw new AppError(503, 'VLM_NOT_CONFIGURED', `Unknown AI provider "${config.vlm.provider}".`);
}

/** Make a short search phrase from a scene description. */
export async function suggestSearchQuery(description: string): Promise<string> {
  const text = await requestText(
    'From this scene description, give 3 to 6 search words to find the place, ' +
      'building, monument or artwork if it is well known. Reply with the words ' +
      'only. If nothing is likely to be known, reply with "none".\n\n' +
      description,
    40,
  );

  const cleaned = text.replace(/["\n]/g, ' ').trim();
  if (!cleaned || /^none\b/i.test(cleaned)) return '';
  return cleaned.slice(0, 120);
}

/** Combine the picture description with checked search results. */
export async function summariseWithSearch(
  description: string,
  query: string,
  results: SearchResult[],
): Promise<string> {
  const facts = results
    .map(
      (item, index) =>
        `${index + 1}. ${item.title} (${item.source}). ${item.snippet}`,
    )
    .join('\n');

  return requestText(
    'Write two or three short sentences for a blind person. Use the picture ' +
      'description and only the search results below. Say clearly when the ' +
      'search results do not confirm the name of the place or object. Do not ' +
      'invent history, dates or names.\n\n' +
      `Picture description:\n${description}\n\n` +
      `Search words: ${query}\n\nSearch results:\n${facts}`,
    200,
  );
}

/** Ask the configured provider for a scene description. */
export async function describeScene(
  image: Buffer,
  contentType: string,
  prompt = DEFAULT_PROMPT,
): Promise<string> {
  if (!isVlmConfigured()) {
    throw new AppError(
      503,
      'VLM_NOT_CONFIGURED',
      'Cloud scene description is off. Set VLM_PROVIDER and VLM_API_KEY on the server.',
    );
  }

  if (config.vlm.provider === 'gemini') {
    return describeWithGemini(image, contentType, prompt);
  }
  if (config.vlm.provider === 'openai') {
    return describeWithOpenAi(image, contentType, prompt);
  }

  throw new AppError(
    503,
    'VLM_NOT_CONFIGURED',
    `Unknown scene provider "${config.vlm.provider}". Use openai or gemini.`,
  );
}
