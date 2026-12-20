import type {UsageProvider} from "@oh-my-pi/pi-ai";
import {finiteNumber, json, login, record} from "../../shared/index";
import {CHAIN_BASE_URL, OPENBROKER_BASE_URL} from "./catalog.ts";

const NGONKA_PER_GNK = 1_000_000_000;
const format = new Intl.NumberFormat("en-US", {maximumFractionDigits: 9});

export function brokerKey(value: unknown): string {
  const key = typeof value === "string" ? value.trim() : "";
  if (!/^obk-[!-~]+$/.test(key)) throw new Error("An OpenBroker obk- API key is required");
  return key;
}

function amount(value: unknown): number | undefined {
  const number = finiteNumber(value);
  if (number !== undefined && Number.isSafeInteger(number) && number >= 0 &&
    (typeof value !== "string" || /^\d+$/.test(value))) return number;
}

function gnk(value: unknown): string {
  const nano = amount(value);
  return nano === undefined ? "unknown" : `${format.format(nano / NGONKA_PER_GNK)} GNK`;
}

function balanceRead(body: unknown) {
  const row = record(body);
  const available = amount(row?.available_ngonka);
  if (typeof row?.status !== "string" || !row.status.trim() || available === undefined) {
    throw new Error("Invalid OpenBroker balance response");
  }
  return {
    active: row.status === "active",
    available,
    ledger: amount(row.balance_ngonka),
    reserved: amount(row.reserved_ngonka),
    minimum: amount(row.min_reserve_ngonka),
  };
}

function accountRequest(key: string, signal?: AbortSignal): RequestInit {
  return {headers: {Authorization: `Bearer ${brokerKey(key)}`}, redirect: "error", signal};
}

export const brokerLogin = login("OpenBroker", "obk-...", async (key, fetchImpl, signal) => {
  balanceRead(await json(`${OPENBROKER_BASE_URL}/balance`, accountRequest(key, signal), fetchImpl));
});

function totalsRead(body: unknown) {
  const totals = record(record(body)?.totals);
  return {
    requests: amount(totals?.requests),
    errors: amount(totals?.errors),
    tokens: amount(totals?.tokens),
    cost: amount(totals?.cost_ngonka),
  };
}

function priceRead(body: unknown): number | undefined {
  const params = record(record(body)?.params);
  return amount(record(params?.devshard_escrow_params)?.token_price);
}

export const brokerUsage: UsageProvider = {
  id: "openbroker",
  usesRequestKey: true,
  validatesCredentials: true,
  retainLastGoodOnFailure: false,
  supports: ({provider, credential}) => provider === "openbroker" && credential.type === "api_key" && !!credential.apiKey,
  async fetchUsage({provider, credential, signal}, context) {
    if (provider !== "openbroker" || credential.type !== "api_key" || !credential.apiKey) return null;
    const init = accountRequest(credential.apiKey, signal);
    const fetchImpl = context.fetch as typeof fetch;
    const [balanceResult, usageResult, priceResult] = await Promise.allSettled([
      json(`${OPENBROKER_BASE_URL}/balance`, init, fetchImpl).then(balanceRead),
      json(`${OPENBROKER_BASE_URL}/usage?page_size=1`, init, fetchImpl).then(totalsRead),
      json(`${CHAIN_BASE_URL}/params`, {signal}, fetchImpl).then(priceRead),
    ]);
    signal?.throwIfAborted();
    if (balanceResult.status === "rejected") throw balanceResult.reason;
    const balance = balanceResult.value;
    const totals = usageResult.status === "fulfilled" ? usageResult.value : undefined;
    const price = priceResult.status === "fulfilled" ? priceResult.value : undefined;
    const rate = price === undefined ? "unknown" : `${format.format(price / 1_000)} GNK per 1M tokens per attempt`;
    return {
      provider,
      fetchedAt: Date.now(),
      limits: [{
        id: "openbroker:account",
        label: "Account (GNK)",
        scope: {provider},
        status: balance.active && balance.available > 0 ? "ok" : "exhausted",
        amount: {
          unit: "credits",
          remaining: balance.available / NGONKA_PER_GNK,
          used: totals?.cost === undefined ? undefined : totals.cost / NGONKA_PER_GNK,
        },
        notes: [
          `${balance.active ? "Active" : "Not active"} · available ${gnk(balance.available)} · ledger ${gnk(balance.ledger)}`,
          `Reserved ${gnk(balance.reserved)} · minimum reserve ${gnk(balance.minimum)}`,
          `Lifetime: ${totals?.requests ?? "unknown"} requests · ${totals?.errors ?? "unknown"} errors · ${totals?.tokens ?? "unknown"} tokens · ${gnk(totals?.cost)}`,
        ],
      }],
      notes: [
        `DevShard rate: ${rate}. Charges can include retries and estimates. USD price unknown.`,
      ],
    };
  },
};
