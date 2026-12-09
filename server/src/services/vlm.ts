import { config } from '../config.js';
import { AppError } from '../errors.js';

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
