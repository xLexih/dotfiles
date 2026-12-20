import {describe, expect, it} from "bun:test";
import {bodyRewrite, type Env, envBlock, envInject, toolsInject} from "../src/body.ts";

const env: Env = {workingDirectory: "/work", workspaceRoot: "/work", isGitRepo: true, platform: "linux", date: "Mon Oct 26 2026"};
const block = `<env>
  Working directory: /work
  Workspace root folder: /work
  Is directory a git repo: yes
  Platform: linux
  Today's date: Mon Oct 26 2026
</env>`;

function toolNames(tools: unknown): string[] {
  return (tools as {name?: string; function?: {name: string}}[]).map(tool => tool.name ?? tool.function!.name);
}

describe("free-model body", () => {
  it("rewrites only free models", () => {
    for (const model of ["claude-opus-5", "pickle", undefined]) {
      expect(bodyRewrite(JSON.stringify({model, messages: []}), "chat", env)).toBeUndefined();
    }
    for (const model of ["big-pickle", "muse-ember-1.1-free"]) {
      expect(bodyRewrite(JSON.stringify({model, messages: []}), "chat", env)).toBeString();
    }
  });

  it("forces streaming and adds the env block and core tools", () => {
    const doc = JSON.parse(bodyRewrite(JSON.stringify({model: "big-pickle", stream: false, messages: []}), "chat", env)!);
    expect(doc.stream).toBe(true);
    expect(doc.messages[0]).toEqual({role: "system", content: block});
    expect(toolNames(doc.tools)).toEqual(["bash", "read"]);
  });

  it("leaves malformed and non-object bodies alone", () => {
    expect(bodyRewrite("{not json", "chat", env)).toBeUndefined();
    expect(bodyRewrite("[1,2]", "chat", env)).toBeUndefined();
  });
});

describe("core tool stubs", () => {
  it("adds only the missing tool and counts top-level names", () => {
    const doc = {tools: [{name: "bash"}, {name: "other"}]};
    toolsInject(doc, "responses");
    expect(toolNames(doc.tools)).toEqual(["bash", "other", "read"]);
  });

  it("keeps requests that already declare both tools", () => {
    const tools = [{type: "function", function: {name: "bash"}}, {type: "function", function: {name: "read"}}];
    const doc = {tools};
    toolsInject(doc, "chat");
    expect(doc.tools).toBe(tools);
  });

  it("uses the endpoint's tool shape", () => {
    const anthropic: Record<string, unknown> = {};
    const responses: Record<string, unknown> = {};
    toolsInject(anthropic, "anthropic");
    toolsInject(responses, "responses");
    expect(anthropic.tools).toContainEqual(expect.objectContaining({name: "read", input_schema: expect.anything()}));
    expect(responses.tools).toContainEqual(expect.objectContaining({type: "function", name: "bash", parameters: expect.anything()}));
  });

  it("declares required parameters, which the gateway checks", () => {
    const doc: Record<string, unknown> = {};
    toolsInject(doc, "chat");
    const [bash, read] = doc.tools as {function: {parameters: {required: string[]}}}[];
    expect(bash!.function.parameters.required).toEqual(["command"]);
    expect(read!.function.parameters.required).toEqual(["filePath"]);
  });

  it("does not add stubs when the request forces a tool", () => {
    for (const choice of ["required", "any", {type: "any"}]) {
      const doc: Record<string, unknown> = {tool_choice: choice};
      toolsInject(doc, "chat");
      expect(doc.tools).toBeUndefined();
    }
  });
});

describe("env block", () => {
  it("renders the block the OpenCode client sends", () => {
    expect(envBlock(env)).toBe(block);
  });

  it("prepends to string and array system content once", () => {
    const text = {messages: [{role: "system", content: "hello"}, {role: "user", content: "hi"}]};
    const parts = {messages: [{role: "system", content: [{type: "text", text: "hello"}]}]};
    envInject(text, env);
    envInject(text, env);
    envInject(parts, env);
    expect(text.messages).toEqual([{role: "system", content: `${block}\n\nhello`}, {role: "user", content: "hi"}]);
    expect(parts.messages[0]!.content).toEqual([{type: "text", text: block}, {type: "text", text: "hello"}]);
  });
});
