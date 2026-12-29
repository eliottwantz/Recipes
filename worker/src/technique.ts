import { z } from "zod";
import { author, httpUrl, list, step, text } from "./recipe.ts";

const topic = z
  .string()
  .max(80)
  .regex(
    /^[a-z0-9]+(-[a-z0-9]+)*$/,
    'Must be a slug: lowercase words without accents, joined by hyphens, such as "cuire-saumon-poele"',
  );

const parameter = z.object({
  "@type": z.literal("PropertyValue").optional(),
  name: text.max(200).describe('What it is about, such as "Température à cœur"'),
  value: text.max(500).describe('What the source says, such as "50 °C" or "la peau se décolle toute seule"'),
});

/** A schema.org HowTo, with what a cooking technique has besides steps. Unknown fields are dropped. */
export const techniqueSchema = z.object({
  "@context": z.string().optional(),
  "@type": z.literal("HowTo").optional(),
  topic: topic.describe(
    "Identifies the technique. The app merges techniques with the same topic, so reuse it for every source on that technique.",
  ),
  name: text.max(300).describe("The outcome, such as \"Saumon à la peau croustillante\". Not the video's title."),
  description: text.max(1000).describe("The principle behind it, in one or two sentences"),
  steps: z
    .array(z.union([step, text]))
    .min(1, "At least one step is required")
    .max(100)
    .describe("What to do, in order"),
  mistakes: z.array(text).max(50).optional().describe("What not to do, one per entry. Omit if the source does not say."),
  parameters: z
    .array(parameter)
    .max(50)
    .optional()
    .describe("Temperatures, times and sensory cues the source states. Metric units only. Never invent one."),
  appliesTo: z
    .array(text.max(100))
    .max(30)
    .optional()
    .describe('Ingredients or dishes it works for, such as "saumon". The app suggests it for recipes that use them.'),
  tool: list.describe('Equipment the source uses, such as "Poêle en inox"'),
  url: httpUrl.optional().describe("Link the technique came from. Always include it when there is one. Omit it for a photo."),
  author: author.optional(),
  keywords: list.describe("Tags, separated by commas"),
});

export type Technique = z.infer<typeof techniqueSchema>;
