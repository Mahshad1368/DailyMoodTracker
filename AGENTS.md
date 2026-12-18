# MoodFlex V2

MoodFlex is a published SwiftUI iOS mood tracker. V2 updates the existing App Store app.
Repository `Mahshad1368/DailyMoodTracker`, branch `feature/v2-upgrade`, local checkout `/Users/mahshadjafari/Documents/Projects/MoodFlex`.

## Working agreements

- Communicate concisely in Persian, including for Finglish prompts. This project preference also applies to English prompts. When context becomes long or dense, remind the user and offer to create or refresh a concise handoff for a new chat.
- Inspect Git status and implementation first. Never assume a roadmap item is still pending. Preserve local changes, existing functionality and user data.
- Maintain V1 compatibility, bundle ID, deployment target and purchases. Preserve local storage, attachments and cloud synchronization.
- Prefer modular reusable SwiftUI components. Separate business logic from views. Avoid unnecessary dependencies. Ask for approval before major architecture changes.
- Build and verify after each task. The standing preference is to commit and push after finishing when explicitly requested. Never commit, push, merge, deploy or submit without the user's explicit request for the action.

## Sol and Luna orchestration

- Handle trivial tasks directly. Avoid unnecessary agent calls and run dependent tasks sequentially.
- For non-trivial development, spawn Sol for read-only analysis and planning. Wait for Sol, review the plan and resolve blockers. Then spawn Luna to implement only the agreed scope. Wait for Luna, verify the diff and test results, then report.

## Protected design identity

- Keep a premium, minimal, organic and sophisticated feel with muted natural colors, matte materials and subtle animations. Avoid neon, glow, excessive gradients and unnecessary cards. Support Light and Dark Mode.
- Emoji selection changes the entire app theme across tabs, screens, sheets and new components. Preserve transitions. Keep historical mood colors and chart colors independent of the current selection.
- Use native iOS emojis in the Home selector, central object and emoji picker. Elsewhere use existing clay assets without tint, falling back to the exact native emoji. Never substitute a category emoji for a custom emoji.
- Keep the circular selector and animated central object with emotion-specific geometry, colors and morphing. Preserve the neutral unselected state and custom personalization. Never show “Custom” as a fallback label.

## Product and data

- Home is a two-tap check-in. Prioritize the wheel, avoid scrolling at standard text sizes and keep greeting, date, streak and settings compact. Preserve Weekly Story visibility including Debug behavior. Include the Add Mood icon beside the question, an Add details bottom sheet, camera and microphone inside the note field, “Save” and Today's Timeline. Omit the redundant This Week card.
- History includes calendar, search, filters and previous entries. Insights provides meaningful emotional analysis. Mood Garden owns streaks, achievements, plant growth and lifetime statistics.
- V1 has five original moods and no custom emojis. Preserve legacy decoding and exact V2 identity for Amazing, Happy, Calm, Neutral, Sad, Anxious, Angry and Tired.
- Custom emojis have a user-editable base category. Persist the resolved category at creation. Never inherit a previous selection. Editing or deleting a profile must preserve historical identity.
- Never assign arbitrary numerical quality scores to emotions or average mood categories. Use consistent date filtering and meaningful denominators. Require sufficient data across multiple days for conclusions. Preserve historical identities, avoid repetition, unsupported conclusions and causal claims. Prefer local calculations without external AI APIs.

## Agreed roadmap

01. Mood data architecture and V1 compatibility.
02. Unified analytics date ranges 7D / 30D / 3M / 1Y.
03. Simplify Home and remove This Week.
04. Consolidate achievements and lifetime stats in Mood Garden.
05. Modular Insights redesign matching Home aesthetics.
06. Mood Overview with accurate percentages and drill-down.
07. Mood Over Time with 100% stacked mood charts.
08. Mood Connections using activity associations.
09. Your Patterns using local deterministic analysis.
10. Personalized Weekly Story redesign.
11. Weekly Stories archive.
12. Regression testing and V1-to-V2 upgrade verification.
