# 人生故事 · 回忆录 — Life Story website

This folder holds the publishable version of Helen's life-story website,
ready to go into the GitHub repository **life-story** and onto GitHub Pages.
It is the same website as the Muse prototype （人生故事 · 回忆录， slug
`ren-sheng-gu-shi-hui-yi-lu`): Claude's layout and pictures, the warm
rice-white and sage-green colours, the full library of 52 questions
(six life chapters + the six healthy-living themes), poems, free writing,
the four sharing levels, the book preview and printing.

## What each file is

- **index.html** — the whole website in one file. No build step:
  open it in a browser and it works. All the words are inside it in
  three languages — 中文 (first), English, हिन्दी — with the same
  optional second-language small print as the Muse site.
- **supabase-schema.sql** — the database setup for Supabase (the
  "records room" that will hold writers' accounts and stories).
  It creates the `profiles` and `stories` tables and the safety
  rules (row-level security) that make the four sharing levels real:
  只有我 / 所有成员 / 我选的人 / 所有人.
- **README.md** — this note.

## How saving works right now

- If a writer is **signed in** and the database tables exist, stories
  save to **Supabase** and follow them to any device.
- If nobody is signed in, or the tables are not set up yet, stories
  save **in the browser on that device** (localStorage), so the page
  always works. Two clearly marked sample stories （示例） appear the
  first time, just like in the Muse prototype.
- The sign-in button on the home page is a **labelled placeholder**:
  phone-number sign-in comes next, once the text-message (SMS)
  service inside Supabase is switched on together with Helen.

## The two next steps

1. **Run the SQL in Supabase.** Sign in at supabase.com → open the
   "lifestory" project → SQL Editor → New query → paste the whole of
   `supabase-schema.sql` → Run. (Plain instructions are also written
   at the top of that file.)
2. **Turn on GitHub Pages.** In the `life-story` repository:
   Settings → Pages → "Build and deployment" → Source: *Deploy from a
   branch* → Branch: `main`, folder `/ (root)` → Save. A few minutes
   later the site is live at
   https://helenwugrady-avon.github.io/life-story/
   The custom domain **renshenggushi.com** can be pointed at it later,
   once Helen buys it.

## About the key in the code

`index.html` contains the Supabase **publishable key**
(`sb_publishable_…`). That is the *public* key — Supabase designs it to
live inside website code that everyone can see. It is **not** the
database password and **not** the secret `service_role` key; those must
never be put in this repository. Safety does not come from hiding the
publishable key — it comes from the row-level security rules in
`supabase-schema.sql`, which the database enforces for every request.

## Notes

- Voice recording uses the device's own microphone (MediaRecorder) and
  the recording is saved with the story — it is never sent to any
  outside speech-to-text service. If a device cannot record, the page
  says so and typing still works.
- Writing has **no word limit** (same as StoryWorth); the page only
  shows a gentle count of how much has been written.
- Printing: on the book preview page, 「打印这本书」 prints only the
  book — cover on its own page, every story starting on a fresh page,
  photos printed whole. The printing advice follows the site language
  (copy shop in China; Lulu / Amazon KDP / IngramSpark in English).
