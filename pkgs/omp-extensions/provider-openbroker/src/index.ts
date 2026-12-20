import type {Model} from "@oh-my-pi/pi-ai";
import {streamOpenAICompletions} from "@oh-my-pi/pi-ai/providers/openai-completions";
import type {ExtensionFactory} from "@oh-my-pi/pi-coding-agent";
import {fetchBrokerModels, OPENBROKER_BASE_URL} from "./catalog.ts";
import {MINIMAX_API} from "./compat.ts";
import {normalizeAssistantContent} from "./normalize.ts";
import {brokerKey, brokerLogin, brokerUsage} from "./usage.ts";

const openBrokerProvider: ExtensionFactory = pi => {
  const environmentKey = process.env.OPENBROKER_API_KEY?.trim();
  pi.registerProvider("openbroker", {
    baseUrl: OPENBROKER_BASE_URL,
    ...(environmentKey ? {apiKey: brokerKey(environmentKey)} : {}),
    oauth: {name: "OpenBroker", login: brokerLogin},
    usage: brokerUsage,
    fetchDynamicModels: () => fetchBrokerModels(fetch, message => pi.logger.warn(message)),
    api: MINIMAX_API,
    streamSimple(model, context, options) {
      return streamOpenAICompletions(model as Model<"openai-completions">, context, {
        ...options,
        apiKey: brokerKey(options?.apiKey),
        disableReasoning: true,
        maxTokens: options?.maxTokens ?? model.maxTokens ?? undefined,
        async onPayload(payload, current, signal) {
          const replacement = await options?.onPayload?.(payload, current, signal);
          return normalizeAssistantContent(replacement === undefined ? payload : replacement);
        },
      });
    },
  });
};

export default openBrokerProvider;
