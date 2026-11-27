import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";

const TITLE_MODEL = "Qwen3-0.6B-4bit";
const OMLX_URL = "http://127.0.0.1:8000";

interface OmlxChatResponse {
  choices: Array<{ message: { content: string } }>;
}

async function generateTitle(text: string): Promise<string> {
  const body = JSON.stringify({
    model: TITLE_MODEL,
    messages: [
      {
        role: "system",
        content: "Name this conversation in 3-6 words. Return ONLY the title, nothing else. Use lower case, no quotes. Be pithy, cool, edgy, specific, concise.",
      },
      { role: "user", content: text.slice(0, 600) },
    ],
    max_tokens: 128,
    temperature: 0.2,
    chat_template_kwargs: { enable_thinking: false },
  });

  const resp = await fetch(`${OMLX_URL}/v1/chat/completions`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body,
    signal: AbortSignal.timeout(10000),
  });

  if (!resp.ok) throw new Error(`oMLX title request failed: HTTP ${resp.status}`);

  const data = (await resp.json()) as OmlxChatResponse;
  const title = data.choices?.[0]?.message?.content?.trim() ?? "";
  const cleanedTitle = title
    .split("\n")[0]
    .replace(/^(title:\s*|["'`])|["'`]$/gi, "")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, 80);
  if (!cleanedTitle) throw new Error("oMLX returned an empty title");
  return cleanedTitle;
}

async function isOmlxReady(): Promise<boolean> {
  try {
    const resp = await fetch(`${OMLX_URL}/health`, { signal: AbortSignal.timeout(2000) });
    return resp.ok;
  } catch {
    return false;
  }
}

async function isTitleModelAvailable(): Promise<boolean> {
  try {
    const resp = await fetch(`${OMLX_URL}/v1/models`, { signal: AbortSignal.timeout(2000) });
    if (!resp.ok) return false;
    const data = (await resp.json()) as { data?: Array<{ id: string }> };
    return data.data?.some((model) => model.id === TITLE_MODEL) ?? false;
  } catch {
    return false;
  }
}

export default function titleRenamer(pi: ExtensionAPI): void {
  pi.on("input", async (event, ctx) => {
    if (event.source !== "interactive") return;

    const userMessages = ctx.sessionManager.getEntries().filter(
      (entry) => entry.type === "message" && (entry as any).message?.role === "user",
    );
    if (userMessages.length > 1) return;

    const text = event.text.trim();
    if (!text) return;

    ctx.ui.setWorkingMessage("Naming conversation...");
    try {
      if (!(await isOmlxReady())) throw new Error("oMLX is unavailable");
      if (!(await isTitleModelAvailable())) throw new Error(`oMLX model is unavailable: ${TITLE_MODEL}`);
      pi.setSessionName(await generateTitle(text));
    } catch (error) {
      console.error("Session title generation failed:", error);
    } finally {
      ctx.ui.setWorkingMessage();
    }

    return { action: "continue" };
  });
}
