import { z } from "zod";

export const text = z.string().trim().min(1).max(5000);

const duration = z
  .string()
  .regex(
    /^P(?=\d|T\d)(\d+D)?(T(?=\d)(\d+H)?(\d+M)?(\d+S)?)?$/,
    'Must be an ISO 8601 duration such as "PT45M" or "PT1H30M"',
  );

export const httpUrl = z.url({ protocol: /^https?$/, error: "Must be a full http(s) URL" }).max(2048);

export const step = z.object({ "@type": z.literal("HowToStep").optional(), text });

export const author = z.object({
  "@type": z.enum(["Person", "Organization"]).optional(),
  name: text.max(300),
});

const section = z.object({
  "@type": z.literal("HowToSection"),
  name: z.string().optional(),
  itemListElement: z.array(z.union([step, text])).min(1),
});

const amount = (unit: string) =>
  z
    .string()
    .max(50)
    .regex(/^\d/, `Must be an amount such as "12 ${unit}"`)
    .optional();

const nutrition = z.object({
  "@type": z.literal("NutritionInformation").optional(),
  servingSize: z.string().max(100).optional(),
  calories: amount("kcal"),
  fatContent: amount("g"),
  saturatedFatContent: amount("g"),
  unsaturatedFatContent: amount("g"),
  transFatContent: amount("g"),
  cholesterolContent: amount("mg"),
  sodiumContent: amount("mg"),
  carbohydrateContent: amount("g"),
  fiberContent: amount("g"),
  sugarContent: amount("g"),
  proteinContent: amount("g"),
});

export const list = z.union([z.string().max(1000), z.array(z.string().max(200)).max(50)]).optional();

/** A schema.org Recipe, limited to what the app can use. Unknown fields are dropped. */
export const recipeSchema = z.object({
  "@context": z.string().optional(),
  "@type": z.literal("Recipe").optional(),
  name: text.max(300).describe("Recipe title"),
  url: httpUrl.optional().describe("Link the recipe came from. Always include it when there is one."),
  author: author.optional(),
  description: z.string().max(5000).optional().describe("A short introduction to the dish"),
  recipeCategory: list.describe('Such as "Dessert" or "Main course"'),
  recipeCuisine: list.describe('Such as "Italian"'),
  keywords: list.describe("Tags, separated by commas"),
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
    .describe("Steps in order. Use a HowToSection for each named part, only if the source has them, or for a technique sheet that came with the recipe."),
  recipeYield: z
    .union([z.string().max(100), z.number()])
    .optional()
    .describe('Such as "4 servings" or "24 cookies". Omit if the source does not say.'),
  prepTime: duration.optional().describe("ISO 8601. Omit if the source does not say."),
  cookTime: duration.optional().describe("ISO 8601. Omit if the source does not say."),
  totalTime: duration.optional().describe("ISO 8601. Omit if the source does not say."),
  nutrition: nutrition.optional().describe("Per serving. Omit if the source does not say."),
});

export type Recipe = z.infer<typeof recipeSchema>;
