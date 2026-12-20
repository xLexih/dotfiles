import {describe, expect, it} from "bun:test";
import {brokerCapabilities, MINIMAX_API} from "../src/compat.ts";

describe("OpenBroker serving profiles", () => {
  it("normalizes only MiniMax with inline reasoning and no effort switch", () => {
    const profile = brokerCapabilities("minimax_m2_append_think", true);
    expect(profile.api).toBe(MINIMAX_API);
    expect(profile.reasoning).toBe(false);
    expect(profile.thinking).toBeUndefined();
    expect(profile.compat).toMatchObject({
      reasoningDeltasMayBeCumulative: true,
      supportsReasoningEffort: false,
      supportsReasoningParams: false,
      omitReasoningEffort: true,
    });
    expect(profile.compat.streamIdleTimeoutMs).toBeUndefined();
  });

  it("uses the DeepSeek and GLM effort vocabularies without imposing native DeepSeek replay", () => {
    const deepSeek = brokerCapabilities("deepseek_v4", true);
    const glm = brokerCapabilities("glm45", true);
    for (const profile of [deepSeek, glm]) {
      expect(profile.api).toBe("openai-completions");
      expect(profile.reasoning).toBe(true);
      expect(profile.thinking).toMatchObject({mode: "effort", efforts: ["low", "high", "max"]});
      expect(profile.compat).toMatchObject({
        supportsReasoningEffort: true,
        supportsReasoningParams: true,
        omitReasoningEffort: false,
        streamMarkupHealingPattern: "thinking",
        disableReasoningOnToolChoice: false,
      });
    }
    expect(deepSeek.thinking).toMatchObject({defaultLevel: "high", requiresEffort: false});
    expect(deepSeek.compat.reasoningDisableMode).toBe("none-effort");
    expect(deepSeek.compat.streamIdleTimeoutMs).toBe(300_000);
    expect(glm.thinking).toMatchObject({defaultLevel: "max", requiresEffort: true});
    expect(glm.compat.reasoningDisableMode).toBe("lowest-effort");
    expect(glm.compat.streamIdleTimeoutMs).toBeUndefined();
  });

  it("preserves Kimi-specific handling without claiming unverified effort levels", () => {
    const kimi = brokerCapabilities("kimi_k2", true);
    expect(kimi.api).toBe("openai-completions");
    expect(kimi.reasoning).toBe(true);
    expect(kimi.thinking).toBeUndefined();
    expect(kimi.compat).toMatchObject({
      streamIdleTimeoutMs: 300_000,
      streamMarkupHealingPattern: "kimi",
      toolSchemaFlavor: "moonshot-mfjs",
      disableReasoningOnForcedToolChoice: true,
      omitReasoningEffort: true,
      supportsReasoningEffort: false,
    });
  });

  it("treats an absent parser as non-reasoning and rejects unknown parsers", () => {
    const plain = brokerCapabilities(undefined, false);
    expect(plain.api).toBe("openai-completions");
    expect(plain.reasoning).toBe(false);
    expect(plain.compat.omitReasoningEffort).toBe(true);
    expect(plain.compat.supportsReasoningEffort).toBe(false);
    expect(() => brokerCapabilities("future_parser", false)).toThrow("unknown reasoning parser: future_parser");
  });

  it("uses standard history, SSE counts and a 20-minute header timeout without promising forced calls", () => {
    for (const parser of [undefined, "minimax_m2_append_think", "deepseek_v4", "glm45", "kimi_k2"]) {
      const profile = brokerCapabilities(parser, true);
      expect(profile.compat).toMatchObject({
        supportsToolChoice: true,
        supportsNamedToolChoice: true,
        supportsForcedToolChoice: false,
        supportsStrictMode: false,
        maxTokensField: "max_tokens",
        streamFirstEventTimeoutMs: 1_200_000,
        supportsUsageInStreaming: true,
        reasoningContentField: "reasoning",
        requiresReasoningContentForToolCalls: false,
        requiresReasoningContentForAllAssistantTurns: false,
        requiresAssistantContentForToolCalls: false,
      });
      expect(profile.compat.reasoningDeltasMayBeCumulative).toBe(parser === "minimax_m2_append_think");
    }
  });
});
