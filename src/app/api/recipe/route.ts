import { NextRequest, NextResponse } from "next/server";
import { db } from "@/lib/db";
import type { Product } from "@/lib/db";

const BRANCH = process.env.GANEI_TIKVA_BRANCH_ID || "";
const GEMINI_API_KEY = process.env.GEMINI_API_KEY || "";

// gemini-2.5-flash is retired: since Dec 1, 2026 Google routes it to gemini-3.5-flash-lite,
// so we name that model directly. Override with GEMINI_MODEL.
const GEMINI_MODEL = process.env.GEMINI_MODEL || "gemini-3.5-flash-lite";

interface GeminiResponse {
  promptFeedback?: { blockReason?: string };
  candidates?: Array<{
    finishReason?: string;
    content?: {
      parts?: Array<{ text?: string; thought?: boolean }>;
    };
  }>;
}

class GeminiError extends Error {
  constructor(public status: number) {
    super(`Gemini error: ${status}`);
  }
}

/** Hebrew message for the user when Gemini itself refuses the call. */
function geminiUserMessage(status: number): string {
  if (status === 402) return "מחולל המתכונים לא זמין כרגע: נגמרה יתרת החיוב של שירות ה-AI. נסו שוב מאוחר יותר.";
  if (status === 429) return "מחולל המתכונים עמוס כרגע. נסו שוב בעוד דקה.";
  return "מחולל המתכונים לא זמין כרגע. נסו שוב מאוחר יותר.";
}

const CATEGORY_LIST = [
  "פירות וירקות", "חלב ביצים ומעדנים", "מזווה ובישול", "בשר עוף ודגים", "מאפייה ולחמים",
  "קפואים", "משקאות", "חטיפים ומתוקים", "אחר",
];

// JSON mode alone only guarantees valid JSON, not its shape: gemini-3.5-flash-lite often
// returns ingredients as plain strings, which the parser then dropped (the 422). A response
// schema makes Gemini return {term, category} objects, with category limited to our list.
const INGREDIENT_SCHEMA = {
  type: "OBJECT",
  properties: {
    term: { type: "STRING" },
    category: { type: "STRING", enum: CATEGORY_LIST },
  },
  required: ["term", "category"],
  propertyOrdering: ["term", "category"],
};
const INGREDIENTS_SCHEMA = { type: "ARRAY", items: INGREDIENT_SCHEMA };
const RECIPE_SCHEMA = {
  type: "OBJECT",
  properties: {
    ingredients: INGREDIENTS_SCHEMA,
    recipe: { type: "STRING" },
  },
  required: ["ingredients", "recipe"],
  propertyOrdering: ["ingredients", "recipe"],
};

async function callGemini(prompt: string, responseSchema: object): Promise<string> {
  const res = await fetch(
    `https://generativelanguage.googleapis.com/v1beta/models/${GEMINI_MODEL}:generateContent?key=${GEMINI_API_KEY}`,
    {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        contents: [{ parts: [{ text: prompt }] }],
        generationConfig: {
          // Gemini 3 thinks at "high" by default, which can use up the output budget before the
          // JSON is written. This is a lookup task, so keep thinking low and leave room for a full recipe.
          thinkingConfig: { thinkingLevel: "low" },
          maxOutputTokens: 16384,
          responseMimeType: "application/json",
          responseSchema,
        },
      }),
    }
  );
  if (!res.ok) throw new GeminiError(res.status);
  const data: GeminiResponse = await res.json();
  const candidate = data.candidates?.[0];
  // Join every non-thought text part: the answer is not always in parts[0].
  const text = (candidate?.content?.parts ?? [])
    .filter(p => !p.thought && typeof p.text === "string")
    .map(p => p.text)
    .join("");
  lastGeminiInfo = {
    model: GEMINI_MODEL,
    finishReason: candidate?.finishReason ?? data.promptFeedback?.blockReason ?? "none",
    textLength: text.length,
    textStart: text.slice(0, 300),
  };
  if (!text.trim() || candidate?.finishReason !== "STOP") {
    console.warn(`[recipe] ${JSON.stringify(lastGeminiInfo)}`);
  }
  return text;
}

/** What the last Gemini call returned, for the "no ingredients" error. Never holds the key. */
let lastGeminiInfo: { model: string; finishReason: string; textLength: number; textStart: string } | null = null;
const geminiInfo = () => lastGeminiInfo;

async function fetchUrlText(url: string): Promise<string> {
  const res = await fetch(url, {
    headers: {
      "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
      "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
      "Accept-Language": "he,en-US;q=0.9,en;q=0.8",
      "Accept-Encoding": "gzip, deflate, br",
      "Cache-Control": "no-cache",
      "Pragma": "no-cache",
    },
    signal: AbortSignal.timeout(10000),
  });
  if (!res.ok) throw new Error(`Failed to fetch URL: ${res.status}`);
  const html = await res.text();
  // Strip tags, collapse whitespace
  const text = html
    .replace(/<script[\s\S]*?<\/script>/gi, " ")
    .replace(/<style[\s\S]*?<\/style>/gi, " ")
    .replace(/<[^>]+>/g, " ")
    .replace(/&nbsp;/g, " ")
    .replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/\s+/g, " ")
    .trim()
    .slice(0, 6000);
  return text;
}

export async function POST(req: NextRequest) {
  if (!GEMINI_API_KEY) {
    return NextResponse.json({ error: "GEMINI_API_KEY not configured" }, { status: 500 });
  }

  const body = await req.json() as { url?: string; text?: string };
  const { url, text } = body;

  if (!url && !text) {
    return NextResponse.json({ error: "Provide url or text" }, { status: 400 });
  }

  let recipeContent = text ?? "";
  const isFreeText = !url && !!text;
  if (url) {
    try {
      const fetched = await fetchUrlText(url);
      recipeContent = fetched + (text ? `\n\n${text}` : "");
    } catch (e) {
      return NextResponse.json({ error: `Could not fetch URL: ${e instanceof Error ? e.message : String(e)}` }, { status: 400 });
    }
  }

  const CATEGORIES = CATEGORY_LIST.join(", ");

  const ingredientInstructions = `Use the most specific Hebrew term that will match a supermarket product name — e.g. "פלפל שחור טחון" not "פלפל", "שמן קנולה" not "שמן", "בצל לבן" not "בצל", "קמח חיטה" not "קמח".
The term should match how the product is named on a supermarket shelf, so it starts with the main ingredient word.
Strip preparation adjectives that describe how the ingredient is prepared in the recipe but don't appear on product packaging — e.g. use "שומשום" not "שומשום קלוי", "שקדים" not "שקדים קצוצים", "גבינה" not "גבינה מגוררת".
Assign the correct category from the list above.`;

  // For free-text requests, generate a recipe and extract ingredients in one call
  const extractPrompt = isFreeText
    ? `You are a helpful cooking assistant. The user described a dish or meal: "${recipeContent}"
Write a full recipe in Hebrew using Markdown formatting, then list the main grocery ingredients.
Available supermarket categories: ${CATEGORIES}

${ingredientInstructions}

The recipe should include:
- A # heading with the dish name
- ## רכיבים section with a bullet list of ingredients with exact quantities (e.g. "- 3 ביצים גדולות", "- 200 גר שוקולד מריר 70%")
- ## הכנה section with numbered steps, each with enough detail to actually cook the dish
- Aim for a complete, useful recipe (150-300 words)

Return a JSON object with exactly two keys — put "ingredients" FIRST, then "recipe":
- "ingredients": an array of objects, each with "term" and "category"
- "recipe": the full Markdown recipe string

Example: {"ingredients":[{"term":"שוקולד מריר","category":"מזווה ובישול"},{"term":"ביצים","category":"חלב ביצים ומעדנים"}],"recipe":"# עוגת שוקולד\\n## רכיבים\\n- 200 גר שוקולד מריר\\n..."}
Return ONLY the raw JSON object, no markdown fences, no other text.`
    : `You are a grocery shopping assistant for an Israeli supermarket.
Given the following recipe content, extract the main grocery ingredients.
Available supermarket categories: ${CATEGORIES}

${ingredientInstructions}

Return ONLY a JSON array of objects, each with "term" and "category".
Example: [{"term":"עגבניות","category":"פירות וירקות"},{"term":"גבינה צהובה 28%","category":"חלב ביצים ומעדנים"},{"term":"שמן זית","category":"מזווה ובישול"}]
Include 5-15 ingredients. Skip basic pantry items like salt/oil unless prominent.

Recipe content:
${recipeContent}`;

  interface IngredientHint { term: string; category: string | null; }
  let ingredientHints: IngredientHint[] = [];
  let generatedRecipe: string | null = null;
  lastGeminiInfo = null;
  try {
    const raw = await callGemini(extractPrompt, isFreeText ? RECIPE_SCHEMA : INGREDIENTS_SCHEMA);
    // Strip markdown code fences if present
    const cleaned = raw.replace(/^```(?:json)?\s*/i, "").replace(/\s*```\s*$/, "").trim();

    const parseHints = (arr: unknown): IngredientHint[] => {
      if (!Array.isArray(arr)) return [];
      return arr
        .map((x): IngredientHint | null => {
          // Fallback for a bare string ingredient: keep the term, with no category hint.
          if (typeof x === "string") return { term: x.trim(), category: null };
          if (typeof x !== "object" || x === null) return null;
          const { term, category } = x as { term?: unknown; category?: unknown };
          return {
            term: String(term ?? "").trim(),
            // Ignore made-up categories: they would only make the category-filtered SQL passes miss.
            category: typeof category === "string" && CATEGORY_LIST.includes(category) ? category : null,
          };
        })
        .filter((x): x is IngredientHint => x !== null && x.term.length > 0)
        .slice(0, 15);
    };

    if (isFreeText) {
      // Try clean JSON.parse first
      let parsed: { ingredients?: unknown; recipe?: unknown } | null = null;
      try { parsed = JSON.parse(cleaned) as { ingredients?: unknown; recipe?: unknown }; } catch { /* fall through */ }

      if (parsed) {
        ingredientHints = parseHints(parsed.ingredients);
        if (typeof parsed.recipe === "string" && parsed.recipe.length > 20) generatedRecipe = parsed.recipe;
      } else {
        // Fallback: extract ingredients array by position
        const ingKey = cleaned.indexOf('"ingredients"');
        if (ingKey !== -1) {
          const arrStart = cleaned.indexOf("[", ingKey);
          const arrEnd = cleaned.indexOf("]", arrStart);
          if (arrStart !== -1 && arrEnd !== -1) {
            try { ingredientHints = parseHints(JSON.parse(cleaned.slice(arrStart, arrEnd + 1))); } catch { /* ignore */ }
          }
        }
        // Fallback: extract recipe string char-by-char
        const recipeKey = cleaned.indexOf('"recipe"');
        if (recipeKey !== -1) {
          const colon = cleaned.indexOf(":", recipeKey);
          const strStart = cleaned.indexOf('"', colon + 1);
          if (strStart !== -1) {
            let pos = strStart + 1;
            let recipeStr = "";
            while (pos < cleaned.length) {
              const ch = cleaned[pos];
              if (ch === "\\" && pos + 1 < cleaned.length) {
                const next = cleaned[pos + 1];
                if (next === "n") recipeStr += "\n";
                else if (next === "t") recipeStr += "\t";
                else recipeStr += next;
                pos += 2;
              } else if (ch === '"') {
                break;
              } else {
                recipeStr += ch;
                pos++;
              }
            }
            if (recipeStr.length > 20) generatedRecipe = recipeStr;
          }
        }
      }
    } else {
      const arrStart = cleaned.indexOf("[");
      const arrEnd = cleaned.lastIndexOf("]");
      if (arrStart !== -1 && arrEnd !== -1 && arrEnd > arrStart) {
        ingredientHints = parseHints(JSON.parse(cleaned.slice(arrStart, arrEnd + 1)));
      }
    }
  } catch (e) {
    if (e instanceof GeminiError) {
      console.error(`[recipe] Gemini returned ${e.status}`);
      return NextResponse.json({ error: geminiUserMessage(e.status) }, { status: 503 });
    }
    return NextResponse.json({ error: `Gemini failed: ${e instanceof Error ? e.message : String(e)}` }, { status: 500 });
  }

  const ingredients = ingredientHints.map(h => h.term);

  if (ingredients.length === 0) {
    // Read through a function: TypeScript can't see callGemini() setting it.
    const info = geminiInfo();
    console.error(`[recipe] no ingredients parsed: ${JSON.stringify(info)}`);
    return NextResponse.json(
      {
        error: info
          ? `Could not extract ingredients from recipe (Gemini: ${info.finishReason}, ${info.textLength} chars)`
          : "Could not extract ingredients from recipe",
        debug: info,
      },
      { status: 422 }
    );
  }

  // For each ingredient, find the best matching product from DB.
  // Strategy: fetch up to 30 candidates that contain ANY ingredient token, then
  // score locally — products whose item_name contains ALL tokens score highest,
  // tiebreak by price. This avoids returning e.g. "פריכיות פלפל שחור" for "פלפל שחור".
  const results: Array<{ ingredient: string; product: Product | null; alternatives: Product[] }> = [];

  await Promise.all(
    ingredientHints.map(async ({ term: ingredient, category: categoryHint }) => {
      const normalize = (s: string) => s.replace(/יי/g, "י").replace(/וו/g, "ו");
      const tokens = ingredient.trim().split(/\s+/).filter(Boolean);
      // Each token gets up to 2 search variants: original + normalized (deduped)
      const tokenVariants = tokens.map(t => Array.from(new Set([t, normalize(t)])));
      if (tokens.length === 0) { results.push({ ingredient, product: null, alternatives: [] }); return; }

      const buildConditions = (withCategory: boolean) => {
        const conds: string[] = [];
        const args: (string | number)[] = [];
        if (BRANCH) { conds.push("branch_id = ?"); args.push(BRANCH); }
        conds.push("COALESCE(is_available, TRUE) = TRUE");
        if (withCategory && categoryHint) { conds.push("category = ?"); args.push(categoryHint); }
        // Each token: item_name must match at least one variant
        for (const variants of tokenVariants) {
          conds.push(`(${variants.map(() => "item_name LIKE ?").join(" OR ")})`);
          args.push(...variants.map(v => `%${v}%`));
        }
        return { conds, args };
      };

      const query = (conds: string[], args: (string | number)[]) => db.execute({
        sql: `SELECT item_code,item_name,item_price,unit_of_measure,quantity,category,manufacturer_name,branch_id,last_updated,COALESCE(is_available,TRUE) as is_available
              FROM products WHERE ${conds.join(" AND ")} AND COALESCE(is_available,TRUE) = TRUE ORDER BY item_price ASC LIMIT 30`,
        args,
      });

      try {
        let rows: Product[] = [];

        // Try 1: all tokens + category filter
        if (categoryHint) {
          const { conds, args } = buildConditions(true);
          rows = (await query(conds, args)).rows as unknown as Product[];
        }

        // Try 2: all tokens, no category filter
        if (rows.length === 0) {
          const { conds, args } = buildConditions(false);
          rows = (await query(conds, args)).rows as unknown as Product[];
        }

        // Try 3: first token only + category (modifier words like "קלוי" may not appear in product names)
        if (rows.length === 0) {
          const conds: string[] = [];
          const args: (string | number)[] = [];
          if (BRANCH) { conds.push("branch_id = ?"); args.push(BRANCH); }
          conds.push("COALESCE(is_available, TRUE) = TRUE");
          if (categoryHint) { conds.push("category = ?"); args.push(categoryHint); }
          const v0 = tokenVariants[0];
          conds.push(`(${v0.map(() => "item_name LIKE ?").join(" OR ")})`);
          args.push(...v0.map(v => `%${v}%`));
          rows = (await query(conds, args)).rows as unknown as Product[];
        }

        // Try 4: first token, no category
        if (rows.length === 0) {
          const conds: string[] = [];
          const args: (string | number)[] = [];
          if (BRANCH) { conds.push("branch_id = ?"); args.push(BRANCH); }
          conds.push("COALESCE(is_available, TRUE) = TRUE");
          const v0 = tokenVariants[0];
          conds.push(`(${v0.map(() => "item_name LIKE ?").join(" OR ")})`);
          args.push(...v0.map(v => `%${v}%`));
          rows = (await query(conds, args)).rows as unknown as Product[];
        }

        if (rows.length === 0) { results.push({ ingredient, product: null, alternatives: [] }); return; }

        // Normalize Hebrew spelling variants: יי→י, double-yod, etc.
        // Score: reward name-start match heavily, whole-word moderately, category match bonus
        const score = (p: Product) => {
          const n = normalize(p.item_name);
          let s = tokens.reduce((acc, t) => {
            const nt = normalize(t);
            const startsWithToken = new RegExp(`^${nt}(\\s|$)`).test(n);
            const wholeWord = new RegExp(`(^|\\s)${nt}(\\s|$)`).test(n);
            return acc + (startsWithToken ? 6 : wholeWord ? 3 : n.includes(nt) ? 1 : 0);
          }, 0);
          if (categoryHint && p.category === categoryHint) s += 2;
          return s;
        };

        // Sort all rows by score desc, price asc
        const sorted = [...rows].sort((a, b) => {
          const sd = score(b) - score(a);
          return sd !== 0 ? sd : a.item_price - b.item_price;
        });

        const best = sorted[0];
        const alternatives = sorted.slice(1, 6); // up to 5 alternatives

        results.push({ ingredient, product: best, alternatives });
      } catch {
        results.push({ ingredient, product: null, alternatives: [] });
      }
    })
  );

  // Sort: matched first (by price), unmatched last
  const matched = results.filter(r => r.product !== null).sort((a, b) => (a.product!.item_price - b.product!.item_price));
  const unmatched = results.filter(r => r.product === null);

  return NextResponse.json({ results: [...matched, ...unmatched], ingredients, recipe: generatedRecipe });
}
