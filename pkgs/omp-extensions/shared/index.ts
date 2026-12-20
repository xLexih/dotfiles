import type {OAuthLoginCallbacks} from "@oh-my-pi/pi-ai/oauth/types";

export async function request(
  url: string,
  init: RequestInit = {},
  fetchImpl: typeof fetch = fetch,
  timeoutMs = 15_000,
): Promise<Response> {
  init.signal?.throwIfAborted();
  const timeout = AbortSignal.timeout(timeoutMs);
  const signal = init.signal ? AbortSignal.any([init.signal, timeout]) : timeout;
  return fetchImpl(url, {...init, signal});
}

export async function json(
  url: string,
  init?: RequestInit,
  fetchImpl?: typeof fetch,
  timeoutMs?: number,
): Promise<unknown> {
  const response = await request(url, init, fetchImpl, timeoutMs);
  if (!response.ok) {
    await response.body?.cancel();
    throw new Error(`HTTP ${response.status}`);
  }
  return response.json();
}

export function login(
  name: string,
  placeholder: string,
  validate: (key: string, fetchImpl: typeof fetch, signal?: AbortSignal) => Promise<void>,
): (callbacks: OAuthLoginCallbacks) => Promise<string> {
  return async callbacks => {
    const {signal} = callbacks;
    signal?.throwIfAborted();
    const key = (await callbacks.onPrompt({message: `Paste your ${name} API key`, placeholder, secret: true})).trim();
    signal?.throwIfAborted();
    if (!key) throw new Error(`${name} API key is required`);
    callbacks.onProgress?.(`Validating ${name} API key...`);
    await validate(key, (callbacks.fetch ?? fetch) as typeof fetch, signal);
    signal?.throwIfAborted();
    return key;
  };
}

export function record(value: unknown): Record<string, unknown> | undefined {
  if (typeof value === "object" && value !== null && !Array.isArray(value)) return value as Record<string, unknown>;
}

export function finiteNumber(value: unknown): number | undefined {
  if (typeof value === "string" && value.trim()) value = Number(value);
  if (typeof value === "number" && Number.isFinite(value)) return value;
}
