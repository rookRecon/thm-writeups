# TryHackMe Writeups

Personal walkthroughs for TryHackMe rooms, written for clarity and for techniques that scale beyond the box. Each writeup leads with the *methodology* and prefers the tooling an analyst would actually reach for over the click-by-click manual route.

> [!NOTE]
> **Ethics.** Everything here targets intentionally vulnerable, sanctioned training environments (CTF rooms with fictional personas and fabricated data). Nothing in this repo targets real people or systems. These notes are for education and authorised practice only.

## Writeups

| Room | Difficulty | Category | Writeup |
| --- | --- | --- | --- |
| OhSINT | Easy | OSINT | [writeups/ohsint/ohsint.md](writeups/ohsint/ohsint.md) |

## Structure

```
.
├── README.md                     # this index
├── _templates/                   # reusable writeup template (Obsidian Templates plugin)
│   └── thm-writeup-template.md
├── writeups/
│   └── <room>/
│       ├── <room>.md             # the walkthrough
│       └── images/               # screenshots for that room
└── scripts/                      # optional helper scripts
```

## Conventions

- Files use only the five alert types that render in **both** Obsidian and GitHub: `NOTE`, `TIP`, `IMPORTANT`, `WARNING`, `CAUTION`.
- Links and image embeds use standard Markdown (relative paths) so they work in both tools — no `[[wikilinks]]` inside published writeups.
- Final answers live behind a collapsible `<details>` block so the page isn't a spoiler at a glance.

---
*Built and maintained in Obsidian, published from the same folder via Git.*
