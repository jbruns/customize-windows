---
status: accepted
---

# Control when updates interrupt, never whether they install

Restarts and feature upgrades that Windows starts on its own are the largest interruption a Quiet machine still has. We decided to pin the feature release and give the owner a fixed number of days to restart after an update before Windows does it, and to leave updates fully automatic otherwise, because a machine that stops installing security updates is no longer Stable.

## Considered Options

- **Turn automatic updates off, or pause them without limit** (what Atlas does by default). Rejected: it removes the interruption by removing the updates.
- **Never restart while the owner is signed in.** Rejected: Microsoft documents that policy as legacy, not applying to Windows 11, and able to stop update restarts altogether.
- **Leave Windows Update alone.** Rejected: an unchosen restart or feature upgrade is an Annoyance by our own definition.

## Consequences

- After the deadline and grace period Windows restarts whatever the owner is doing. That forced restart is the price of staying Stable.
- The pinned feature release must be moved by hand when the owner wants the next one, and must differ between Windows 11 and Windows 10.
- The same test applies to every later setting: if a way to be Quiet reduces security updates or default protections, it is not taken.
