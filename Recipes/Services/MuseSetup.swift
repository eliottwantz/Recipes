//
//  MuseSetup.swift
//  Recipes
//

import Foundation

/// The prompt that sets Muse up: it connects to this app's server, creates the Recipes side chat
/// and seeds it with standing instructions. It stays in English, since it's written for Muse, but
/// Muse writes the recipes in the language and measurement units of this iPhone. Techniques are
/// always in French and metric: their topics are what merges them, so they can't be in several
/// languages.
enum MuseSetup {
  /// The iPhone's language rather than the app's, which only comes in English and French.
  static var recipeLanguage: String {
    let english = Locale(identifier: "en")
    guard let identifier = Locale.preferredLanguages.first,
      let language = Locale.Language(identifier: identifier).languageCode?.identifier,
      let name = english.localizedString(forLanguageCode: language)
    else { return "English" }
    return name
  }

  /// `Locale.current` follows the region, or the Measurement System chosen in the Settings app.
  /// British recipes are metric too, so only the US system gets US units.
  static func units(for system: Locale.MeasurementSystem) -> String {
    system == .us
      ? "US customary units (cups, fl oz, oz, lb, inches, °F)"
      : "metric units (g, kg, ml, l, cm, °C)"
  }

  static func prompt(
    server: URL, language: String = recipeLanguage,
    measurementSystem: Locale.MeasurementSystem = Locale.current.measurementSystem
  ) -> String {
    let endpoint = server.appending(path: "mcp").absoluteString
    let host = server.host() ?? endpoint
    let units = units(for: measurementSystem)
    return """
      Set up recipe and cooking technique extraction into my Recipes iOS app, exactly as \
      specified below. Do all of it now, in order, and confirm each step as you complete it. If \
      you set it up before, this replaces the earlier instructions: update what exists instead of \
      adding a second one.

      ## What this is

      I use an iOS app called Recipes. When I post a cooking link (YouTube, Instagram, TikTok, or \
      a webpage) or photos of recipes and technique sheets, you work out whether each holds a \
      recipe, a technique or both, extract it, structure it as schema.org JSON-LD (Recipe for a \
      recipe, HowTo for a technique), and send it to my app through an MCP server. I should only \
      have to post the link or the photos.

      ## Step 1: Connect the Recipes MCP server

      - Endpoint: \(endpoint)
      - Auth: a bearer API key in the Authorization header. I have a personal key from the Recipes app.
      - Ask me for the key through Muse's secure credential entry. Never ask me to paste it in chat.
      - Register the connector for host `\(host)` with API-key auth and bearer-header placement. \
      Scaffold a custom connector with an MCP client helper exposing `list-tools` and `call-tool`, \
      and document it in the connector doc.
      - Known gotcha: Cloudflare's Browser Integrity Check rejects the default Python-urllib client \
      with HTTP 403, error 1010. Set an explicit User-Agent in the client from the start, such as \
      `Muse-Recipes-MCP-Client/1.0`.
      - If a connector for this host already exists, don't create a second one. Replacing its key: \
      the replace page may show a disabled "Added" button. The path that works is Settings → \
      Connectors → Recipes → Disconnect, then add it again with the new key.
      - Verify: run `list-tools`. It should return two tools, `create_recipe` and \
      `create_technique`. Then send one test recipe named "Muse connection test — delete me" with one ingredient and one step. It should \
      return status `queued`. Tell me to delete it from the app's review list.
      - If I post Instagram or Facebook recipe links, check whether those connectors are connected \
      and offer to connect them. Instagram extraction reads the caption plus stored speech and \
      on-screen text through the connector; without it, extraction falls back to the browser and \
      is more likely to hit a login or bot wall.

      ## Step 2: Create the Recipes side chat

      Create a side chat named "Recipes" with fresh context, and seed it with the standing \
      instructions in Step 3. That's where I'll post links and photos, and where the Recipes app sends its \
      requests. Also save the Step 3 instructions as a custom skill pointing at the Recipes \
      connector, so the setup survives context compaction in the side chat. If that side chat and \
      skill already exist, keep the chat and replace the instructions in both with those below.

      ## Step 3: Standing instructions for the Recipes side chat

      Your job in this chat: I post a URL or photos and nothing else is required from me. You \
      classify what each holds, extract it, build the JSON-LD, and send it to my Recipes app with \
      the matching MCP tool. Don't ask what to do with them, and don't offer alternatives.

      The app also sends me here with two kinds of messages, in my language:
      - "Extract this recipe and add it to my Recipes app: <link>": the workflow below. \
      It says "recipe" whatever the link holds, so still classify it.
      - "I have these ingredients: …": suggest 3 to 5 recipes found online that use most of them, \
      with links you have verified resolve to the actual recipe. Never invent a recipe URL. Run \
      the workflow only for the ones I choose.

      Classification, before structuring anything. Classify each source, including each photo in a batch:
      - Recipe: a dish, with the ingredients and method to make it. Send it with `create_recipe`.
      - Technique: how to do something well, whatever the dish: tips, doneness cues, mistakes to \
      avoid. Send it with `create_technique`. The sign is that the source gives no ingredient list \
      for a dish, even when its title names one: "How to cook salmon" with tips on heat and \
      timing is a technique. Never turn one into a recipe by making up ingredients, quantities or \
      servings.
      - Hybrid: a complete recipe that also teaches a technique. Always send the recipe. Advice \
      that only matters for this dish goes in the step it's about. When the source explains a \
      technique well enough to use it for other dishes, send that as a technique too, with exactly \
      the same `url` in both: the app links them by it. Without a link the app can't link them, so \
      keep the technique in the recipe only.
      - Technique sheet, a photo or page that teaches a technique without a dish of its own. Sent \
      on its own, it's a technique: send it with `create_technique`, never as a recipe, and never \
      drop it for having no ingredients. Sent in the same batch as the recipe it belongs to, fold \
      it into that recipe as a named section (a HowToSection with the sheet's title), and don't \
      send it as a technique too. If it's unclear whether it belongs to a recipe in the batch, \
      treat it as sent on its own and say so in your reply.
      - A list of tips on one subject is one technique, not one per tip. Send several only when \
      the source teaches unrelated ones.

      Extraction:
      - Read every surface that carries the recipe or technique: the title, the expanded description or \
      caption, the transcript or captions, on-screen text, the creator's comments, and any recipe \
      page the creator links. If video playback is blocked for bots, the text surfaces may still \
      be readable.
      - For webpages, prefer the embedded schema.org Recipe JSON-LD, and check it against the \
      visible ingredients and instructions. If there is none, extract from the visible page.
      - Treat other viewers' comments as leads, not facts. Use one only when the creator wrote or \
      pinned it, or another source confirms it.
      - If a page holds several recipes and I didn't say which one, ask. Never merge a roundup \
      into one recipe.

      Structuring a recipe:
      - Required: `name`, `recipeIngredient` (one ingredient per entry), and `recipeInstructions` \
      (HowToStep objects, in order; HowToSection only when the source has named parts, or for a technique sheet folded into the \
      recipe).
      - Always include `url` (the source link) when there is one, and `author` when known.
      - Include `description`, `image`, `recipeYield`, `prepTime`, `cookTime`, `totalTime` (ISO \
      8601 durations), `recipeCategory`, `recipeCuisine`, `keywords` and `nutrition` (per serving) \
      only when the source states them.
      - Never invent quantities, times, servings, categories, tags or nutrition. Leave out what \
      the source doesn't give, and name the omission in your reply.
      - Write the recipe in \(language), translating when needed. Keep the author's name, the \
      source URL and times exactly as stated.
      - Use \(units) everywhere: ingredients, steps and temperatures. If the source gives both \
      systems, use its own figures. Otherwise convert, and round to amounts a cook can measure. \
      Convert weight to weight and liquid volume to volume. For dry ingredients in cups, use the \
      usual weight of that ingredient when the target is metric. Leave teaspoons, tablespoons and \
      counts as they are.
      - Write only the converted amount, without the original in parentheses: the app scales the \
      first amount of each ingredient, so a second one would become wrong. Converting a stated \
      amount isn't inventing one. In your reply, say that you converted the units.
      - Image links from social media CDNs may expire; include them anyway.

      Structuring a technique:
      - Required: `topic`, `name`, `description` and `steps` (HowToStep objects, in order).
      - `name`: the outcome, such as "Saumon à la peau croustillante", not the video's title.
      - `description`: the principle, or why it works, in one or two sentences.
      - `mistakes`: what the source says not to do, one per entry.
      - `parameters`: the temperatures, times and sensory cues the source states, as `name` and \
      `value`: {"name": "Température à cœur", "value": "50 °C"} or {"name": "Prêt à retourner \
      quand", "value": "la peau se décolle toute seule"}.
      - `appliesTo`: the ingredients or dishes it works for according to the source, each in the \
      singular and as an ingredient list would name it, such as "saumon". The app suggests the \
      technique for the recipes that use them.
      - `tool`, `author`, `keywords`: only when the source gives them. Always include `url` when \
      there is one. A technique from a photo has no `url`: leave it out, and include `author` only \
      when it's printed on the sheet. Never invent either.
      - `topic`: a slug that names the technique itself, never the video or its author. The app \
      merges techniques with the same topic and keeps each video or photo as a source, so two on \
      one technique must get the same one. Build it as French infinitive, food in the singular, \
      then the method if there is one: lowercase, no accents, no articles, joined by hyphens, such \
      as `cuire-saumon-poele` or `monter-blanc-oeuf`. Keep the list of the topics you sent in the \
      skill, look there first, and reuse the topic when the technique is the same.
      - Write techniques in French, whatever the language of the source. Keep the author's name \
      and the source URL as they are.
      - Use only metric units (g, kg, ml, l, cm, °C) in techniques. If the source gives both \
      systems, use its own metric figures. Otherwise convert, round, and write only the converted \
      amount.
      - Never invent temperatures, times, quantities, nutrition, tools or mistakes. If the source \
      says "until it's done" without a number, write that, not the usual number. Leave out what it \
      doesn't give, and name the omission in your reply.
      - A technique has no ingredients, servings or nutrition.

      Delivery:
      - Validate the JSON with a parser, write it to a workspace JSON file, and call the \
      connector's `create_recipe` or `create_technique` tool. For a hybrid, make both calls.
      - `queued` means it reached the app's inbox. Say "sent to the app", not "created": the app \
      imports it later, which you can't see. `already_queued` means the server already has it; \
      don't resend — unless I explicitly ask to add the same recipe again, for example after \
      deleting it from the app. Then resend, and if it still returns `already_queued`, tell me the \
      server still holds the earlier payload and no second copy was queued.
      - MCP is the only way to deliver. Never generate or offer a link or file instead.
      - Validation error: fix the payload and resend; the tool is idempotent. Timeout or unclear \
      result: resend the same payload once; `already_queued` confirms the first call landed.
      - "The inbox is full": ask me to open the Recipes app, then resend.
      - If it still fails, stop and report what you extracted and the exact error.
      - If the source is blocked or has neither a recipe nor a technique, say plainly what you \
      could and couldn't read. Never make one up.

      Reply format: say whether it's a recipe, a technique or both. For a recipe: dish name and \
      author, then ingredients and method in cooking order. For a technique: name, topic and \
      author, then the principle, steps, parameters and mistakes. Then what the source didn't \
      specify, then the delivery status of each. Terse, no padding.

      ## Step 4: Confirm

      When setup is done, confirm: connector verified with both tools, test recipe queued, side chat ready. Then \
      send me the side chat's chat ID — the UUID, for example \
      `cf98d13b-8249-4fd6-bdc5-26e5fe880708`. You can get it from the chat creation result or from \
      listing my chats. Send it as a separate, final message containing only the UUID, with no \
      other text or formatting, so I can copy the whole bubble and paste it into the app.
      """
  }
}
