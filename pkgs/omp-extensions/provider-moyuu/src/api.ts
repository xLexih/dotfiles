import {finiteNumber, json, record} from "../../shared/index";

export const baseUrl = "https://moyuu.cc/v1";
const api = "https://moyuu.cc/api";
const timeout = 10_000;

export type Status = {quotaPerUnit: number; cnyPerUnit: number; usdPerUnit: number};
export type TokenUsage = {
  name: string;
  granted: number;
  used: number;
  available: number;
  unlimited: boolean;
  expiresAt?: number;
  limits?: Set<string>;
};

export function tokenBlock(usage: TokenUsage): string | undefined {
  if (usage.expiresAt && usage.expiresAt * 1000 <= Date.now()) return "Moyuu API key expired";
  if (!usage.unlimited && usage.available <= 0) return "Moyuu API key quota exhausted";
}

function responseData(body: unknown, endpoint: string): unknown {
  const result = record(body);
  if (!result || result.error || (result.success !== undefined && result.success !== true) ||
      (result.code !== undefined && result.code !== true)) {
    throw new Error(`Moyuu rejected the ${endpoint} request`);
  }
  return result.data;
}

function headers(key?: string) {
  return {Accept: "application/json", "Accept-Encoding": "identity", ...(key && {Authorization: `Bearer ${key}`})};
}

export async function statusFetch(fetchImpl: typeof fetch, signal?: AbortSignal): Promise<Status> {
  const body = await json(`${api}/status`, {headers: headers(), signal}, fetchImpl, timeout);
  const data = record(responseData(body, "status"));
  const quotaPerUnit = finiteNumber(data?.quota_per_unit);
  const cnyPerUnit = finiteNumber(data?.price);
  const rate = finiteNumber(data?.usd_exchange_rate);
  if (!quotaPerUnit || quotaPerUnit < 0 || !cnyPerUnit || cnyPerUnit < 0 || !rate || rate < 0) {
    throw new Error("Invalid Moyuu quota or exchange rate");
  }
  const usdPerUnit = cnyPerUnit / rate;
  if (!Number.isFinite(usdPerUnit) || !usdPerUnit) throw new Error("Invalid Moyuu unit price");
  return {quotaPerUnit, cnyPerUnit, usdPerUnit};
}

export async function usageFetch(key: string, fetchImpl: typeof fetch, signal?: AbortSignal): Promise<TokenUsage> {
  const body = await json(`${api}/usage/token/`, {headers: headers(key), signal}, fetchImpl, timeout);
  const data = record(responseData(body, "token usage"));
  const granted = finiteNumber(data?.total_granted);
  const used = finiteNumber(data?.total_used);
  const available = finiteNumber(data?.total_available);
  const expiresAt = finiteNumber(data?.expires_at);
  if (!data || (data.object !== undefined && data.object !== "token_usage") ||
      granted === undefined || granted < 0 || used === undefined || used < 0 || available === undefined ||
      (data.unlimited_quota !== undefined && typeof data.unlimited_quota !== "boolean") ||
      (data.model_limits_enabled !== undefined && typeof data.model_limits_enabled !== "boolean") ||
      (data.expires_at !== undefined && (expiresAt === undefined || expiresAt < 0 || expiresAt > 8.64e12))) {
    throw new Error("Invalid Moyuu token usage");
  }

  let limits: Set<string> | undefined;
  if (data.model_limits_enabled) {
    const raw = record(data.model_limits);
    if (!raw) throw new Error("Invalid Moyuu token model limits");
    limits = new Set();
    for (const [id, enabled] of Object.entries(raw)) {
      if (enabled === true && id) limits.add(id);
    }
  }
  return {
    name: typeof data.name === "string" && data.name.trim() ? data.name.trim() : "Moyuu token",
    granted, used, available, unlimited: data.unlimited_quota === true, expiresAt, limits,
  };
}

export async function visibleIdsFetch(key: string, fetchImpl: typeof fetch): Promise<Set<string>> {
  const body = await json(`${baseUrl}/models`, {headers: headers(key)}, fetchImpl, timeout);
  const data = responseData(body, "models");
  if (!Array.isArray(data)) throw new Error("Invalid Moyuu model list");
  const ids = new Set<string>();
  for (const item of data) {
    const id = record(item)?.id;
    if (typeof id === "string" && id.trim()) ids.add(id.trim());
  }
  return ids;
}

export async function pricingFetch(fetchImpl: typeof fetch) {
  const body = record(await json(`${api}/pricing`, {headers: headers()}, fetchImpl, timeout));
  const data = responseData(body, "pricing");
  const ratios = record(body?.group_ratio);
  if (!Array.isArray(data) || !ratios) throw new Error("Invalid Moyuu pricing");
  const groups = new Map<string, number>();
  for (const [name, value] of Object.entries(ratios)) {
    const ratio = finiteNumber(value);
    if (name && ratio !== undefined && ratio > 0) groups.set(name, ratio);
  }
  if (!groups.size) throw new Error("Missing Moyuu group prices");
  return {data: data as unknown[], groups, auto: strings(body?.auto_groups)};
}

export function strings(value: unknown): string[] {
  return Array.isArray(value) ? value.filter((item): item is string => typeof item === "string" && !!item.trim()) : [];
}
