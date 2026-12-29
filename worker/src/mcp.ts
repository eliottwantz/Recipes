import { type CallToolResult, McpServer } from "@modelcontextprotocol/server";
import { createMcpHandler } from "agents/mcp/server";
import { z } from "zod";
import { enqueue, type InboxItem } from "./inbox.ts";
import { notifyNewItem, type PushEnv } from "./push.ts";
import { recipeSchema } from "./recipe.ts";
import { techniqueSchema } from "./technique.ts";

const outputSchema = z.object({ id: z.string(), status: z.enum(["queued", "already_queued"]) });
const annotations = { readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: false };

/** Serves one request for an already authenticated user. The tools are write-only:
 * a Muse key can add recipes and techniques but never read anything back. */
export function handleMcp(request: Request, env: PushEnv, ctx: ExecutionContext, userId: string) {
  async function add(item: InboxItem): Promise<CallToolResult> {
    const result = await enqueue(env.DB, userId, item);
    if (result.status === "full") {
      return {
        isError: true,
        content: [
          {
            type: "text",
            text: "The inbox is full. Ask the user to open the Recipes app so it can import what is waiting, then try again.",
          },
        ],
      };
    }
    if (result.status === "queued") ctx.waitUntil(notifyNewItem(env, userId, result.id, item));
    return { structuredContent: result, content: [{ type: "text", text: JSON.stringify(result) }] };
  }

  const handler = createMcpHandler(
    () => {
      const server = new McpServer({ name: "recipes", version: "1.1.0" });
      server.registerTool(
        "create_recipe",
        {
          title: "Create recipe",
          description:
            "Adds a recipe to the user's Recipes app. Takes a schema.org Recipe. " +
            "Never invent quantities, times or servings: leave out what the source does not state.",
          inputSchema: recipeSchema,
          outputSchema,
          annotations,
        },
        (recipe) => add({ kind: "recipe", content: recipe }),
      );
      server.registerTool(
        "create_technique",
        {
          title: "Create technique",
          description:
            "Adds a cooking technique to the user's Recipes app: how to do something well, whatever the recipe. " +
            "Takes a schema.org HowTo. Use create_recipe for a dish with its ingredients, " +
            "and for a technique sheet that came with its recipe, as a named section of it. " +
            "Never invent temperatures, times or quantities: leave out what the source does not state.",
          inputSchema: techniqueSchema,
          outputSchema,
          annotations,
        },
        (technique) => add({ kind: "technique", content: technique }),
      );
      return server;
    },
    { corsOptions: false },
  );
  return handler(request, env, ctx);
}
