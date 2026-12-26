---
paths:
  - "mobile/**"
---

# Mobile app

- It must work with no signal. Read through the cache in `mobile/lib/offline/`, and send anything a climber can do on a mountain through its outbox. Don't call `fetch` directly.
- On-mountain screens: big tap targets, one hand, readable in bright sun, at most two taps to log a summit.
- Purchases go through RevenueCat, never Stripe. Apple rejects the app otherwise.
- Browsing must work signed out, and each permission prompt must say why. Apple checks both.
- Expo packages are pinned to one canary build. Upgrade them together or not at all.
- A cloud thread can check types but can't run a simulator. Say that a screen wasn't seen running, or ask to run the thread on Ben's computer.
- Plans and store steps: `docs/mobile_roadmap.md`.
