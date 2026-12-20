import type {Effort, OpenAICompat, ThinkingConfig} from "@oh-my-pi/pi-ai";

export const MINIMAX_API = "openbroker-minimax";

const efforts = ["low", "high", "max"] as Effort[];

export function brokerCapabilities(parser: string | undefined, supportsTools: boolean) {
  const miniMax = parser === "minimax_m2_append_think";
  const deepSeek = parser === "deepseek_v4";
  const glm = parser === "glm45";
  const kimi = parser === "kimi_k2";
  if (parser !== undefined && !miniMax && !deepSeek && !glm && !kimi) {
    throw new Error(`unknown reasoning parser: ${parser}`);
  }

  const thinking: ThinkingConfig | undefined = deepSeek || glm ? {
    mode: "effort",
    efforts,
    defaultLevel: (glm ? "max" : "high") as Effort,
    requiresEffort: glm,
  } : undefined;
  const compat: OpenAICompat = {
    supportsStore: false,
    supportsDeveloperRole: false,
    supportsMultipleSystemMessages: false,
    supportsReasoningEffort: !!thinking,
    supportsReasoningParams: !!thinking,
    trustExplicitThinkingOnly: true,
    omitReasoningEffort: !thinking,
    thinkingFormat: "openai",
    reasoningDisableMode: deepSeek ? "none-effort" : "lowest-effort",
    reasoningDeltasMayBeCumulative: miniMax,
    reasoningContentField: "reasoning",
    requiresReasoningContentForToolCalls: false,
    requiresReasoningContentForAllAssistantTurns: false,
    requiresAssistantContentForToolCalls: false,
    supportsSamplingParams: true,
    supportsPenaltyAndStopParams: true,
    supportsUsageInStreaming: true,
    streamIdleTimeoutMs: deepSeek || kimi ? 300_000 : undefined,
    streamFirstEventTimeoutMs: 1_200_000,
    streamMarkupHealingPattern: kimi ? "kimi" : "thinking",
    toolSchemaFlavor: kimi ? "moonshot-mfjs" : "none",
    disableReasoningOnToolChoice: false,
    disableReasoningOnForcedToolChoice: kimi,
    supportsToolChoice: supportsTools,
    supportsForcedToolChoice: false,
    supportsNamedToolChoice: supportsTools,
    supportsStrictMode: false,
    toolStrictMode: "none",
    maxTokensField: "max_tokens",
  };
  return {
    api: miniMax ? MINIMAX_API : "openai-completions",
    reasoning: !!thinking || kimi,
    thinking,
    supportsTools,
    compat,
  };
}
