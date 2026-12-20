import { McpServer } from "@modelcontextprotocol/server";
import { createMcpHandler } from "agents/mcp/server";
import { z } from "zod";
import { enqueue } from "./inbox.ts";
import { notifyNewRecipe, type PushEnv } from "./push.ts";
import { recipeSchema } from "./recipe.ts";

/** Serves one request for an already authenticated user. The only tool is write-only:
 * a Muse key can add recipes but never read anything back. */
export function handleMcp(request: Request, env: PushEnv, ctx: ExecutionContext, userId: string) {
  const handler = createMcpHandler(
    () => {
      const server = new McpServer({ name: "recipes", version: "1.0.0" });
      server.registerTool(
        "create_recipe",
        {
          title: "Create recipe",
          description:
            "Adds a recipe to the user's Recipes app. Takes a schema.org Recipe. " +
            "Never invent quantities, times or servings: leave out what the source does not state.",
          inputSchema: recipeSchema,
          outputSchema: z.object({ id: z.string(), status: z.enum(["queued", "already_queued"]) }),
          annotations: { readOnlyHint: false, destructiveHint: false, idempotentHint: true, openWorldHint: false },
        },
        async (recipe) => {
          const result = await enqueue(env.DB, userId, recipe);
          if (result.status === "full") {
            return {
              isError: true,
              content: [
                {
                  type: "text",
                  text: "The inbox is full. Ask the user to open the Recipes app so it can import the waiting recipes, then try again.",
                },
              ],
            };
          }
          if (result.status === "queued") {
            ctx.waitUntil(notifyNewRecipe(env, userId, result.id, recipe.name));
          }
          return { structuredContent: result, content: [{ type: "text", text: JSON.stringify(result) }] };
        },
      );
      return server;
    },
    { corsOptions: false },
  );
  return handler(request, env, ctx);
}
