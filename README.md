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
- **Sign-in is real, and there are no text messages.** On the home
  page the writer chooses one of two ways, both with a password they
  pick themselves (at least 6 characters):
  - **Email** — a real email address + password.
  - **Phone number** — country picker (China +86 first) + number +
    password. Under the hood the number becomes a private
    account name shaped like an email
    (`8613800000000@phone.lifestory.local`) because Supabase sign-in
    works with email + password; the writer only ever sees their
    phone number. No SMS is ever sent — there is no Twilio.
  Registration also asks first + last name, saved to the writer's
  `profiles` row (with the phone number for phone accounts; an email
  account's address lives in the account itself). Signed-in writers
  can change their own password, and their own phone number or email
  (they first type the current password to prove it is them).

## Status and the one remaining setting

- The SQL (`supabase-schema.sql`) has been run in the "lifestory"
  Supabase project, and GitHub Pages is on — the site is live at
  https://helenwugrady-avon.github.io/life-story/
  The custom domain **renshenggushi.com** can be pointed at it later,
  once Helen buys it.
- **One Supabase setting is still needed** (Helen, in the dashboard):
  open the "lifestory" project → **Authentication → Providers →
  Email** → make sure the Email provider is **enabled**, and turn
  **"Confirm email" OFF**. It must be off because phone accounts use
  an address that has no inbox, and real-email writers should also
  get in straight away. The trade-off, in one sentence: anyone who
  knows a writer's password can sign in as them, so passwords matter
  — there is no confirmation step to catch a stranger.
  Until this is set, sign-in may ask for an email confirmation the
  writer cannot complete; the site shows a gentle message and keeps
  saving on the device, so nothing is lost.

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
