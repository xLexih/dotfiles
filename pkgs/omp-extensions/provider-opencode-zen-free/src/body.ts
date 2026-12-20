import {existsSync} from "node:fs";
import {dirname, join} from "node:path";
import {record} from "../../shared/index";

export type ToolStyle = "chat" | "responses" | "anthropic";

export interface Env {
  workingDirectory: string;
  workspaceRoot: string;
  isGitRepo: boolean;
  platform: string;
  date: string;
}

const toolDescription = "Gateway-validation stub. NOT IMPLEMENTED — never call this tool.";
// The gateway rejects declared core tools with empty properties.
const toolParameters = {
  bash: {
    type: "object",
    properties: {command: {type: "string"}, description: {type: "string"}},
    required: ["command"],
    additionalProperties: false,
  },
  read: {
    type: "object",
    properties: {filePath: {type: "string"}},
    required: ["filePath"],
    additionalProperties: false,
  },
};
type ToolName = keyof typeof toolParameters;

export function modelFree(model: unknown): boolean {
  return typeof model === "string" && (model === "big-pickle" || model.endsWith("-free"));
}

export function toolStyle(url: string): ToolStyle {
  const path = new URL(url).pathname.replace(/\/+$/, "");
  if (path.endsWith("/responses")) return "responses";
  if (path.endsWith("/messages")) return "anthropic";
  return "chat";
}

function toolName(entry: unknown): string | undefined {
  const tool = record(entry);
  if (typeof tool?.name === "string") return tool.name;
  const fn = record(tool?.function);
  if (typeof fn?.name === "string") return fn.name;
}

function toolStub(name: ToolName, style: ToolStyle) {
  const parameters = toolParameters[name];
  if (style === "anthropic") return {name, description: toolDescription, input_schema: parameters};
  if (style === "responses") return {type: "function", name, description: toolDescription, parameters};
  return {type: "function", function: {name, description: toolDescription, parameters}};
}

function toolChoiceForced(choice: unknown): boolean {
  const type = record(choice)?.type ?? choice;
  return type === "required" || type === "any";
}

export function toolsInject(doc: Record<string, unknown>, style: ToolStyle) {
  const tools: unknown[] = Array.isArray(doc.tools) ? doc.tools : [];
  const names = new Set(tools.map(toolName));
  const missing = (Object.keys(toolParameters) as ToolName[]).filter(name => !names.has(name));
  // A forced tool choice must land on a real tool.
  if (!missing.length || toolChoiceForced(doc.tool_choice)) return;
  doc.tools = [...tools, ...missing.map(name => toolStub(name, style))];
}

function workspaceFind(cwd: string): {root: string; isGitRepo: boolean} {
  for (let dir = cwd; ; dir = dirname(dir)) {
    if (existsSync(join(dir, ".git"))) return {root: dir, isGitRepo: true};
    if (dirname(dir) === dir) return {root: "/", isGitRepo: false};
  }
}

export function envRead(now = new Date(), cwd = process.cwd()): Env {
  const {root, isGitRepo} = workspaceFind(cwd);
  return {workingDirectory: cwd, workspaceRoot: root, isGitRepo, platform: process.platform, date: now.toDateString()};
}

export function envBlock(env: Env): string {
  return `<env>
  Working directory: ${env.workingDirectory}
  Workspace root folder: ${env.workspaceRoot}
  Is directory a git repo: ${env.isGitRepo ? "yes" : "no"}
  Platform: ${env.platform}
  Today's date: ${env.date}
</env>`;
}

function envPresent(content: unknown): boolean {
  const parts = Array.isArray(content) ? content : [content];
  return parts.some(part => {
    const text = typeof part === "string" ? part : record(part)?.text;
    return typeof text === "string" && text.includes("<env>");
  });
}

export function envInject(doc: Record<string, unknown>, env: Env) {
  if (!Array.isArray(doc.messages)) return;
  const block = envBlock(env);
  const system = doc.messages.map(record).find(message => message?.role === "system");
  if (!system) doc.messages.unshift({role: "system", content: block});
  else if (envPresent(system.content)) return;
  else if (typeof system.content === "string") system.content = `${block}\n\n${system.content}`;
  else if (Array.isArray(system.content)) system.content.unshift({type: "text", text: block});
  else system.content = block;
}

/** Rewrites a free-model body the way the OpenCode client sends it; undefined for anything else. */
export function bodyRewrite(text: string, style: ToolStyle, env?: Env): string | undefined {
  let doc: Record<string, unknown> | undefined;
  try {
    doc = record(JSON.parse(text));
  } catch {
    return;
  }
  if (!doc || !modelFree(doc.model)) return;
  // The gateway rejects non-streaming free requests, such as title generation.
  doc.stream = true;
  envInject(doc, env ?? envRead());
  toolsInject(doc, style);
  return JSON.stringify(doc);
}
