import {record} from "../../shared/index";

type ContentPart = {type: "text"; text: string; name: string};
const EMPTY_CONTENT_PLACEHOLDER = "[empty]";

function nonEmptyText(value: unknown): string {
  return typeof value === "string" && value.trim() ? value : EMPTY_CONTENT_PLACEHOLDER;
}

function contentName(message: Record<string, unknown>): string {
  return typeof message.name === "string" && message.name.trim()
    ? message.name
    : message.role === "tool" ? "tool" : "assistant";
}

function normalizePart(value: unknown, name: string): ContentPart {
  const part = record(value);
  return {
    type: "text",
    text: nonEmptyText(part?.text),
    name: typeof part?.name === "string" && part.name.trim() ? part.name : name,
  };
}

export function normalizeAssistantContent(payload: unknown): unknown {
  const messages = record(payload)?.messages;
  if (!Array.isArray(messages)) return payload;
  for (const message of messages) {
    const msg = record(message);
    if (msg?.role !== "assistant" && msg?.role !== "tool") continue;
    const name = contentName(msg);
    msg.content = Array.isArray(msg.content)
      ? (msg.content.length ? msg.content : [{}]).map(part => normalizePart(part, name))
      : [{type: "text", text: nonEmptyText(msg.content), name}];
  }
  return payload;
}
