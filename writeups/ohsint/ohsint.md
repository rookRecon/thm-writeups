---
title: "OhSINT — TryHackMe Walkthrough"
platform: TryHackMe
room: "OhSINT"
room_url: "https://tryhackme.com/room/ohsint"
difficulty: Easy
category: OSINT
tags:
  - thm
  - osint
  - recon
  - exif
  - geolocation
status: complete
date: 2026-05-28
author: "rookRecon"
---

# OhSINT — TryHackMe Walkthrough

> Given a single image, build a complete identity profile of the account behind it using only open sources. OhSINT is the canonical "pivot from one artifact outward" exercise.

> [!NOTE]
> **Room:** [OhSINT](https://tryhackme.com/room/ohsint) · **Difficulty:** Easy · **Skills:** EXIF analysis · username enumeration · account correlation · BSSID geolocation · defeating client-side data hiding
>
> **Target note:** "OWoodflint" is a *fictional CTF persona*. Every account, email, password, and Wi-Fi network in this room was fabricated by the room author for training. None of it belongs to a real person — this is a sanctioned target.

---

## TL;DR

One downloaded image carries a username in its metadata. That username is a **selector**: feed it to an automated enumerator and it resolves to a Twitter/X account, a GitHub, and a WordPress blog. The Twitter bio leaks a **BSSID**, which a wardriving database (WiGLE) turns into a physical city. The WordPress blog hides an email and a password in plain sight — the password is "invisible" only because of a CSS colour trick that `curl` ignores entirely. Six minutes, one selector, full profile.

```
image.jpg ──exiftool──▶ username ──maigret──▶ ┌─ Twitter ──▶ BSSID ──WiGLE──▶ city + SSID
                                              ├─ GitHub  ──▶ location hint
                                              └─ WordPress ▶ email + hidden password + holiday
```

---

## Why this walkthrough is different

Most OhSINT writeups online do four things: dump all of `exiftool`, Google the username by hand, eyeball the WiGLE web map, and drag-select the white password text. That works, but it's slow, unreproducible, and teaches habits that don't scale to a real engagement. This walkthrough swaps each of those for the method an actual analyst would reach for:

- **Targeted metadata extraction** instead of scrolling a wall of EXIF.
- **Automated multi-platform username enumeration** (Maigret) that also *extracts* profile data, instead of manual searching.
- **The WiGLE API + `jq`** instead of clicking the web map — reproducible, scriptable, and it becomes copy-pasteable evidence.
- **`curl | grep` to defeat the hidden-text trick** instead of mouse-highlighting — and a short explanation of *why* "hidden in white" is not hiding at all.
- A **structured findings table** at the end, the way you'd hand intel to a teammate.

---

## Methodology

The mental model is **selector pivoting**. You start with one artifact (the image), extract a *selector* from it (a username), and use that selector to discover accounts. Each account is a new source you mine for more selectors (a BSSID, an email, a location) until the profile closes.

| Phase | Goal | This room |
| --- | --- | --- |
| 1. Artifact triage | Squeeze data out of the file itself | EXIF metadata |
| 2. Selector extraction | Find the pivot value | Username in `Copyright`/`Artist` |
| 3. Enumeration & correlation | Find accounts owning that selector | Maigret → Twitter, GitHub, WordPress |
| 4. Source exploitation | Mine each account for more data | bio, repos, blog posts |
| 5. Geolocation | Turn a technical artifact into a place | BSSID → WiGLE → city |
| 6. Reporting | Consolidate into a usable profile | findings table |

---

## Tooling & Setup

| Tool | Purpose | Install (Kali) |
| --- | --- | --- |
| `exiftool` | Read image metadata | preinstalled / `sudo apt install libimage-exiftool-perl` |
| `maigret` | Username enumeration + profile parsing | `pipx install maigret` (Python 3.11 recommended) |
| `sherlock` | Lighter-weight enumeration cross-check | `pipx install sherlock-project` |
| `curl` + `grep` | Pull raw page source past CSS hiding | preinstalled |
| `jq` | Parse JSON API responses | `sudo apt install jq` |
| WiGLE account | BSSID → geolocation lookup | free at wigle.net (API token on your account page) |

> [!TIP]
> **Researcher OPSEC.** Even against a fictional target, build the habit: route OSINT traffic through a VPN and use a sock-puppet account for any platform that requires a login, so your real identity and home IP never touch the target's infrastructure. Treat it as a rehearsal for engagements where it actually matters.

---

## Walkthrough

### Step 0 — Get the artifact

Download the image attached to the room (a desktop-wallpaper JPEG) into a clean working directory.

```bash
mkdir -p ~/thm/ohsint && cd ~/thm/ohsint
# move the downloaded image here, e.g. WindowsXP_1.jpg
ls -la
```

---

### Step 1 — Triage the image (metadata)

**Objective:** extract everything the file itself is willing to tell you, and find a selector to pivot on.

**Standard approach**

```bash
exiftool WindowsXP_1.jpg
```

This dumps ~40 fields and you scroll for the interesting one. Fine, but noisy.

**More effective approach** — ask for only the identity- and location-bearing fields, in machine-readable form:

```bash
# Targeted: only fields that tend to carry identity or location
exiftool -Artist -Copyright -Comment -XMP:all -GPS:all -j WindowsXP_1.jpg

# Or grep across grouped, short-form output
exiftool -a -G1 -s WindowsXP_1.jpg | grep -Ei 'artist|copyright|comment|author|owner|gps'
```

**Finding:** the `Copyright` / `Artist` field contains a username — your first **selector**.

> [!IMPORTANT]
> EXIF survives because most tools that *display* an image never *strip* it. The fields that matter for OSINT are predictable: `Artist`/`Copyright`/`Author` (identity), `GPS*` (location), `Comment`/`Software`/`Make`/`Model` (device fingerprinting). Note what's *absent* too — there's **no GPS** here, which tells you the geolocation will have to come from a pivot, not the file. Reading absence is as useful as reading presence.

<!-- screenshot: ![exiftool output showing the Copyright username](images/01-exiftool.png) -->

---

### Step 2 — Username enumeration (the big upgrade)

**Objective:** find every account that uses this username, without typing it into a dozen sites by hand.

**Standard approach**

```text
Search engine ▶ "OWoodflint" ▶ click results one by one
```

**More effective approach** — automate it. **Maigret** is the right tool here: it checks 500+ sites by default, and crucially it *parses* the profile pages it finds and extracts data (bios, linked accounts, IDs), so it does Phase 4 work for you in the same pass.

```bash
# Default run (500 top sites), write an HTML report you can attach to the writeup
maigret OWoodflint --html

# Cast a wider net (2500+ sites) if the default misses something
maigret OWoodflint -a

# Pro move: hand Maigret a profile URL and let it parse + recursively pivot
maigret --parse https://twitter.com/OWoodflint
```

Cross-check with **Sherlock** if you want a second opinion (it's a flat existence-checker — faster, less detail):

```bash
sherlock OWoodflint
```

**Finding:** the username resolves to three accounts — a **Twitter/X** profile, a **GitHub** account, and a **WordPress** blog.

> [!IMPORTANT]
> A hit is a *lead*, not proof of ownership. Confirm correlation before you trust it: do the accounts share the same avatar, the same bio phrasing, the same linked handles? Same display picture across Twitter + GitHub + WordPress is strong evidence it's one person. Maigret's parsing makes this correlation cheap because it surfaces the linking details for you. Sherlock will also throw false positives on sites that return `200` for any username — always click through to verify.

<!-- screenshot: ![maigret report listing discovered accounts](images/02-maigret.png) -->

---

### Step 3 — Mine the Twitter/X account

**Objective:** extract identity details and any technical artifacts.

Open the profile (via your sock puppet / VPN). Look at three things deliberately:

1. **The avatar** — it's a picture of a **cat**. (Answers the "what is the avatar of" question.) Habit worth keeping: download the avatar and reverse-image-search it (`images.google.com`, Yandex, PimEyes) — avatars are reused across platforms and often crack accounts that share no username.
2. **The bio / location field** — names the city directly, which you'll *independently confirm* via the BSSID in the next step. Two sources agreeing is how you raise confidence.
3. **The tweets** — one of them contains a **BSSID** (the MAC address of a wireless access point). Copy it exactly; it's the selector for Step 4.

**Finding:** avatar = cat; a stated city; and a **BSSID** of the form `B4:5D:50:AA:86:41` *(read the exact value off the live tweet — don't trust mine blindly)*.

> [!IMPORTANT]
> A profile page is a *source*, not just a picture. Bios, pinned posts, "joined" dates, who they follow, and stray technical strings (a MAC, an IP, an email) are all extractable intelligence. The BSSID here is the bridge from "online identity" to "physical location."

<!-- screenshot: ![twitter profile: cat avatar + BSSID in a tweet](images/03-twitter.png) -->

---

### Step 4 — Geolocate via the BSSID (WiGLE) — the second big upgrade

**Objective:** turn the access point's MAC address into a physical location.

**The concept:** wardrivers around the world log "I saw access point `X` at GPS coordinates `Y`" into crowdsourced databases. **WiGLE** is the largest. So a BSSID you found in a tweet can be matched against billions of those observations to place a router — and by extension its owner — on a map. (If you've done any wardriving yourself, this is the consumer side of the exact data you were uploading.)

**Standard approach:** wigle.net ▶ paste the BSSID into Advanced Search ▶ read the city off the map.

**More effective approach** — query the **WiGLE API** with `curl` and parse it with `jq`. This is reproducible, scriptable, and the JSON output drops straight into your writeup as evidence (no screenshot needed):

```bash
# Get your encoded token from your WiGLE account page (Account → "Encoded for use")
WIGLE_TOKEN="PASTE_YOUR_ENCODED_API_TOKEN"
BSSID="B4:5D:50:AA:86:41"   # the MAC from the tweet

curl -s "https://api.wigle.net/api/v2/network/search?netid=${BSSID}" \
  -H "Authorization: Basic ${WIGLE_TOKEN}" \
  -H "Accept: application/json" \
| jq '.results[] | {ssid, city, region, country, trilat, trilong}'
```

**Finding:** the API returns the network's **SSID** and a **city** with lat/long. The city matches the Twitter bio (confidence ↑), and the **SSID** answers the "what is the SSID of the WAP" question.

> [!CAUTION]
> WiGLE's free tier is rate-limited and the `netid` filter can be finicky — confirm the result matches what the web Advanced Search returns if anything looks off. Use the encoded token (not raw cookies), and keep queries to the minimum you need.

> [!IMPORTANT]
> BSSID geolocation is a genuinely powerful, real-world technique — it's how a leaked MAC in a photo, a screenshot, or a config file can deanonymise a location. The defensive takeaway: never post access-point MACs publicly, and randomise where you can.

<!-- screenshot: ![wigle api JSON result with city + SSID](images/04-wigle.png) -->

---

### Step 5 — Mine the GitHub account

**Objective:** pull any additional details (and practise VCS-metadata mining).

Read the profile and the repos — a README carries a location hint relevant to a room question.

**More effective approach** — don't stop at the rendered README. Version control leaks:

```bash
# List repos via the API (no auth needed for public data)
curl -s https://api.github.com/users/OWoodflint/repos | jq '.[].full_name'

# Clone and read commit metadata — author emails frequently leak real identities
git clone https://github.com/OWoodflint/<repo>.git
cd <repo> && git log --format='%an <%ae>  %ad'
```

**Finding:** location/profile detail confirming the city, plus practice spotting that commit history is a data source attackers routinely mine for real emails and names.

> [!IMPORTANT]
> `git log` author emails, old branches, and committed-then-deleted secrets are a staple of real recon. The rendered page is the polite surface; the `.git` history is the honest one.

<!-- screenshot: ![github profile / repo README](images/05-github.png) -->

---

### Step 6 — Mine the WordPress blog (defeat the hidden-text trick)

**Objective:** find the email and the "hidden" password.

The blog has a post containing an email address, a holiday mention, and a password that's been made the **same colour as the background** so it's invisible in the browser.

**Standard approach:** drag-select across the page (or `Ctrl+A`) to highlight the white text and reveal it.

**More effective approach** — the rendered page lies; the **source** doesn't. CSS colour is presentation, not security, so fetch the raw HTML and search it:

```bash
# Pull the page and grep for the things that matter, regardless of how they're styled
curl -s https://<the-wordpress-blog-url>/ | grep -iE 'password|gmail|email|color:\s*#fff'

# See it in context (the hidden text is in the DOM exactly like any other text)
curl -s https://<the-wordpress-blog-url>/ | sed -n '/[Pp]assword/,+2p'
```

**Finding:**
- an **email address** — `OWoodflint@gmail.com` — and the **site you found it on is the WordPress blog** (answers both the email question and the "what site" question);
- a **holiday location** mentioned in a post;
- the **password**, revealed in the raw HTML. *(Commonly documented as `pennYDr0pper.` — read the exact string out of your own `curl` output and trust that, not me.)*

> [!IMPORTANT]
> This is the single most transferable lesson in the room: **rendered ≠ source, and visual hiding is not security.** White-on-white text, `display:none`, off-screen positioning, `opacity:0`, comments in the HTML — `curl` and View-Source ignore all of it. The same instinct catches hidden form fields, commented-out credentials, and data smuggled in page metadata on real targets.

<!-- screenshot: ![curl output revealing the hidden password](images/06-wordpress.png) -->

---

## Findings Summary

The deliverable of any OSINT task isn't a list of flags — it's a consolidated profile. This is what you'd hand a teammate:

| Field | Value | Source | Method |
| --- | --- | --- | --- |
| Username (selector) | `OWoodflint` | Image EXIF | `exiftool` |
| Avatar subject | Cat | Twitter/X | manual review |
| City | *(from WiGLE + bio)* | Twitter bio + BSSID | bio read / WiGLE API |
| Access-point BSSID | `B4:5D:50:AA:86:41` *(verify)* | Tweet | manual review |
| Wi-Fi SSID | *(from WiGLE)* | WiGLE | API + `jq` |
| Email | `OWoodflint@gmail.com` | WordPress blog | `curl \| grep` |
| Email found on | WordPress blog | — | source review |
| Password | *(hidden text — read from source)* | WordPress blog | `curl \| grep` |
| Holiday location | *(from blog post)* | WordPress blog | source review |

---

## Room Answers

> [!WARNING]
> Spoilers. **Verify every value against your own run before publishing** — never put unverified findings under your name, and THM occasionally rotates room data. The exact-string answers (BSSID, SSID, password) are best read straight out of your own tool output.

<details>
<summary>Click to reveal answers</summary>

1. **What is this user's avatar of?** — A cat.
2. **What city is this person in?** — Read from the Twitter bio and confirmed via the WiGLE BSSID lookup. *(Verify.)*
3. **What is the SSID of the WAP he connected to?** — From the WiGLE API result for the BSSID. *(Verify in your output.)*
4. **What is his personal email address?** — `OWoodflint@gmail.com`
5. **What site did you find his email address on?** — His WordPress blog.
6. **Where has he gone on holiday?** — From the relevant WordPress blog post. *(Verify.)*
7. **What is the person's password?** — The hidden (white-on-white) text on the WordPress blog; read it from your `curl`/View-Source output. *(Commonly documented as `pennYDr0pper.` — confirm the exact string yourself.)*

</details>

---

## Key Takeaways

- **One selector unlocks a network.** A single username from metadata cascaded into three accounts and a physical location. Squeeze the artifact first.
- **Automate enumeration.** Maigret/Sherlock turn an hour of manual searching into seconds — and Maigret's parsing does correlation work for free.
- **Technical artifacts geolocate people.** A BSSID in a photo is a map pin. Defensively: don't publish access-point MACs.
- **Rendered ≠ source.** Client-side hiding (colour, `display:none`, opacity) is defeated by `curl`/View-Source every time. This is the room's most reusable lesson.
- **Reporting is the skill.** The findings table — not the flag list — is what makes this professional and portfolio-worthy.

---

## References

- [exiftool](https://exiftool.org/) — metadata extraction
- [Maigret](https://github.com/soxoj/maigret) — username enumeration + profile parsing
- [Sherlock](https://github.com/sherlock-project/sherlock) — username existence checker
- [WiGLE API docs](https://api.wigle.net/) — `/api/v2/network/search`
- [OSINT Framework](https://osintframework.com/) — tool/source directory
