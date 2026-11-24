# QwikWins example: *Making the perfect cup of tea*

Status: **draft content for Rab's review** (24 Nov 2026). It follows [qwikwins-design.md](qwikwins-design.md); nothing
has been built.

Three pieces:

1. **Tea know-how diagnostic.** A standalone tool. It runs on its own in a community, or from the course.
2. **Making the perfect cup of tea.** The course: the diagnostic step, content at the learner's level, and a scenario
   check.
3. **Brew planner.** An app the learner keeps using after the course.

Scores are on a 0–10 scale per answer: 10 is the best way, 6 works but isn't the best, 3 is a common mistake, 0 is
wrong or unsafe.

---

## 1. Tool: Tea know-how diagnostic

| | |
|---|---|
| Type | Diagnostic |
| Owner | J's Tuition Club (Wayfinder: Joe) |
| Audience | J's Community; can also be published publicly as a free taster |
| Time | About 5 minutes, 10 questions |

### Inputs (parameters a course can pass in)

| Parameter | Values | Effect |
|---|---|---|
| `FOCUS` | `All` (default), `Hot`, `Fruit`, `Iced` | Shows only the questions for that area; the others are skipped and don't count |
| `CONTEXT` | `Home` (default), `Hospitality` | Changes the wording of scenarios ("your friend" or "a customer"); scoring is the same |

### Outputs (the contract: what a course can see)

| Output | Type | Meaning |
|---|---|---|
| `SCORE` | 0–100 | Total score as a percentage of the questions answered |
| `LEVEL` | Beginner / Intermediate / Advanced | Below 40 / 40–69 / 70 and over |
| `WEAK_AREAS` | List | Areas scoring below 50%, e.g. `Temperature, Fruit and herbal` |
| `AREA_<name>` | 0–100 each | Score per area (Water, Temperature, Timing, Milk and extras, Fruit and herbal, Iced, Storage) |

A course sees only these outputs, never the learner's individual answers.

### Questions

**D1. Water** (area: Water)
You're about to make a pot of tea. The kettle still has water in it from this morning. What do you do?
| Answer | Score |
|---|---|
| Empty it and boil fresh cold water | 10 |
| Top it up with fresh water and boil | 6 |
| Boil what's there; water is water | 3 |
| Use hot water from the tap to save time | 0 |

**D2. Black tea temperature** (area: Temperature)
What water do you want for a strong black tea, such as English Breakfast?
| Answer | Score |
|---|---|
| Freshly boiled, used straight away | 10 |
| Boiled and left for 5 minutes | 6 |
| Hand-hot | 3 |
| It doesn't matter | 0 |

**D3. Green tea** (area: Temperature)
A friend gives you good green tea. How do you brew it?
| Answer | Score |
|---|---|
| Water off the boil, about 70–80°C, for 2–3 minutes | 10 |
| Boiling water, but only for 1 minute | 6 |
| Boiling water for 4–5 minutes, like black tea | 3 |
| Cold water, straight from the tap | 0 |

**D4. Steeping a teabag** (area: Timing)
You're making a mug of black tea with a teabag. How long do you leave it?
| Answer | Score |
|---|---|
| 3–5 minutes, depending on how strong you like it | 10 |
| About 1 minute, then squeeze the bag to make it stronger | 3 |
| Until the tea is cool enough to drink | 3 |
| Dip it in and out a couple of times | 0 |

**D5. Milk in a mug** (area: Milk and extras)
You're making tea in a mug with a teabag. When does the milk go in?
| Answer | Score |
|---|---|
| After the tea has steeped and the bag is out | 10 |
| Halfway through steeping | 3 |
| Before the water, so it doesn't scald | 3 |
| Milk goes in with the bag and boiling water | 0 |

**D6. Lemon** (area: Milk and extras)
Someone asks for lemon in their black tea. What else do you check?
| Answer | Score |
|---|---|
| That they don't also want milk: lemon makes milk curdle | 10 |
| Whether they want sugar too | 6 |
| Nothing: add lemon and milk as usual | 0 |
| Add the lemon before the water so it infuses | 3 |

**D7. Fruit tea** (area: Fruit and herbal)
How do you make a fruit or herbal infusion?
| Answer | Score |
|---|---|
| Freshly boiled water, steep 5–8 minutes | 10 |
| Freshly boiled water, steep 1–2 minutes | 6 |
| Water off the boil, as for green tea | 3 |
| Cold water, left in the fridge, unless the pack says it's made for cold infusing | 0 |

> **Why D7 matters:** fruit and herbal infusions are plant material that hasn't been treated, so they are made with
> freshly boiled water. Products sold for cold infusion are prepared for it; ordinary ones aren't.

**D8. Milk in fruit tea** (area: Fruit and herbal)
A child wants milk in their strawberry fruit tea. What do you say?
| Answer | Score |
|---|---|
| Fruit teas are usually acidic, so milk may curdle; try it without, or a little honey | 10 |
| Fine, add plenty of milk | 0 |
| Add milk first, then the tea | 3 |
| Use cream instead | 3 |

**D9. Quick iced tea** (area: Iced)
It's hot, and you want iced black tea in 10 minutes. What's the best way?
| Answer | Score |
|---|---|
| Brew it double strength with hot water, then pour it over lots of ice | 10 |
| Brew it normally and put it in the fridge | 3 |
| Put teabags in cold water for 10 minutes | 3 |
| Brew normally and add 2 ice cubes | 6 |

**D10. Storage** (area: Storage)
Where do you keep loose tea?
| Answer | Score |
|---|---|
| In an airtight tin, away from light, heat and strong smells | 10 |
| In its paper bag in a cupboard | 6 |
| In a glass jar on a sunny windowsill, so you can see it | 3 |
| In the fridge, open, next to the onions | 0 |

### Scoring

- **Area scores:** total for that area's questions ÷ maximum × 100.
- **`SCORE`:** total ÷ (number of questions answered × 10) × 100.
- **`LEVEL`:** a Band rule on `SCORE`.
- **`WEAK_AREAS`:** areas below 50%.

In construct terms, every question is a scored multiple choice. A **Score** rule gives `{S:SCORE}`, and a **Band**
rule gives `LEVEL`. `FOCUS` maps to **show-when** on each question, e.g. D9 shows when `FOCUS` is `All` or `Iced`.

---

## 2. Course: Making the perfect cup of tea

| | |
|---|---|
| Type | Course |
| Includes | 1 run of the Tea know-how diagnostic; 12 months of the Brew planner |
| Pass mark for each scenario check | 70% |
| Attempts | 2 repeats; after that, Joe is notified to offer a mentoring session |

### Section 1: Know your level

| Step | Kind | Detail |
|---|---|---|
| 1.1 | **Tool step** | Tea know-how diagnostic. Passes `FOCUS = All`. Wants `SCORE`, `LEVEL`, `WEAK_AREAS`. Freshness: a result from the last 30 days can be reused if the learner chooses. |
| 1.2 | Information | "Your level is {A:LEVEL}. Here's what we'll cover…" The text lists `WEAK_AREAS`. |

### Section 2: Brewing well

The learner sees **only the content for their level**. The slide and video ranges are placeholders until Joe's
material exists.

| Step | Show when | Content |
|---|---|---|
| 2.1 Beginner: a proper mug of black tea | `{A:LEVEL} = 'Beginner'` or the section is being repeated | Slides 1–7, video 0–7 min: fresh water, a full boil, 3–5 minutes, bag out, then milk; don't squeeze the bag |
| 2.2 Intermediate: green, herbal and fruit | `{A:LEVEL} = 'Intermediate'` | Slides 8–10, video 8–12 min: temperature by tea type, why fruit infusions need boiling water, milk and lemon don't mix |
| 2.3 Advanced: iced and cold brew | `{A:LEVEL} = 'Advanced'` | Slides 11–19, video 13–20 min: flash chilling, cold brew in the fridge, iced fruit tea done safely, batch brewing |
| 2.4 Extra help | `WEAK_AREAS` includes an area not covered at this level | A short clip per weak area, e.g. *Storage in 2 minutes* |

### Section 2 check: Scenarios

All levels take the same check, so everyone shows they can apply it, not just recall it.

**S1.** Your friend's kettle was boiled 20 minutes ago. They want a strong builder's tea, fast.
| Answer | Score |
|---|---|
| Re-boil the kettle, then brew 4–5 minutes, bag out, then milk | 10 |
| Use the warm water and leave the bag in longer | 3 |
| Use the warm water and squeeze the bag hard | 0 |
| Microwave a mug of the warm water | 3 |

**S2.** A guest asks for iced fruit tea on a hot day, with an ordinary fruit tea (not a cold-infusion one).
| Answer | Score |
|---|---|
| Brew with freshly boiled water, steep 5–8 minutes, cool quickly over plenty of ice, then fridge | 10 |
| Brew with freshly boiled water and leave it on the side to cool for a few hours | 3 |
| Put the bags in cold water in the fridge overnight | 0 |
| Make it with water off the boil to save cooling time | 3 |

**S3.** Someone wants green tea but says it always tastes bitter.
| Answer | Score |
|---|---|
| Let the water cool to about 70–80°C and steep for 2–3 minutes | 10 |
| Add sugar to hide the bitterness | 3 |
| Use more tea for a shorter time with boiling water | 6 |
| Steep it longer so the bitterness "settles" | 0 |

**S4.** You're making a pot for four people: two take milk, one takes lemon, one takes it black.
| Answer | Score |
|---|---|
| Brew the pot, pour, then add milk or a lemon slice to each cup, never both | 10 |
| Add milk to the pot so it's ready for everyone | 0 |
| Make the lemon one in a separate mug with milk | 3 |
| Brew it stronger and let people add water | 6 |

**S5.** You want a big jug of iced black tea for a party tomorrow.
| Answer | Score |
|---|---|
| Cold brew it: teabags in cold water in the fridge overnight, then strain; keep it chilled | 10 |
| Brew it hot tonight and leave it on the side until the party | 3 |
| Brew it hot tomorrow and add a few ice cubes | 6 |
| Steep teabags in warm water on the side overnight | 0 |

**Result:** a **Band** rule on the check score.
- **70% or more: Pass.** Section 3 appears.
- **Below 70%:** **Repeat section**. Section 2 shows again, this time with the Beginner content (2.1), plus the
  content for the learner's own level. It allows 2 repeats; after the last, Joe is notified.

### Section 3: Tea for a crowd *(outline only)*
Batch brewing, keeping tea hot (or cold) for an hour, and timing a round for 10 people. It has its own short scenario
check.

### Finish
The learner is told the **Brew planner** is now in *My tools* for 12 months.

---

## 3. App: Brew planner

| | |
|---|---|
| Type | App |
| Runs | Unlimited for 12 months (included with the course); sold separately as a subscription |

**Inputs:** the tea (black, green, white, oolong, herbal, fruit), hot or iced, mug or pot, how many cups, and with or
without milk.

**Outputs:**
- water temperature and steep time;
- method (for iced: flash chill or cold brew, with the safe method for fruit infusions);
- tea quantity for the number of cups;
- "Milk: yes or no", with a warning if lemon is also chosen.

Each run is a workbook, so the learner builds a history of their brews. Later it could show "your usual".

---

## 4. Demo set-up (when Rab says go)

| Organisation | Type | Parent | Role in the demo |
|---|---|---|---|
| **QWS_Admin** | Platform | – | Runs the platform and the Store; approves publishing |
| **J's Tuition Club** | Wayfinder | QWS_Admin | Authors the course, the diagnostic and the app; admin **Joe** |
| **J's Community** | Community | J's Tuition Club | Individuals Joe invites; Subscribers group with 2–3 demo learners |
| **Acme Cafés Ltd** | Client | J's Tuition Club | A business buyer: sees only the course plus the app, with staff as Subscribers |
| *(none yet)* | | | Left empty to demo onboarding a new client live |

Demo learners would show:
- one learner at **Beginner** who repeats Section 2;
- one learner at **Advanced** who passes straight away;
- one learner who **reuses** a recent standalone diagnostic result.
