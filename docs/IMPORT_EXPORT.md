# Import and export (JSON)

**Today → Backup → Export to a file** saves everything in the app as one JSON
file (tasks with their subtasks, repeat schedule and completion history, goals,
milestones, logged values, time entries, categories, notes and Health data).
Sample data is
left out. Save it in Files, iCloud Drive or send it to yourself.

**Today → Backup → Import from a file** reads such a file. Before anything
changes it shows what's in the file: how many items are new and how many are
already in the app.

- Items are matched by `id`. One that's already in the app is **updated** from
  the file; anything else is **added**. Nothing is ever deleted.
- Importing the same file twice changes nothing the second time.
- Keep exports private: they hold your personal data. Don't commit them to
  this (public) repository.

## Writing a file by hand

Almost everything is optional, so a file can be short. This adds a goal with a
milestone and three tasks (one due sometime in a week):

```json
{
  "goals": [
    { "id": "6F0C3E0A-1C2B-4D8E-9A51-2B7C9D3E4F10", "title": "Run a half marathon",
      "horizon": "longTerm", "dueDate": "2027-05-01" }
  ],
  "milestones": [
    { "id": "0B1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F5",
      "goalID": "6F0C3E0A-1C2B-4D8E-9A51-2B7C9D3E4F10", "title": "Run 10 km" }
  ],
  "tasks": [
    { "title": "Buy running shoes", "dueDate": "2027-01-10", "dueIsWeek": true,
      "goalID": "6F0C3E0A-1C2B-4D8E-9A51-2B7C9D3E4F10" },
    { "title": "First 5 km run", "dueDate": "2027-01-12T07:00", "hasDueTime": true,
      "milestoneID": "0B1D2E3F-4A5B-4C6D-8E9F-A0B1C2D3E4F5" },
    { "title": "Run", "dueDate": "2027-01-11",
      "recurrence": { "frequency": "weekly", "mode": "timesPerPeriod", "timesPerPeriod": 3 } }
  ]
}
```

- **ids** are only needed where something links to it. Items without one get a
  new id (so importing that file twice adds them twice).
- **Dates** can be a day (`"2027-01-10"`), a local time (`"2027-01-12T07:00"`)
  or full ISO 8601 (`"2027-01-12T12:00:00Z"`).
- A field left out keeps its current value, or the default for a new item.
- Links to things that don't exist are dropped, with a note in the preview.
- Field names are matched ignoring case (`goalId` works for `goalID`), and some
  common alternatives are understood: `type` for `horizon`, `isCompleted: true`
  for a completion date, `count` inside `recurrence` for "times per week", and
  `name`/`description` for `title`/`notes`. Anything else the app can't store
  is listed in the preview under "Won't be imported".

### Having an AI write the file

Paste this page into the chat and ask it to "write a Utility import file using
exactly these field names". Check the preview before tapping Import.

### Fields

| Item | Fields |
|---|---|
| categories | `id`, `name`, `colorKey`, `order` |
| goals | `id`, `title`, `notes`, `categoryID`, `milestoneGrace`, `healthMetric` (a Health metric, or `workoutCount`/`workoutMinutes`/`workoutDistance`), `workoutFilter` ("" = any workout), `horizon` (`longTerm`/`shortTerm`), `measurement` (`milestoneBased`, `taskBased`, `targetValue`, `numeric`, `duration`, `frequency`, `habitBased`), `targetValue`, `startValue`, `unit`, `frequencyPeriod` (`week`/`month`), `startDate`, `dueDate`, `status` (`active`, `paused`, `completed`, `archived`), `parentGoalID`, `parentMilestoneID` |
| milestones | `id`, `goalID` (required), `title`, `notes`, `dueDate`, `completedAt`, `autoComplete`, `weight`, `order`, `checkpointValue` |
| tasks | `id`, `title`, `notes`, `priority` (0–3), `dueDate`, `hasDueTime`, `dueIsWeek`, `reminderOffsetMinutes`, `completedAt`, `categoryID`, `goalID` or `milestoneID`, `subtasks` [`title`, `isDone`], `recurrence` {`frequency` (`daily`/`weekly`/`monthly`), `interval`, `weekdays` (1 = Sunday … 7), `dayOfMonth`, `mode` (`fixed`, `afterCompletion`, `timesPerPeriod`), `timesPerPeriod`, `endDate`, `anchor`}, `completions` [`occurrenceDate`, `completedAt`], `pauses` [`start`, `end`], `workoutFilter` (missing = off, "" = any workout, or a type), `workoutsSince` |
| progressEntries | `id`, `goalID`, `date`, `value`, `note` |
| timeEntries | `id`, `start`, `end`, `note`, `taskID` or `goalID` |
| healthSamples | `metric` (`weight`, `bodyFat`, `steps`, `activeEnergy`, `restingEnergy`, `dietaryEnergy`, `protein`, `carbs`, `fat`, `bloodOxygen`), `date`, `value`; matched by metric and day |
| workouts | `type` ("Running"), `start`, `minutes`, `distanceKm`, `calories`; matched by type and start minute |
| notes | `id`, `text`, `richText` (RTF, base64), `createdAt`, `updatedAt`, `pinnedAt` |
