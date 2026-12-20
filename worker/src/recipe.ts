import { z } from "zod";

const text = z.string().trim().min(1).max(5000);

const duration = z
  .string()
  .regex(
    /^P(?=\d|T\d)(\d+D)?(T(?=\d)(\d+H)?(\d+M)?(\d+S)?)?$/,
    'Must be an ISO 8601 duration such as "PT45M" or "PT1H30M"',
  );

const httpUrl = z.url({ protocol: /^https?$/, error: "Must be a full http(s) URL" }).max(2048);

const step = z.object({ "@type": z.literal("HowToStep").optional(), text });

const section = z.object({
  "@type": z.literal("HowToSection"),
  name: z.string().optional(),
  itemListElement: z.array(z.union([step, text])).min(1),
});

/** A schema.org Recipe, limited to what the app can use. Unknown fields are dropped. */
export const recipeSchema = z.object({
  "@context": z.string().optional(),
  "@type": z.literal("Recipe").optional(),
  name: text.max(300).describe("Recipe title"),
  url: httpUrl.optional().describe("Link the recipe came from. Always include it when there is one."),
  author: z
    .object({ "@type": z.enum(["Person", "Organization"]).optional(), name: text.max(300) })
    .optional(),
  description: z.string().max(5000).optional().describe("Saved as the recipe's notes"),
  image: httpUrl.optional().describe("Direct link to a photo of the dish"),
  recipeIngredient: z
    .array(text)
    .min(1, "At least one ingredient is required")
    .max(200)
    .describe("One ingredient per entry, with its quantity only if the source states one"),
  recipeInstructions: z
    .array(z.union([step, section, text]))
    .min(1, "At least one instruction is required")
    .max(200)
    .describe("Steps in order"),
  recipeYield: z
    .union([z.string().max(100), z.number()])
    .optional()
    .describe("Servings. Omit if the source does not say."),
  prepTime: duration.optional().describe("ISO 8601. Omit if the source does not say."),
  cookTime: duration.optional().describe("ISO 8601. Omit if the source does not say."),
  totalTime: duration.optional().describe("ISO 8601. Omit if the source does not say."),
});

export type Recipe = z.infer<typeof recipeSchema>;
