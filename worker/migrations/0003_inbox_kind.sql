-- What an item is. Older versions of the app only understand recipes, so they are never sent the rest.
ALTER TABLE inbox ADD COLUMN kind TEXT NOT NULL DEFAULT 'recipe' CHECK (kind IN ('recipe', 'technique'));
