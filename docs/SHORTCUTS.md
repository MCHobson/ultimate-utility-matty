# Apple Health → Utility with Shortcuts

With a free Apple ID the app can't read Apple Health itself (Apple doesn't
allow it; tested 2026-12-26). Apple's **Shortcuts** app can, and it can pass
what it reads to two Utility actions:

- **Log Goal Value**: adds a value to a target-value or numeric goal. The same
  value twice on one day is logged once, so a daily automation is safe.
- **Complete Task**: checks off a task. A repeating task is checked off for
  today; running it again the same day does nothing.

Open Utility once after installing so Shortcuts sees its actions.

## Weight → "Lose 30 lbs" (every morning)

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

## Workouts → "Gym"

**With an Apple Watch:** Automation → + → **Apple Watch Workout** → choose
the workout type(s) → **Ends** → Run Immediately → add **Complete Task**,
Task: **Gym**.

**Without one** (counts any workout logged in Health that day):
1. Automation → + → **Time of Day**, 9:00 PM, Daily, Run Immediately.
2. **Find Health Samples**: Type **Workouts**, filter **Start Date is today**, Limit 1.
3. **If** Health Samples **has any value** → **Complete Task**, Task: **Gym** → End If.

## Notes
- Everything stays on the iPhone.
- If an automation shows "Already logged" or "already done today", nothing changed.
- A paid Apple Developer account later lets the app read Health directly.
