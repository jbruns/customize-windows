---
status: accepted
---

# Quiet Firefox by policy, not with a generated profile

Firefox is the browser the Loadout installs, and it interrupts its owner too: welcome pages, sponsored shortcuts, stories, recommendations, studies and AI features. We decided to turn those off with Mozilla's own Group Policy settings, in the Overlay, as for Edge, and to leave everything a web page can use as Mozilla ships it. Quiet is about what Firefox does unprompted, not about what sites can do.

## Considered Options

- **A profile generated with ffprofile.** What the owner used before. Rejected: beside the annoyances it turns off WebGL, WebRTC, media devices and third-party cookies by default, and sites break without saying why. In a side-by-side test with Firefox 162, Google's embedded sign-in did not appear on Claude's sign-in page with its defaults, and did with stock Firefox and with these policies. It also turns off malware checks and automatic updates, sets preferences Mozilla does not document as policy, and has to be made again for each profile.
- **Mozilla's Strict tracking protection.** Rejected as a default: Mozilla itself warns that it breaks some sites. The owner can choose it in Settings.

## Consequences

- The policies apply to every Firefox profile and do nothing where Firefox is not installed.
- uBlock Origin is installed by policy, and the owner can turn it off for one site or altogether. A site that misbehaves should be tried without it first.
- Skipping the Terms of Use screen means Mozilla takes the terms as accepted. Remove that entry to be asked.
- AI features are off but not locked, so choosing one is still possible.
- Mozilla's policy templates are a checked and watched source, like Microsoft's.
