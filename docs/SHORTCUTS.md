# Apple Health → Utility with Shortcuts

With a free Apple ID the app can't read Apple Health itself (Apple doesn't
allow it; tested 2026-12-26). Apple's **Shortcuts** app can, and it can pass
what it reads to three Utility actions:

- **Save Health Data**: saves days of one Health metric (weight, steps, energy,
  protein…) to Tracker → Health. One value is kept per day, so sending the same
  days again updates them. Goals can follow a metric ("Track from Health").
- **Log Goal Value**: adds a value to a target-value or numeric goal. The same
  value twice on one day is logged once, so a daily automation is safe.
- **Complete Task**: checks off a task. A repeating task is checked off for
  today; running it again the same day does nothing.

Open Utility once after installing so Shortcuts sees its actions.

## Health data → Tracker → Health (recommended)

One shortcut can send every metric. For each metric:

1. **Find Health Samples**: Type (e.g. **Steps**), Start Date **is in the last
   7 days**. For daily totals (steps, energy, protein, carbs, fat) choose
   **Group By: Day**; for blood oxygen, Group By Day gives the day's average.
   For weight and body fat, leave grouping off.
2. **Get Details of Health Sample** → **Value**, and again → **Start Date**.
3. **Text**: put the Value variable, a new line, then the Start Date variable.
   (Shortcuts writes all the values, then all the dates — the format Utility
   reads.)
4. **Save Health Data** (search "Utility"): Metric **Steps**, Data: the Text.

Repeat steps 1–4 for each metric in the same shortcut. Utility also accepts
"value - date" (or "value : date") pairs, one per line or all run together on one line
("15000 - Dec 24, 2026 at 12:11 AM 3200 - Dec 25, 2026 at 12:07 AM …"). A name
before each pair ("Steps - 15000 : 2026-12-24" or "Steps | 15000 | 2026-12-24") is skipped. If the numbers of values and dates differ, the
action stops with a message instead of guessing.

**All metrics in one action:** choose Metric **Several (by name)** and put each
metric's name before its values, e.g. a Text with
`Steps - <Value> : <Start Date>` for steps, `Weight - <Value> : <Start Date>`
for weight, and so on. Utility saves each value to the metric it names.
Names it knows: Weight, Body Fat Percentage, Steps, Active Energy, Resting
Energy, Dietary Energy, Protein, Carbohydrates, Total Fat, Blood Oxygen (and
Apple Health's longer names, e.g. "Active Energy Burned"). Values can carry
units ("205.4 lb", "97 %"); body fat and blood oxygen sent as 0.182 / 0.97 are
read as percentages. With a single metric chosen, a name for a different
metric stops the action instead of saving to the wrong place.

**When to run it:** iOS doesn't let Shortcuts read Health while the phone is
locked, so a night-time automation fails. Use **Automation → App → Utility →
Is Opened → Run Immediately**: each time you open Utility, the data is fresh.

To make a goal follow the data: edit the goal (target-value or amount goals),
**Track from Health → Weight**. Set **Milestone grace** (e.g. 3 lbs): a reached
milestone stays checked until the value goes back past it by more than that.

## Weight → "Lose 30 lbs" with Log Goal Value (older way)

1. **Shortcuts → Automation → + → Time of Day.** Pick 8:00 AM, Daily, and
   **Run Immediately** (no confirmation). Tap Next, then **New Blank Automation**.
2. Add **Find Health Samples**:
   - Type: **Weight**
   - Sort by: **Start Date**, Order: **Latest First**, Limit: **1**
3. Add **Get Details of Health Sample** → **Value**.
   (Shortcuts uses the unit set in the Health app; use the same unit as the goal.)
4. Add **Log Goal Value** (search "Utility"):
   - Goal: **Lose 30 lbs**
   - Value: the **Value** from step 3
5. Done. Tap the play button once to try it: the goal's log gets today's weight,
   and milestones complete themselves when a weigh-in reaches them.

## Workouts → Tracker → Health

1. **Find Health Samples**: Type **Workouts**, Start Date **is in the last 30
   days**, Sort by **Start Date**, Latest First.
2. **Save Health Data**: Metric **Workouts**, Data: the Health Samples from step 1
   (Shortcuts turns them into a table: *Activity | Start Time | Duration |
   Distance | Calories*). A plain list of types and start times also works.

Put it in the same shortcut as your other metrics. Sending the same workouts
again updates them instead of adding copies. Duration is read as minutes;
distance in km, mi or m.

**Ticking off a task:** edit the task → **Complete from workouts → Any workout**
(or one type, e.g. **Running**). Workouts from the start of that week on count:
- a "3 times a week" task counts each workout once (a time you tick by hand
  stands in for that day's first workout, so nothing is counted twice);
- other repeating tasks complete when a workout comes in on or after the due day;
- a one-off task completes at the first workout.

**Goals:** a *times per period* goal can **Count workouts from Health**; a
*time spent* goal adds workout minutes; an *amount* goal can **Track from Health
→ Workouts (count / minutes / distance)**, e.g. "Run 100 km" with **Workout
type: Running**. Each goal chooses **Any workout** or one type.

## Notes
- Everything stays on the iPhone.
- If an automation shows "Already logged" or "already done today", nothing changed.
- A paid Apple Developer account later lets the app read Health directly.
