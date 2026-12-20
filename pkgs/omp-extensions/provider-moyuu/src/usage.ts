import type {UsageAmount, UsageReport} from "@oh-my-pi/pi-ai";
import {statusFetch, tokenBlock, usageFetch} from "./api.ts";

export type CatalogSummary = {group?: string; modelCount: number; limits?: Set<string>};

export async function reportFetch(
  key: string,
  summary: CatalogSummary | undefined,
  fetchImpl: typeof fetch,
  signal?: AbortSignal,
) {
  const [usage, status] = await Promise.all([usageFetch(key, fetchImpl, signal), statusFetch(fetchImpl, signal)]);
  const {quotaPerUnit, cnyPerUnit, usdPerUnit} = status;
  const usd = (quota: number) => quota / quotaPerUnit * usdPerUnit;
  const money = (quota: number) => `¥${(quota / quotaPerUnit * cnyPerUnit).toFixed(2)} ($${usd(quota).toFixed(2)})`;
  const amount: UsageAmount = {unit: "usd", used: usd(usage.used)};
  const notes: string[] = [];
  const blocked = tokenBlock(usage);
  const sameLimits = summary?.limits && usage.limits
    ? summary.limits.size === usage.limits.size && summary.limits.isSubsetOf(usage.limits)
    : summary?.limits === usage.limits;
  if (summary && sameLimits && !blocked) {
    if (summary.group) notes.push(`Pricing group: ${summary.group}`);
    notes.push(`Models available: ${summary.modelCount}`);
  }
  if (usage.unlimited) {
    notes.push(`Quota: unlimited (used ${money(usage.used)})`);
  } else {
    amount.limit = usd(usage.granted);
    amount.remaining = usd(usage.available);
    let percent = "";
    if (usage.granted > 0) {
      amount.usedFraction = Math.min(1, usage.used / usage.granted);
      amount.remainingFraction = Math.max(0, Math.min(1, usage.available / usage.granted));
      percent = ` (${Math.round(usage.used / usage.granted * 100)}%)`;
    }
    notes.push(`Granted: ${money(usage.granted)} · Used: ${money(usage.used)}${percent} · Available: ${money(usage.available)}`);
  }
  const fetchedAt = Date.now();
  if (usage.expiresAt !== undefined) {
    const date = usage.expiresAt ? new Date(usage.expiresAt * 1000).toISOString().slice(0, 10) : "never";
    notes.push(`Expires: ${date}`);
  }
  if (usage.limits) notes.push(`Model limits: ${[...usage.limits].join(", ") || "none allowed"}`);

  const report: UsageReport = {
    provider: "moyuu",
    fetchedAt,
    limits: [{
      id: "quota",
      label: usage.name,
      scope: {provider: "moyuu"},
      status: blocked ? "exhausted" : "ok",
      amount,
      notes,
    }],
  };
  return {report, text: [`Moyuu token: ${usage.name}`, ...notes].join("\n")};
}
